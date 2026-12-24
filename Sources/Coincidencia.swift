import Foundation

/// Lo que identifica a una app para buscar sus restos.
struct Huella {
    let app: AppInfo
    let ids: [String]          // Bundle ID principal (el primero) y los de sus componentes, en minúsculas
    let grupos: [String]
    let prefijo: String        // "com.fabricante."
    let empresa: String?       // "fabricante"
    let nombres: [String]      // nombres normalizados (el primero es el de la app)
    let team: String?
    let rutaApp: String
    let archivoApp: String     // "nombre.app"

    init(_ a: AppInfo) {
        app = a
        var vistos = Set<String>()
        ids = ([a.bundleID] + a.idsInternos + a.etiquetasArranque)
            .map { $0.lowercased() }
            .filter { !$0.isEmpty && vistos.insert($0).inserted }
        grupos = a.grupos.map { $0.lowercased() }
        let bid = a.bundleID.lowercased()
        prefijo = Coincidencia.prefijoFabricante(bid)
        let comps = bid.split(separator: ".").map(String.init)
        if comps.count >= 3, comps[1].count >= 3, !Coincidencia.genericas.contains(comps[1]) {
            empresa = comps[1]
        } else {
            empresa = nil
        }
        var vn = Set<String>()
        nombres = [a.nombre, a.nombreBundle, a.nombreVisible, a.ejecutable]
            .map(Coincidencia.normal)
            .filter { $0.count >= 3 && !Coincidencia.genericas.contains($0) && vn.insert($0).inserted }
        team = a.teamID?.lowercased()
        rutaApp = a.url.path.lowercased()
        archivoApp = a.url.lastPathComponent.lowercased()
    }
}

enum TipoCoincidencia {
    case id, grupo, arranque, nombre, informe, fabricante, team, parecido, empresa

    /// Coincidencias que pueden compartir varias apps del mismo fabricante.
    var compartible: Bool {
        switch self {
        case .fabricante, .team, .parecido, .empresa: return true
        default: return false
        }
    }
}

struct ResultadoCoincidencia {
    var confianza: Confianza
    var motivo: String
    var tipo: TipoCoincidencia
    var fuerza: Int
    var compartido = false
    var rango: Int { confianza.rawValue * 10000 + fuerza }
}

enum Coincidencia {
    static let genericas: Set<String> = [
        "app", "apps", "mac", "macos", "osx", "inc", "ltd", "llc", "com", "org", "net", "dev", "www",
        "example", "company", "github", "gitlab", "electron", "main", "run", "launcher", "applet", "stub",
        "helper", "update", "updater", "agent", "daemon", "service", "data", "cache", "caches", "logs",
    ]

    static let excluidos = ["com.apple.", "group.com.apple.", "com.yuskilabs.sweeep"]

    static let extensiones = [
        ".plist", ".savedstate", ".binarycookies", ".log", ".ips", ".crash", ".diag", ".hang", ".spin",
        ".kext", ".plugin", ".qlgenerator", ".mdimporter", ".prefpane", ".saver", ".bundle", ".component",
        ".driver", ".appex", ".app", ".xpc", ".db", ".sqlite", ".lock", ".pid", ".sfl", ".sfl2", ".sfl3",
        ".framework", ".help", ".helpindex",
    ]

    static func normal(_ s: String) -> String {
        String(s.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// Nombre sin extensiones conocidas y sin el UUID final de las preferencias ByHost.
    static func base(_ nombre: String) -> String {
        var b = nombre
        let l = b.lowercased()
        for ext in extensiones where l.hasSuffix(ext) {
            b = String(b.dropLast(ext.count)); break
        }
        // com.fabricante.app.0123ABCD-…  (ByHost)
        let comps = b.split(separator: ".")
        if comps.count >= 3, let ultimo = comps.last, esUUID(String(ultimo)) {
            b = comps.dropLast().joined(separator: ".")
        }
        return b
    }

    static func esUUID(_ s: String) -> Bool {
        let hex = s.filter { $0 != "-" }
        guard hex.count == 32 || hex.count == 12 else { return false }
        return hex.allSatisfy { $0.isHexDigit }
    }

    /// "com.fabricante." (o los tres primeros componentes si el segundo es genérico, como com.github.usuario.)
    static func prefijoFabricante(_ id: String) -> String {
        let comps = id.lowercased().split(separator: ".").map(String.init)
        guard comps.count >= 3 else { return comps.count == 2 ? id.lowercased() + "." : "" }
        if genericas.contains(comps[1]) {
            return comps.count >= 4 ? comps[0...2].joined(separator: ".") + "." : ""
        }
        return comps[0...1].joined(separator: ".") + "."
    }

    /// ¿Aparece el identificador entero? «com.google.chrome» está en «ABC.com.google.chrome.helper»,
    /// pero no en «com.google.chromeremotedesktop», que es otro programa.
    static func contieneID(_ texto: String, _ id: String) -> Bool {
        guard let primero = id.first else { return false }
        func esLetra(_ c: Character) -> Bool { c.isLetter || c.isNumber }
        var desde = texto.startIndex
        while let r = texto.range(of: id, range: desde..<texto.endIndex) {
            let antes = r.lowerBound == texto.startIndex || !esLetra(primero) || !esLetra(texto[texto.index(before: r.lowerBound)])
            let despues = r.upperBound == texto.endIndex || !esLetra(texto[r.upperBound])
            if antes && despues { return true }
            desde = texto.index(after: r.lowerBound)
        }
        return false
    }

    /// Compara un nombre de archivo con la huella de una app.
    static func evaluar(_ nombreArchivo: String, _ h: Huella, informes: Bool) -> ResultadoCoincidencia? {
        let b = base(nombreArchivo).lowercased()
        if b.isEmpty || b.hasPrefix(".") { return nil }

        // 1. Bundle ID de la app o de sus componentes
        for (i, id) in h.ids.enumerated() {
            let partes = id.split(separator: ".").count
            if b == id || b.hasPrefix(id + ".") || b.hasPrefix(id + "_") || b.hasSuffix("." + id)
                || (partes >= 3 && contieneID(b, id)) {
                return ResultadoCoincidencia(confianza: .seguro, motivo: i == 0 ? "Coincide el Bundle ID" : "Bundle ID de un componente de la app",
                             tipo: .id, fuerza: id.count)
            }
        }
        // 2. Grupos de apps (Group Containers)
        for g in h.grupos where b == g || b.hasPrefix(g + ".") {
            return ResultadoCoincidencia(confianza: .seguro, motivo: "Grupo de apps de la app", tipo: .grupo, fuerza: g.count)
        }
        if excluidos.contains(where: { b.hasPrefix($0) }) { return nil }

        let n = normal(b)
        // 3. Mismo nombre
        if h.nombres.contains(n) {
            return ResultadoCoincidencia(confianza: .probable, motivo: "Mismo nombre que la app", tipo: .nombre, fuerza: n.count)
        }
        // 4. Informes de fallos: "Nombre-2026-12-20-…"
        if informes, let principal = h.nombres.first, n.hasPrefix(principal) {
            return ResultadoCoincidencia(confianza: .probable, motivo: "Informe de fallos de la app", tipo: .informe, fuerza: principal.count)
        }
        // 5. Mismo fabricante (prefijo del Bundle ID)
        if h.prefijo.count > 4, b.hasPrefix(h.prefijo) {
            return ResultadoCoincidencia(confianza: .probable, motivo: "Mismo fabricante (\(h.prefijo.dropLast()))", tipo: .fabricante, fuerza: h.prefijo.count)
        }
        // 6. Mismo desarrollador (Team ID)
        if let t = h.team, b.hasPrefix(t + ".") {
            return ResultadoCoincidencia(confianza: .probable, motivo: "Mismo desarrollador (Team ID)", tipo: .team, fuerza: t.count)
        }
        // 7. Parecidos
        for nm in h.nombres where nm.count >= 5 && n.hasPrefix(nm) {
            return ResultadoCoincidencia(confianza: .dudoso, motivo: "El nombre empieza como el de la app", tipo: .parecido, fuerza: nm.count)
        }
        if let e = h.empresa, e.count >= 4 {
            let partes = b.split(whereSeparator: { ".-_ ".contains($0) }).map { normal(String($0)) }
            if partes.contains(e) || n == e {
                return ResultadoCoincidencia(confianza: .dudoso, motivo: "Nombre del fabricante", tipo: .empresa, fuerza: e.count)
            }
        }
        return nil
    }

    /// Igual, pero descarta lo que pertenece mejor a otra app instalada y marca lo compartido.
    static func evaluar(_ nombreArchivo: String, _ h: Huella, _ otras: [Huella], informes: Bool) -> ResultadoCoincidencia? {
        guard var r = evaluar(nombreArchivo, h, informes: informes) else { return nil }
        // Los grupos de Apple los usa también macOS, aunque ninguna otra app de la lista los declare.
        if r.tipo == .grupo && nombreArchivo.lowercased().contains("group.com.apple.") { r.compartido = true }
        for o in otras {
            guard let ro = evaluar(nombreArchivo, o, informes: informes) else { continue }
            if ro.rango > r.rango { return nil }
            if ro.confianza == r.confianza && (r.tipo.compartible || ro.tipo.compartible || ro.rango == r.rango) {
                r.compartido = true
            }
        }
        return r
    }

    /// Plist de launchd: ¿arranca algo de esta app?
    static func evaluarArranque(_ u: URL, _ h: Huella) -> ResultadoCoincidencia? {
        guard u.pathExtension.lowercased() == "plist",
              let d = NSDictionary(contentsOf: u) as? [String: Any] else { return nil }
        var textos: [String] = []
        if let l = d["Label"] as? String { textos.append(l) }
        if let p = d["Program"] as? String { textos.append(p) }
        if let p = d["BundleProgram"] as? String { textos.append(p) }
        if let a = d["ProgramArguments"] as? [String] { textos += a }
        if let a = d["AssociatedBundleIdentifiers"] as? [String] { textos += a }
        if let a = d["AssociatedBundleIdentifiers"] as? String { textos.append(a) }
        let low = textos.map { $0.lowercased() }
        if low.contains(where: { $0.hasPrefix(h.rutaApp + "/") || $0 == h.rutaApp }) {
            return ResultadoCoincidencia(confianza: .seguro, motivo: "Arranca un programa de la app", tipo: .arranque, fuerza: 900)
        }
        for id in h.ids where low.contains(where: { $0 == id || $0.hasPrefix(id + ".") || contieneID($0, "/" + id) }) {
            return ResultadoCoincidencia(confianza: .seguro, motivo: "Servicio de la app", tipo: .arranque, fuerza: 800 + id.count)
        }
        if low.contains(where: { $0.contains("/" + h.archivoApp + "/") }) {
            return ResultadoCoincidencia(confianza: .probable, motivo: "Arranca un programa de una app con el mismo nombre", tipo: .arranque, fuerza: 500)
        }
        return nil
    }
}
