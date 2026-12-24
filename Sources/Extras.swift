import Foundation
import AppKit
import CoreServices
import Darwin
import Security

// MARK: - Ejecutar como administrador (una sola petición de contraseña por sesión)

/// La primera vez que hace falta, pide permiso con el diálogo de autorización de macOS (que admite Touch ID
/// cuando el sistema lo ofrece) y deja abierto un intérprete de root conectado solo a Sweeep por una tubería.
/// Mientras la app siga abierta, el resto de operaciones de administrador ya no vuelven a pedir nada.
/// Al cerrar Sweeep la tubería se cierra y ese intérprete termina. Si algo falla, se usa AppleScript como antes.
enum Admin {
    static func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    private static let lock = NSLock()
    private static var auth: AuthorizationRef?
    private static var tuberia: UnsafeMutablePointer<FILE>?
    private static let marcaFin = "__SWEEEP_FIN__:"

    private typealias AEWP = @convention(c) (AuthorizationRef, UnsafePointer<CChar>, AuthorizationFlags,
                                             UnsafePointer<UnsafeMutablePointer<CChar>?>,
                                             UnsafeMutablePointer<UnsafeMutablePointer<FILE>?>?) -> OSStatus

    /// Ejecuta un script bash con privilegios. Devuelve la salida, o el código de error (-128 = cancelado).
    /// Se llama fuera del hilo principal.
    static func ejecutar(_ script: String, motivo: String) -> (salida: String?, error: Int?) {
        lock.lock(); defer { lock.unlock() }
        switch porSesion(script) {
        case .ok(let salida): return (salida, nil)
        case .fallo(let codigo): return (nil, codigo)
        case .cancelado: return (nil, -128)
        case .noDisponible: return porAppleScript(script, motivo: motivo)
        }
    }

    /// Pide la contraseña sin hacer nada todavía. Devuelve nil si se concede, o el código de error.
    static func pedirPermiso(motivo: String) -> Int? { ejecutar(":", motivo: motivo).error }

    /// Si se canceló la contraseña, volver a buscar vuelve a pedirla.
    static func volverAPreguntar() { Root.olvidarNegativa() }

    /// Lo que se escribe en el intérprete de root. El script va por la tubería, nunca a un archivo: otro
    /// programa del usuario podría cambiarlo antes de que se ejecute.
    static func orden(_ script: String) -> String {
        "( eval \(q(script)) ) 2>&1 </dev/null; c=$?; printf '\\n\(marcaFin)%d\\n' \"$c\"\n"
    }

    private enum Resultado { case ok(String), fallo(Int), cancelado, noDisponible }

    /// Usa (o abre) el intérprete de root de la sesión.
    private static func porSesion(_ script: String) -> Resultado {
        for intento in 0..<2 {
            if tuberia == nil {
                switch abrirSesion() {
                case .cancelado: return .cancelado
                case .ok: break
                default: return .noDisponible
                }
            }
            guard let f = tuberia else { return .noDisponible }
            let fd = fileno(f)
            if !escribir(fd, orden(script)) { cerrarSesion(); continue }
            // Leer hasta la línea con la marca de fin
            var datos = Data()
            var lineas: [String] = []
            var terminado = false
            var salidaCodigo: Int32 = 0
            var trozo = [UInt8](repeating: 0, count: 65536)
            lectura: while true {
                let n = read(fd, &trozo, trozo.count)
                if n < 0 && errno == EINTR { continue }
                if n <= 0 { break }
                datos.append(contentsOf: trozo[0..<n])
                while let i = datos.firstIndex(of: 10) {
                    let linea = String(decoding: datos[datos.startIndex..<i], as: UTF8.self)
                    datos.removeSubrange(datos.startIndex...i)
                    if linea.hasPrefix(marcaFin) {
                        salidaCodigo = Int32(linea.dropFirst(marcaFin.count)) ?? 0
                        terminado = true; break lectura
                    }
                    lineas.append(linea)
                }
            }
            if !terminado {
                Log.write("administrador: la sesión de root se cerró (intento \(intento + 1))")
                cerrarSesion(); continue
            }
            if lineas.last == "" { lineas.removeLast() }   // el salto de línea que se añade antes de la marca
            if salidaCodigo != 0 {
                // Igual que «do shell script»: un código distinto de 0 se trata como error
                Log.write("administrador: el script terminó con código \(salidaCodigo)")
                return .fallo(Int(salidaCodigo))
            }
            return .ok(lineas.joined(separator: "\n"))
        }
        return .noDisponible
    }

    private static func abrirSesion() -> Resultado {
        guard let sec = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_NOW),
              let sym = dlsym(sec, "AuthorizationExecuteWithPrivileges") else {
            Log.write("administrador: AuthorizationExecuteWithPrivileges no disponible")
            return .noDisponible
        }
        let aewp = unsafeBitCast(sym, to: AEWP.self)
        if auth == nil {
            let motivo = "Sweeep necesita permiso de administrador para trabajar con archivos del sistema. Solo te lo pedirá una vez mientras la app esté abierta."
            var ref: AuthorizationRef?
            let estado: OSStatus = kAuthorizationRightExecute.withCString { nombre in
                "prompt".withCString { clave in
                motivo.withCString { texto in
                    var derecho = AuthorizationItem(name: nombre, valueLength: 0, value: nil, flags: 0)
                    var aviso = AuthorizationItem(name: clave, valueLength: Int(strlen(texto)),
                                                  value: UnsafeMutableRawPointer(mutating: texto), flags: 0)
                    return withUnsafeMutablePointer(to: &derecho) { pd in
                        withUnsafeMutablePointer(to: &aviso) { pa in
                            var derechos = AuthorizationRights(count: 1, items: pd)
                            var entorno = AuthorizationEnvironment(count: 1, items: pa)
                            let flags: AuthorizationFlags = [.interactionAllowed, .extendRights, .preAuthorize]
                            return AuthorizationCreate(&derechos, &entorno, flags, &ref)
                        }
                    }
                }
            }
                }
            if estado == errAuthorizationCanceled { return .cancelado }
            guard estado == errAuthorizationSuccess, let ref else {
                Log.write("administrador: AuthorizationCreate falló (\(estado))")
                return estado == errAuthorizationDenied ? .cancelado : .noDisponible
            }
            auth = ref
        }
        guard let auth else { return .noDisponible }
        var f: UnsafeMutablePointer<FILE>?
        // La herramienta arranca con uid efectivo 0 pero uid real del usuario, y bash descartaría el privilegio.
        // zsh -p lo conserva; «UID=0» fija también el uid real y luego se sustituye por bash, ya como root completo.
        let textos = ["-p", "-c", "UID=0 && exec /bin/bash"]
        var args: [UnsafeMutablePointer<CChar>?] = textos.map { strdup($0) }
        args.append(nil)
        defer { args.forEach { free($0) } }
        let estado = args.withUnsafeBufferPointer { aewp(auth, "/bin/zsh", [], $0.baseAddress!, &f) }
        if estado == errAuthorizationCanceled { return .cancelado }
        guard estado == errAuthorizationSuccess, let f else {
            Log.write("administrador: no se pudo abrir la sesión de root (\(estado))")
            return .noDisponible
        }
        var uno: Int32 = 1
        setsockopt(fileno(f), SOL_SOCKET, SO_NOSIGPIPE, &uno, socklen_t(MemoryLayout<Int32>.size))
        signal(SIGPIPE, SIG_IGN)
        tuberia = f
        Log.write("administrador: sesión de root abierta")
        return .ok("")
    }

    private static func escribir(_ fd: Int32, _ texto: String) -> Bool {
        let bytes = Array(texto.utf8)
        let total = bytes.count
        var hecho = 0
        while hecho < total {
            let desde = hecho
            let n = bytes.withUnsafeBytes { write(fd, $0.baseAddress! + desde, total - desde) }
            if n < 0 && errno == EINTR { continue }
            if n <= 0 { return false }
            hecho += n
        }
        return true
    }

    private static func cerrarSesion() {
        if let f = tuberia { fclose(f) }
        tuberia = nil
    }

    /// Método anterior: AppleScript con contraseña (pide la contraseña cada vez).
    private static func porAppleScript(_ script: String, motivo: String) -> (salida: String?, error: Int?) {
        let texto = script.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let fuente = """
        do shell script "/bin/bash -c " & quoted form of "\(texto)" with prompt "\(motivo)" with administrator privileges without altering line endings
        """
        var salida: String?
        var codigo: Int?
        let trabajo = {
            var err: NSDictionary?
            let r = NSAppleScript(source: fuente)?.executeAndReturnError(&err)
            if let err {
                codigo = (err[NSAppleScript.errorNumber] as? Int) ?? -1
                Log.write("administrador: error \(codigo!) \((err[NSAppleScript.errorMessage] as? String) ?? "")")
            } else {
                salida = r?.stringValue ?? ""
            }
        }
        if Thread.isMainThread { trabajo() } else { DispatchQueue.main.sync(execute: trabajo) }
        return (salida, codigo)
    }
}

// MARK: - Fichas de Homebrew (casks): rutas exactas que deja cada app

enum Homebrew {
    struct Ficha {
        let token: String
        let rutas: [String]
        var siVacias: [String] = []     // «rmdir»: Homebrew solo las quita si están vacías
        var version: String?     // la última publicada; nil si el autor no la numera
        var web: URL?
    }

    static let api = URL(string: "https://formulae.brew.sh/api/cask.json")!
    static var cache: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/com.yuskilabs.sweeep/cask.json")
    }
    private static let lock = NSLock()
    private static var indice: [String: [Ficha]] = [:]     // "spotify.app" → fichas (hay apps distintas con el mismo nombre)
    private static var cargado = false

    static var fecha: Date? {
        (try? FileManager.default.attributesOfItem(atPath: cache.path)[.modificationDate]) as? Date
    }

    /// Descarga la lista si no hay o tiene más de 7 días (o si se fuerza) y prepara el índice.
    static func cargar(forzar: Bool = false) {
        DispatchQueue.main.async {
            Ajustes.shared.actualizandoHomebrew = true
            Ajustes.shared.fechaHomebrew = fecha
        }
        DispatchQueue.global(qos: .utility).async {
            let viejo = fecha.map { Date().timeIntervalSince($0) > 7 * 86400 } ?? true
            if forzar || viejo {
                descargar()
            }
            indexar()
            DispatchQueue.main.async {
                Ajustes.shared.actualizandoHomebrew = false
                Ajustes.shared.fechaHomebrew = fecha
            }
        }
    }

    /// Para buscar actualizaciones hace falta la lista del día. Se llama fuera del hilo principal.
    static func ponerAlDia() {
        let viejo = fecha.map { Date().timeIntervalSince($0) > 86400 } ?? true
        if viejo { descargar() }
        lock.lock(); let listo = cargado; lock.unlock()
        if viejo || !listo { indexar() }
        DispatchQueue.main.async { Ajustes.shared.fechaHomebrew = fecha }
    }

    private static func descargar() {
        let sem = DispatchSemaphore(value: 0)
        var req = URLRequest(url: api)
        req.timeoutInterval = 60
        URLSession.shared.dataTask(with: req) { data, resp, err in
            defer { sem.signal() }
            guard let data, (resp as? HTTPURLResponse)?.statusCode == 200, data.count > 100_000 else {
                Log.write("homebrew: no se pudo descargar (\(err?.localizedDescription ?? "respuesta no válida"))")
                return
            }
            try? FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: cache)
            Log.write("homebrew: lista descargada (\(data.count / 1024) KB)")
        }.resume()
        sem.wait()
    }

    private static func indexar() {
        guard let data = try? Data(contentsOf: cache),
              let lista = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        let nuevo = fichas(lista)
        lock.lock(); indice = nuevo; cargado = true; lock.unlock()
        Log.write("homebrew: \(nuevo.count) apps con ficha")
    }

    static func fichas(_ lista: [[String: Any]]) -> [String: [Ficha]] {
        var nuevo: [String: [Ficha]] = [:]
        for cask in lista {
            guard let token = cask["token"] as? String, let artefactos = cask["artifacts"] as? [Any] else { continue }
            var apps: [String] = []
            var rutas: [String] = []
            var vacias: [String] = []
            for a in artefactos {
                guard let d = a as? [String: Any] else { continue }
                if let v = d["app"] { apps += textos(v).filter { $0.lowercased().hasSuffix(".app") } }
                for clave in ["zap", "uninstall"] {
                    guard let v = d[clave] as? [Any] else { continue }
                    for e in v {
                        guard let ed = e as? [String: Any] else { continue }
                        for k in ["trash", "delete"] { if let x = ed[k] { rutas += textos(x) } }
                        if let x = ed["rmdir"] { vacias += textos(x) }
                    }
                }
            }
            guard !apps.isEmpty else { continue }
            let absoluta: (String) -> Bool = { $0.hasPrefix("/") || $0.hasPrefix("~") }
            var f = Ficha(token: token, rutas: rutas.filter(absoluta), siVacias: vacias.filter(absoluta))
            // «1.2.3,4567»: detrás de la coma va el número interno.
            if let v = (cask["version"] as? String)?.split(separator: ",").first.map(String.init), v != "latest" { f.version = v }
            f.web = (cask["homepage"] as? String).flatMap(URL.init(string:))
            for app in apps {
                let k = (app as NSString).lastPathComponent.lowercased()
                // Las variantes («firefox@beta») comparten nombre con la normal, que es la que vale.
                if token.contains("@") {
                    if nuevo[k] == nil { nuevo[k] = [f] }
                } else if nuevo[k]?.contains(where: { $0.token == token }) != true {
                    nuevo[k] = (nuevo[k] ?? []).filter { !$0.token.contains("@") } + [f]
                }
            }
        }
        return nuevo
    }

    private static func carpetaCask(_ token: String) -> String? {
        caskrooms.map { $0 + "/" + token }.first {
            var dir: ObjCBool = false
            return FileManager.default.fileExists(atPath: $0, isDirectory: &dir) && dir.boolValue
        }
    }

    /// Entre varias fichas con el mismo nombre de app, la que se instaló con Homebrew o la que nombra su
    /// identificador. Si no está claro, ninguna: sería buscar los restos de otra app.
    static func elegir(_ l: [Ficha], bundleID: String, instalada: (String) -> Bool) -> Ficha? {
        if l.count < 2 { return l.first }
        let conCarpeta = l.filter { instalada($0.token) }
        if conCarpeta.count == 1 { return conCarpeta[0] }
        let id = bundleID.lowercased()
        let conID = l.filter { f in !id.isEmpty && f.rutas.contains { Coincidencia.contieneID($0.lowercased(), id) } }
        return conID.count == 1 ? conID[0] : nil
    }

    private static func textos(_ v: Any) -> [String] {
        if let s = v as? String { return [s] }
        if let a = v as? [Any] { return a.flatMap(textos) }
        return []
    }

    static let caskrooms = ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"]
    static let brews = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]

    /// Si la app se instaló con «brew install --cask», su token y la carpeta del Caskroom.
    static func cask(_ app: AppInfo) -> (token: String, carpeta: String)? {
        var tokens: [String] = []
        if let f = ficha(app) { tokens.append(f.token) }
        let guion = app.nombreVisible.lowercased().replacingOccurrences(of: " ", with: "-")
        tokens += [guion, app.nombre.lowercased().replacingOccurrences(of: " ", with: "-")]
        // Si el nombre deducido es el de la ficha de otra app, esa carpeta no es suya.
        let otras = Set(fichas(de: app).map(\.token)).subtracting(tokens.prefix(ficha(app) == nil ? 0 : 1))
        for t in tokens where !t.isEmpty && !t.contains("/") && !otras.contains(t) {
            if let p = carpetaCask(t) { return (t, p) }
        }
        return nil
    }

    /// Homebrew da por instalada una app mientras exista su carpeta en el Caskroom. Se mueve a la Papelera como
    /// lo demás: «brew uninstall» borraría la app y otros archivos sin pasar por la Papelera.
    static func restoCask(_ app: AppInfo) -> Resto? {
        guard let c = cask(app) else { return nil }
        var r = Resto(url: URL(fileURLWithPath: c.carpeta), categoria: .homebrew, confianza: .seguro,
                      motivo: "Instalada con Homebrew: si no, Homebrew la seguiría dando por instalada")
        r.titulo = "Quitar también de Homebrew («\(c.token)»)"
        return r
    }

    static func ficha(_ app: AppInfo) -> Ficha? {
        elegir(fichas(de: app), bundleID: app.bundleID) { carpetaCask($0) != nil }
    }

    private static func fichas(de app: AppInfo) -> [Ficha] {
        lock.lock(); defer { lock.unlock() }
        return indice[app.url.lastPathComponent.lowercased()] ?? []
    }

    private static func vacia(_ ruta: String) -> Bool {
        guard let l = try? FileManager.default.contentsOfDirectory(atPath: ruta) else { return false }
        return !l.contains { $0 != ".DS_Store" && $0 != ".localized" }
    }

    static func expandir(_ p: String) -> [String] {
        let e = (p as NSString).expandingTildeInPath
        if !e.contains("*") && !e.contains("?") && !e.contains("[") {
            return (try? FileManager.default.attributesOfItem(atPath: e)) != nil ? [e] : []
        }
        var g = glob_t()
        defer { globfree(&g) }
        guard glob(e, 0, nil, &g) == 0 else { return [] }
        var res: [String] = []
        for i in 0..<Int(g.gl_pathc) {
            if let c = g.gl_pathv[i] { res.append(String(cString: c)) }
        }
        return res
    }

    static func categoria(_ ruta: String) -> Categoria {
        let r = ruta
        if r.contains("/Containers/") || r.contains("/Group Containers/") || r.contains("/Application Scripts/") { return .contenedores }
        if r.contains("/Preferences/") { return .preferencias }
        if r.contains("/Caches/") || r.hasPrefix("/private/var/folders/") { return .caches }
        if r.contains("/LaunchAgents/") || r.contains("/LaunchDaemons/") || r.contains("/PrivilegedHelperTools/") { return .arranque }
        if r.contains("/Saved Application State/") { return .estado }
        if r.contains("/HTTPStorages/") || r.contains("/WebKit/") || r.contains("/Cookies/") { return .web }
        if r.contains("/Logs/") { return .registros }
        if r.contains("/Application Support/") { return .soporte }
        return .otros
    }

    static func restos(_ app: AppInfo, _ oh: [Huella]) -> [Resto] {
        guard let f = ficha(app) else { return [] }
        let h = Huella(app)
        let prohibidas = ["/System/", "/bin/", "/sbin/", "/usr/bin/", "/usr/sbin/", "/usr/lib/"]
        var res: [Resto] = []
        for (patron, soloVacia) in f.rutas.map({ ($0, false) }) + f.siVacias.map({ ($0, true) }) {
            for ruta in expandir(patron) {
                if soloVacia && !vacia(ruta) { continue }
                let u = URL(fileURLWithPath: ruta).standardizedFileURL
                let p = u.path
                if p == app.url.path || prohibidas.contains(where: { p.hasPrefix($0) }) { continue }
                if p.hasPrefix("/Applications/") && p.lowercased().hasSuffix(".app") { continue }
                if p == Formato.home || p == Formato.home + "/Library" { continue }
                let cat = categoria(p)
                var r = Resto(url: u, categoria: cat, confianza: .seguro, motivo: "Ficha de Homebrew «\(f.token)»")
                // ¿Lo usa también otra app instalada?
                if let m = Coincidencia.evaluar(u.lastPathComponent, h, oh, informes: false) {
                    r.compartido = m.compartido      // «com.google.Chrome.plist» es solo de Chrome; «Google», no
                } else {
                    r.compartido = oh.contains { o in
                        guard let m = Coincidencia.evaluar(u.lastPathComponent, o, informes: false) else { return false }
                        return m.confianza >= .probable || m.tipo == .empresa
                    }
                }
                if cat == .arranque && u.pathExtension.lowercased() == "plist" {
                    r.servicio = ServicioArranque(sistema: p.hasPrefix("/Library/LaunchDaemons/"))
                }
                res.append(r)
            }
        }
        return res
    }
}

// MARK: - Librería de root (/private/var/root/Library)

enum Root {
    static let carpetas: [(String, Categoria)] = [
        ("/private/var/root/Library/Preferences", .preferencias),
        ("/private/var/root/Library/Caches", .caches),
        ("/private/var/root/Library/Application Support", .soporte),
        ("/private/var/root/Library/Containers", .contenedores),
        ("/private/var/root/Library/Group Containers", .contenedores),
        ("/private/var/root/Library/HTTPStorages", .web),
        ("/private/var/root/Library/Logs", .registros),
    ]
    private static var listado: [(ruta: String, kb: Int64)]?
    private static let lock = NSLock()

    static func reiniciar() { lock.lock(); listado = nil; negada = false; lock.unlock() }

    /// No se dio la contraseña: no se vuelve a pedir hasta que el usuario busque otra vez, pero se avisa.
    private static var negada = false
    static var sinPermiso: Bool { lock.lock(); defer { lock.unlock() }; return negada }
    static func olvidarNegativa() { lock.lock(); negada = false; lock.unlock() }

    static func aviso() -> Resto {
        var r = Resto(url: URL(fileURLWithPath: "/root-sin-permiso"), categoria: .sistema, confianza: .seguro,
                      motivo: "No diste la contraseña. Pulsa ⌘R para volver a intentarlo")
        r.titulo = "No se ha mirado en la Librería de root"
        r.detalle = "Puede haber restos ahí"
        r.soloInfo = true
        r.aviso = "Faltan resultados"
        r.dueno = "librería de root"
        return r
    }

    /// Lista la Librería de root (pide la contraseña la primera vez de cada sesión).
    static func entradas() -> [(ruta: String, kb: Int64)] {
        lock.lock()
        if let l = listado { lock.unlock(); return l }
        if negada { lock.unlock(); return [] }
        lock.unlock()
        var s = ""
        for (c, _) in carpetas {
            s += "d=\(Admin.q(c)); [ -d \"$d\" ] && for f in \"$d\"/* \"$d\"/.[!.]*; do [ -e \"$f\" ] || continue; printf '%s\\t%s\\n' \"$(/usr/bin/du -sk \"$f\" 2>/dev/null | /usr/bin/cut -f1)\" \"$f\"; done\n"
        }
        // «:» al final: que falte una de las carpetas no es un error.
        let (salida, error) = Admin.ejecutar(s + ":\n", motivo: "Sweeep necesita tu contraseña para buscar restos en la Librería de root.")
        if let error {
            Log.write("root: no se pudo mirar (\(error))")
            lock.lock(); negada = true; lock.unlock()
            return []
        }
        var res: [(String, Int64)] = []
        for linea in (salida ?? "").split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let p = linea.split(separator: "\t", maxSplits: 1).map(String.init)
            guard p.count == 2 else { continue }
            res.append((p[1], Int64(p[0]) ?? 0))
        }
        Log.write("root: \(res.count) entradas")
        lock.lock(); listado = res; lock.unlock()
        return res
    }

    static func categoria(_ ruta: String) -> Categoria {
        carpetas.first { ruta.hasPrefix($0.0 + "/") }?.1 ?? .otros
    }

    static func restos(_ h: Huella, _ oh: [Huella]) -> [Resto] {
        var res: [Resto] = []
        for (ruta, kb) in entradas() {
            let u = URL(fileURLWithPath: ruta)
            guard let m = Coincidencia.evaluar(u.lastPathComponent, h, oh, informes: false) else { continue }
            var r = Resto(url: u, categoria: categoria(ruta), confianza: m.confianza,
                          motivo: m.motivo + " · Librería de root", compartido: m.compartido)
            r.deRoot = true
            r.requiereAdmin = true
            r.tamano = kb * 1024
            res.append(r)
        }
        return res
    }
}

// MARK: - Extensiones del sistema y de red, VPN

enum Sistema {
    static let ajustesExtensiones = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
    static let ajustesVPN = "x-apple.systempreferences:com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension"

    static func restos(_ h: Huella) -> [Resto] {
        var res: [Resto] = []
        let (_, out) = Buscador.ejecutar("/usr/bin/systemextensionsctl", ["list"])
        var red = false
        for linea in out.split(separator: "\n").map(String.init) {
            if linea.hasPrefix("---") { red = linea.contains("network"); continue }
            let campos = linea.split(separator: "\t", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard campos.count >= 6 else { continue }
            let team = campos[2].lowercased()
            let id = campos[3].components(separatedBy: " (").first ?? campos[3]
            let lid = id.lowercased()
            let nombre = campos[4]
            let estado = campos[5].trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            let suya = (h.team != nil && team == h.team) || h.ids.contains(where: { lid == $0 || lid.hasPrefix($0 + ".") })
                || (!h.prefijo.isEmpty && lid.hasPrefix(h.prefijo))
            guard suya, !estado.contains("uninstalled") else { continue }
            var r = Resto(url: URL(fileURLWithPath: "/Library/SystemExtensions/" + id), categoria: .sistema, confianza: .seguro,
                          motivo: red ? "Extensión de red (VPN, filtro de contenido o proxy)" : "Extensión del sistema")
            r.titulo = nombre.isEmpty ? id : nombre
            r.detalle = "\(id) · \(estado)"
            r.soloInfo = true
            r.aviso = "macOS la quita al borrar la app. Si sigue activa, desactívala en Ajustes › General › Elementos de inicio y extensiones"
            r.ajustesURL = ajustesExtensiones
            res.append(r)
        }
        // Configuraciones de VPN de la app
        let (_, vpn) = Buscador.ejecutar("/usr/sbin/scutil", ["--nc", "list"])
        for linea in vpn.split(separator: "\n").map(String.init) {
            guard let a = linea.range(of: "[VPN/"), let b = linea.range(of: "]", range: a.upperBound..<linea.endIndex) else { continue }
            let id = String(linea[a.upperBound..<b.lowerBound])
            let lid = id.lowercased()
            guard h.ids.contains(where: { lid == $0 || lid.hasPrefix($0 + ".") }) || (!h.prefijo.isEmpty && lid.hasPrefix(h.prefijo)) else { continue }
            var nombre = id
            if let q1 = linea.firstIndex(of: "\""), let q2 = linea[linea.index(after: q1)...].firstIndex(of: "\"") {
                nombre = String(linea[linea.index(after: q1)..<q2])
            }
            var r = Resto(url: URL(fileURLWithPath: "/vpn/" + id + "/" + nombre), categoria: .sistema, confianza: .seguro,
                          motivo: "Configuración de VPN")
            r.titulo = "VPN «\(nombre)»"
            r.detalle = id
            r.soloInfo = true
            r.aviso = "Quítala en Ajustes del Sistema › VPN"
            r.ajustesURL = ajustesVPN
            res.append(r)
        }
        // Perfiles de configuración de la app (por identificador o por el nombre del fabricante)
        for p in Perfiles.listar() {
            let lid = p.identificador.lowercased()
            guard h.ids.contains(where: { lid == $0 || lid.hasPrefix($0 + ".") }) || (!h.prefijo.isEmpty && lid.hasPrefix(h.prefijo)) else { continue }
            var r = Resto(url: URL(fileURLWithPath: "/perfil/" + p.id), categoria: .sistema, confianza: .seguro,
                          motivo: "Perfil de configuración")
            r.titulo = "Perfil «\(p.nombre)»"
            r.detalle = p.organizacion.isEmpty ? p.identificador : "\(p.organizacion) · \(p.identificador)"
            r.soloInfo = true
            r.aviso = "Quítalo en Ajustes del Sistema › General › Gestión de dispositivos"
            r.ajustesURL = Perfiles.ajustesURL
            res.append(r)
        }
        return res
    }
}

// MARK: - Dock

enum Dock {
    /// Quita del Dock los iconos anclados de estas apps. Devuelve true si quitó alguno.
    @discardableResult
    static func quitar(_ apps: [AppInfo]) -> Bool {
        let dominio = "com.apple.dock" as CFString
        guard !apps.isEmpty,
              var lista = CFPreferencesCopyAppValue("persistent-apps" as CFString, dominio) as? [[String: Any]] else { return false }
        let rutas = Set(apps.map { $0.url.standardizedFileURL.path.lowercased() })
        let ids = Set(apps.map { $0.bundleID.lowercased() })
        let antes = lista.count
        lista.removeAll { tile in
            guard let td = tile["tile-data"] as? [String: Any] else { return false }
            if let fd = td["file-data"] as? [String: Any], let s = fd["_CFURLString"] as? String, let u = URL(string: s) {
                if rutas.contains(u.standardizedFileURL.path.lowercased()) { return true }
                if FileManager.default.fileExists(atPath: u.path) { return false }     // es el icono de otra copia
            }
            return (td["bundle-identifier"] as? String).map { ids.contains($0.lowercased()) } ?? false
        }
        guard lista.count != antes else { return false }
        CFPreferencesSetAppValue("persistent-apps" as CFString, lista as CFArray, dominio)
        CFPreferencesAppSynchronize(dominio)
        Buscador.ejecutar("/usr/bin/killall", ["Dock"])
        Log.write("dock: quitados \(antes - lista.count) iconos")
        return true
    }
}

// MARK: - Último uso de una app (Spotlight)

enum Uso {
    static func ultimo(_ u: URL) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, u as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }
}

// MARK: - Ítems de inicio («Abrir al iniciar sesión»)

enum ItemsInicio {
    /// nil si macOS no deja preguntar a Eventos del Sistema (permiso de Automatización).
    static func listar() -> [(nombre: String, ruta: String)]? {
        let script = """
        set out to ""
        with timeout of 30 seconds
            tell application "System Events"
                repeat with li in every login item
                    set p to ""
                    try
                        set p to path of li
                    end try
                    if p is missing value then set p to ""
                    set out to out & (name of li) & tab & p & linefeed
                end repeat
            end tell
        end timeout
        return out
        """
        let (c, out) = Buscador.ejecutar("/usr/bin/osascript", ["-e", script])
        guard c == 0 else { return nil }
        return out.split(separator: "\n").compactMap { l in
            let p = l.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            return p.count == 2 && !p[0].isEmpty ? (p[0], p[1]) : nil
        }
    }

    /// Quita el que tiene ese nombre y esa ruta: puede haber otro con el mismo nombre.
    static func borrar(_ nombre: String, ruta: String) -> Bool {
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        let script = """
        with timeout of 30 seconds
            tell application "System Events"
                set i to 0
                repeat with li in every login item
                    set i to i + 1
                    set p to ""
                    try
                        set p to path of li
                    end try
                    if p is missing value then set p to ""
                    if (name of li) is \(q(nombre)) and p is \(q(ruta)) then
                        delete login item i
                        return "OK"
                    end if
                end repeat
            end tell
        end timeout
        return "NO"
        """
        let (c, out) = Buscador.ejecutar("/usr/bin/osascript", ["-e", script])
        return c == 0 && out.hasPrefix("OK")
    }

    static let sinPermiso = "macOS no deja ver los ítems de inicio: permite a Sweeep controlar «Eventos del Sistema» en Ajustes › Privacidad y seguridad › Automatización"
    static let ajustesPermiso = "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
}
