import Foundation

/// Sitios menos habituales donde también dejan restos las apps:
/// conexiones con navegadores, archivos ocultos de la carpeta de usuario y contenedores de servicios.
enum OtrosSitios {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    // MARK: - Navegadores: NativeMessagingHosts

    /// Carpetas donde una app registra el puente con su extensión del navegador (un .json por extensión).
    static var carpetasNavegador: [String] {
        let AS = home + "/Library/Application Support/"
        let usuario = ["Google/Chrome", "Google/Chrome Beta", "Google/Chrome Canary", "Chromium",
                       "BraveSoftware/Brave-Browser", "Microsoft Edge", "Vivaldi", "Arc/User Data",
                       "Opera Software/Opera Stable", "Yandex/YandexBrowser", "Mozilla", "LibreWolf", "Zen"]
            .map { AS + $0 + "/NativeMessagingHosts" }
        let sistema = ["/Library/Google/Chrome/NativeMessagingHosts", "/Library/Microsoft/Edge/NativeMessagingHosts",
                       "/Library/Application Support/Chromium/NativeMessagingHosts",
                       "/Library/Application Support/Mozilla/NativeMessagingHosts",
                       "/Library/Application Support/BraveSoftware/Brave-Browser/NativeMessagingHosts"]
        return usuario + sistema
    }

    struct Puente {
        let url: URL
        let nombre: String      // «com.1password.1password»
        let programa: String?   // ruta del ejecutable al que llama el navegador
        let navegador: String
    }

    static func puentes() -> [Puente] {
        var res: [Puente] = []
        for c in carpetasNavegador {
            for u in Buscador.contenido(URL(fileURLWithPath: c)) where u.pathExtension.lowercased() == "json" {
                let d = (try? Data(contentsOf: u)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                let nav = navegador(c)
                res.append(Puente(url: u, nombre: (d?["name"] as? String) ?? u.deletingPathExtension().lastPathComponent,
                                  programa: d?["path"] as? String, navegador: nav))
            }
        }
        return res
    }

    static func navegador(_ carpeta: String) -> String {
        let pares = [("Chrome Beta", "Chrome Beta"), ("Chrome Canary", "Chrome Canary"), ("Chrome", "Chrome"), ("Chromium", "Chromium"),
                     ("Brave", "Brave"), ("Edge", "Edge"), ("Vivaldi", "Vivaldi"), ("Arc", "Arc"), ("Opera", "Opera"),
                     ("Yandex", "Yandex"), ("Mozilla", "Firefox"), ("LibreWolf", "LibreWolf"), ("Zen", "Zen")]
        return pares.first { carpeta.contains($0.0) }?.1 ?? "navegador"
    }

    static func restosNavegador(_ app: AppInfo, _ h: Huella, _ oh: [Huella]) -> [Resto] {
        var res: [Resto] = []
        for p in puentes() {
            var conf: Confianza?
            var motivo = ""
            if let prog = p.programa, prog.hasPrefix(app.url.path + "/") {
                conf = .seguro; motivo = "El navegador llama a un programa de dentro de la app"
            } else if let m = Coincidencia.evaluar(p.nombre, h, oh, informes: false), m.confianza >= .probable, !m.compartido {
                conf = m.confianza; motivo = m.motivo
            }
            guard let conf else { continue }
            var r = Resto(url: p.url, categoria: .navegadores, confianza: conf,
                          motivo: motivo + " · conexión con su extensión de \(p.navegador)")
            r.titulo = "\(p.nombre) (\(p.navegador))"
            res.append(r)
        }
        return res
    }

    /// Puentes cuyo programa ya no existe: la app se borró y su extensión quedó desconectada.
    static func puentesHuerfanos() -> [Resto] {
        puentes().compactMap { p in
            guard let prog = p.programa, prog.hasPrefix("/"), !fm.fileExists(atPath: prog) else { return nil }
            var r = Resto(url: p.url, categoria: .navegadores, confianza: .seguro,
                          motivo: "Apunta a un programa que ya no existe: \(prog)")
            r.titulo = "\(p.nombre) (\(p.navegador))"
            r.dueno = p.nombre.lowercased()
            if let d = Buscador.discoAusente(prog) { r.aviso = "El programa está en el disco «\(d)», que ahora no está conectado" }
            return r
        }
    }

    // MARK: - Archivos ocultos de la carpeta de usuario (~/.app, ~/.config/app…)

    /// Nunca se proponen: son de la terminal, del sistema o de herramientas compartidas.
    static let ocultosProtegidos: Set<String> = [
        ".trash", ".ssh", ".gnupg", ".config", ".local", ".cache", ".cfusertextencoding", ".ds_store", ".localized",
        ".zshrc", ".zshenv", ".zprofile", ".zlogin", ".zlogout", ".zsh_history", ".zsh_sessions", ".zcompdump",
        ".bashrc", ".bash_profile", ".bash_history", ".bash_sessions", ".profile", ".inputrc", ".viminfo", ".vimrc", ".vim",
        ".gitconfig", ".gitignore", ".gitignore_global", ".git-credentials", ".lesshst", ".python_history", ".node_repl_history",
        ".npm", ".npmrc", ".yarn", ".yarnrc", ".pnpm-store", ".gem", ".cargo", ".rustup", ".pyenv", ".nvm", ".rbenv", ".bun",
        ".oh-my-zsh", ".swiftpm", ".m2", ".gradle", ".cocoapods", ".android", ".netrc", ".wget-hsts", ".sudo_as_admin_successful",
        ".claude", ".claude.json", ".ccr"]

    static func ocultos(_ h: Huella, _ oh: [Huella]) -> [Resto] {
        var res: [Resto] = []
        func evaluar(_ u: URL, _ nombre: String, _ donde: String) {
            guard let m = Coincidencia.evaluar(nombre, h, oh, informes: false), m.confianza >= .probable else { return }
            var r = Resto(url: u, categoria: .ocultos, confianza: m.confianza, motivo: m.motivo + " · \(donde)", compartido: m.compartido)
            if m.confianza < .seguro { r.aviso = "Revisa que no sea de otra herramienta con el mismo nombre" }
            res.append(r)
        }
        for u in Buscador.contenido(URL(fileURLWithPath: home)) {
            let n = u.lastPathComponent
            guard n.hasPrefix("."), n.count > 2, !ocultosProtegidos.contains(n.lowercased()) else { continue }
            evaluar(u, String(n.dropFirst()), "archivo oculto en tu carpeta")
        }
        for sub in [".config", ".local/share", ".local/state", ".cache"] {
            for u in Buscador.contenido(URL(fileURLWithPath: home + "/" + sub)) {
                let n = u.lastPathComponent
                guard !n.hasPrefix(".") else { continue }
                evaluar(u, n, "en ~/\(sub)")
            }
        }
        return res
    }

    // MARK: - Contenedores de servicios (~/Library/Daemon Containers, nombrados con un UUID)

    static func contenedoresServicio(_ h: Huella) -> [Resto] {
        var res: [Resto] = []
        for u in Buscador.contenido(URL(fileURLWithPath: home + "/Library/Daemon Containers")) {
            let meta = u.appendingPathComponent(".com.apple.containermanagerd.metadata.plist")
            guard let d = NSDictionary(contentsOf: meta) as? [String: Any],
                  let id = d["MCMMetadataIdentifier"] as? String,
                  let m = Coincidencia.evaluar(id, h, informes: false), m.confianza == .seguro else { continue }
            var r = Resto(url: u, categoria: .contenedores, confianza: .seguro, motivo: m.motivo + " · contenedor de un servicio («\(id)»)")
            r.titulo = id
            res.append(r)
        }
        return res
    }
}
