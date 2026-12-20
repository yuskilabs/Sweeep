import Foundation
import Darwin

struct Ubicacion {
    let url: URL
    let categoria: Categoria
    var informes = false        // informes de fallos: "Nombre-fecha.ips"
    var arranque = false        // plists de launchd
    var sistemaArranque = false // LaunchDaemons
    var mirarDentro = false     // carpetas de fabricante: buscar también un nivel por debajo
}

enum Buscador {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    static func ubicaciones() -> [Ubicacion] {
        var u: [Ubicacion] = []
        func add(_ p: String, _ c: Categoria, informes: Bool = false, arranque: Bool = false,
                 sistema: Bool = false, dentro: Bool = false) {
            u.append(Ubicacion(url: URL(fileURLWithPath: p), categoria: c, informes: informes,
                               arranque: arranque, sistemaArranque: sistema, mirarDentro: dentro))
        }
        let extensiones = ["Internet Plug-Ins", "QuickLook", "Spotlight", "PreferencePanes", "Services",
                           "Screen Savers", "Audio/Plug-Ins/Components", "Audio/Plug-Ins/HAL", "Audio/Plug-Ins/VST",
                           "Audio/Plug-Ins/VST3", "Address Book Plug-Ins", "Contextual Menu Items", "ColorPickers",
                           "Input Methods", "Widgets"]
        // Usuario
        let L = home + "/Library/"
        add(L + "Application Support", .soporte, dentro: true)
        add(L + "Application Support/CrashReporter", .registros, informes: true)
        add(L + "Caches", .caches, dentro: true)
        add(L + "Preferences", .preferencias)
        add(L + "Preferences/ByHost", .preferencias)
        add(L + "Containers", .contenedores)
        add(L + "Group Containers", .contenedores)
        add(L + "Application Scripts", .contenedores)
        add(L + "Saved Application State", .estado)
        add(L + "Autosave Information", .estado)
        add(L + "HTTPStorages", .web)
        add(L + "WebKit", .web)
        add(L + "Cookies", .web)
        add(L + "Logs", .registros, dentro: true)
        add(L + "Logs/DiagnosticReports", .registros, informes: true)
        add(L + "LaunchAgents", .arranque, arranque: true)
        for e in extensiones { add(L + e, .extensiones) }
        // Sistema
        add("/Library/Application Support", .soporte, dentro: true)
        add("/Library/Caches", .caches, dentro: true)
        add("/Library/Preferences", .preferencias)
        add("/Library/Logs", .registros, dentro: true)
        add("/Library/Logs/DiagnosticReports", .registros, informes: true)
        add("/Library/LaunchAgents", .arranque, arranque: true)
        add("/Library/LaunchDaemons", .arranque, arranque: true, sistema: true)
        add("/Library/PrivilegedHelperTools", .arranque)
        add("/Library/Extensions", .extensiones)
        for e in extensiones { add("/Library/" + e, .extensiones) }
        // Cachés y temporales del usuario en /private/var/folders
        for c in [Int32(_CS_DARWIN_USER_CACHE_DIR), Int32(_CS_DARWIN_USER_TEMP_DIR)] {
            if let p = carpetaUsuario(c) { add(p, .caches) }
        }
        return u
    }

    static func carpetaUsuario(_ nombre: Int32) -> String? {
        let len = confstr(nombre, nil, 0)
        guard len > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: len)
        confstr(nombre, &buf, len)
        let s = String(cString: buf)
        return s.isEmpty ? nil : (s.hasSuffix("/") ? String(s.dropLast()) : s)
    }

    static func contenido(_ u: URL) -> [URL] {
        (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: nil, options: [])) ?? []
    }

    static func esCarpeta(_ u: URL) -> Bool {
        var d: ObjCBool = false
        return fm.fileExists(atPath: u.path, isDirectory: &d) && d.boolValue
    }

    // MARK: - Búsqueda de restos de una app

    static func restos(de app: AppInfo, otras: [AppInfo]) -> [Resto] {
        let h = Huella(app)
        let oh = otras.filter { $0.id != app.id && $0.bundleID.lowercased() != app.bundleID.lowercased() }.map(Huella.init)
        var res: [String: Resto] = [:]
        func add(_ r: Resto) {
            if let e = res[r.id], e.confianza >= r.confianza { return }
            res[r.id] = r
        }

        add(Resto(url: app.url, categoria: .app, confianza: .seguro, motivo: "La aplicación"))

        for ub in ubicaciones() {
            for u in contenido(ub.url) {
                let nombre = u.lastPathComponent
                if nombre == ".DS_Store" || nombre == ".localized" { continue }
                var m = Coincidencia.evaluar(nombre, h, oh, informes: ub.informes)
                if ub.arranque, m == nil || m!.confianza < .seguro, let ma = Coincidencia.evaluarArranque(u, h) {
                    m = ma
                }
                guard let m else { continue }
                let carpeta = esCarpeta(u)
                // Carpeta de fabricante compartida: buscar dentro lo que es de esta app.
                if carpeta && ub.mirarDentro && (m.compartido || m.tipo == .empresa) {
                    for c in contenido(u) {
                        guard let mc = Coincidencia.evaluar(c.lastPathComponent, h, oh, informes: false),
                              mc.confianza >= .probable, !mc.tipo.compartible else { continue }
                        add(Resto(url: c, categoria: ub.categoria, confianza: mc.confianza,
                                  motivo: mc.motivo + " (dentro de «\(nombre)»)"))
                    }
                }
                var r = Resto(url: u, categoria: ub.categoria, confianza: m.confianza, motivo: m.motivo, compartido: m.compartido)
                if ub.arranque && u.pathExtension.lowercased() == "plist" {
                    r.servicio = ServicioArranque(sistema: ub.sistemaArranque)
                }
                add(r)
            }
        }

        for r in recibos(h, oh, ruta: app.url.path) { add(r) }

        return terminar(Array(res.values))
    }

    /// Quita lo que está dentro de otro resto, calcula tamaños y permisos y ordena.
    static func terminar(_ lista: [Resto]) -> [Resto] {
        let orden = lista.sorted { $0.id.count < $1.id.count }
        var carpetas: [String] = []
        var res: [Resto] = []
        for var r in orden {
            if carpetas.contains(where: { r.id.hasPrefix($0 + "/") }) { continue }
            if r.recibo == nil {
                if esCarpeta(r.url) { carpetas.append(r.id) }
                r.tamano = tamano(r.url)
                r.requiereAdmin = requiereAdmin(r.url)
            }
            res.append(r)
        }
        return res.sorted {
            if $0.categoria != $1.categoria { return $0.categoria < $1.categoria }
            return $0.url.lastPathComponent.localizedCaseInsensitiveCompare($1.url.lastPathComponent) == .orderedAscending
        }
    }

    // MARK: - Recibos de paquetes (.pkg)

    static func recibos(_ h: Huella, _ oh: [Huella], ruta: String) -> [Resto] {
        let (code, out) = ejecutar("/usr/sbin/pkgutil", ["--pkgs"])
        guard code == 0 else { return [] }
        var res: [Resto] = []
        let prohibidas = ["/System/", "/bin/", "/sbin/", "/usr/bin/", "/usr/sbin/", "/usr/lib/", "/usr/libexec/",
                          "/private/etc/", "/etc/", "/Applications/"]
        for id in out.split(separator: "\n").map(String.init) where !id.isEmpty {
            guard let m = Coincidencia.evaluar(id, h, oh, informes: false), m.confianza >= .probable else { continue }
            var recibo = Resto(url: URL(fileURLWithPath: "/private/var/db/receipts/\(id).plist"), categoria: .paquete,
                               confianza: m.confianza, motivo: "Recibo de instalación «\(id)»", compartido: m.compartido)
            recibo.recibo = id
            recibo.requiereAdmin = true
            res.append(recibo)

            // Archivos que instaló el paquete fuera de la app
            var volumen = "/", lugar = "/"
            let (c2, info) = ejecutar("/usr/sbin/pkgutil", ["--pkg-info-plist", id])
            if c2 == 0, let data = info.data(using: .utf8),
               let d = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                volumen = (d["volume"] as? String) ?? "/"
                lugar = (d["install-location"] as? String) ?? "/"
            }
            let (c3, files) = ejecutar("/usr/sbin/pkgutil", ["--only-files", "--files", id])
            guard c3 == 0 else { continue }
            var n = 0
            for rel in files.split(separator: "\n") where !rel.isEmpty {
                let p = URL(fileURLWithPath: volumen).appendingPathComponent(lugar).appendingPathComponent(String(rel)).standardizedFileURL
                let path = p.path
                if path.hasPrefix(ruta + "/") || path.contains(".app/") { continue }
                if prohibidas.contains(where: { path.hasPrefix($0) }) { continue }
                guard fm.fileExists(atPath: path) else { continue }
                res.append(Resto(url: p, categoria: .paquete, confianza: m.confianza,
                                 motivo: "Instalado por el paquete «\(id)»", compartido: m.compartido))
                n += 1
                if n >= 300 { break }
            }
        }
        return res
    }

    // MARK: - Utilidades

    static func tamano(_ u: URL) -> Int64 {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let v = try? u.resourceValues(forKeys: Set(keys)) else { return 0 }
        if v.isSymbolicLink == true { return 0 }
        if v.isDirectory != true { return Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0) }
        var t: Int64 = 0
        if let en = fm.enumerator(at: u, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) {
            for case let f as URL in en {
                if let fv = try? f.resourceValues(forKeys: Set(keys)), fv.isDirectory != true {
                    t += Int64(fv.totalFileAllocatedSize ?? fv.fileAllocatedSize ?? 0)
                }
            }
        }
        return t
    }

    static func requiereAdmin(_ u: URL) -> Bool {
        let padre = u.deletingLastPathComponent().path
        if !fm.isWritableFile(atPath: padre) { return true }
        if esCarpeta(u) && !fm.isWritableFile(atPath: u.path) { return true }
        return false
    }

    @discardableResult
    static func ejecutar(_ path: String, _ args: [String]) -> (Int32, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return (-1, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
}
