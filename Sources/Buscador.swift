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
                           "Input Methods", "Widgets", "Audio/Plug-Ins/CLAP", "Audio/Plug-Ins/MAS", "Automator",
                           "CoreImage", "Dictionaries", "Mail/Bundles", "Safari/Extensions", "Workflows/Applications"]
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
        add(L + "Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments", .estado)
        add(L + "Caches/com.apple.nsurlsessiond/Downloads", .caches)
        add(L + "Caches/com.apple.helpd/Generated", .caches)
        add(L + "Scripts/Applications", .soporte)
        add(L + "Audio/Presets", .soporte)
        add(L + "Application Support/FileProvider", .soporte)
        add(L + "Application Support/Caches", .caches)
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
        add("/Library/Frameworks", .extensiones)
        add("/Library/Audio/MIDI Drivers", .extensiones)
        add("/Library/Printers", .extensiones)
        add("/Users/Shared", .soporte)
        add("/Users/Shared/Library/Application Support", .soporte)
        // Complementos del sistema menos conocidos
        add("/Library/Filesystems", .extensiones)                       // macFUSE y similares
        add("/Library/Security/SecurityAgentPlugins", .extensiones)     // plugins de inicio de sesión (VPN, gestión)
        add("/Library/DirectoryServices/PlugIns", .extensiones)
        add("/Library/Image Capture/Devices", .extensiones)
        add("/Library/Application Support/Avid/Audio/Plug-Ins", .extensiones)
        add("/Library/Application Support/Digidesign/Plug-Ins", .extensiones)
        add("/Library/Application Support/Final Cut Pro System Support/Plug-ins", .extensiones)
        add("/Library/Receipts", .paquete)                              // recibos antiguos de instaladores
        // Ocultas del sistema (Unix)
        add("/private/var/log", .registros, dentro: true)
        add("/private/tmp", .caches)
        add("/private/etc/paths.d", .comandos)                          // carpetas que la app añade al PATH
        add("/private/etc/manpaths.d", .comandos)
        add("/private/etc/newsyslog.d", .registros)
        add("/usr/local/etc", .soporte)
        add("/usr/local/share", .soporte)
        add("/usr/local/var", .soporte)
        add("/usr/local/opt", .soporte)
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
        func add(_ nuevo: Resto) {
            var r = nuevo
            if let e = res[r.id] {
                // Que otra fuente (la ficha de Homebrew) esté más segura no quita que lo use otra app.
                if e.compartido || r.compartido { r.compartido = true; res[r.id]!.compartido = true }
                if e.confianza >= r.confianza { return }
            }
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
                                  motivo: mc.motivo + " (dentro de «\(nombre)»)", compartido: mc.compartido))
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
        for r in comandos(app) { add(r) }
        for r in icloud(h) { add(r) }
        for r in permisos(h) { add(r) }
        for r in OtrosSitios.restosNavegador(app, h, oh) { add(r) }
        for r in OtrosSitios.ocultos(h, oh) { add(r) }
        for r in OtrosSitios.contenedoresServicio(h) { add(r) }
        for r in Llavero.restos(h) { add(r) }
        if let r = Homebrew.restoCask(app) { add(r) }
        let ajustes = Ajustes.shared
        if ajustes.usarHomebrew { for r in Homebrew.restos(app, oh) { add(r) } }
        if ajustes.mostrarSistema { for r in Sistema.restos(h) { add(r) } }
        if ajustes.buscarEnRoot {
            for r in Root.restos(h, oh) { add(r) }
            if Root.sinPermiso { add(Root.aviso()) }
        }

        return Array(res.values)    // Store junta las de varias apps y llama a terminar()
    }

    /// Quita lo que está dentro de otro resto que ya va marcado, calcula tamaños y permisos y ordena.
    static func terminar(_ lista: [Resto]) -> [Resto] {
        let orden = lista.sorted { $0.id.count < $1.id.count }
        var carpetas = Set<String>()
        var res: [Resto] = []
        let ajustes = Ajustes.shared
        let excluidos = ajustes.exclusionesVigentes
        for var r in orden {
            if r.dentroDe(carpetas) { continue }
            if (r.esArchivo || r.deRoot) && ajustes.estaExcluido(r.id) { continue }
            if r.esArchivo && !r.deRoot {
                r.tamano = tamano(r.url)
                r.requiereAdmin = requiereAdmin(r.url)
            }
            r.proteger(excluidos: excluidos)
            // Si la carpeta no va marcada (compartida con otra app, por ejemplo), lo de dentro se enseña aparte.
            if r.esArchivo && !r.deRoot && r.marcadoPorDefecto && esCarpeta(r.url) { carpetas.insert(r.id) }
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

    // MARK: - Enlaces de terminal (code, subl…) que apuntan dentro de la app

    static func comandos(_ app: AppInfo) -> [Resto] {
        var res: [Resto] = []
        let dirs = ["/usr/local/bin", "/opt/homebrew/bin", home + "/bin", home + "/.local/bin"]
        // También los que apuntan a su carpeta de Homebrew, que se quedarían rotos.
        let bases = [app.url.path, app.url.resolvingSymlinksInPath().path] + [Homebrew.cask(app)?.carpeta].compactMap { $0 }
        for d in dirs {
            for u in contenido(URL(fileURLWithPath: d)) {
                guard let destino = try? fm.destinationOfSymbolicLink(atPath: u.path) else { continue }
                let abs = destino.hasPrefix("/") ? destino : URL(fileURLWithPath: d).appendingPathComponent(destino).standardizedFileURL.path
                let real = URL(fileURLWithPath: abs).resolvingSymlinksInPath().path
                if bases.contains(where: { abs.hasPrefix($0 + "/") || real.hasPrefix($0 + "/") }) {
                    var r = Resto(url: u, categoria: .comandos, confianza: .seguro, motivo: "Enlace de terminal a la app")
                    r.detalle = "\(Formato.ruta(u.deletingLastPathComponent())) → \(Formato.ruta(URL(fileURLWithPath: abs)))"
                    res.append(r)
                }
            }
        }
        return res
    }

    // MARK: - Datos de la app en iCloud Drive (~/Library/Mobile Documents)

    static func icloud(_ h: Huella) -> [Resto] {
        var res: [Resto] = []
        for u in contenido(URL(fileURLWithPath: home + "/Library/Mobile Documents")) {
            var id = u.lastPathComponent.replacingOccurrences(of: "~", with: ".").lowercased()
            if id.hasPrefix("icloud.") { id = String(id.dropFirst(7)) }
            if let t = h.team, id.hasPrefix(t + ".") { id = String(id.dropFirst(t.count + 1)) }
            guard !id.hasPrefix("com.apple") else { continue }
            if h.ids.contains(where: { id == $0 || id.hasPrefix($0 + ".") }) || h.grupos.contains(id) {
                var r = Resto(url: u, categoria: .icloud, confianza: .seguro, motivo: "Carpeta de iCloud Drive de la app")
                r.aviso = "Se borra de iCloud en todos tus dispositivos"
                res.append(r)
            }
        }
        return res
    }

    // MARK: - Permisos de privacidad (TCC): cámara, micrófono, accesos…

    static let nombresTCC: [String: String] = [
        "Camera": "Cámara", "Microphone": "Micrófono", "ScreenCapture": "Grabación de pantalla",
        "Accessibility": "Accesibilidad", "SystemPolicyAllFiles": "Acceso total al disco",
        "ListenEvent": "Monitorización de entrada", "PostEvent": "Control del ordenador",
        "AppleEvents": "Automatización", "SystemPolicyDocumentsFolder": "Documentos",
        "SystemPolicyDownloadsFolder": "Descargas", "SystemPolicyDesktopFolder": "Escritorio",
        "SystemPolicyNetworkVolumes": "Volúmenes de red", "SystemPolicyRemovableVolumes": "Volúmenes extraíbles",
        "SystemPolicyAppBundles": "Gestión de apps", "SystemPolicyAppData": "Datos de otras apps",
        "Photos": "Fotos", "AddressBook": "Contactos", "Calendar": "Calendarios", "Reminders": "Recordatorios",
        "BluetoothAlways": "Bluetooth", "MediaLibrary": "Música y multimedia", "SpeechRecognition": "Reconocimiento de voz",
        "DeveloperTool": "Herramientas de desarrollo", "FileProviderDomain": "Proveedores de archivos",
        "LiverpoolLocal": "Red local", "UserTracking": "Seguimiento", "Willow": "Casa", "FocusStatus": "Concentración",
    ]

    /// Permisos delicados que conviene enseñar aparte, con el panel de Ajustes donde se quitan.
    static let panelesTCC: [(servicio: String, panel: String)] = [
        ("Accessibility", "Privacy_Accessibility"), ("ScreenCapture", "Privacy_ScreenCapture"),
        ("SystemPolicyAllFiles", "Privacy_AllFiles"), ("ListenEvent", "Privacy_ListenEvent"),
        ("PostEvent", "Privacy_Accessibility"), ("AppleEvents", "Privacy_Automation"),
        ("Camera", "Privacy_Camera"), ("Microphone", "Privacy_Microphone"),
        ("SystemPolicyAppBundles", "Privacy_AppBundles"),
    ]

    static func permisos(_ h: Huella) -> [Resto] {
        let seguros = ([h.app.bundleID] + h.app.idsInternos)
            .filter { !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || ".-_".contains($0) } }
        guard !seguros.isEmpty else { return [] }
        let lista = seguros.map { "'\($0.lowercased())'" }.joined(separator: ",")
        let sql = "select distinct service, client from access where lower(client) in (\(lista));"
        var clientes = Set<String>()    // solo los que tienen permisos: tccutil falla con los demás
        func consultar(_ db: String) -> [String] {
            guard fm.fileExists(atPath: db) else { return [] }
            let (c, out) = ejecutar("/usr/bin/sqlite3", ["-readonly", "-separator", "\t", db, sql])
            guard c == 0 else { return [] }
            return out.split(separator: "\n").compactMap { l in
                let p = l.split(separator: "\t").map(String.init)
                guard p.count == 2 else { return nil }
                clientes.insert(p[1])
                return p[0]
            }
        }
        let usuario = consultar(home + "/Library/Application Support/com.apple.TCC/TCC.db")
        let sistema = consultar("/Library/Application Support/com.apple.TCC/TCC.db")
        let servicios = Array(Set(usuario + sistema)).sorted()
        guard !servicios.isEmpty else { return [] }
        let nombres = servicios.map { s -> String in
            let k = s.hasPrefix("kTCCService") ? String(s.dropFirst("kTCCService".count)) : s
            return nombresTCC[k] ?? k
        }
        var r = Resto(url: URL(fileURLWithPath: "/private/var/db/tcc/" + h.app.bundleID), categoria: .permisos,
                      confianza: .seguro, motivo: "Se restablecen con tccutil (macOS volverá a preguntar)")
        r.titulo = "Permisos de privacidad de la app"
        r.detalle = nombres.joined(separator: ", ")
        r.tcc = clientes.sorted()
        r.requiereAdmin = !sistema.isEmpty
        var res = [r]
        // Aviso aparte de los permisos delicados, con un botón a su panel
        let claves = Set(servicios.map { $0.hasPrefix("kTCCService") ? String($0.dropFirst("kTCCService".count)) : $0 })
        var vistos = Set<String>()
        let concedidos = Set((Seguridad.permisos(h.app) ?? []).filter(\.concedido).map(\.servicio))
        for (s, panel) in panelesTCC where claves.contains(s) && concedidos.contains(s) {
            let nombre = nombresTCC[s] ?? s
            guard vistos.insert(nombre).inserted else { continue }
            var i = Resto(url: URL(fileURLWithPath: "/private/var/db/tcc-info/" + h.app.bundleID + "/" + s), categoria: .permisos,
                          confianza: .seguro, motivo: "Puedes quitárselo a mano en Ajustes del Sistema")
            i.titulo = "Tiene permiso de \(nombre)"
            i.detalle = "Privacidad y seguridad › \(nombre)"
            i.soloInfo = true
            i.ajustesURL = "x-apple.systempreferences:com.apple.preference.security?" + panel
            res.append(i)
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

    /// El disco externo en el que está esa ruta, si ahora no está conectado: lo que apunta a él no está huérfano.
    static func discoAusente(_ ruta: String) -> String? {
        let p = ruta.split(separator: "/", maxSplits: 2).map(String.init)
        guard ruta.hasPrefix("/Volumes/"), p.count == 3, !fm.fileExists(atPath: "/Volumes/" + p[1]) else { return nil }
        return p[1]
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
