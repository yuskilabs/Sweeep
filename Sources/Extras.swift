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
        let carpeta = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Sweeep")
        try? FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let archivo = carpeta.appendingPathComponent("admin-\(UUID().uuidString.prefix(8)).sh")
        do {
            try ("#!/bin/bash\n" + script).write(to: archivo, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: archivo.path)
        } catch {
            return (nil, -1)
        }
        defer { try? FileManager.default.removeItem(at: archivo) }

        lock.lock(); defer { lock.unlock() }
        switch porSesion(archivo.path) {
        case .ok(let salida): return (salida, nil)
        case .fallo(let codigo): return (nil, codigo)
        case .cancelado: return (nil, -128)
        case .noDisponible: return porAppleScript(archivo.path, motivo: motivo)
        }
    }

    private enum Resultado { case ok(String), fallo(Int), cancelado, noDisponible }

    /// Usa (o abre) el intérprete de root de la sesión.
    private static func porSesion(_ ruta: String) -> Resultado {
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
            let orden = "/bin/bash \(q(ruta)) 2>&1 </dev/null; c=$?; printf '\\n\(marcaFin)%d\\n' \"$c\"\n"
            if !escribir(fd, orden) { cerrarSesion(); continue }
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
    private static func porAppleScript(_ ruta: String, motivo: String) -> (salida: String?, error: Int?) {
        let fuente = """
        do shell script "/bin/bash " & quoted form of "\(ruta)" with prompt "\(motivo)" with administrator privileges without altering line endings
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
    }

    static let api = URL(string: "https://formulae.brew.sh/api/cask.json")!
    static var cache: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/com.yuskilabs.sweeep/cask.json")
    }
    private static let lock = NSLock()
    private static var indice: [String: Ficha] = [:]     // "spotify.app" → ficha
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
        var nuevo: [String: Ficha] = [:]
        for cask in lista {
            guard let token = cask["token"] as? String, let artefactos = cask["artifacts"] as? [Any] else { continue }
            var apps: [String] = []
            var rutas: [String] = []
            for a in artefactos {
                guard let d = a as? [String: Any] else { continue }
                if let v = d["app"] { apps += textos(v).filter { $0.lowercased().hasSuffix(".app") } }
                for clave in ["zap", "uninstall"] {
                    guard let v = d[clave] as? [Any] else { continue }
                    for e in v {
                        guard let ed = e as? [String: Any] else { continue }
                        for k in ["trash", "delete", "rmdir"] { if let x = ed[k] { rutas += textos(x) } }
                    }
                }
            }
            guard !apps.isEmpty, !rutas.isEmpty else { continue }
            let f = Ficha(token: token, rutas: rutas.filter { $0.hasPrefix("/") || $0.hasPrefix("~") })
            for app in apps { nuevo[(app as NSString).lastPathComponent.lowercased()] = f }
        }
        lock.lock(); indice = nuevo; cargado = true; lock.unlock()
        Log.write("homebrew: \(nuevo.count) apps con ficha")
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
        for t in tokens where !t.isEmpty && !t.contains("/") {
            for c in caskrooms {
                let p = c + "/" + t
                var dir: ObjCBool = false
                if FileManager.default.fileExists(atPath: p, isDirectory: &dir), dir.boolValue { return (t, p) }
            }
        }
        return nil
    }

    static func restoCask(_ app: AppInfo) -> Resto? {
        guard let c = cask(app), brews.contains(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil }
        let token = c.token, carpeta = c.carpeta
        var r = Resto(url: URL(fileURLWithPath: carpeta), categoria: .homebrew, confianza: .seguro,
                      motivo: "Instalada con Homebrew: si no, Homebrew la seguiría dando por instalada")
        r.titulo = "Desinstalar también de Homebrew («\(token)»)"
        r.detalle = "Se ejecuta brew uninstall --cask \(token)"
        r.cask = token
        return r
    }

    /// Ejecuta brew uninstall --cask como el usuario (Homebrew no admite root). Máximo 3 minutos.
    static func desinstalar(_ token: String) -> Bool {
        guard let brew = brews.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return false }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: brew)
        p.arguments = ["uninstall", "--cask", "--force", token]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["HOMEBREW_NO_AUTO_UPDATE"] = "1"
        env["HOMEBREW_NO_ENV_HINTS"] = "1"
        env["HOMEBREW_NO_INSTALL_CLEANUP"] = "1"
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return false }
        let limite = Date().addingTimeInterval(180)
        DispatchQueue.global().async { while p.isRunning && Date() < limite { Thread.sleep(forTimeInterval: 0.5) }; if p.isRunning { p.terminate() } }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let salida = String(data: data, encoding: .utf8) ?? ""
        Log.write("brew uninstall --cask \(token): código \(p.terminationStatus)\n\(salida.suffix(1500))")
        return p.terminationStatus == 0 || !caskrooms.contains { FileManager.default.fileExists(atPath: $0 + "/" + token) }
    }

    static func ficha(_ app: AppInfo) -> Ficha? {
        lock.lock(); defer { lock.unlock() }
        return indice[app.url.lastPathComponent.lowercased()]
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
        let prohibidas = ["/System/", "/bin/", "/sbin/", "/usr/bin/", "/usr/sbin/", "/usr/lib/"]
        var res: [Resto] = []
        for patron in f.rutas {
            for ruta in expandir(patron) {
                let u = URL(fileURLWithPath: ruta).standardizedFileURL
                let p = u.path
                if p == app.url.path || prohibidas.contains(where: { p.hasPrefix($0) }) { continue }
                if p.hasPrefix("/Applications/") && p.lowercased().hasSuffix(".app") { continue }
                if p == Formato.home || p == Formato.home + "/Library" { continue }
                let cat = categoria(p)
                var r = Resto(url: u, categoria: cat, confianza: .seguro, motivo: "Ficha de Homebrew «\(f.token)»")
                // ¿Lo usa también otra app instalada?
                if oh.contains(where: { (Coincidencia.evaluar(u.lastPathComponent, $0, informes: false)?.confianza ?? .dudoso) >= .probable }) {
                    r.compartido = true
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

    static func reiniciar() { lock.lock(); listado = nil; lock.unlock() }

    /// Lista la Librería de root (pide la contraseña la primera vez de cada sesión).
    static func entradas() -> [(ruta: String, kb: Int64)] {
        lock.lock()
        if let l = listado { lock.unlock(); return l }
        lock.unlock()
        var s = ""
        for (c, _) in carpetas {
            s += "d=\(Admin.q(c)); [ -d \"$d\" ] && for f in \"$d\"/* \"$d\"/.[!.]*; do [ -e \"$f\" ] || continue; printf '%s\\t%s\\n' \"$(/usr/bin/du -sk \"$f\" 2>/dev/null | /usr/bin/cut -f1)\" \"$f\"; done\n"
        }
        let (salida, _) = Admin.ejecutar(s, motivo: "Sweeep necesita tu contraseña para buscar restos en la Librería de root.")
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
            if let b = td["bundle-identifier"] as? String, ids.contains(b.lowercased()) { return true }
            if let fd = td["file-data"] as? [String: Any], let s = fd["_CFURLString"] as? String,
               let u = URL(string: s), rutas.contains(u.standardizedFileURL.path.lowercased()) { return true }
            return false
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
    static func listar() -> [(nombre: String, ruta: String)] {
        let script = """
        set out to ""
        tell application "System Events"
            repeat with li in every login item
                set p to ""
                try
                    set p to path of li
                end try
                set out to out & (name of li) & tab & p & linefeed
            end repeat
        end tell
        return out
        """
        let (c, out) = Buscador.ejecutar("/usr/bin/osascript", ["-e", script])
        guard c == 0 else { return [] }
        return out.split(separator: "\n").compactMap { l in
            let p = l.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            return p.count == 2 && !p[0].isEmpty ? (p[0], p[1]) : nil
        }
    }

    static func borrar(_ nombre: String) -> Bool {
        let n = nombre.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return Buscador.ejecutar("/usr/bin/osascript", ["-e", "tell application \"System Events\" to delete login item \"\(n)\""]).0 == 0
    }
}
