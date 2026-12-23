import Foundation
import AppKit
import Security

/// Lectura de las apps instaladas y de su «huella» (Bundle ID, Team ID, grupos, componentes internos).
enum Apps {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser

    static var carpetasFijas: [URL] {
        [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")]
    }

    // Bundle ID de las apps vistas en cada carpeta añadida. Si la carpeta deja de estar (disco externo
    // desconectado), sus datos no deben pasar por huérfanos.
    private static let claveCarpetas = "appsDeCarpetas"
    private static var recordadas: [String: [String]] {
        (UserDefaults.standard.dictionary(forKey: claveCarpetas) as? [String: [String]]) ?? [:]
    }

    static func olvidarCarpetas(salvo: [String]) {
        UserDefaults.standard.set(recordadas.filter { salvo.contains($0.key) }, forKey: claveCarpetas)
        let g = (UserDefaults.standard.dictionary(forKey: claveGrupos) as? [String: [String]]) ?? [:]
        UserDefaults.standard.set(g.filter { salvo.contains($0.key) }, forKey: claveGrupos)
    }

    static func idsNoDisponibles() -> [String] {
        recordadas.filter { !fm.fileExists(atPath: $0.key) }.flatMap(\.value)
    }

    private static let claveGrupos = "gruposDeCarpetas"

    /// Las apps de esas carpetas desconectadas, con lo poco que se sabe de ellas: al desinstalar otra app del
    /// mismo fabricante, lo que comparten no debe salir marcado.
    static func noDisponibles() -> [AppInfo] {
        func app(_ id: String, team: String?, grupos: [String] = []) -> AppInfo {
            var a = AppInfo(url: URL(fileURLWithPath: "/no-disponible/\(id).app"), nombre: "", nombreVisible: "", bundleID: id,
                            version: "", ejecutable: "", nombreBundle: "")
            a.teamID = team
            a.grupos = grupos
            a.completa = true
            return a
        }
        var res = idsNoDisponibles().map { id -> AppInfo in
            guard let t = Huerfanos.prefijoTeam(id) else { return app(id, team: nil) }
            return app(String(id.dropFirst(t.count + 1)), team: t)
        }
        let grupos = (UserDefaults.standard.dictionary(forKey: claveGrupos) as? [String: [String]]) ?? [:]
        let g = grupos.filter { !fm.fileExists(atPath: $0.key) }.flatMap(\.value)
        if !g.isEmpty { res.append(app("", team: nil, grupos: g)) }
        return res
    }

    /// Lo que forma parte de macOS (o está en un disco de solo lectura) y Sweeep misma no se analizan ni se tocan.
    static func motivoIntocable(_ a: AppInfo) -> String? {
        let ruta = a.url.resolvingSymlinksInPath().path
        if a.bundleID.lowercased() == "com.yuskilabs.sweeep" { return "Sweeep no se desinstala a sí misma. Ciérrala y arrástrala a la Papelera." }
        if ruta.hasPrefix("/System/") || (esDelSistema(a.url) && a.bundleID.lowercased().hasPrefix("com.apple.")) {
            return "«\(a.nombreVisible)» forma parte de macOS: ni la app ni sus datos se tocan."
        }
        if esDelSistema(a.url) { return "«\(a.nombreVisible)» está en un disco de solo lectura, como la imagen de un instalador. Elige la que tienes en Aplicaciones." }
        return nil
    }

    /// Lista rápida (solo Info.plist). La firma y los componentes se completan después.
    static func instaladas() -> [AppInfo] {
        var urls: [URL] = []
        let extra = Ajustes.shared.carpetasApps
        for base in carpetasFijas + extra.map({ URL(fileURLWithPath: $0) }) {
            guard let items = try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: [.isDirectoryKey],
                                                          options: [.skipsHiddenFiles]) else { continue }
            for u in items {
                if u.pathExtension.lowercased() == "app" {
                    urls.append(u)
                } else if (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    // Subcarpetas: Utilidades, carpetas de fabricantes, Setapp…
                    if let sub = try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                        for s in sub where s.pathExtension.lowercased() == "app" { urls.append(s) }
                    }
                }
            }
        }
        var vistos = Set<String>()
        var res: [AppInfo] = []
        for u in urls {
            let real = u.resolvingSymlinksInPath().path
            guard !vistos.contains(real) else { continue }
            vistos.insert(real)
            if esDelSistema(u) { continue }
            if let a = info(u), a.bundleID.lowercased() != "com.yuskilabs.sweeep" { res.append(a) }
        }
        // Recordar lo que hay en cada carpeta añadida que ahora está disponible.
        var memoria = recordadas
        var grupos = (UserDefaults.standard.dictionary(forKey: claveGrupos) as? [String: [String]]) ?? [:]
        for c in extra where fm.fileExists(atPath: c) {
            var g = Set<String>()
            memoria[c] = urls.filter { $0.path.hasPrefix(c + "/") }.compactMap { u in
                guard let id = plist(u)?["CFBundleIdentifier"] as? String else { return nil }
                let f = firma(u)
                g.formUnion(f.grupos)
                return f.team.map { "\($0).\(id)" } ?? id      // con el Team ID también se reconocen sus grupos
            }
            grupos[c] = g.sorted()
        }
        UserDefaults.standard.set(memoria.filter { extra.contains($0.key) }, forKey: claveCarpetas)
        UserDefaults.standard.set(grupos.filter { extra.contains($0.key) }, forKey: claveGrupos)
        // Copias sueltas en Descargas y Escritorio (solo el primer nivel), solo si ya está instalada en Aplicaciones.
        let ids = Set(res.map { $0.bundleID.lowercased() })
        for base in ["Downloads", "Desktop"].map({ home.appendingPathComponent($0) }) {
            guard let items = try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil,
                                                          options: [.skipsHiddenFiles]) else { continue }
            for u in items where u.pathExtension.lowercased() == "app" {
                let real = u.resolvingSymlinksInPath().path
                guard !vistos.contains(real) else { continue }
                vistos.insert(real)
                if let a = info(u), ids.contains(a.bundleID.lowercased()) { res.append(a) }
            }
        }
        return res.sorted { $0.nombreVisible.localizedCaseInsensitiveCompare($1.nombreVisible) == .orderedAscending }
    }

    /// Apps del volumen del sistema (Safari…): no se pueden borrar.
    static func esDelSistema(_ u: URL) -> Bool {
        if let v = try? u.resourceValues(forKeys: [.volumeIsReadOnlyKey]), v.volumeIsReadOnly == true { return true }
        return false
    }

    static func plist(_ u: URL) -> [String: Any]? {
        let candidatos = [
            u.appendingPathComponent("Contents/Info.plist"),
            u.appendingPathComponent("WrappedBundle/Info.plist"),   // apps de iPhone/iPad
            u.appendingPathComponent("Info.plist"),
        ]
        for p in candidatos {
            if let d = NSDictionary(contentsOf: p) as? [String: Any] { return d }
        }
        // Apps de iPhone/iPad: Wrapper/Nombre.app/Info.plist
        if let w = try? fm.contentsOfDirectory(at: u.appendingPathComponent("Wrapper"), includingPropertiesForKeys: nil),
           let inner = w.first(where: { $0.pathExtension == "app" }),
           let d = NSDictionary(contentsOf: inner.appendingPathComponent("Info.plist")) as? [String: Any] {
            return d
        }
        return nil
    }

    static func info(_ u: URL) -> AppInfo? {
        guard let d = plist(u), let bid = d["CFBundleIdentifier"] as? String, !bid.isEmpty else { return nil }
        let nombre = u.deletingPathExtension().lastPathComponent
        var visible = fm.displayName(atPath: u.path)
        if visible.lowercased().hasSuffix(".app") { visible = String(visible.dropLast(4)) }
        let ejecutable = (d["CFBundleExecutable"] as? String) ?? ""
        var a = AppInfo(url: u,
                       nombre: nombre,
                       nombreVisible: visible,
                       bundleID: bid,
                       version: (d["CFBundleShortVersionString"] as? String) ?? (d["CFBundleVersion"] as? String) ?? "",
                       ejecutable: ejecutable,
                       nombreBundle: (d["CFBundleName"] as? String) ?? nombre)
        a.arquitectura = arquitectura(u, ejecutable: ejecutable)
        return a
    }

    /// Lee la cabecera Mach-O del ejecutable principal. Solo Intel = solo x86_64 (necesita Rosetta).
    /// Las apps de iPhone/iPad (Wrapper) son siempre de Apple Silicon.
    static func arquitectura(_ u: URL, ejecutable: String) -> Arquitectura {
        if fm.fileExists(atPath: u.appendingPathComponent("Wrapper").path) ||
           fm.fileExists(atPath: u.appendingPathComponent("WrappedBundle").path) { return .apple }
        guard !ejecutable.isEmpty,
              let h = FileHandle(forReadingAtPath: u.appendingPathComponent("Contents/MacOS/\(ejecutable)").path) else { return .desconocida }
        defer { try? h.close() }
        let datos = [UInt8](h.readData(ofLength: 4096))
        guard datos.count >= 8 else { return .desconocida }
        func be(_ i: Int) -> UInt32 {
            guard i + 4 <= datos.count else { return 0 }
            return UInt32(datos[i]) << 24 | UInt32(datos[i+1]) << 16 | UInt32(datos[i+2]) << 8 | UInt32(datos[i+3])
        }
        func le(_ i: Int) -> UInt32 { be(i).byteSwapped }
        let arm: UInt32 = 0x0100000C, x86: UInt32 = 0x01000007
        var tipos: [UInt32] = []
        let magia = be(0)
        if magia == 0xCAFEBABE || magia == 0xCAFEBABF {            // universal
            let n = Int(min(be(4), 20))
            let paso = magia == 0xCAFEBABF ? 32 : 20
            for k in 0..<n { tipos.append(be(8 + k * paso)) }
        } else if magia == 0xCFFAEDFE || magia == 0xCEFAEDFE {     // un solo procesador (little endian)
            tipos.append(le(4))
        } else {
            return .desconocida                                    // guion u otro formato
        }
        if tipos.contains(arm) { return .apple }
        if tipos.contains(x86) { return .intel }
        return .desconocida
    }

    /// Añade firma (Team ID y grupos) y los identificadores de sus componentes internos.
    /// Sin el tamaño es mucho más rápida: las búsquedas solo necesitan los identificadores.
    static func completar(_ a: AppInfo, conTamano: Bool) -> AppInfo {
        if a.completa && (!conTamano || a.tamano != nil) { return a }
        var r = a
        let h = identidad(a)
        r.teamID = h.team
        r.grupos = h.grupos
        r.idsInternos = h.ids
        r.etiquetasArranque = h.etiquetas
        if conTamano && r.tamano == nil { r.tamano = Buscador.tamano(a.url) }
        r.ultimoUso = Uso.ultimo(a.url)
        r.completa = true
        return r
    }

    static func completar(_ a: AppInfo) -> AppInfo { completar(a, conTamano: true) }

    private typealias Identidad = (team: String?, grupos: [String], ids: [String], etiquetas: [String])
    private static var identidades: [String: Identidad] = [:]
    private static let candado = NSLock()

    /// Firma y componentes. Se guardan: cada análisis los necesita de todas las apps para saber qué se comparte.
    private static func identidad(_ a: AppInfo) -> Identidad {
        let clave = "\(a.url.path)|\(a.bundleID)|\(a.version)"
        candado.lock(); let ya = identidades[clave]; candado.unlock()
        if let ya { return ya }
        let f = firma(a.url), i = internos(a.url, bid: a.bundleID)
        let r: Identidad = (f.team, f.grupos, i.ids, i.etiquetas)
        candado.lock(); identidades[clave] = r; candado.unlock()
        return r
    }

    /// Lo que ocupan sus datos en la Librería: carpetas con su Bundle ID o su nombre (no los grupos compartidos
    /// con otras apps). Es una estimación rápida para ordenar la lista; el análisis completo encuentra más.
    static func tamanoDatos(_ a: AppInfo, todas: [AppInfo]) -> Int64 {
        let lib = home.appendingPathComponent("Library")
        let bid = a.bundleID
        var rutas: Set<String> = []
        func add(_ r: String) { rutas.insert(lib.appendingPathComponent(r).path) }
        add("Containers/\(bid)")
        add("Application Scripts/\(bid)")
        add("Application Support/\(bid)")
        add("Caches/\(bid)")
        add("HTTPStorages/\(bid)")
        add("WebKit/\(bid)")
        add("Saved Application State/\(bid).savedState")
        add("Preferences/\(bid).plist")
        add("Logs/\(bid)")
        // Carpetas con el nombre de la app, si ninguna otra app instalada se llama igual.
        let nombre = a.nombreBundle.isEmpty ? a.nombre : a.nombreBundle
        if nombre.count >= 3 && !todas.contains(where: { $0.id != a.id && ($0.nombreBundle == nombre || $0.nombre == nombre) }) {
            add("Application Support/\(nombre)")
            add("Caches/\(nombre)")
            add("Logs/\(nombre)")
        }
        // Grupos de la app que no comparte con otra app instalada.
        for g in a.grupos where !todas.contains(where: { $0.id != a.id && $0.grupos.contains(g) }) {
            add("Group Containers/\(g)")
        }
        return rutas.reduce(Int64(0)) { t, r in fm.fileExists(atPath: r) ? t + Buscador.tamano(URL(fileURLWithPath: r)) : t }
    }

    static func firma(_ u: URL) -> (team: String?, grupos: [String]) {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(u as CFURL, SecCSFlags(), &code) == errSecSuccess, let code else { return (nil, []) }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: UInt32(kSecCSSigningInformation)), &info) == errSecSuccess,
              let d = info as? [String: Any] else { return (nil, []) }
        let team = d[kSecCodeInfoTeamIdentifier as String] as? String
        var grupos: [String] = []
        if let ent = d[kSecCodeInfoEntitlementsDict as String] as? [String: Any] {
            grupos += (ent["com.apple.security.application-groups"] as? [String]) ?? []
        }
        return (team, grupos)
    }

    /// Bundle IDs de apps auxiliares, extensiones y servicios XPC que lleva dentro, y etiquetas de sus plists de launchd.
    static func internos(_ u: URL, bid: String) -> (ids: [String], etiquetas: [String]) {
        let contents = u.appendingPathComponent("Contents")
        var ids = Set<String>()
        var etiquetas = Set<String>()
        let prefijo = Coincidencia.prefijoFabricante(bid.lowercased())
        guard let en = fm.enumerator(at: contents, includingPropertiesForKeys: [.isDirectoryKey],
                                     options: [.skipsHiddenFiles]) else { return ([], []) }
        var n = 0
        for case let x as URL in en {
            n += 1
            if n > 30000 { break }
            let ext = x.pathExtension.lowercased()
            let padre = x.deletingLastPathComponent().lastPathComponent
            if ext == "framework" || ext == "lproj" || ext == "nib" || ext == "car" { en.skipDescendants(); continue }
            if en.level > 5 { en.skipDescendants(); continue }
            if ["app", "appex", "xpc", "systemextension"].contains(ext) {
                if let d = plist(x), let id = d["CFBundleIdentifier"] as? String { ids.insert(id) }
            } else if ext == "plist", padre == "LaunchAgents" || padre == "LaunchDaemons" {
                if let d = NSDictionary(contentsOf: x) as? [String: Any], let l = d["Label"] as? String { etiquetas.insert(l) }
            } else if padre == "LaunchServices" {
                ids.insert(x.lastPathComponent)
            }
        }
        ids.remove(bid)
        let validos = ids.filter { id in
            let l = id.lowercased()
            if l.hasPrefix("com.apple.") || l.hasPrefix("com.github.electron") || l.hasPrefix("org.sparkle-project.") { return false }
            return !prefijo.isEmpty && l.hasPrefix(prefijo)
        }
        let etis = etiquetas.filter { !$0.lowercased().hasPrefix("com.apple.") }
        return (validos.sorted(), etis.sorted())
    }
}
