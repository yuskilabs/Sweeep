import Foundation
import AppKit

/// Limpieza general: cachés y registros de todas las apps, e instaladores olvidados.
/// Los sitios de desarrollo, IA y descargas a medias están en LimpiezaExtra.
/// No toca ajustes ni datos: todo lo que propone se puede volver a generar o descargar.
enum Limpieza {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser.path
    static let minimo: Int64 = 512 * 1024          // por debajo de esto no merece la pena enseñarlo

    static let grupoInstaladores = "Instaladores"
    static let grupoCaches = "Cachés"
    static let grupoRegistros = "Registros"
    static let grupoInformes = "Informes de fallos"
    static let grupoCopias = "Copias del iPhone y el iPad"
    static let grupos = [grupoInstaladores, LimpiezaExtra.grupoMedias, grupoCopias, LimpiezaExtra.grupoIA, LimpiezaExtra.grupoDesarrollo,
                         grupoCaches, grupoRegistros, grupoInformes]

    static func iconoGrupo(_ g: String) -> String {
        switch g {
        case grupoInstaladores: return "arrow.down.circle"
        case grupoCaches: return "clock.arrow.circlepath"
        case grupoRegistros: return "doc.text"
        case grupoCopias: return "iphone"
        case LimpiezaExtra.grupoMedias: return "arrow.down.circle.dotted"
        case LimpiezaExtra.grupoIA: return "brain"
        case LimpiezaExtra.grupoDesarrollo: return "hammer"
        default: return Extensiones.iconoGrupo(g) ?? "exclamationmark.triangle"
        }
    }

    /// Librerías que muchas apps llevan dentro: no son de ninguna app concreta.
    static let librerias = ["cctclearcutlogger", "sentry", "sentrycrash", "crashlytics", "com.crashlytics", "io.sentry",
                            "com.plausiblelabs", "io.branch", "io.fabric", "firebase", "com.firebase", "com.google.firebase"]

    /// A quién pertenece una carpeta de caché o de registros.
    enum Dueno {
        case app(AppInfo, abierta: Bool)
        case fabricante(String, [AppInfo])     // carpeta de un fabricante que comparten varias apps (p. ej. «Google»)
    }

    struct Indice {
        var porID: [String: AppInfo] = [:]       // bundle ID (minúsculas) → app
        var porNombre: [String: AppInfo] = [:]   // nombre normalizado → app
        var porFabricante: [String: [AppInfo]] = [:]   // «google» → [Chrome, Gemini…]
        var abiertas: Set<String> = []

        init(_ apps: [AppInfo]) {
            for a in apps where !a.bundleID.isEmpty {
                porID[a.bundleID.lowercased()] = a
                for i in a.idsInternos { porID[i.lowercased()] = a }
                porNombre[Limpieza.normalizar(a.nombreVisible)] = a
                porNombre[Limpieza.normalizar(a.nombre)] = a
                var fabs = Set<String>()
                let partes = a.bundleID.lowercased().split(separator: ".")
                if partes.count >= 3 { fabs.insert(String(partes[1])) }
                if let primera = a.nombreVisible.split(separator: " ").first, a.nombreVisible.contains(" ") {
                    fabs.insert(Limpieza.normalizar(String(primera)))
                }
                for f in fabs where f.count >= 3 { porFabricante[f, default: []].append(a) }
            }
            abiertas = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
        }

        func abierta(_ a: AppInfo) -> Bool {
            ([a.bundleID] + a.idsInternos).contains { abiertas.contains($0.lowercased()) }
        }

        func dueno(_ nombre: String) -> Dueno? {
            let l = nombre.lowercased()
            let propio = (Bundle.main.bundleIdentifier ?? "com.yuskilabs.sweeep").lowercased()
            if l.hasPrefix("com.apple.") || l.hasPrefix(propio) || l == "sweeep" { return nil }
            if Limpieza.librerias.contains(where: { l == $0 || l.hasPrefix($0 + ".") }) { return nil }
            if let a = porID[l] { return .app(a, abierta: abierta(a)) }
            if let par = porID.first(where: { l.hasPrefix($0.key + ".") }) { return .app(par.value, abierta: abierta(par.value)) }
            if let a = porNombre[Limpieza.normalizar(nombre)] { return .app(a, abierta: abierta(a)) }
            // Carpeta o identificador de un fabricante con apps instaladas
            let partes = l.split(separator: ".")
            let fab = partes.count >= 2 ? String(partes[1]) : Limpieza.normalizar(nombre)
            if let apps = porFabricante[fab], !apps.isEmpty {
                let nombreFab = partes.count >= 2 ? fab.capitalized : nombre
                return .fabricante(nombreFab, apps)
            }
            return nil      // de macOS o de una app que ya no está (eso lo ve la pestaña Huérfanos)
        }
    }

    /// Se llama fuera del hilo principal.
    static func buscar(instaladas: [AppInfo]) -> [Resto] {
        let indice = Indice(instaladas)
        var res: [Resto] = []

        func anadir(_ u: URL, _ cat: Categoria, id: String, grupo: String, motivo: String) {
            if Ajustes.shared.estaExcluido(u.path) { return }
            guard let d = indice.dueno(id) else { return }
            let t = Buscador.tamano(u)
            guard t >= minimo else { return }
            var r = Resto(url: u, categoria: cat, confianza: .seguro, motivo: motivo)
            r.tamano = t
            r.dueno = grupo
            r.detalle = Formato.ruta(u)
            switch d {
            case .app(let a, let abierta):
                r.titulo = a.nombreVisible
                r.icono = a.url.path
                r.abierta = abierta
            case .fabricante(let f, let apps):
                let nombres = apps.map(\.nombreVisible).sorted()
                r.titulo = "\(f) (\(nombres.prefix(3).joined(separator: ", "))\(nombres.count > 3 ? "…" : ""))"
                r.icono = apps.first?.url.path
                r.compartido = true
                r.motivo = motivo + " · la comparten varias apps del mismo fabricante"
            }
            res.append(r)
        }

        // Lo que tiene nombre propio (Homebrew, npm, Claude…) va en su grupo y no se repite en Cachés.
        res += LimpiezaExtra.herramientas() + LimpiezaExtra.versionesClaude() + LimpiezaExtra.electron(indice)
        let vistos = Set(res.map(\.id))
        for u in contenido(home + "/Library/Caches") where !vistos.contains(u.path) {
            anadir(u, .caches, id: u.lastPathComponent, grupo: grupoCaches, motivo: "Caché: la app la vuelve a crear cuando la necesita")
        }
        for c in contenido(home + "/Library/Containers") {
            let cache = c.appendingPathComponent("Data/Library/Caches")
            guard fm.fileExists(atPath: cache.path) else { continue }
            anadir(cache, .caches, id: c.lastPathComponent, grupo: grupoCaches, motivo: "Caché de la app (en su contenedor)")
        }
        for u in contenido(home + "/Library/Logs") {
            let n = u.lastPathComponent
            if n == "DiagnosticReports" || n == "Sweeep.log" { continue }
            anadir(u, .registros, id: n.replacingOccurrences(of: ".log", with: ""), grupo: grupoRegistros, motivo: "Registro de la app")
        }
        // Informes de fallos de apps instaladas (los de macOS se dejan)
        for u in contenido(home + "/Library/Logs/DiagnosticReports") {
            let n = u.lastPathComponent
            guard !n.hasPrefix("."), !Ajustes.shared.estaExcluido(u.path) else { continue }
            // «Spotify-2026-12-01-101010.ips» → «Spotify»
            let proceso = String(n.split(separator: "-").first ?? Substring(n)).replacingOccurrences(of: "_", with: " ")
            guard let a = indice.porNombre[Limpieza.normalizar(proceso)] else { continue }
            var r = Resto(url: u, categoria: .registros, confianza: .seguro, motivo: "Informe de un fallo pasado")
            r.tamano = Buscador.tamano(u)
            r.dueno = grupoInformes
            r.titulo = a.nombreVisible
            r.icono = a.url.path
            r.detalle = Formato.ruta(u)
            res.append(r)
        }

        // Adjuntos que Mail guardó al abrirlos
        let mail = URL(fileURLWithPath: home + "/Library/Containers/com.apple.mail/Data/Library/Mail Downloads")
        if fm.fileExists(atPath: mail.path), !Ajustes.shared.estaExcluido(mail.path) {
            let t = Buscador.tamano(mail)
            if t >= minimo {
                var r = Resto(url: mail, categoria: .caches, confianza: .seguro,
                              motivo: "Adjuntos que abriste desde Mail. Si cambiaste alguno, los cambios solo están aquí")
                r.sinMarcar = true
                r.titulo = "Mail: adjuntos ya abiertos"
                r.detalle = Formato.ruta(mail)
                r.tamano = t
                r.dueno = grupoCaches
                r.icono = "/System/Applications/Mail.app"
                r.abierta = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.mail").isEmpty
                res.append(r)
            }
        }
        res += CopiasIOS.restos()
        res += instaladores(instaladas) + LimpiezaExtra.descargasAMedias()
        let excluidos = Ajustes.shared.exclusionesVigentes
        for i in res.indices { res[i].proteger(excluidos: excluidos) }
        return res
    }

    // MARK: - Instaladores olvidados

    static let icloud = home + "/Library/Mobile Documents/com~apple~CloudDocs"
    /// Dónde se quedan los instaladores. Solo el primer nivel de cada carpeta.
    static var carpetasInstaladores: [String] {
        var c = [home + "/Downloads", home + "/Desktop", icloud, icloud + "/Downloads", icloud + "/Desktop"]
        // Con «Escritorio y Documentos en iCloud», el Escritorio es el mismo por las dos rutas.
        var vistas = Set<String>()
        c.removeAll { !vistas.insert(URL(fileURLWithPath: $0).resolvingSymlinksInPath().path).inserted }
        return c
    }

    static let extensionesInstalador: Set<String> = ["dmg", "pkg", "mpkg"]
    static let extensionesComprimidas: Set<String> = ["zip", "xip", "tar", "gz", "tgz", "bz2", "7z", "rar"]

    /// Solo letras y números, en minúsculas: «CleanShot X» → «cleanshotx».
    static func normalizar(_ s: String) -> String {
        String(s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    /// Lo que queda del nombre del archivo detrás del de la app, o nil si el nombre de la app no acaba en palabra
    /// completa: «Diapositivas» no es de «Dia», pero «ZoomInstaller» sí es de «Zoom».
    static func resto(_ archivo: String, tras app: String) -> String? {
        var falta = Substring(app)
        var i = archivo.startIndex
        var anterior: Character = " "
        while i < archivo.endIndex, !falta.isEmpty {
            let c = normalizar(String(archivo[i]))
            if !c.isEmpty {
                guard falta.hasPrefix(c) else { return nil }
                falta = falta.dropFirst(c.count)
                anterior = archivo[i]
            }
            i = archivo.index(after: i)
        }
        guard falta.isEmpty else { return nil }
        if i < archivo.endIndex, archivo[i].isLetter, !(archivo[i].isUppercase && !anterior.isUppercase) { return nil }
        return String(archivo[i...])
    }

    /// Detrás del nombre solo hay versión, procesador o palabras de instalador. Con un nombre corto, que puede
    /// ser una palabra cualquiera, hace falta además alguna de esas pistas («Dia 3.zip» no basta).
    static func pareceInstalador(_ resto: String, corto: Bool) -> Bool {
        let palabras: Set<String> = ["mac", "macos", "osx", "darwin", "arm", "arm64", "aarch64", "x64", "x86", "amd64", "intel", "apple",
                                     "silicon", "universal", "installer", "install", "setup", "latest", "stable", "release", "beta", "app"]
        let sinVersion = resto.replacingOccurrences(of: #"(?i)(^|[^a-z0-9])v?\d+([._]\d+)*[a-z]?\d*(?![a-z0-9])"#, with: " ", options: .regularExpression)
        // «ZoomInstallerFull» → «Installer Full»
        let separado = sinVersion.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression).lowercased()
        let l = separado.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard l.allSatisfy({ palabras.contains($0) || $0.allSatisfy(\.isNumber) }) else { return false }
        return !corto || l.contains(where: palabras.contains) || resto.range(of: #"\d\.\d"#, options: .regularExpression) != nil
    }

    static func instaladores(_ instaladas: [AppInfo]) -> [Resto] {
        let apps = instaladas.map { (normalizar($0.nombreVisible), $0.nombreVisible, $0) }
            .filter { $0.0.count >= 3 }
            .sorted { $0.0.count > $1.0.count }   // el nombre más largo primero (evita «Code» antes que «Xcode»)
        var res: [Resto] = []
        for u in carpetasInstaladores.flatMap(contenido) {
            let ext = u.pathExtension.lowercased()
            let instalador = extensionesInstalador.contains(ext)
            guard instalador || extensionesComprimidas.contains(ext) else { continue }
            if Ajustes.shared.estaExcluido(u.path) { continue }
            let base = normalizar(u.deletingPathExtension().lastPathComponent)
            let nombre = u.deletingPathExtension().lastPathComponent
            let app = apps.first { base.hasPrefix($0.0) && resto(nombre, tras: $0.0) != nil }
            // «Dia de clase.zip» no tiene pinta de instalador de Dia: se enseña sin marcar.
            let dudoso = !instalador && app.map { !pareceInstalador(resto(nombre, tras: $0.0) ?? "", corto: $0.0.count < 5) } == true
            if app == nil && !instalador { continue }      // un .zip cualquiera no es asunto nuestro
            var r = Resto(url: u, categoria: .instaladores, confianza: app != nil && !dudoso ? .seguro : .dudoso,
                          motivo: app.map { dudoso ? "Empieza como «\($0.1)», pero puede ser un archivo tuyo" : "Instalador de «\($0.1)», que ya está instalada" } ?? "Instalador de una app")
            r.tamano = Buscador.tamano(u)
            r.dueno = grupoInstaladores
            if let f = (try? u.resourceValues(forKeys: [.creationDateKey]))?.creationDate {
                r.detalle = Formato.ruta(u.deletingLastPathComponent()).replacingOccurrences(of: "~/Library/Mobile Documents/com~apple~CloudDocs", with: "iCloud Drive") + " · guardado " + Formato.relativa.localizedString(for: f, relativeTo: Date())
            }
            if let a = app?.2, !dudoso { r.icono = a.url.path }
            else if dudoso {
                r.aviso = "Puede ser un archivo tuyo: revísalo antes de quitarlo"
                r.etiqueta = "Revisar"
            } else {
                r.aviso = "No encuentro la app instalada: revisa si todavía lo necesitas"
                r.etiqueta = "Revisar"
            }
            if u.path.hasPrefix(icloud + "/") || (try? u.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true {
                r.aviso = "Está en iCloud: desaparecerá de todos tus dispositivos"
                r.etiqueta = "iCloud"
            }
            res.append(r)
        }
        return res
    }

    static func contenido(_ ruta: String) -> [URL] {
        (try? fm.contentsOfDirectory(at: URL(fileURLWithPath: ruta), includingPropertiesForKeys: nil, options: [])) ?? []
    }
}
