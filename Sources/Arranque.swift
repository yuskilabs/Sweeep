import Foundation
import AppKit

/// Algo que se abre o se queda funcionando al encender el Mac o al iniciar sesión.
struct ElementoArranque: Identifiable, Hashable {
    enum Tipo: Int, Comparable {
        case itemInicio, agenteUsuario, agenteSistema, servicio
        static func < (a: Tipo, b: Tipo) -> Bool { a.rawValue < b.rawValue }

        var titulo: String {
            switch self {
            case .itemInicio: return "Se abren al iniciar sesión"
            case .agenteUsuario: return "Agentes de tu usuario"
            case .agenteSistema: return "Agentes para todos los usuarios"
            case .servicio: return "Servicios del sistema (daemons)"
            }
        }
        var icono: String {
            switch self {
            case .itemInicio: return "person.crop.circle.badge.checkmark"
            case .agenteUsuario: return "person.circle"
            case .agenteSistema: return "person.2.circle"
            case .servicio: return "gearshape.2"
            }
        }
        /// Necesita contraseña para cambiarlo o borrarlo.
        var admin: Bool { self == .agenteSistema || self == .servicio }
    }

    let tipo: Tipo
    let etiqueta: String          // Label del plist o nombre del ítem de inicio
    let url: URL                  // plist (agentes y servicios) o la app (ítems de inicio)
    var programa: String?
    var rutaItem: String?         // ítems de inicio: la ruta tal como la da macOS (puede venir vacía)
    var activo: Bool
    var enMarcha = false
    var programaExiste = true
    var app: AppInfo?             // app a la que pertenece, si se sabe
    var seguro = false            // true: el programa está dentro de la app o coincide su identificador
    var desactivadoEnAjustes = false   // no lo ha desactivado Sweeep pero macOS no lo carga (Ajustes › Ítems de inicio)
    var sinPrograma = false       // el plist no indica qué arrancar: no hace nada
    var nombrePrograma: String?   // nombre del .app o .bundle que lo ejecuta (si no es de una app concreta)
    var iconoPrograma: String?    // ruta de ese .app o .bundle
    var fabricante: [String] = [] // apps instaladas del mismo fabricante (cuando no es de una sola)

    var id: String { "\(tipo.rawValue):\(url.path):\(etiqueta)" }
    var nombre: String { app?.nombreVisible ?? nombrePrograma ?? etiqueta }
}

enum Arranque {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static var sinPermisoItems = false     // la última vez, macOS no dejó leer los ítems de inicio
    static let claveDesactivados = "itemsInicioDesactivados"
    static let mensajeAjustes = "macOS lo tiene desactivado en Ajustes › General › Ítems de inicio › Actividad en segundo plano. Actívalo allí (te abro el panel)"

    /// Se llama fuera del hilo principal.
    static func listar(apps: [AppInfo]) -> [ElementoArranque] {
        let uid = getuid()
        let desUsuario = desactivados(Buscador.ejecutar("/bin/launchctl", ["print-disabled", "gui/\(uid)"]).1)
        let desSistema = desactivados(Buscador.ejecutar("/bin/launchctl", ["print-disabled", "system"]).1)
        let lista = Buscador.ejecutar("/bin/launchctl", ["list"]).1
        let enMarcha = cargados(lista, soloConProceso: true)
        let cargadosUsuario = cargados(lista, soloConProceso: false)

        var res: [ElementoArranque] = []
        let carpetas: [(URL, ElementoArranque.Tipo)] = [
            (home.appendingPathComponent("Library/LaunchAgents"), .agenteUsuario),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), .agenteSistema),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), .servicio),
        ]
        for (carpeta, tipo) in carpetas {
            guard let items = try? fm.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil) else { continue }
            for u in items where u.pathExtension.lowercased() == "plist" {
                let d = NSDictionary(contentsOf: u) as? [String: Any] ?? [:]
                let etiqueta = (d["Label"] as? String) ?? u.deletingPathExtension().lastPathComponent
                if etiqueta.lowercased().hasPrefix("com.apple.") { continue }
                let programa = (d["Program"] as? String) ?? (d["ProgramArguments"] as? [String])?.first
                let anulado = tipo == .servicio ? desSistema[etiqueta] : desUsuario[etiqueta]
                let desactivadoPlist = (d["Disabled"] as? Bool) ?? false
                let desactivado = anulado ?? desactivadoPlist
                // macOS puede no cargarlo aunque no esté desactivado con launchctl: es el interruptor de
                // Ajustes › General › Ítems de inicio › Actividad en segundo plano.
                let cargado = tipo == .servicio
                    ? Buscador.ejecutar("/bin/launchctl", ["print", "system/\(etiqueta)"]).0 == 0
                    : cargadosUsuario.contains(etiqueta)
                var e = ElementoArranque(tipo: tipo, etiqueta: etiqueta, url: u, programa: programa,
                                         activo: !desactivado && cargado)
                e.sinPrograma = programa == nil && d["BundleProgram"] == nil && !cargado
                e.desactivadoEnAjustes = !desactivado && !cargado && !e.sinPrograma
                e.enMarcha = tipo != .servicio && enMarcha.contains(etiqueta)
                if let p = programa, p.hasPrefix("/") { e.programaExiste = fm.fileExists(atPath: p) || Buscador.discoAusente(p) != nil }
                let d2 = dueno(etiqueta: etiqueta, programa: programa, apps: apps)
                e.app = d2.0
                e.seguro = d2.1
                e.fabricante = d2.2
                if let p = programa, let paquete = paquete(p) {
                    e.nombrePrograma = URL(fileURLWithPath: paquete).deletingPathExtension().lastPathComponent
                    e.iconoPrograma = fm.fileExists(atPath: paquete) ? paquete : nil
                }
                res.append(e)
            }
        }

        // Ítems de inicio (Ajustes › General › Ítems de inicio), y los que Sweeep desactivó.
        let leidos = ItemsInicio.listar()
        sinPermisoItems = leidos == nil
        let activos = leidos ?? []
        let rutasActivas = Set(activos.map(\.ruta))
        for (nombre, ruta) in activos {
            var e = ElementoArranque(tipo: .itemInicio, etiqueta: nombre, url: URL(fileURLWithPath: ruta), activo: true)
            e.rutaItem = ruta
            e.programaExiste = ruta.isEmpty || fm.fileExists(atPath: ruta) || Buscador.discoAusente(ruta) != nil
            e.app = apps.first { $0.url.path == ruta }
            e.seguro = e.app != nil
            res.append(e)
        }
        for par in guardados() where !rutasActivas.contains(par[1]) {
            var e = ElementoArranque(tipo: .itemInicio, etiqueta: par[0], url: URL(fileURLWithPath: par[1]), activo: false)
            e.programaExiste = fm.fileExists(atPath: par[1]) || Buscador.discoAusente(par[1]) != nil
            e.app = apps.first { $0.url.path == par[1] }
            res.append(e)
        }
        return res
    }

    /// Salida de `launchctl print-disabled`: "etiqueta" => disabled/enabled (o true/false en versiones antiguas).
    static func desactivados(_ salida: String) -> [String: Bool] {
        var r: [String: Bool] = [:]
        for l in salida.split(separator: "\n") {
            let partes = l.components(separatedBy: "=>")
            guard partes.count == 2 else { continue }
            let k = partes[0].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let v = partes[1].trimmingCharacters(in: .whitespaces).lowercased()
            if v.hasPrefix("disabled") || v.hasPrefix("true") { r[k] = true }
            else if v.hasPrefix("enabled") || v.hasPrefix("false") { r[k] = false }
        }
        return r
    }

    /// Salida de `launchctl list`: PID  estado  etiqueta. Con soloConProceso, solo los que están funcionando.
    static func cargados(_ salida: String, soloConProceso: Bool) -> Set<String> {
        var r = Set<String>()
        for l in salida.split(separator: "\n").dropFirst() {
            let c = l.split(separator: "\t").map(String.init)
            if c.count == 3, !soloConProceso || c[0] != "-" { r.insert(c[2]) }
        }
        return r
    }

    /// El .app o .bundle más exterior que contiene el programa (p. ej. GoogleUpdater.app).
    static func paquete(_ programa: String) -> String? {
        let comps = programa.split(separator: "/", omittingEmptySubsequences: false)
        for i in comps.indices {
            let c = comps[i].lowercased()
            if c.hasSuffix(".app") || c.hasSuffix(".bundle") { return comps[...i].joined(separator: "/") }
        }
        return nil
    }

    /// App a la que pertenece. Si solo coincide el fabricante (p. ej. el actualizador de Google), no se
    /// atribuye a ninguna app: se devuelven las apps de ese fabricante.
    static func dueno(etiqueta: String, programa: String?, apps: [AppInfo]) -> (AppInfo?, Bool, [String]) {
        if let p = programa, let a = apps.first(where: { p.hasPrefix($0.url.path + "/") }) { return (a, true, []) }
        let l = etiqueta.lowercased()
        if let a = apps.first(where: { $0.etiquetasArranque.contains(etiqueta) }) { return (a, true, []) }
        // «com.fabricante.app.agente», pero no «com.fabricante.appcenter». Si encajan varias, la más concreta.
        let suyas = apps.filter { a in
            let id = a.bundleID.lowercased()
            guard !id.isEmpty, l.hasPrefix(id) else { return false }
            return l.dropFirst(id.count).first.map { !$0.isLetter && !$0.isNumber } ?? true
        }
        if let a = suyas.max(by: { $0.bundleID.count < $1.bundleID.count }) { return (a, true, []) }
        let pre = Coincidencia.prefijoFabricante(l)
        if !pre.isEmpty {
            let delFabricante = apps.filter { $0.bundleID.lowercased().hasPrefix(pre) }.map(\.nombreVisible)
            return (nil, false, Array(Set(delFabricante)).sorted())
        }
        return (nil, false, [])
    }

    // MARK: - Activar y desactivar

    /// Devuelve nil si ha ido bien, o el motivo del fallo. Se llama fuera del hilo principal.
    static func cambiar(_ e: ElementoArranque, activar: Bool) -> String? {
        let uid = getuid()
        let ruta = e.url.path
        switch e.tipo {
        case .itemInicio:
            if activar {
                guard fm.fileExists(atPath: ruta) else { return "La app ya no está en \(Formato.ruta(e.url))" }
                let p = ruta.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
                let s = "tell application \"System Events\" to make login item at end with properties {path:\"\(p)\", hidden:false}"
                guard Buscador.ejecutar("/usr/bin/osascript", ["-e", s]).0 == 0 else {
                    return "macOS no dejó añadirlo (revisa el permiso de Automatización para Eventos del Sistema)"
                }
                olvidar(ruta)
            } else {
                guard ItemsInicio.borrar(e.etiqueta, ruta: e.rutaItem ?? ruta) else {
                    return "macOS no dejó quitarlo (revisa el permiso de Automatización para Eventos del Sistema)"
                }
                recordar(e.etiqueta, ruta)
            }
        case .agenteUsuario, .agenteSistema:
            let dominio = "gui/\(uid)"
            if activar {
                let c = Buscador.ejecutar("/bin/launchctl", ["enable", "\(dominio)/\(e.etiqueta)"]).0
                if c != 0 { return "launchctl no dejó activarlo" }
                Buscador.ejecutar("/bin/launchctl", ["bootstrap", dominio, ruta])   // si ya estaba cargado, da igual
                if Buscador.ejecutar("/bin/launchctl", ["print", "\(dominio)/\(e.etiqueta)"]).0 != 0 {
                    return Arranque.mensajeAjustes
                }
            } else {
                let c = Buscador.ejecutar("/bin/launchctl", ["disable", "\(dominio)/\(e.etiqueta)"]).0
                if c != 0 { return "launchctl no dejó desactivarlo" }
                Buscador.ejecutar("/bin/launchctl", ["bootout", "\(dominio)/\(e.etiqueta)"])
            }
        case .servicio:
            let q = Admin.q
            let s = activar
                ? "/bin/launchctl enable \(q("system/" + e.etiqueta)) && { /bin/launchctl bootstrap system \(q(ruta)) >/dev/null 2>&1; echo OK; }"
                : "/bin/launchctl disable \(q("system/" + e.etiqueta)) && { /bin/launchctl bootout \(q("system/" + e.etiqueta)) >/dev/null 2>&1; echo OK; }"
            let (salida, error) = Admin.ejecutar(s, motivo: "Sweeep necesita tu contraseña para \(activar ? "activar" : "desactivar") un servicio del sistema.")
            if error == -128 { return "Has cancelado la contraseña" }
            if salida?.contains("OK") != true { return "launchctl no dejó cambiarlo" }
        }
        Log.write("arranque: \(activar ? "activado" : "desactivado") \(e.etiqueta)")
        return nil
    }

    // MARK: - Ítems de inicio desactivados por Sweeep (para poder volver a activarlos)

    static func guardados() -> [[String]] {
        (UserDefaults.standard.array(forKey: claveDesactivados) as? [[String]]) ?? []
    }

    static func recordar(_ nombre: String, _ ruta: String) {
        var g = guardados().filter { $0.count == 2 && $0[1] != ruta }
        g.append([nombre, ruta])
        UserDefaults.standard.set(g, forKey: claveDesactivados)
    }

    static func olvidar(_ ruta: String) {
        UserDefaults.standard.set(guardados().filter { $0.count == 2 && $0[1] != ruta }, forKey: claveDesactivados)
    }

    /// Lo que se manda a la Papelera al borrar un agente o servicio.
    static func resto(_ e: ElementoArranque) -> Resto {
        var r = Resto(url: e.url, categoria: .arranque, confianza: .seguro, motivo: "Arranque")
        r.servicio = ServicioArranque(sistema: e.tipo == .servicio)
        r.requiereAdmin = e.tipo.admin
        r.titulo = e.etiqueta
        r.tamano = Int64((try? e.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        return r
    }
}

// MARK: - Perfiles de configuración

/// Perfiles instalados (VPN, antivirus, MDM de empresa…). Solo se enseñan: se quitan en Ajustes.
struct PerfilConfiguracion: Identifiable, Hashable {
    let nombre: String
    let identificador: String
    let organizacion: String
    let deSistema: Bool
    var id: String { (deSistema ? "s:" : "u:") + identificador }
}

enum Perfiles {
    static let ajustesURL = "x-apple.systempreferences:com.apple.Profiles-Settings.extension"
    private static var cache: [PerfilConfiguracion]?
    private static let lock = NSLock()

    /// Se llama fuera del hilo principal. Con la Librería de root activada, también los del sistema.
    static func listar(recargar: Bool = false) -> [PerfilConfiguracion] {
        lock.lock(); defer { lock.unlock() }
        if let c = cache, !recargar { return c }
        var res: [String: PerfilConfiguracion] = [:]
        let (_, xml) = Buscador.ejecutar("/usr/bin/profiles", ["show", "-type", "configuration", "-output", "stdout-xml"])
        for p in leer(xml) { res[p.id] = p }
        if Ajustes.shared.buscarEnRoot {
            let (salida, _) = Admin.ejecutar("/usr/bin/profiles show -type configuration -output stdout-xml",
                                             motivo: "Sweeep necesita tu contraseña para ver los perfiles de configuración.")
            for p in leer(salida ?? "") { res[p.id] = p }
        }
        let lista = res.values.filter { !$0.identificador.lowercased().hasPrefix("com.apple.") }
            .sorted { $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending }
        cache = lista
        return lista
    }

    static func leer(_ xml: String) -> [PerfilConfiguracion] {
        guard let i = xml.range(of: "<?xml"), let datos = String(xml[i.lowerBound...]).data(using: .utf8),
              let raiz = try? PropertyListSerialization.propertyList(from: datos, format: nil) else { return [] }
        var res: [PerfilConfiguracion] = []
        func recorrer(_ x: Any, sistema: Bool) {
            if let d = x as? [String: Any] {
                if let id = d["ProfileIdentifier"] as? String {
                    res.append(PerfilConfiguracion(nombre: (d["ProfileDisplayName"] as? String) ?? id, identificador: id,
                                                   organizacion: (d["ProfileOrganization"] as? String) ?? "", deSistema: sistema))
                    return
                }
                for (k, v) in d { recorrer(v, sistema: sistema || k == "_computerlevel") }
            } else if let a = x as? [Any] {
                a.forEach { recorrer($0, sistema: sistema) }
            }
        }
        recorrer(raiz, sistema: false)
        return res
    }
}
