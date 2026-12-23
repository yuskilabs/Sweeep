import Foundation
import AppKit

/// Más sitios para Limpieza: cachés que las apps guardan dentro de sus datos, herramientas de desarrollo,
/// apps de IA y descargas a medias. Todo se puede volver a generar o descargar; lo que cuesta recuperar sale sin marcar.
enum LimpiezaExtra {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    static let grupoIA = "Apps de IA"
    static let grupoDesarrollo = "Herramientas de desarrollo"
    static let grupoMedias = "Descargas a medias"

    // MARK: - Cachés dentro de Application Support (apps hechas con Electron o Chromium)

    /// Carpetas con nombres propios del motor de Chromium: son cachés en cualquier app que lo use.
    static let cachesElectron: Set<String> = ["Cache", "Code Cache", "GPUCache", "DawnCache", "DawnGraphiteCache", "DawnWebGPUCache",
                                              "ShaderCache", "GrShaderCache", "CachedData", "CachedExtensionVSIXs"]

    /// Las cachés de una carpeta de datos. Solo si se reconoce el motor: una carpeta «Cache» suelta puede ser otra cosa.
    static func cachesInternas(_ carpeta: URL) -> [URL] {
        let hijos = Limpieza.contenido(carpeta.path)
        let nombres = Set(hijos.map(\.lastPathComponent))
        guard nombres.contains("Code Cache") || nombres.contains("GPUCache") || nombres.contains("CachedData") else { return [] }
        return hijos.filter { cachesElectron.contains($0.lastPathComponent) && Buscador.esCarpeta($0) }
    }

    static func electron(_ indice: Limpieza.Indice) -> [Resto] {
        var res: [Resto] = []
        for c in Limpieza.contenido(home + "/Library/Application Support") {
            guard case .app(let a, let abierta)? = indice.dueno(c.lastPathComponent) else { continue }
            for u in cachesInternas(c) {
                guard var r = resto(u, .caches, Limpieza.grupoCaches, "Caché interna («\(u.lastPathComponent)»): la app la vuelve a crear") else { continue }
                r.titulo = a.nombreVisible
                r.icono = a.url.path
                r.abierta = abierta
                res.append(r)
            }
        }
        return res
    }

    // MARK: - Desarrollo e IA

    private struct Sitio {
        let ruta: String
        let titulo: String
        let grupo: String
        let motivo: String
        var aviso: String? = nil
    }

    private static let sitios: [Sitio] = [
        // Homebrew y gestores de paquetes
        .init(ruta: "Library/Caches/Homebrew", titulo: "Homebrew", grupo: grupoDesarrollo, motivo: "Descargas de paquetes ya instalados"),
        .init(ruta: ".npm/_cacache", titulo: "npm", grupo: grupoDesarrollo, motivo: "Paquetes descargados; se vuelven a bajar"),
        .init(ruta: ".npm/_npx", titulo: "npx", grupo: grupoDesarrollo, motivo: "Programas que se ejecutaron una vez con npx"),
        .init(ruta: "Library/Caches/Yarn", titulo: "Yarn", grupo: grupoDesarrollo, motivo: "Paquetes descargados; se vuelven a bajar"),
        .init(ruta: "Library/Caches/pnpm", titulo: "pnpm", grupo: grupoDesarrollo, motivo: "Datos de paquetes; se vuelven a bajar"),
        .init(ruta: ".bun/install/cache", titulo: "Bun", grupo: grupoDesarrollo, motivo: "Paquetes descargados; se vuelven a bajar"),
        .init(ruta: "Library/Caches/node-gyp", titulo: "node-gyp", grupo: grupoDesarrollo, motivo: "Archivos para compilar módulos; se vuelven a bajar"),
        .init(ruta: "Library/Caches/pip", titulo: "pip (Python)", grupo: grupoDesarrollo, motivo: "Paquetes descargados; se vuelven a bajar"),
        .init(ruta: ".cache/uv", titulo: "uv (Python)", grupo: grupoDesarrollo, motivo: "Paquetes descargados; se vuelven a bajar"),
        .init(ruta: "Library/Caches/go-build", titulo: "Go", grupo: grupoDesarrollo, motivo: "Compilaciones intermedias"),
        .init(ruta: ".cargo/registry/cache", titulo: "Cargo (Rust)", grupo: grupoDesarrollo, motivo: "Paquetes descargados; se vuelven a bajar"),
        .init(ruta: ".gradle/caches", titulo: "Gradle", grupo: grupoDesarrollo, motivo: "Dependencias y compilaciones; se vuelven a bajar"),
        .init(ruta: "Library/Caches/CocoaPods", titulo: "CocoaPods", grupo: grupoDesarrollo, motivo: "Paquetes descargados; se vuelven a bajar"),
        .init(ruta: "Library/Caches/org.swift.swiftpm", titulo: "Swift Package Manager", grupo: grupoDesarrollo, motivo: "Paquetes descargados; se vuelven a bajar"),
        .init(ruta: "Library/Caches/ms-playwright", titulo: "Playwright", grupo: grupoDesarrollo, motivo: "Navegadores de prueba",
              aviso: "Son varios cientos de MB que habrá que volver a descargar si lo usas"),
        .init(ruta: "Library/Developer/Xcode/DerivedData", titulo: "Xcode: compilaciones", grupo: grupoDesarrollo, motivo: "Xcode las vuelve a crear al compilar"),
        .init(ruta: "Library/Developer/CoreSimulator/Caches", titulo: "Simuladores de Xcode", grupo: grupoDesarrollo, motivo: "Caché de los simuladores"),
        .init(ruta: "Library/Developer/Xcode/iOS DeviceSupport", titulo: "Xcode: datos de tus dispositivos", grupo: grupoDesarrollo, motivo: "Símbolos para depurar en el iPhone",
              aviso: "Xcode los vuelve a copiar al conectar cada dispositivo, y tarda"),
        // IA: solo cachés y registros. Conversaciones, memorias, planes y skills no se tocan nunca.
        .init(ruta: ".claude/debug", titulo: "Claude Code: registros", grupo: grupoIA, motivo: "Registros de depuración. Tus conversaciones no se tocan"),
        .init(ruta: ".claude/cache", titulo: "Claude Code: caché", grupo: grupoIA, motivo: "Se vuelve a crear sola. Tus conversaciones no se tocan"),
        .init(ruta: "Library/Caches/claude-cli-nodejs", titulo: "Claude Code: registros", grupo: grupoIA, motivo: "Registros de las conexiones. Tus conversaciones no se tocan"),
        .init(ruta: ".codex/log", titulo: "Codex: registros", grupo: grupoIA, motivo: "Registros. Tus sesiones no se tocan"),
        .init(ruta: "Library/Application Support/Claude/vm_bundles", titulo: "Claude: entorno de trabajo", grupo: grupoIA, motivo: "Máquina virtual que usa Claude para trabajar con archivos",
              aviso: "Son varios GB que se volverán a descargar si lo usas, y puede guardar trabajo a medias"),
        .init(ruta: ".ollama/models", titulo: "Ollama: modelos", grupo: grupoIA, motivo: "Modelos descargados", aviso: "Tendrás que volver a descargar los que uses"),
        .init(ruta: ".lmstudio/models", titulo: "LM Studio: modelos", grupo: grupoIA, motivo: "Modelos descargados", aviso: "Tendrás que volver a descargar los que uses"),
        .init(ruta: ".cache/huggingface", titulo: "Hugging Face: modelos", grupo: grupoIA, motivo: "Modelos descargados", aviso: "Tendrás que volver a descargar los que uses"),
        .init(ruta: ".cache/whisper", titulo: "Whisper: modelos", grupo: grupoIA, motivo: "Modelos de transcripción descargados", aviso: "Tendrás que volver a descargar los que uses"),
    ]

    static func herramientas() -> [Resto] {
        sitios.compactMap { s in
            guard var r = resto(URL(fileURLWithPath: home + "/" + s.ruta), .caches, s.grupo, s.motivo) else { return nil }
            r.titulo = s.titulo
            r.aviso = s.aviso
            if s.aviso != nil { r.etiqueta = "Revisar" }
            return r
        }
    }

    /// Versiones antiguas que Claude Code deja al actualizarse. Se conservan la que está en uso y la más nueva.
    static func versionesClaude(_ base: String = home) -> [Resto] {
        var res: [Resto] = []
        let enUso = URL(fileURLWithPath: base + "/.local/bin/claude").resolvingSymlinksInPath().path
        for carpeta in [base + "/.local/share/claude/versions", base + "/Library/Application Support/Claude/claude-code"] {
            let versiones = Limpieza.contenido(carpeta)
                .filter { $0.lastPathComponent.range(of: #"^\d+\.\d+\.\d+"#, options: .regularExpression) != nil }
                .sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending }
            for u in versiones.dropFirst() where enUso != u.path && !enUso.hasPrefix(u.path + "/") {
                guard var r = resto(u, .caches, grupoIA, "Versión antigua: ya tienes la \(versiones[0].lastPathComponent)") else { continue }
                r.titulo = "Claude Code \(u.lastPathComponent)"
                res.append(r)
            }
        }
        return res
    }

    // MARK: - Descargas a medias

    static let extensionesMedias: Set<String> = ["crdownload", "download", "part", "partial", "opdownload"]

    static func descargasAMedias(_ carpeta: String = home + "/Downloads", ahora: Date = Date()) -> [Resto] {
        Limpieza.contenido(carpeta).compactMap { u in
            guard extensionesMedias.contains(u.pathExtension.lowercased()), !Ajustes.shared.estaExcluido(u.path) else { return nil }
            var r = Resto(url: u, categoria: .instaladores, confianza: .seguro, motivo: "Descarga que no llegó a terminar")
            r.tamano = Buscador.tamano(u)
            r.dueno = grupoMedias
            let f = (try? fm.attributesOfItem(atPath: u.path)[.modificationDate]) as? Date ?? ahora
            r.detalle = Formato.ruta(u.deletingLastPathComponent()) + " · " + Formato.relativa.localizedString(for: f, relativeTo: ahora)
            if ahora.timeIntervalSince(f) < 3 * 86400 {
                r.aviso = "Es reciente: comprueba que no se esté descargando"
                r.etiqueta = "Revisar"
            }
            return r
        }
    }

    // MARK: - Común

    private static func resto(_ u: URL, _ cat: Categoria, _ grupo: String, _ motivo: String) -> Resto? {
        guard fm.fileExists(atPath: u.path), !Ajustes.shared.estaExcluido(u.path) else { return nil }
        let t = Buscador.tamano(u)
        guard t >= Limpieza.minimo else { return nil }
        var r = Resto(url: u, categoria: cat, confianza: .seguro, motivo: motivo)
        r.tamano = t
        r.dueno = grupo
        r.detalle = Formato.ruta(u)
        return r
    }
}

// MARK: - Menciones a apps borradas en la configuración

/// Líneas de la configuración de la terminal o de los servidores MCP que apuntan a una app que ya no existe.
/// Solo se avisa: esos archivos no se tocan, y su contenido no se enseña porque puede llevar contraseñas.
enum Menciones {
    static let home = FileManager.default.homeDirectoryForCurrentUser.path
    static let archivos = [".zshrc", ".zprofile", ".zshenv", ".zlogin", ".bash_profile", ".bashrc", ".profile", ".config/fish/config.fish",
                           ".claude.json", ".claude/settings.json", ".cursor/mcp.json", ".codex/config.toml",
                           "Library/Application Support/Claude/claude_desktop_config.json"]

    /// Rutas de apps («/Applications/Nombre.app») que aparecen en una línea.
    static func apps(en linea: String, home: String = Menciones.home) -> [String] {
        let l = linea.replacingOccurrences(of: "\\ ", with: " ").replacingOccurrences(of: "\\/", with: "/")
        guard let re = try? NSRegularExpression(pattern: #"(\$HOME|\$\{HOME\}|~|/Users/[^/\s"']+)?/Applications/[^:"'=;]*?\.app(?=[/"':;\s]|$)"#) else { return [] }
        return re.matches(in: l, range: NSRange(l.startIndex..., in: l)).compactMap { Range($0.range, in: l) }.map { r in
            var p = String(l[r])
            for v in ["$HOME", "${HOME}", "~"] where p.hasPrefix(v) { p = home + p.dropFirst(v.count) }
            return p
        }
    }

    static func huerfanas() -> [Resto] {
        var res: [Resto] = []
        for a in archivos {
            let u = URL(fileURLWithPath: home + "/" + a)
            guard !Ajustes.shared.estaExcluido(u.path), let t = try? String(contentsOf: u, encoding: .utf8), t.utf8.count < 5_000_000 else { continue }
            let comentarios = !a.hasSuffix(".json")
            var lineas: [String: [Int]] = [:]
            for (i, l) in t.components(separatedBy: "\n").enumerated() where l.contains("/Applications/") || l.contains("\\/Applications") {
                if comentarios && l.trimmingCharacters(in: .whitespaces).hasPrefix("#") { continue }
                for app in Set(apps(en: l)) where !FileManager.default.fileExists(atPath: app) { lineas[app, default: []].append(i + 1) }
            }
            for (app, n) in lineas.sorted(by: { $0.key < $1.key }) {
                let nombre = ((app as NSString).lastPathComponent as NSString).deletingPathExtension
                var r = Resto(url: u, categoria: .comandos, confianza: .probable,
                              motivo: "Apunta a \(Formato.ruta(URL(fileURLWithPath: app))), que ya no existe. Sweeep no cambia este archivo: quita la línea a mano si quieres")
                r.titulo = "\(Formato.ruta(u)) menciona «\(nombre)»"
                r.detalle = (n.count == 1 ? "Línea " : "Líneas ") + n.prefix(6).map(String.init).joined(separator: ", ")
                r.soloInfo = true
                r.enFinder = true
                r.dueno = nombre.lowercased()
                r.clave = u.path + "#" + app
                res.append(r)
            }
        }
        return res
    }
}

// MARK: - Reparaciones

/// Arreglos concretos de macOS. No borran datos: rehacen listas y miniaturas.
enum Reparacion: String, CaseIterable, Identifiable {
    case abrirCon = "«Abrir con» con apps repetidas o borradas"
    case iconos = "Iconos que salen mal o en blanco"
    case vistaRapida = "Vista rápida y miniaturas que no salen"
    case spotlight = "Spotlight no encuentra cosas"
    var id: String { rawValue }

    var icono: String {
        switch self {
        case .abrirCon: return "arrow.triangle.2.circlepath"
        case .iconos: return "app.dashed"
        case .vistaRapida: return "eye"
        case .spotlight: return "magnifyingglass"
        }
    }

    var explicacion: String {
        switch self {
        case .abrirCon: return "Se rehace la lista de «Abrir con». No se borra nada. El Finder se reinicia."
        case .iconos: return "La caché de iconos va a la Papelera y macOS la vuelve a crear. Te pedirá la contraseña, y el Finder y el Dock se reinician."
        case .vistaRapida: return "Se rehacen las miniaturas y los complementos de Vista rápida. El Finder se reinicia."
        case .spotlight: return "Se rehace el índice del disco. Te pedirá la contraseña. Mientras dura (de minutos a un par de horas), Spotlight encontrará menos cosas y el Mac puede ir más lento."
        }
    }

    /// Se llama fuera del hilo principal. Devuelve el texto del resultado y si ha ido bien.
    func hacer() -> (Bool, String) {
        switch self {
        case .abrirCon:
            let ok = AbrirCon.reconstruir()
            return (ok, ok ? "Se ha rehecho la lista de «Abrir con». Si aún ves apps borradas, reinicia el Mac." : "macOS no dejó rehacer la lista de «Abrir con».")
        case .iconos:
            var res = Borrador.Resultado()
            var r = Resto(url: URL(fileURLWithPath: "/Library/Caches/com.apple.iconservices.store"), categoria: .caches, confianza: .seguro, motivo: "")
            r.requiereAdmin = true
            if FileManager.default.fileExists(atPath: r.url.path) { Borrador.comoAdministrador([r], &res) }
            if res.cancelado { return (false, "Cancelaste la contraseña. No se ha cambiado nada.") }
            if let f = res.fallos.first { return (false, "macOS no dejó mover la caché de iconos (\(f.1)).") }
            Buscador.ejecutar("/usr/bin/killall", ["iconservicesagent"])
            Buscador.ejecutar("/usr/bin/killall", ["Dock"])
            Buscador.ejecutar("/usr/bin/killall", ["Finder"])
            return (true, "macOS está volviendo a crear los iconos. Si alguno sigue mal, reinicia el Mac.")
        case .vistaRapida:
            let a = Buscador.ejecutar("/usr/bin/qlmanage", ["-r"]).0
            let b = Buscador.ejecutar("/usr/bin/qlmanage", ["-r", "cache"]).0
            guard a == 0 && b == 0 else { return (false, "macOS no dejó rehacer la Vista rápida.") }
            Buscador.ejecutar("/usr/bin/killall", ["Finder"])
            return (true, "Se han rehecho la Vista rápida y las miniaturas.")
        case .spotlight:
            let (salida, codigo) = Admin.ejecutar("/usr/bin/mdutil -E / 2>&1", motivo: "Sweeep necesita tu contraseña para rehacer el índice de Spotlight.")
            if codigo == -128 { return (false, "Cancelaste la contraseña. No se ha cambiado nada.") }
            let t = (salida ?? "").lowercased()
            guard codigo == nil, !t.contains("error"), !t.contains("disabled") else { return (false, "macOS no dejó rehacer el índice. Comprueba que Spotlight esté activado en Ajustes del Sistema.") }
            return (true, "Spotlight está rehaciendo su índice. Puedes seguir usando el Mac.")
        }
    }
}
