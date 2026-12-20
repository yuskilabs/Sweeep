import Foundation
import AppKit

/// Limpieza general: cachés y registros de todas las apps, e instaladores olvidados en Descargas.
/// No toca ajustes ni datos: todo lo que propone se puede volver a generar o descargar.
enum Limpieza {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser.path
    static let minimo: Int64 = 512 * 1024          // por debajo de esto no merece la pena enseñarlo

    static let grupoInstaladores = "Instaladores en Descargas"
    static let grupoInformes = "Informes de fallos"

    /// Se llama fuera del hilo principal.
    static func buscar(instaladas: [AppInfo]) -> [Resto] {
        var nombres: [String: String] = [:]           // bundle ID (minúsculas) → nombre visible
        for a in instaladas where !a.bundleID.isEmpty {
            nombres[a.bundleID.lowercased()] = a.nombreVisible
            for i in a.idsInternos { nombres[i.lowercased()] = a.nombreVisible }
        }
        let abiertas = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
        let propio = (Bundle.main.bundleIdentifier ?? "com.yuskilabs.sinrastro").lowercased()

        func dueno(_ id: String) -> (String, Bool) {
            let l = id.lowercased()
            if let n = nombres[l] { return (n, abiertas.contains(l)) }
            if let par = nombres.first(where: { l.hasPrefix($0.key + ".") }) { return (par.value, abiertas.contains(par.key)) }
            return (id, abiertas.contains(l))
        }
        func esDeApple(_ n: String) -> Bool {
            let l = n.lowercased()
            if l.hasPrefix("com.apple.") || l.hasPrefix(propio) { return true }
            // Las carpetas de los servicios del sistema suelen ser una palabra en minúsculas sin puntos (akd, nsurlsessiond…)
            return !n.contains(".") && n == l
        }

        var res: [Resto] = []
        func anadir(_ u: URL, _ cat: Categoria, id: String, motivo: String) {
            let p = u.path
            if Ajustes.shared.estaExcluido(p) { return }
            let t = Buscador.tamano(u)
            guard t >= minimo else { return }
            let (nombre, abierta) = dueno(id)
            var r = Resto(url: u, categoria: cat, confianza: .seguro, motivo: motivo)
            r.tamano = t
            r.dueno = nombre
            if abierta { r.aviso = "La app está abierta: ciérrala antes de borrar su caché" }
            res.append(r)
        }

        // Cachés de la Librería
        for u in contenido(home + "/Library/Caches") {
            let n = u.lastPathComponent
            if esDeApple(n) { continue }
            anadir(u, .caches, id: n, motivo: "Caché: la app la vuelve a crear cuando la necesita")
        }
        // Cachés de las apps con sandbox (dentro de su contenedor)
        for c in contenido(home + "/Library/Containers") {
            let id = c.lastPathComponent
            if esDeApple(id) { continue }
            let cache = c.appendingPathComponent("Data/Library/Caches")
            guard fm.fileExists(atPath: cache.path) else { continue }
            anadir(cache, .caches, id: id, motivo: "Caché de la app (en su contenedor)")
        }
        // Registros
        for u in contenido(home + "/Library/Logs") {
            let n = u.lastPathComponent
            if n == "DiagnosticReports" || n == "SinRastro.log" || esDeApple(n) { continue }
            anadir(u, .registros, id: n.replacingOccurrences(of: ".log", with: ""), motivo: "Registro de la app")
        }
        // Informes de fallos de apps de terceros
        var informes: [Resto] = []
        for u in contenido(home + "/Library/Logs/DiagnosticReports") {
            let n = u.lastPathComponent
            guard !n.hasPrefix("."), !Ajustes.shared.estaExcluido(u.path) else { continue }
            var r = Resto(url: u, categoria: .registros, confianza: .seguro, motivo: "Informe de un fallo pasado")
            r.tamano = Buscador.tamano(u)
            r.dueno = grupoInformes
            informes.append(r)
        }
        if informes.reduce(Int64(0), { $0 + $1.tamano }) >= minimo { res += informes }

        res += instaladores(instaladas)
        return res.sorted { $0.tamano > $1.tamano }
    }

    // MARK: - Instaladores olvidados en Descargas

    static let extensionesInstalador: Set<String> = ["dmg", "pkg", "mpkg"]
    static let extensionesComprimidas: Set<String> = ["zip", "xip", "tar", "gz", "tgz", "bz2", "7z", "rar"]

    /// Solo letras y números, en minúsculas: «CleanShot X» → «cleanshotx».
    static func normalizar(_ s: String) -> String {
        String(s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    static func instaladores(_ instaladas: [AppInfo]) -> [Resto] {
        let apps = instaladas.map { (normalizar($0.nombreVisible), $0.nombreVisible) }
            .filter { $0.0.count >= 3 }
            .sorted { $0.0.count > $1.0.count }   // el nombre más largo primero (evita «Code» antes que «Xcode»)
        var res: [Resto] = []
        for u in contenido(home + "/Downloads") {
            let ext = u.pathExtension.lowercased()
            let instalador = extensionesInstalador.contains(ext)
            guard instalador || extensionesComprimidas.contains(ext) else { continue }
            if Ajustes.shared.estaExcluido(u.path) { continue }
            let base = normalizar(u.deletingPathExtension().lastPathComponent)
            let app = apps.first { base.hasPrefix($0.0) }?.1
            if app == nil && !instalador { continue }      // un .zip cualquiera no es asunto nuestro
            var r = Resto(url: u, categoria: .instaladores, confianza: app != nil ? .seguro : .probable,
                          motivo: app.map { "Instalador de «\($0)», que ya está instalada" } ?? "Instalador de una app")
            r.tamano = Buscador.tamano(u)
            r.dueno = grupoInstaladores
            if let f = (try? u.resourceValues(forKeys: [.creationDateKey]))?.creationDate {
                r.detalle = "~/Downloads · descargado " + Formato.relativa.localizedString(for: f, relativeTo: Date())
            }
            if app == nil { r.aviso = "No encuentro la app instalada: revisa si todavía lo necesitas" }
            res.append(r)
        }
        return res
    }

    static func contenido(_ ruta: String) -> [URL] {
        (try? fm.contentsOfDirectory(at: URL(fileURLWithPath: ruta), includingPropertiesForKeys: nil, options: [])) ?? []
    }
}
