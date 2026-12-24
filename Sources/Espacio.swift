import Foundation
import AppKit
import Darwin

/// Una carpeta o un archivo grande dentro del análisis de espacio.
final class NodoEspacio: Identifiable {
    let ruta: String
    let esCarpeta: Bool
    let modificado: Date
    weak var padre: NodoEspacio?
    var tamano: Int64 = 0
    var archivos = 0
    var hijos: [NodoEspacio] = []       // del que más ocupa al que menos
    var tamanoMenudo: Int64 = 0         // lo que suman los archivos y carpetas pequeños, que no se guardan uno a uno
    var sinPermiso = false
    var id: String { ruta }
    var nombre: String { ruta == "/" ? "Este Mac" : (ruta as NSString).lastPathComponent }

    init(ruta: String, esCarpeta: Bool, modificado: Date) {
        self.ruta = ruta
        self.esCarpeta = esCarpeta
        self.modificado = modificado
    }

    /// .app, .photoslibrary… se ven como un solo archivo, igual que en el Finder.
    var esPaquete: Bool { esCarpeta && AnalisisEspacio.paquetes.contains((ruta as NSString).pathExtension.lowercased()) }
    var sePuedeAbrir: Bool { esCarpeta && !esPaquete }

    /// Quita el nodo del árbol y descuenta lo que ocupaba de las carpetas que lo contienen.
    func quitar() {
        padre?.hijos.removeAll { $0 === self }
        var p = padre
        while let n = p { n.tamano -= tamano; n.archivos -= archivos; p = n.padre }
        padre = nil
    }
}

/// Recorre una carpeta y mide lo que ocupa cada cosa. Solo lee: no abre archivos ni descarga nada de la nube.
final class AnalisisEspacio {
    static let paquetes: Set<String> = ["app", "photoslibrary", "musiclibrary", "tvlibrary", "imovielibrary", "fcpbundle", "logicx", "band",
                                        "bundle", "framework", "plugin", "kext", "appex", "xpc", "sparsebundle", "pages", "numbers", "key",
                                        "rtfd", "xcodeproj", "xcarchive", "pvm", "utm", "vmwarevm", "lrdata", "aplibrary", "scptd", "pkg", "mpkg"]
    /// Lo que no se recorre: otros discos, y el volumen de datos, que ya se ve por su ruta normal.
    static let saltar: Set<String> = ["/System/Volumes", "/Volumes", "/dev", "/net", "/home", "/private/var/vm", "/.vol", "/cores"]

    static let minimo: Int64 = 1_000_000        // por debajo, se suma en «archivos pequeños»
    static let grande: Int64 = 50_000_000       // desde aquí sale en «Archivos grandes»

    private let candado = NSLock()
    private var _cancelado = false
    func cancelar() { candado.lock(); _cancelado = true; candado.unlock() }
    var cancelado: Bool { candado.lock(); defer { candado.unlock() }; return _cancelado }

    private(set) var grandes: [NodoEspacio] = []
    private(set) var carpetasSinPermiso = 0

    /// Se llama fuera del hilo principal. nil si se cancela o no se puede leer.
    func recorrer(_ raiz: String, avance: (Int, Int64, String) -> Void) -> NodoEspacio? {
        // Que mirar una carpeta de iCloud, Drive o Dropbox no haga que se descargue (IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES).
        let politica = getiopolicy_np(3, 1)
        _ = setiopolicy_np(3, 1, 1)
        defer { _ = setiopolicy_np(3, 1, politica < 0 ? 0 : politica) }

        guard let c = strdup(raiz) else { return nil }
        defer { free(c) }
        var rutas: [UnsafeMutablePointer<CChar>?] = [c, nil]
        guard let fts = fts_open(&rutas, FTS_PHYSICAL | FTS_NOCHDIR, nil) else { return nil }
        defer { fts_close(fts) }

        // El disco de la carpeta elegida; al mirar todo el Mac, también el volumen de datos.
        var discos = Set<dev_t>()
        for r in raiz == "/" ? ["/", "/System/Volumes/Data"] : [raiz] {
            var s = stat()
            if stat(r, &s) == 0 { discos.insert(s.st_dev) }
        }

        var pila: [NodoEspacio] = []
        var enlaces = Set<UInt64>()             // archivos con varios enlaces duros: se cuentan una vez
        var total = 0, bytes: Int64 = 0
        var ultimo = Date()
        var resultado: NodoEspacio?

        while let e = fts_read(fts) {
            if total & 0x3FF == 0 {
                if cancelado { return nil }
                if Date().timeIntervalSince(ultimo) > 0.25 {
                    ultimo = Date()
                    avance(total, bytes, pila.last?.ruta ?? raiz)
                }
            }
            let info = Int32(e.pointee.fts_info)
            switch info {
            case FTS_D:
                let s = e.pointee.fts_statp.pointee
                let n = NodoEspacio(ruta: String(cString: e.pointee.fts_path), esCarpeta: true, modificado: Self.fecha(s))
                n.padre = pila.last
                pila.append(n)
                total += 1
                let enNube = s.st_flags & 0x4000_0000 != 0      // SF_DATALESS: solo está en la nube
                if enNube || (Self.saltar.contains(n.ruta) && n.ruta != raiz) || !discos.contains(s.st_dev) {
                    fts_set(fts, e, FTS_SKIP)
                }
            case FTS_DP, FTS_DNR:
                guard let n = pila.popLast() else { continue }
                if info == FTS_DNR { n.sinPermiso = true; carpetasSinPermiso += 1 }
                if n.esPaquete { n.hijos = []; n.tamanoMenudo = 0 }
                n.hijos.sort { $0.tamano > $1.tamano }
                if let p = pila.last {
                    p.tamano += n.tamano
                    p.archivos += n.archivos
                    if n.tamano >= Self.minimo || n.sinPermiso { p.hijos.append(n) } else { p.tamanoMenudo += n.tamano }
                    if n.esPaquete && n.tamano >= Self.grande && !dentroDePaquete(pila) { grandes.append(n) }
                } else {
                    resultado = n
                }
            case FTS_F, FTS_SL, FTS_SLNONE, FTS_DEFAULT:
                guard let p = pila.last else { continue }
                let s = e.pointee.fts_statp.pointee
                total += 1
                if s.st_nlink > 1, !enlaces.insert(UInt64(s.st_ino)).inserted { continue }
                let t = Int64(s.st_blocks) * 512
                bytes += t
                p.tamano += t
                p.archivos += 1
                if t >= Self.minimo && info == FTS_F {
                    let n = NodoEspacio(ruta: String(cString: e.pointee.fts_path), esCarpeta: false, modificado: Self.fecha(s))
                    n.tamano = t
                    n.archivos = 1
                    n.padre = p
                    p.hijos.append(n)
                    if t >= Self.grande && !dentroDePaquete(pila) { grandes.append(n) }
                } else {
                    p.tamanoMenudo += t
                }
            default: break
            }
        }
        if cancelado { return nil }
        grandes.sort { $0.tamano > $1.tamano }
        return resultado
    }

    private func dentroDePaquete(_ pila: [NodoEspacio]) -> Bool { pila.contains { $0.esPaquete } }

    private static func fecha(_ s: stat) -> Date { Date(timeIntervalSince1970: TimeInterval(s.st_mtimespec.tv_sec)) }

    // MARK: - Qué se puede mover a la Papelera

    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    /// Motivo por el que algo solo se enseña, o nil si se puede mover. Ante la duda, no se toca.
    static func intocable(_ ruta: String, home: String = AnalisisEspacio.home) -> String? {
        let ext = (ruta as NSString).pathExtension.lowercased()
        if ext == "app" { return "Es una app: quítala desde la pestaña Apps, con todos sus restos" }
        if ["photoslibrary", "musiclibrary", "tvlibrary"].contains(ext) || ruta.contains(".photoslibrary/") {
            return "Es una fototeca o biblioteca: borra su contenido desde su app"
        }
        if ruta.hasPrefix("/Volumes/") {
            let partes = ruta.split(separator: "/")
            if partes.count < 3 { return "Es un disco" }
            return partes[2].hasPrefix(".") ? "Es del sistema" : nil
        }
        if ruta.hasPrefix("/Users/Shared/") { return nil }
        guard ruta.hasPrefix(home + "/") else { return "Es del sistema o de otras cuentas: solo se enseña" }

        let partes = ruta.dropFirst(home.count + 1).split(separator: "/").map(String.init)
        let primera = partes[0]
        if primera == "Library" {
            guard partes.count >= 3 else { return "Es una carpeta de macOS" }
            if ["Mobile Documents", "CloudStorage"].contains(partes[1]) { return "Está en la nube: se borraría en todos tus dispositivos" }
            let abiertas: Set<String> = ["Application Support", "Caches", "Containers", "Group Containers", "Logs", "Developer"]
            guard abiertas.contains(partes[1]) else { return "Lo usa macOS o una app de Apple" }
            let l = partes[2].lowercased()
            if l.contains("com.apple.") || ["addressbook", "clouddocs", "mobilesync", "sweeep", "knowledge", "callhistorydb"].contains(l) {
                return l == "mobilesync" ? "Son copias del iPhone: están en la pestaña Limpieza" : "Lo usa macOS o una app de Apple"
            }
            if partes.count < (partes[1] == "Containers" ? 5 : partes[1] == "Group Containers" ? 4 : 0) { return "Son los datos de una app: quítalos desde la pestaña Apps" }
            return nil
        }
        if partes.count == 1 {
            let fijas: Set<String> = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Public", "Applications", "Sites"]
            if fijas.contains(primera) { return "Es una carpeta de macOS: entra para ver lo que hay dentro" }
            if OtrosSitios.ocultosProtegidos.contains(primera.lowercased()) { return "Lo usan la terminal u otras herramientas" }
        }
        if primera == ".Trash" { return "Ya está en la Papelera: vacíala para recuperar el espacio" }
        if [".ssh", ".gnupg"].contains(primera) { return "Son tus claves" }
        return nil
    }

    /// Lo anterior más las exclusiones del usuario.
    static func motivoIntocable(_ n: NodoEspacio, excluidos: [String]) -> String? {
        if n.sinPermiso { return "macOS no deja leerla" }
        if let m = intocable(n.ruta) { return m }
        if Ajustes.shared.estaExcluido(n.ruta) { return "La tienes en Exclusiones" }
        if excluidos.contains(where: { $0.hasPrefix(n.ruta + "/") }) { return "Dentro hay algo que tienes en Exclusiones" }
        return nil
    }
}

/// Estado de la pestaña Espacio.
final class EspacioStore: ObservableObject {
    static let shared = EspacioStore()

    enum Vista: String, CaseIterable, Identifiable {
        case carpetas = "Carpetas", grandes = "Archivos grandes", duplicados = "Duplicados"
        var id: String { rawValue }
    }

    @Published var origen = AnalisisEspacio.home
    @Published var raiz: NodoEspacio?
    @Published var actual: NodoEspacio?
    @Published var grandes: [NodoEspacio] = []
    @Published var vista: Vista = .carpetas
    @Published var mesesAntiguo = 0             // 0 = todos
    @Published var marcados: [String: NodoEspacio] = [:]
    @Published var analizando = false
    @Published var avance = ""
    @Published var sinPermiso = 0
    @Published var libre: Int64 = 0
    @Published var purgable: Int64 = 0
    @Published var capacidad: Int64 = 0
    @Published var usos: [String: Date] = [:]   // última vez que se abrió cada archivo grande (Spotlight)
    private(set) var excluidos: [String] = []
    private var analisis: AnalisisEspacio?

    func analizar(_ ruta: String? = nil) {
        analisis?.cancelar()
        if let ruta { origen = ruta }
        let a = AnalisisEspacio()
        analisis = a
        analizando = true
        avance = ""
        raiz = nil; actual = nil; grandes = []; marcados = [:]; usos = [:]
        excluidos = Ajustes.shared.exclusionesVigentes
        medirDisco()
        let origen = origen
        DispatchQueue.global(qos: .userInitiated).async {
            let inicio = Date()
            let r = a.recorrer(origen) { n, bytes, carpeta in
                let t = "\(n.formatted()) elementos · \(Formato.tamano(bytes))\n\(Formato.ruta(URL(fileURLWithPath: carpeta)))"
                DispatchQueue.main.async { if self.analisis === a { self.avance = t } }
            }
            let lista = Array(a.grandes.prefix(300))
            Log.write("espacio: \(Formato.ruta(URL(fileURLWithPath: origen))) en \(Int(Date().timeIntervalSince(inicio))) s, \(a.grandes.count) archivos grandes, \(a.carpetasSinPermiso) carpetas sin permiso")
            DispatchQueue.main.async {
                guard self.analisis === a else { return }
                self.raiz = r
                self.actual = r
                self.grandes = lista
                self.sinPermiso = a.carpetasSinPermiso
                self.analizando = false
            }
            var usos: [String: Date] = [:]
            for n in lista { if let d = Uso.ultimo(URL(fileURLWithPath: n.ruta)) { usos[n.ruta] = d } }
            DispatchQueue.main.async { if self.analisis === a { self.usos = usos } }
        }
    }

    func cancelar() {
        analisis?.cancelar()
        analisis = nil
        analizando = false
    }

    func elegirCarpeta() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.prompt = "Analizar"
        p.message = "Elige la carpeta o el disco que quieres analizar"
        if p.runModal() == .OK, let u = p.url { analizar(u.path) }
    }

    func medirDisco() {
        let v = try? URL(fileURLWithPath: origen).resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                                                           .volumeAvailableCapacityForImportantUsageKey])
        capacidad = Int64(v?.volumeTotalCapacity ?? 0)
        let ya = Int64(v?.volumeAvailableCapacity ?? 0)
        libre = max(ya, v?.volumeAvailableCapacityForImportantUsage ?? 0)
        purgable = libre - ya
    }

    // MARK: - Lista

    /// De la raíz a la carpeta que se está viendo.
    var camino: [NodoEspacio] {
        var c: [NodoEspacio] = []
        var n = actual
        while let x = n { c.insert(x, at: 0); n = x.padre }
        return c
    }

    func ultimoUso(_ n: NodoEspacio) -> Date { max(usos[n.ruta] ?? .distantPast, n.modificado) }

    var grandesFiltrados: [NodoEspacio] {
        guard mesesAntiguo > 0 else { return grandes }
        let limite = Calendar.current.date(byAdding: .month, value: -mesesAntiguo, to: Date()) ?? Date()
        return grandes.filter { ultimoUso($0) < limite }
    }

    func motivo(_ n: NodoEspacio) -> String? { AnalisisEspacio.motivoIntocable(n, excluidos: excluidos) }

    func marcar(_ n: NodoEspacio, _ v: Bool) {
        if v && motivo(n) == nil { marcados[n.ruta] = n } else { marcados[n.ruta] = nil }
    }

    /// Lo marcado, como restos para el mismo borrado que el resto de la app.
    var restos: [Resto] {
        marcados.values.sorted { $0.tamano > $1.tamano }.map { n in
            var r = Resto(url: URL(fileURLWithPath: n.ruta), categoria: .otros, confianza: .seguro, motivo: "Elegido en Espacio")
            r.tamano = n.tamano
            r.requiereAdmin = Buscador.requiereAdmin(r.url)
            return r
        }
    }

    /// Después de borrar: quita del árbol lo que ya no está.
    func quitar(_ rutas: Set<String>) {
        // Si se ha movido la carpeta que se está viendo, se sube a la primera que sigue ahí.
        if let a = actual, rutas.contains(where: { a.ruta == $0 || a.ruta.hasPrefix($0 + "/") }) {
            actual = camino.last { n in !rutas.contains { n.ruta == $0 || n.ruta.hasPrefix($0 + "/") } } ?? raiz
        }
        for r in rutas {
            guard let n = marcados[r] ?? grandes.first(where: { $0.ruta == r }) else { continue }
            n.quitar()
            marcados[r] = nil
        }
        // Lo que estaba dentro de una carpeta movida también ha desaparecido.
        let fuera: (String) -> Bool = { p in rutas.contains { p == $0 || p.hasPrefix($0 + "/") } }
        grandes.removeAll { fuera($0.ruta) }
        for k in marcados.keys where fuera(k) { marcados[k] = nil }
        medirDisco()
        objectWillChange.send()
    }
}
