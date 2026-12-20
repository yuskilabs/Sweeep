import Foundation

/// Restos de apps que ya no están instaladas (por ejemplo, las que se borraron arrastrándolas a la Papelera).
enum Huerfanos {
    /// Identificadores del sistema o de componentes compartidos que nunca se tratan como huérfanos.
    static let protegidos = [
        "com.apple.", "org.cups.", "org.ntp.", "org.postfix.", "org.openbsd.", "com.openssh.", "org.isc.",
        "org.samba.", "org.swift.", "org.llvm.", "org.python.", "com.oracle.", "org.sparkle-project.",
        "com.github.electron", "com.yuskilabs.",
        // Atajos de Apple (antes Workflow): sus grupos siguen llamándose is.workflow.*
        "is.workflow.",
        // Java instalado sin app
        "net.java.", "org.openjdk.", "com.azul.", "org.eclipse.adoptium.",
        // Cachés de librerías que van dentro de otras apps (pueden ser de una app instalada)
        "com.plausiblelabs.", "io.branch.", "com.crashlytics.", "io.fabric.", "io.sentry.",
        "com.google.firebase", "com.firebase.", "com.segment.", "com.amplitude.", "com.mixpanel.",
        "com.bugsnag.", "com.appcenter.", "com.microsoft.appcenter",
    ]

    static func buscar(instaladas: [AppInfo]) -> [Resto] {
        var ids = Set<String>()
        var fabricantes = Set<String>()
        var teams = Set<String>()
        var nombres = Set<String>()

        func conocer(_ id: String) {
            var l = id.lowercased()
            if l.hasPrefix("group.") { l = String(l.dropFirst(6)) }
            if let t = prefijoTeam(l) { teams.insert(t); l = String(l.dropFirst(t.count + 1)) }
            guard !l.isEmpty else { return }
            ids.insert(l)
            let p = Coincidencia.prefijoFabricante(l)
            if !p.isEmpty { fabricantes.insert(p) }
        }

        for a in instaladas {
            conocer(a.bundleID)
            a.idsInternos.forEach(conocer)
            a.etiquetasArranque.forEach(conocer)
            a.grupos.forEach(conocer)
            if let t = a.teamID { teams.insert(t.lowercased()) }
            nombres.insert(Coincidencia.normal(a.nombre))
        }
        idsSpotlight().forEach(conocer)
        idsCarpetasSistema().forEach(conocer)
        let (c, pkgs) = Buscador.ejecutar("/usr/sbin/pkgutil", ["--pkgs"])
        if c == 0 { pkgs.split(separator: "\n").forEach { conocer(String($0)) } }
        Log.write("huérfanos: \(ids.count) identificadores conocidos, \(fabricantes.count) fabricantes, \(teams.count) Team ID")

        func conocido(_ id: String) -> Bool {
            if ids.contains(id) { return true }
            let p = Coincidencia.prefijoFabricante(id)
            return !p.isEmpty && fabricantes.contains(p)
        }

        var res: [Resto] = []
        for ub in Buscador.ubicaciones() {
            for u in Buscador.contenido(ub.url) {
                let nombre = u.lastPathComponent
                if nombre.hasPrefix(".") { continue }
                var candidato = Coincidencia.base(nombre).lowercased()
                var servicio: ServicioArranque?

                if ub.arranque {
                    guard u.pathExtension.lowercased() == "plist",
                          let d = NSDictionary(contentsOf: u) as? [String: Any] else { continue }
                    if programaExiste(d) { continue }
                    let asociados = ((d["AssociatedBundleIdentifiers"] as? [String]) ?? [])
                        + [(d["AssociatedBundleIdentifiers"] as? String)].compactMap { $0 }
                    if asociados.contains(where: { conocido($0.lowercased()) }) { continue }
                    if let l = d["Label"] as? String { candidato = l.lowercased() }
                    servicio = ServicioArranque(sistema: ub.sistemaArranque)
                }

                var team: String?
                if candidato.hasPrefix("group.") { candidato = String(candidato.dropFirst(6)) }
                if let t = prefijoTeam(candidato) {
                    team = t
                    candidato = String(candidato.dropFirst(t.count + 1))
                    if candidato.hasPrefix("group.") { candidato = String(candidato.dropFirst(6)) }
                }
                if candidato.isEmpty || candidato.contains("apple") { continue }
                if protegidos.contains(where: { candidato.hasPrefix($0) }) { continue }

                if let team {
                    // Contenedor de grupo «TEAMID.algo»: huérfano si ese desarrollador no tiene apps instaladas.
                    if teams.contains(team) { continue }
                    if pareceID(candidato) && conocido(candidato) { continue }
                    if nombres.contains(Coincidencia.normal(candidato)) { continue }
                } else {
                    guard pareceID(candidato) else { continue }
                    if conocido(candidato) { continue }
                }

                var r = Resto(url: u, categoria: ub.categoria, confianza: .probable,
                              motivo: "Ninguna app instalada usa este identificador")
                r.servicio = servicio
                r.dueno = candidato
                res.append(r)
            }
        }
        return Buscador.terminar(res)
    }

    /// «com.fabricante.app» y similares.
    static func pareceID(_ b: String) -> Bool {
        let comps = b.split(separator: ".")
        guard comps.count >= 3, let tld = comps.first, (2...4).contains(tld.count),
              tld.allSatisfy({ $0.isLetter && $0.isLowercase }) else { return false }
        return b.allSatisfy { $0.isLetter || $0.isNumber || "._-".contains($0) }
    }

    /// «ABCDE12345.» al principio (Team ID de 10 caracteres).
    static func prefijoTeam(_ s: String) -> String? {
        let comps = s.split(separator: ".", maxSplits: 1)
        guard comps.count == 2, comps[0].count == 10,
              comps[0].allSatisfy({ $0.isNumber || ($0.isLetter && $0.isASCII) }),
              comps[0].contains(where: { $0.isNumber }) else { return nil }
        return String(comps[0]).lowercased()
    }

    static func programaExiste(_ d: [String: Any]) -> Bool {
        var prog = d["Program"] as? String
        if prog == nil, let a = d["ProgramArguments"] as? [String] { prog = a.first }
        guard let p = prog, p.hasPrefix("/") else { return d["BundleProgram"] != nil }
        return FileManager.default.fileExists(atPath: p)
    }

    /// Todos los bundles que conoce Spotlight (apps en cualquier carpeta, extensiones…).
    static func idsSpotlight() -> [String] {
        let (code, out) = Buscador.ejecutar("/usr/bin/mdfind", ["-attr", "kMDItemCFBundleIdentifier", "kMDItemCFBundleIdentifier == \"*\""])
        guard code == 0 else { return [] }
        var res: [String] = []
        let clave = "kMDItemCFBundleIdentifier = "
        for linea in out.split(separator: "\n") {
            guard let r = linea.range(of: clave, options: .backwards) else { continue }
            var v = String(linea[r.upperBound...]).trimmingCharacters(in: .whitespaces)
            v = v.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if !v.isEmpty && v != "(null)" { res.append(v) }
        }
        return res
    }

    /// Respaldo por si Spotlight está desactivado: apps de las carpetas habituales.
    static func idsCarpetasSistema() -> [String] {
        let fm = FileManager.default
        var res: [String] = []
        for base in ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                     FileManager.default.homeDirectoryForCurrentUser.path + "/Applications"] {
            for u in (try? fm.contentsOfDirectory(at: URL(fileURLWithPath: base), includingPropertiesForKeys: nil)) ?? []
            where u.pathExtension.lowercased() == "app" {
                if let d = Apps.plist(u), let id = d["CFBundleIdentifier"] as? String { res.append(id) }
            }
        }
        return res
    }
}
