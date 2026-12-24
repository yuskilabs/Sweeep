import Foundation
import AppKit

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
        Apps.idsNoDisponibles().forEach(conocer)   // apps de un disco que ahora no está conectado
        let (c, pkgs) = Buscador.ejecutar("/usr/sbin/pkgutil", ["--pkgs"])
        if c == 0 { pkgs.split(separator: "\n").forEach { conocer(String($0)) } }
        Log.write("huérfanos: \(ids.count) identificadores conocidos, \(fabricantes.count) fabricantes, \(teams.count) Team ID")

        func conocido(_ id: String) -> Bool {
            if ids.contains(id) { return true }
            let p = Coincidencia.prefijoFabricante(id)
            return !p.isEmpty && fabricantes.contains(p)
        }

        /// Devuelve el identificador «dueño» si el nombre parece de una app que ya no está; si no, nil.
        func dueno(_ candidatoOriginal: String) -> String? {
            var candidato = candidatoOriginal.lowercased()
            var team: String?
            if candidato.hasPrefix("group.") { candidato = String(candidato.dropFirst(6)) }
            if let t = prefijoTeam(candidato) {
                team = t
                candidato = String(candidato.dropFirst(t.count + 1))
                if candidato.hasPrefix("group.") { candidato = String(candidato.dropFirst(6)) }
            }
            if candidato.isEmpty || candidato.contains("apple") { return nil }
            if protegidos.contains(where: { candidato.hasPrefix($0) }) { return nil }
            if let team {
                // Contenedor de grupo «TEAMID.algo»: huérfano si ese desarrollador no tiene apps instaladas.
                if teams.contains(team) { return nil }
                if pareceID(candidato) && conocido(candidato) { return nil }
                if nombres.contains(Coincidencia.normal(candidato)) { return nil }
            } else {
                guard pareceID(candidato), !conocido(candidato) else { return nil }
            }
            return candidato
        }

        let ajustes = Ajustes.shared
        var res: [Resto] = []
        for ub in Buscador.ubicaciones() {
            for u in Buscador.contenido(ub.url) {
                let nombre = u.lastPathComponent
                if nombre.hasPrefix(".") { continue }
                var candidato = Coincidencia.base(nombre)
                var servicio: ServicioArranque?

                if ub.arranque {
                    guard u.pathExtension.lowercased() == "plist",
                          let d = NSDictionary(contentsOf: u) as? [String: Any] else { continue }
                    if programaExiste(d) { continue }
                    let asociados = ((d["AssociatedBundleIdentifiers"] as? [String]) ?? [])
                        + [(d["AssociatedBundleIdentifiers"] as? String)].compactMap { $0 }
                    if asociados.contains(where: { conocido($0.lowercased()) }) { continue }
                    if let l = d["Label"] as? String { candidato = l }
                    servicio = ServicioArranque(sistema: ub.sistemaArranque)
                }
                guard let id = dueno(candidato) else { continue }
                var r = Resto(url: u, categoria: ub.categoria, confianza: .probable,
                              motivo: "Ninguna app instalada usa este identificador")
                r.servicio = servicio
                r.dueno = id
                res.append(r)
            }
        }

        // Conexiones con extensiones de navegador cuyo programa ya no existe
        res += OtrosSitios.puentesHuerfanos()
        // Líneas de la configuración de la terminal o de MCP que apuntan a una app borrada (solo aviso)
        res += Menciones.huerfanas()

        // Librería de root
        if ajustes.buscarEnRoot {
            for (ruta, kb) in Root.entradas() {
                let u = URL(fileURLWithPath: ruta)
                guard let id = dueno(Coincidencia.base(u.lastPathComponent)) else { continue }
                var r = Resto(url: u, categoria: Root.categoria(ruta), confianza: .probable,
                              motivo: "Ninguna app instalada usa este identificador · Librería de root")
                r.dueno = id
                r.deRoot = true
                r.requiereAdmin = true
                r.tamano = kb * 1024
                res.append(r)
            }
            if Root.sinPermiso { res.append(Root.aviso()) }
        }

        // Permisos de privacidad de apps que ya no existen
        if ajustes.huerfanosPermisos {
            let sql = "select client, service from access where client_type = 0;"
            var porCliente: [String: (servicios: Set<String>, sistema: Bool)] = [:]
            for (db, sistema) in [(FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Application Support/com.apple.TCC/TCC.db", false),
                                  ("/Library/Application Support/com.apple.TCC/TCC.db", true)] {
                let (c, out) = Buscador.ejecutar("/usr/bin/sqlite3", ["-readonly", "-separator", "\t", db, sql])
                guard c == 0 else { continue }
                for linea in out.split(separator: "\n") {
                    let p = linea.split(separator: "\t").map(String.init)
                    guard p.count == 2 else { continue }
                    var e = porCliente[p[0]] ?? ([], false)
                    e.servicios.insert(p[1])
                    e.sistema = e.sistema || sistema
                    porCliente[p[0]] = e
                }
            }
            for (cliente, e) in porCliente {
                let l = cliente.lowercased()
                guard !l.hasPrefix("com.apple."), !protegidos.contains(where: { l.hasPrefix($0) }),
                      !conocido(l), NSWorkspace.shared.urlForApplication(withBundleIdentifier: cliente) == nil,
                      cliente.allSatisfy({ $0.isLetter || $0.isNumber || ".-_".contains($0) }) else { continue }
                let nombres = e.servicios.sorted().map { s -> String in
                    let k = s.hasPrefix("kTCCService") ? String(s.dropFirst("kTCCService".count)) : s
                    return Buscador.nombresTCC[k] ?? k
                }
                // macOS no deja restablecer con tccutil los permisos de una app que ya no existe («No such bundle
                // identifier»), y la base del sistema está protegida por SIP. Se enseñan como aviso, con el panel donde se quitan.
                var r = Resto(url: URL(fileURLWithPath: "/private/var/db/tcc-info/" + cliente), categoria: .permisos, confianza: .probable,
                              motivo: "No hacen nada sin la app. macOS no deja quitarlos sueltos: desaparecen si reinstalas la app y la desinstalas con Sweeep.")
                r.titulo = "Permisos de «\(cliente)»"
                r.detalle = nombres.joined(separator: ", ")
                r.soloInfo = true
                r.dueno = l
                res.append(r)
            }
        }

        // Ítems de inicio («Abrir al iniciar sesión») cuya app ya no existe
        if ajustes.huerfanosInicio {
            let items = ItemsInicio.listar()
            if items == nil {
                var r = Resto(url: URL(fileURLWithPath: "/login-item-sin-permiso"), categoria: .arranque, confianza: .probable,
                              motivo: ItemsInicio.sinPermiso)
                r.titulo = "No se han podido mirar los ítems de inicio"
                r.detalle = "Falta el permiso de Automatización"
                r.soloInfo = true
                r.ajustesURL = ItemsInicio.ajustesPermiso
                r.dueno = "ítems de inicio"
                res.append(r)
            }
            for (nombre, ruta) in items ?? [] {
                guard ruta.isEmpty || !FileManager.default.fileExists(atPath: ruta) else { continue }
                var r = Resto(url: URL(fileURLWithPath: "/login-item/" + nombre), categoria: .arranque, confianza: .probable,
                              motivo: "Abrir al iniciar sesión: la app ya no existe")
                r.titulo = "Ítem de inicio «\(nombre)»"
                r.detalle = ruta.isEmpty ? "Sin ruta" : Formato.ruta(URL(fileURLWithPath: ruta))
                r.itemInicio = nombre
                r.rutaItem = ruta
                r.clave = "/login-item/\(nombre)|\(ruta)"
                if let d = Buscador.discoAusente(ruta) { r.aviso = "Está en el disco «\(d)», que ahora no está conectado" }
                r.dueno = nombre
                res.append(r)
            }
        }
        // «Permitir en segundo plano» de apps que ya no existen (solo aviso; necesita contraseña)
        if ajustes.buscarEnRoot && !Root.sinPermiso { res += SegundoPlano.huerfanos() }
        return Buscador.terminar(res)
    }

    /// «com.fabricante.app» y similares.
    static func pareceID(_ b: String) -> Bool {
        let comps = b.split(separator: ".")
        guard comps.count >= 3, let tld = comps.first, (2...4).contains(tld.count),
              tld.allSatisfy({ $0.isLetter && $0.isLowercase }) else { return false }
        // Registros rotados del sistema («wifi.log.0.bz2», «system.log.3.gz»…) no son identificadores.
        let extensiones: Set<String> = ["log", "bz2", "gz", "xz", "zip", "txt", "out", "err", "asl", "old", "bak", "tmp"]
        if comps.contains(where: { $0.allSatisfy(\.isNumber) }) { return false }
        if comps.dropFirst().contains(where: { extensiones.contains($0.lowercased()) }) { return false }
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
        let fm = FileManager.default
        guard let p = prog, !p.isEmpty else { return d["BundleProgram"] != nil }
        if p.hasPrefix("/") { return fm.fileExists(atPath: p) || Buscador.discoAusente(p) != nil }
        // «python3 /ruta/guion.py»: launchd lo busca en estas carpetas. Lo que importa es el guion.
        let carpetas = ["/usr/bin", "/bin", "/usr/sbin", "/sbin", "/usr/local/bin", "/opt/homebrew/bin"]
        guard d["BundleProgram"] != nil || carpetas.contains(where: { fm.fileExists(atPath: $0 + "/" + p) }) else { return false }
        guard let guion = (d["ProgramArguments"] as? [String])?.dropFirst().first(where: { $0.hasPrefix("/") }) else { return true }
        return fm.fileExists(atPath: guion) || Buscador.discoAusente(guion) != nil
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
