import Foundation

// MARK: - Llavero: contraseñas y sesiones guardadas por la app

/// Lee los atributos del llavero de inicio de sesión (nunca las contraseñas) con `security dump-keychain`.
enum Llavero {
    struct Entrada {
        let clase: String      // "genp" (contraseña genérica) o "inet" (de internet)
        let servicio: String
        let cuenta: String
    }

    static func entradas() -> [Entrada] {
        let llavero = FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Keychains/login.keychain-db"
        let (c, out) = Buscador.ejecutar("/usr/bin/security", ["dump-keychain", llavero])
        guard c == 0 else { return [] }
        var res: [Entrada] = []
        var clase = "", servicio = "", cuenta = ""
        func cerrar() {
            if (clase == "genp" || clase == "inet") && !servicio.isEmpty { res.append(Entrada(clase: clase, servicio: servicio, cuenta: cuenta)) }
            clase = ""; servicio = ""; cuenta = ""
        }
        for linea in out.split(separator: "\n") {
            let l = linea.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("keychain:") { cerrar(); continue }
            if l.hasPrefix("class:") { clase = valor(l).replacingOccurrences(of: "\"", with: "") }
            else if l.hasPrefix("\"svce\"") || l.hasPrefix("\"srvr\"") { servicio = valor(l) }
            else if l.hasPrefix("\"acct\"") { cuenta = valor(l) }
        }
        cerrar()
        return res
    }

    /// `"svce"<blob>="com.app.algo"` → `com.app.algo`
    static func valor(_ l: String) -> String {
        // Lo que no es ASCII sale en hexadecimal: `"acct"<blob>=0x4A6F73C3A9  "Jos\303\251"`
        if let h = l.range(of: "=0x") {
            let hex = Array(l[h.upperBound...].prefix { $0.isHexDigit })
            let bytes = stride(from: 0, to: hex.count - 1, by: 2).compactMap { UInt8(String(hex[$0...$0 + 1]), radix: 16) }
            return String(bytes: bytes, encoding: .utf8) ?? ""
        }
        guard let i = l.range(of: "=\"") ?? l.range(of: "= \"") else {
            if let j = l.range(of: ":") { return l[j.upperBound...].trimmingCharacters(in: .whitespaces) }
            return ""
        }
        var v = String(l[i.upperBound...])
        if v.hasSuffix("\"") { v.removeLast() }
        return v
    }

    static func restos(_ h: Huella) -> [Resto] {
        var res: [Resto] = []
        for e in entradas() where e.clase == "genp" {
            // Solo coincidencias exactas por Bundle ID: el llavero es delicado
            guard let m = Coincidencia.evaluar(e.servicio, h, informes: false), m.confianza == .seguro else { continue }
            var r = Resto(url: URL(fileURLWithPath: "/keychain/" + e.servicio + "/" + e.cuenta), categoria: .llavero,
                          confianza: .seguro, motivo: m.motivo + " · no se puede devolver desde el Historial")
            r.titulo = e.servicio
            r.detalle = e.cuenta.isEmpty ? "Contraseña o sesión guardada" : "Cuenta: \(e.cuenta)"
            r.llavero = [e.servicio, e.cuenta]
            r.sinMarcar = true
            res.append(r)
        }
        return res
    }

    static func borrar(_ r: Resto) -> Bool {
        guard let k = r.llavero, k.count == 2 else { return false }
        var args = ["delete-generic-password", "-s", k[0]]
        if !k[1].isEmpty { args += ["-a", k[1]] }
        else if entradas().filter({ $0.clase == "genp" && $0.servicio == k[0] }).count != 1 {
            // Sin la cuenta, `security` quitaría la primera que encuentre, que puede ser otra.
            Log.write("llavero: \(k[0]) no tiene cuenta y hay varias entradas iguales; no se toca")
            return false
        }
        let ok = Buscador.ejecutar("/usr/bin/security", args).0 == 0
        Log.write("llavero: borrar \(k[0]) / \(k[1]): \(ok ? "ok" : "error")")
        return ok
    }
}

// MARK: - Copias de seguridad del iPhone y el iPad (Finder)

enum CopiasIOS {
    static var carpeta: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/MobileSync/Backup")
    }

    static func restos() -> [Resto] {
        var res: [Resto] = []
        for u in Buscador.contenido(carpeta) where Buscador.esCarpeta(u) {
            let info = NSDictionary(contentsOf: u.appendingPathComponent("Info.plist")) as? [String: Any]
            let nombre = (info?["Device Name"] as? String) ?? (info?["Display Name"] as? String) ?? "Dispositivo"
            let modelo = (info?["Product Name"] as? String) ?? (info?["Product Type"] as? String) ?? ""
            let fecha = info?["Last Backup Date"] as? Date
            var r = Resto(url: u, categoria: .copias, confianza: .seguro,
                          motivo: "Copia de seguridad hecha desde el Finder: bórrala solo si ya no la necesitas")
            r.titulo = "Copia de \(nombre)"
            var partes: [String] = []
            if !modelo.isEmpty { partes.append(modelo) }
            partes.append(fecha.map { "última copia " + Formato.relativa.localizedString(for: $0, relativeTo: Date()) } ?? "sin fecha")
            r.detalle = partes.joined(separator: " · ")
            r.tamano = Buscador.tamano(u)
            r.dueno = Limpieza.grupoCopias
            r.sinMarcar = true
            r.icono = "/System/Applications/iPhone Mirroring.app"
            if !FileManager.default.fileExists(atPath: r.icono!) { r.icono = nil }
            res.append(r)
        }
        return res
    }
}

// MARK: - Menú «Abrir con» (base de datos de LaunchServices)

enum AbrirCon {
    static let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    /// Vuelve a crear la lista de apps que ofrece «Abrir con». No borra nada. Se llama fuera del hilo principal.
    static func reconstruir() -> Bool {
        var (c, _) = Buscador.ejecutar(lsregister, ["-kill", "-r", "-domain", "local", "-domain", "system", "-domain", "user"])
        if c != 0 { (c, _) = Buscador.ejecutar(lsregister, ["-r", "-f", "-domain", "local", "-domain", "system", "-domain", "user"]) }
        Log.write("lsregister: código \(c)")
        if c == 0 { Buscador.ejecutar("/usr/bin/killall", ["Finder"]) }
        return c == 0
    }
}

// MARK: - «Permitir en segundo plano» (Background Task Management)

enum SegundoPlano {
    static let ajustes = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"

    /// Entradas que apuntan a una app que ya no existe. Necesita la contraseña (sfltool dumpbtm como root),
    /// así que solo se mira si está activada la búsqueda en la Librería de root.
    static func huerfanos() -> [Resto] {
        let (salida, _) = Admin.ejecutar("/usr/bin/sfltool dumpbtm 2>/dev/null",
                                         motivo: "Sweeep necesita tu contraseña para revisar «Permitir en segundo plano».")
        guard let salida else { return [] }
        var res: [Resto] = []
        var vistos = Set<String>()
        var nombre = "", ruta = ""
        func cerrar() {
            defer { nombre = ""; ruta = "" }
            guard !ruta.isEmpty, !ruta.hasPrefix("/System/"), !ruta.hasPrefix("/usr/"),
                  !FileManager.default.fileExists(atPath: ruta), vistos.insert(ruta).inserted else { return }
            var r = Resto(url: URL(fileURLWithPath: "/btm" + ruta), categoria: .arranque, confianza: .probable,
                          motivo: "macOS no deja quitarlo desde aquí; suele limpiarse solo al reiniciar")
            r.titulo = "Permitir en segundo plano: «\(nombre.isEmpty ? URL(fileURLWithPath: ruta).lastPathComponent : nombre)»"
            r.detalle = "Apunta a \(Formato.ruta(URL(fileURLWithPath: ruta))), que ya no existe"
            r.soloInfo = true
            r.ajustesURL = ajustes
            r.dueno = nombre.isEmpty ? "segundo plano" : nombre.lowercased()
            res.append(r)
        }
        for linea in salida.split(separator: "\n") {
            let l = linea.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("UUID:") { cerrar(); continue }
            if l.hasPrefix("Name:") { nombre = String(l.dropFirst(5)).trimmingCharacters(in: .whitespaces) }
            else if l.hasPrefix("URL:") {
                let v = String(l.dropFirst(4)).trimmingCharacters(in: .whitespaces)
                if let u = URL(string: v), u.isFileURL { ruta = u.path }
            } else if l.hasPrefix("Executable Path:"), ruta.isEmpty {
                ruta = String(l.dropFirst("Executable Path:".count)).trimmingCharacters(in: .whitespaces)
            }
        }
        cerrar()
        return res
    }
}
