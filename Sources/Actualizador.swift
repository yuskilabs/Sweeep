import Foundation
import AppKit
import Security

/// Actualización de Sweeep desde GitHub: la rama «app» del repositorio tiene siempre el último zip y su versión.
enum Actualizacion {
    static let web = URL(string: "https://github.com/yuskilabs/Sweeep")!
    static let origen = URL(string: "https://raw.githubusercontent.com/yuskilabs/Sweeep/app/")!
    static let fm = FileManager.default

    struct Fallo: Error {
        let texto: String
        var descargada: URL? = nil      // la app nueva, ya comprobada, si no se pudo colocar en su sitio
    }

    // MARK: - Versiones

    /// «Sweeep v2.6 · commit abc1234 · fecha» → «2.6»
    static func leerVersion(_ texto: String) -> String? {
        guard let r = texto.range(of: #"^Sweeep v[0-9]+(\.[0-9]+){1,2}(?=\s)"#, options: .regularExpression) else { return nil }
        return String(texto[r].dropFirst("Sweeep v".count))
    }

    /// 2.10 es mayor que 2.9, y 2.6 es igual que 2.6.0.
    static func esMayor(_ a: String, que b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let m = i < x.count ? x[i] : 0, n = i < y.count ? y[i] : 0
            if m != n { return m > n }
        }
        return false
    }

    // MARK: - Descarga (se llama fuera del hilo principal)

    static func descargar(_ url: URL) throws -> Data {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        req.timeoutInterval = 60
        let sem = DispatchSemaphore(value: 0)
        var datos: Data?
        var motivo = "sin respuesta"
        URLSession.shared.dataTask(with: req) { d, resp, err in
            let codigo = (resp as? HTTPURLResponse)?.statusCode ?? 200
            if let err { motivo = err.localizedDescription }
            else if codigo != 200 { motivo = "GitHub respondió \(codigo)" }
            else { datos = d }
            sem.signal()
        }.resume()
        sem.wait()
        guard let datos else { throw Fallo(texto: "No se pudo conectar con GitHub (\(motivo)). Vuelve a intentarlo dentro de unos minutos.") }
        return datos
    }

    static func ultimaVersion(en base: URL = origen) throws -> String {
        let d = try descargar(base.appendingPathComponent("VERSION.txt"))
        guard let v = leerVersion(String(decoding: d, as: UTF8.self)) else {
            throw Fallo(texto: "No se entiende la versión publicada en GitHub.")
        }
        return v
    }

    // MARK: - Comprobación

    /// La app nueva tiene que cumplir el requisito de firma de la instalada: mismo identificador y mismo certificado.
    static func comprobarFirma(_ nueva: URL, como actual: URL) throws {
        var a: SecStaticCode?, n: SecStaticCode?
        var requisito: SecRequirement?
        guard SecStaticCodeCreateWithPath(actual as CFURL, SecCSFlags(), &a) == errSecSuccess, let a,
              SecCodeCopyDesignatedRequirement(a, SecCSFlags(), &requisito) == errSecSuccess, let requisito,
              SecStaticCodeCreateWithPath(nueva as CFURL, SecCSFlags(), &n) == errSecSuccess, let n else {
            throw Fallo(texto: "No se pudo leer la firma de la versión nueva, así que no se ha instalado.")
        }
        let opciones = SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate))
        let estado = SecStaticCodeCheckValidity(n, opciones, requisito)
        guard estado == errSecSuccess else {
            Log.write("actualización: firma rechazada (\(estado))")
            throw Fallo(texto: "La versión nueva no está firmada con el mismo certificado que esta, así que no se ha instalado.")
        }
    }

    // MARK: - Instalación

    /// Descarga la versión, la comprueba y la pone en el sitio de la actual, que va a la Papelera.
    static func instalar(version: String, en actual: URL, desde base: URL = origen) throws {
        if actual.path.contains("/AppTranslocation/") {
            throw Fallo(texto: "Mueve antes Sweeep a la carpeta Aplicaciones y vuelve a abrirla.")
        }
        let carpeta = fm.temporaryDirectory.appendingPathComponent("Sweeep-\(UUID().uuidString)")
        try fm.createDirectory(at: carpeta, withIntermediateDirectories: true)
        var conservar = false
        defer { if !conservar { try? fm.removeItem(at: carpeta) } }

        let zip = carpeta.appendingPathComponent("Sweeep.zip")
        try descargar(base.appendingPathComponent("Sweeep_v\(version).zip")).write(to: zip)
        guard Buscador.ejecutar("/usr/bin/ditto", ["-x", "-k", zip.path, carpeta.path]).0 == 0 else {
            throw Fallo(texto: "El archivo descargado está dañado. Vuelve a intentarlo.")
        }
        let nueva = carpeta.appendingPathComponent("Sweeep.app")
        let info = NSDictionary(contentsOf: nueva.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleShortVersionString"] as? String == version else {
            throw Fallo(texto: "El archivo descargado no es la versión \(version).")
        }
        try comprobarFirma(nueva, como: actual)

        var enPapelera: NSURL?
        do {
            try fm.trashItem(at: actual, resultingItemURL: &enPapelera)
        } catch {
            conservar = true
            Log.write("actualización: no se pudo retirar la versión actual (\(error.localizedDescription))")
            throw Fallo(texto: "macOS no dejó sustituir la app. Te enseño la versión nueva en el Finder: cierra Sweeep y arrástrala a Aplicaciones.", descargada: nueva)
        }
        do {
            try fm.moveItem(at: nueva, to: actual)
        } catch {
            Log.write("actualización: no se pudo colocar la nueva (\(error.localizedDescription)); se devuelve la anterior")
            if let e = enPapelera as URL? { try? fm.moveItem(at: e, to: actual) }
            throw Fallo(texto: "No se pudo colocar la versión nueva. Sigues con la que tenías.")
        }
        Log.write("actualización: instalada la \(version); la anterior está en la Papelera")
    }

    /// Espera a que termine el proceso y abre la app.
    static func abrir(_ app: URL, alTerminar pid: Int32) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "n=0; while /bin/kill -0 \"$1\" 2>/dev/null && [ $n -lt 3000 ]; do /bin/sleep 0.2; n=$((n+1)); done; /usr/bin/open \"$2\"",
                       "sh", String(pid), app.path]
        try p.run()
    }
}

/// Estado de la actualización para la interfaz.
final class Actualizador: ObservableObject {
    static let shared = Actualizador()

    enum Estado: Equatable {
        case sinBuscar, buscando, alDia, disponible(String), instalando(String), fallo(String)
    }

    @Published var estado: Estado = .sinBuscar
    @Published var ultimaBusqueda: Date?
    /// Se queda mientras se vuelve a buscar o se instala, para que el aviso no aparezca y desaparezca.
    @Published var versionNueva: String?
    /// Lo que trae la versión nueva, por versiones. Vacío si no se ha podido leer.
    @Published var notas: [NotasVersion] = []
    var instalando: Bool { if case .instalando = estado { return true }; return false }

    static var versionActual: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    private var ocupado: Bool {
        switch estado {
        case .buscando, .instalando: return true
        default: return false
        }
    }

    /// Al abrir la app y, si se queda abierta, como mucho una vez al día. Los fallos de conexión no se enseñan.
    func buscarSiToca() {
        guard Ajustes.shared.buscarActualizaciones else { return }
        if let u = ultimaBusqueda, Date().timeIntervalSince(u) < 86400 { return }
        buscar(manual: false)
    }

    func buscar(manual: Bool) {
        guard !ocupado else { return }
        let antes = estado
        ultimaBusqueda = Date()
        estado = .buscando
        DispatchQueue.global(qos: .utility).async {
            var nuevo: Estado
            var notas: [NotasVersion] = []
            do {
                let v = try Actualizacion.ultimaVersion()
                nuevo = Actualizacion.esMayor(v, que: Self.versionActual) ? .disponible(v) : .alDia
                Log.write("actualización: en GitHub está la \(v)")
                if case .disponible = nuevo, let d = try? Actualizacion.descargar(NotasVersion.origen) {
                    notas = NotasVersion.leer(String(decoding: d, as: UTF8.self))
                        .filter { Actualizacion.esMayor($0.version, que: Self.versionActual) && !Actualizacion.esMayor($0.version, que: v) }
                }
            } catch {
                let t = (error as? Actualizacion.Fallo)?.texto ?? error.localizedDescription
                Log.write("actualización: \(t)")
                nuevo = manual ? .fallo(t) : antes
            }
            DispatchQueue.main.async {
                self.estado = nuevo
                switch nuevo {
                case .disponible(let v): self.versionNueva = v; self.notas = notas
                case .alDia: self.versionNueva = nil; self.notas = []
                default: break
                }
            }
        }
    }

    func instalar(_ version: String) {
        guard !ocupado, !Store.shared.borrando else { return }
        estado = .instalando(version)
        let app = Bundle.main.bundleURL
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try Actualizacion.instalar(version: version, en: app)
                try Actualizacion.abrir(app, alTerminar: getpid())
                DispatchQueue.main.async { NSApp.terminate(nil) }
            } catch {
                let f = error as? Actualizacion.Fallo
                let t = f?.texto ?? error.localizedDescription
                Log.write("actualización: \(t)")
                DispatchQueue.main.async {
                    self.estado = .disponible(version)
                    Store.shared.mensaje = Mensaje(titulo: "No se pudo actualizar", texto: t)
                    if let u = f?.descargada { NSWorkspace.shared.activateFileViewerSelecting([u]) }
                }
            }
        }
    }
}

/// Un apartado de NOVEDADES.md: «## 4.0» y sus líneas «- …».
struct NotasVersion: Identifiable, Equatable {
    static let origen = URL(string: "https://raw.githubusercontent.com/yuskilabs/Sweeep/main/NOVEDADES.md")!
    let version: String
    var lineas: [String] = []
    var id: String { version }

    static func leer(_ texto: String) -> [NotasVersion] {
        var res: [NotasVersion] = []
        for l in texto.components(separatedBy: .newlines) {
            if l.hasPrefix("## ") {
                res.append(NotasVersion(version: l.dropFirst(3).trimmingCharacters(in: .whitespaces)))
            } else if l.hasPrefix("- "), !res.isEmpty {
                res[res.count - 1].lineas.append(String(l.dropFirst(2)))
            }
        }
        return res.filter { !$0.lineas.isEmpty }
    }

    /// Las de la versión instalada, que van dentro de la app.
    static let instalada: [NotasVersion] = {
        guard let u = Bundle.main.url(forResource: "NOVEDADES", withExtension: "md"), let t = try? String(contentsOf: u, encoding: .utf8) else { return [] }
        return leer(t).filter { $0.version == Actualizador.versionActual }
    }()
}
