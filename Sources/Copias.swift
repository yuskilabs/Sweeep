import Foundation
import AppKit

/// Copias de seguridad de los ajustes y datos de una app en un solo archivo «.sweeep».
///
/// Es un tar comprimido: primero `manifiesto.json` y después los archivos con su ruta relativa a la carpeta del usuario.
/// Solo entra lo que está en sitios conocidos de esa carpeta (`rutaValida`), y al restaurar se aplica la misma regla,
/// porque el archivo puede venir de cualquier parte.
enum Copias {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser.path
    static let tipo = "sweeep"
    static let formato = 1
    private static let nombreManifiesto = "manifiesto.json"

    struct Elemento: Codable, Hashable, Identifiable {
        let ruta: String            // relativa a la carpeta del usuario
        let categoria: String
        var bytes: Int64
        var compartido: Bool
        var id: String { ruta }

        var url: URL { URL(fileURLWithPath: Copias.home + "/" + ruta) }
        var tipo: Categoria { Categoria.allCases.first { "\($0)" == categoria } ?? .otros }
        var existe: Bool { Copias.existe(url.path) }
    }

    struct Manifiesto: Codable {
        let formato: Int
        let app: String
        let bundleID: String
        let version: String
        let fecha: Date
        let macOS: String
        let carpeta: String         // carpeta del usuario donde se hizo
        var elementos: [Elemento]
        var bytes: Int64 { elementos.reduce(0) { $0 + $1.bytes } }
    }

    struct Fallo: LocalizedError {
        let texto: String
        var movidos: Borrador.Resultado?      // lo que se quedó en la Papelera, si no se pudo deshacer del todo
        init(_ t: String, movidos: Borrador.Resultado? = nil) { texto = t; self.movidos = movidos }
        var errorDescription: String? { texto }
    }

    /// Permite cancelar desde la interfaz un trabajo que va por detrás.
    final class Control {
        private let candado = NSLock()
        private var parar = false
        var cancelado: Bool { candado.lock(); defer { candado.unlock() }; return parar }
        func cancelar() { candado.lock(); parar = true; candado.unlock() }
        func comprobar() throws { if cancelado { throw Fallo("Cancelado") } }
    }

    static func existe(_ ruta: String) -> Bool { Borrador.inodo(ruta) != nil }

    static func esEnlace(_ ruta: String) -> Bool {
        var s = stat()
        return lstat(ruta, &s) == 0 && s.st_mode & S_IFMT == S_IFLNK
    }

    // MARK: - Qué puede entrar en una copia

    private static let carpetas: Set<String> = ["Application Support", "Preferences", "Containers", "Group Containers", "Application Scripts",
                                                "Saved Application State", "Autosave Information", "HTTPStorages", "WebKit", "Cookies"]
    /// Del sistema aunque no lleven «com.apple.» en el nombre.
    private static let delSistema: Set<String> = ["addressbook", "animoji", "callhistorydb", "callhistorytransactions", "cloudkit", "crashreporter", "caches",
                                                  "differentialprivacy", "dock", "facetime", "fileprovider", "icloud", "knowledge", "mobilesync", "networkserviceproxy",
                                                  "syncservices", "sweeep", "byhost", "loginwindow.plist", "mobilemeaccounts.plist", "contextstoreagent.plist"]

    /// ¿Es algo propio de una app dentro de la carpeta del usuario? Vale para guardar y para restaurar.
    static func rutaValida(_ ruta: String, bundleID: String) -> Bool {
        let p = ruta.components(separatedBy: "/")
        guard !p.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }), !ruta.contains("\0"), !ruta.contains("\n") else { return false }
        if p[0] == "Library" {
            guard p.count >= 3, carpetas.contains(p[1]) else { return false }
            // Fuera de Application Support solo valen los elementos sueltos, no lo de dentro de otra carpeta.
            let porEquipo = p[1] == "Preferences" && p[2] == "ByHost"
            guard p[1] == "Application Support" || p.count == (porEquipo ? 4 : 3) else { return false }
            let nombre = (porEquipo ? p[3] : p[2]).lowercased()
            guard !nombre.hasPrefix("."), !delSistema.contains(nombre) else { return false }
            if nombre.contains("com.apple.") { return bundleID.lowercased().hasPrefix("com.apple.") && nombre.contains(bundleID.lowercased()) }
            return true
        }
        if p.count == 1 { return p[0].hasPrefix(".") && !OtrosSitios.ocultosProtegidos.contains(p[0].lowercased()) }
        if p.count == 2, p[0] == ".config" { return !p[1].hasPrefix(".") }
        if p.count == 3, p[0] == ".local", ["share", "state"].contains(p[1]) { return !p[2].hasPrefix(".") }
        return false
    }

    /// Lo que se puede guardar de una app y lo que se queda fuera (se cuenta, no se calla).
    static func candidatos(_ restos: [Resto], bundleID: String) -> (dentro: [Elemento], fuera: [Resto]) {
        var dentro: [Elemento] = [], fuera: [Resto] = []
        for r in restos.filter({ $0.categoria.esDato && $0.categoria != .caches && $0.categoria != .registros }).sinAnidados {
            guard r.esArchivo, !r.deRoot, r.categoria != .icloud, r.url.path.hasPrefix(home + "/") else { fuera.append(r); continue }
            let rel = String(r.url.path.dropFirst(home.count + 1))
            guard rutaValida(rel, bundleID: bundleID), !esEnlace(r.url.path) else { fuera.append(r); continue }
            dentro.append(Elemento(ruta: rel, categoria: "\(r.categoria)", bytes: r.tamano, compartido: r.compartido))
        }
        return (dentro, fuera)
    }

    // MARK: - Medir y apartar las cachés

    struct Medida {
        var bytes: Int64 = 0
        var excluidos: [String] = []     // rutas relativas: cachés, temporales y conexiones abiertas
        var ilegibles: [String] = []
    }

    static func medir(_ ruta: String) -> Medida {
        var m = Medida()
        let raiz = URL(fileURLWithPath: home + "/" + ruta)
        let claves: [URLResourceKey] = [.fileSizeKey, .fileResourceTypeKey]
        /// Devuelve true si es una carpeta en la que no hay que entrar.
        func anotar(_ u: URL, _ rel: String) -> Bool {
            guard let v = try? u.resourceValues(forKeys: Set(claves)) else { m.ilegibles.append(rel); return false }
            switch v.fileResourceType {
            case .directory?:
                if esCache(u, rel, raiz: ruta) { m.excluidos.append(rel); return true }
                if access(u.path, R_OK | X_OK) != 0 { m.ilegibles.append(rel); return true }
            case .regular?:
                if access(u.path, R_OK) != 0 { m.ilegibles.append(rel) }
                m.bytes += Int64(v.fileSize ?? 0)
            case .symbolicLink?: break
            default: m.excluidos.append(rel)
            }
            return false
        }
        guard !anotar(raiz, ruta), Buscador.esCarpeta(raiz) else { return m }
        let base = raiz.path
        guard let en = fm.enumerator(at: raiz, includingPropertiesForKeys: claves, options: [], errorHandler: { u, _ in
            m.ilegibles.append(ruta + u.path.dropFirst(base.count)); return true
        }) else { m.ilegibles.append(ruta); return m }
        for case let u as URL in en {
            let rel = ruta + u.path.dropFirst(base.count)
            if anotar(u, rel) { en.skipDescendants() }
        }
        return m
    }

    private static func esCache(_ u: URL, _ rel: String, raiz: String) -> Bool {
        let dentro = rel.dropFirst(raiz.count + 1)
        if raiz.hasPrefix("Library/Containers/") && ["Data/Library/Caches", "Data/Library/Logs", "Data/tmp"].contains(dentro) { return true }
        if raiz.hasPrefix("Library/Group Containers/") && ["Library/Caches", "Library/Logs"].contains(dentro) { return true }
        guard LimpiezaExtra.cachesElectron.contains(u.lastPathComponent), rel != raiz else { return false }
        return LimpiezaExtra.cachesInternas(u.deletingLastPathComponent()).contains { $0.lastPathComponent == u.lastPathComponent }
    }

    // MARK: - Guardar

    /// Se llama fuera del hilo principal. Si algo no se puede leer, no se hace la copia: nunca queda una a medias.
    static func guardar(app: AppInfo, elementos: [Elemento], en destino: URL, control: Control, avance: @escaping (String) -> Void) throws {
        for e in elementos where (destino.path + "/").hasPrefix(e.url.path + "/") {
            throw Fallo("No se puede guardar la copia dentro de los datos que se copian. Elige otra carpeta.")
        }
        avance("Cerrando \(app.nombreVisible)…")
        guard Borrador.cerrar(Apps.completar(app, conTamano: false)) else {
            throw Fallo("\(app.nombreVisible) sigue abierta (quizá tiene cambios sin guardar). Ciérrala y vuelve a intentarlo.")
        }
        avance("Preparando los archivos…")
        var excluidos: [String] = [], ilegibles: [String] = [], entran: [Elemento] = []
        for var e in elementos where e.existe {
            try control.comprobar()
            let m = medir(e.ruta)
            e.bytes = m.bytes
            excluidos += m.excluidos
            ilegibles += m.ilegibles
            entran.append(e)
        }
        guard !entran.isEmpty else { throw Fallo("Ya no hay nada que guardar.") }
        if !ilegibles.isEmpty {
            Log.write("copia de \(app.bundleID): ilegibles \(ilegibles.prefix(20))")
            throw Fallo("No se puede leer \(ilegibles.count == 1 ? "1 archivo" : "\(ilegibles.count) archivos"), así que la copia estaría incompleta. Revisa que Sweeep tenga Acceso total al disco.\n\nPor ejemplo: ~/\(ilegibles[0])")
        }

        let temporal = fm.temporaryDirectory.appendingPathComponent("SweeepCopia-" + UUID().uuidString)
        try fm.createDirectory(at: temporal, withIntermediateDirectories: true)
        let parcial = destino.deletingLastPathComponent().appendingPathComponent("." + UUID().uuidString + ".parcial")
        // Solo se quita lo que acaba de crear Sweeep.
        defer { try? fm.removeItem(at: temporal); try? fm.removeItem(at: parcial) }

        let man = Manifiesto(formato: formato, app: app.nombreVisible, bundleID: app.bundleID, version: app.version, fecha: Date(),
                             macOS: ProcessInfo.processInfo.operatingSystemVersionString, carpeta: home, elementos: entran)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(man).write(to: temporal.appendingPathComponent(nombreManifiesto))
        let lista = temporal.appendingPathComponent("lista"), fuera = temporal.appendingPathComponent("fuera")
        try Data((entran.map(\.ruta).joined(separator: "\0") + "\0").utf8).write(to: lista)
        try Data((excluidos.map { "^" + escapar($0) }.joined(separator: "\n") + "\n").utf8).write(to: fuera)

        guard fm.createFile(atPath: parcial.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw Fallo("No se puede escribir en esa carpeta. Elige otra.")
        }
        try tar(["-czf", parcial.path, "-C", temporal.path, nombreManifiesto, "-C", home, "-X", fuera.path, "--null", "-T", lista.path],
                en: temporal, control: control) {
            avance("Guardando… \(Formato.tamano(tamano(parcial.path))) escritos")
        }

        // Se lee entera antes de darla por buena: tar comprueba la compresión y aquí se mira que esté todo.
        avance("Comprobando la copia…")
        let dentro = temporal.appendingPathComponent("contenido")
        try tar(["-tf", parcial.path], en: temporal, salida: dentro, control: control) {}
        let hay = Set(String(decoding: try Data(contentsOf: dentro), as: UTF8.self).split(separator: "\n").map { $0.hasSuffix("/") ? String($0.dropLast()) : String($0) })
        for e in entran where !hay.contains(e.ruta) { throw Fallo("La copia no ha quedado completa: falta ~/\(e.ruta).") }
        guard try leer(parcial).elementos.count == entran.count else { throw Fallo("La copia no ha quedado bien.") }

        try control.comprobar()
        if existe(destino.path) {
            // Ya se confirmó en el panel de guardar; aun así, la anterior va a la Papelera.
            do { try fm.trashItem(at: destino, resultingItemURL: nil) }
            catch { throw Fallo("Ya hay un archivo con ese nombre y no se puede mover a la Papelera. Ponle otro nombre.") }
        }
        try fm.moveItem(at: parcial, to: destino)
        Log.write("copia de \(app.bundleID): \(entran.count) elementos, \(tamano(destino.path)) bytes, en \(destino.path)")
    }

    private static func tamano(_ ruta: String) -> Int64 {
        var s = stat()
        return lstat(ruta, &s) == 0 ? Int64(s.st_size) : 0
    }

    /// Los patrones de tar tienen comodines.
    private static func escapar(_ s: String) -> String {
        s.reduce(into: "") { if "\\*?[]$^".contains($1) { $0 += "\\" }; $0.append($1) }
    }

    // MARK: - Leer

    static func leer(_ u: URL) throws -> Manifiesto {
        let (codigo, texto) = Buscador.ejecutar("/usr/bin/tar", ["-xOqf", u.path, nombreManifiesto])
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        struct Version: Decodable { let formato: Int }
        let datos = Data(texto.utf8)
        guard codigo == 0, let v = try? dec.decode(Version.self, from: datos) else {
            throw Fallo("«\(u.lastPathComponent)» no es una copia de Sweeep o está dañada.")
        }
        guard v.formato <= formato else { throw Fallo("Esta copia es de una versión más nueva de Sweeep. Actualiza Sweeep para abrirla.") }
        guard var m = try? dec.decode(Manifiesto.self, from: datos) else { throw Fallo("«\(u.lastPathComponent)» está dañada.") }
        var vistas = Set<String>()
        let todos = m.elementos.count
        m.elementos = m.elementos.filter { rutaValida($0.ruta, bundleID: m.bundleID) && vistas.insert($0.ruta).inserted }
        // Nada dentro de otro elemento de la misma copia.
        let rutas = m.elementos.map(\.ruta)
        m.elementos.removeAll { e in rutas.contains { e.ruta.hasPrefix($0 + "/") } }
        if m.elementos.count != todos { Log.write("copia \(u.lastPathComponent): \(todos - m.elementos.count) rutas no permitidas, descartadas") }
        guard !m.elementos.isEmpty else { throw Fallo("Esta copia no tiene nada que Sweeep pueda restaurar.") }
        return m
    }

    // MARK: - Restaurar

    /// Se llama fuera del hilo principal. Extrae aparte, manda lo actual a la Papelera y coloca lo de la copia.
    /// Si algo falla, lo deja todo como estaba.
    static func restaurar(_ copia: URL, _ man: Manifiesto, elegidos: [Elemento], apps: [AppInfo], control: Control,
                          avance: @escaping (String) -> Void) throws -> Borrador.Resultado {
        let casa = URL(fileURLWithPath: home)
        if let libre = try? casa.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           libre > 0, libre < man.bytes + 200_000_000 {
            throw Fallo("No hay sitio: la copia necesita \(Formato.tamano(man.bytes)) y quedan \(Formato.tamano(libre)) libres.")
        }
        avance("Extrayendo la copia…")
        // En el mismo disco que la carpeta del usuario, para que colocarlo sea solo cambiarlo de sitio.
        let temporal = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: casa, create: true)
        defer { try? fm.removeItem(at: temporal) }
        let datos = temporal.appendingPathComponent("datos")
        try fm.createDirectory(at: datos, withIntermediateDirectories: true)
        try tar(["-xpf", copia.path, "-C", datos.path], en: temporal, control: control) {}
        for e in elegidos {
            var ruta = datos.path
            for p in e.ruta.components(separatedBy: "/") {
                ruta += "/" + p
                guard existe(ruta), !esEnlace(ruta) else { throw Fallo("La copia está incompleta: falta ~/\(e.ruta). No se ha tocado nada.") }
            }
        }

        for a in apps {
            avance("Cerrando \(a.nombreVisible)…")
            guard Borrador.cerrar(Apps.completar(a, conTamano: false)) else {
                throw Fallo("\(a.nombreVisible) sigue abierta (quizá tiene cambios sin guardar). Ciérrala y vuelve a intentarlo. No se ha tocado nada.")
            }
        }
        try control.comprobar()

        avance("Colocando los archivos…")
        let r = try apartar(elegidos.filter(\.existe).map { Resto(url: $0.url, categoria: $0.tipo, confianza: .seguro, motivo: "", tamano: Buscador.tamano($0.url)) })
        var puestos: [Elemento] = []
        do {
            for e in elegidos {
                try fm.createDirectory(at: e.url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.moveItem(at: datos.appendingPathComponent(e.ruta), to: e.url)
                puestos.append(e)
            }
        } catch {
            Log.write("restaurar copia: \(error)")
            for e in puestos { try? fm.moveItem(at: e.url, to: datos.appendingPathComponent(e.ruta)) }
            try deshacer(r, "No se pudo colocar la copia (\(error.localizedDescription)).")
        }
        olvidarPreferencias()
        Log.write("copia restaurada de \(man.bundleID): \(puestos.map(\.ruta))")
        return r
    }

    /// Manda a la Papelera lo que se va a sustituir: o todo, o nada.
    static func apartar(_ l: [Resto]) throws -> Borrador.Resultado {
        guard !l.isEmpty else { olvidarPreferencias(); return Borrador.Resultado() }
        let r = Borrador.borrar(l, apps: [])
        olvidarPreferencias()
        if let f = r.fallos.first { try deshacer(r, "No se pudo apartar ~/\(f.0.url.path.dropFirst(home.count + 1)): \(f.1).") }
        return r
    }

    private static func deshacer(_ r: Borrador.Resultado, _ motivo: String) throws -> Never {
        let d = Borrador.restaurar(r.destinos, inodos: r.inodos)
        olvidarPreferencias()
        guard !d.pendientes.isEmpty else { throw Fallo(motivo + " Se ha dejado todo como estaba.") }
        var queda = r
        queda.destinos = d.pendientes
        queda.movidos = r.movidos.filter { d.pendientes[$0.id] != nil }
        throw Fallo(motivo + " Lo que había está en la Papelera y se puede devolver desde el Historial.", movidos: queda)
    }

    /// macOS guarda las preferencias en memoria: si no, la app vería las de antes.
    static func olvidarPreferencias() { Buscador.ejecutar("/usr/bin/killall", ["-u", NSUserName(), "cfprefsd"]) }

    // MARK: - tar

    private static func tar(_ args: [String], en temporal: URL, salida: URL? = nil, control: Control, cada: () -> Void) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        p.arguments = args
        // Sin esto, una app abierta desde el Finder no tiene idioma y tar no sabe guardar los nombres con acentos.
        p.environment = ["PATH": "/usr/bin:/bin", "LC_ALL": "en_US.UTF-8", "TMPDIR": temporal.path]
        let errores = temporal.appendingPathComponent("errores-" + UUID().uuidString)
        fm.createFile(atPath: errores.path, contents: nil)
        p.standardError = try FileHandle(forWritingTo: errores)
        p.standardInput = FileHandle.nullDevice
        if let salida {
            fm.createFile(atPath: salida.path, contents: nil)
            p.standardOutput = try FileHandle(forWritingTo: salida)
        } else { p.standardOutput = FileHandle.nullDevice }
        try p.run()
        while p.isRunning {
            if control.cancelado { p.terminate(); p.waitUntilExit(); throw Fallo("Cancelado") }
            cada()
            Thread.sleep(forTimeInterval: 0.2)
        }
        guard p.terminationStatus == 0 else {
            let t = String(decoding: (try? Data(contentsOf: errores)) ?? Data(), as: UTF8.self)
            Log.write("tar \(args.first ?? ""): código \(p.terminationStatus): \(t.prefix(2000))")
            if t.contains("No space left") { throw Fallo("No queda sitio en el disco.") }
            throw Fallo(args[0].hasPrefix("-c") ? "No se pudo guardar la copia: \(t.split(separator: "\n").first ?? "error desconocido")"
                                                : "La copia está dañada o no se puede leer. No se ha tocado nada.")
        }
    }
}
