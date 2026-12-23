import Foundation
import AppKit

/// Pestaña Extensiones: complementos sueltos en la Librería (se pueden mandar a la Papelera)
/// y extensiones de navegador (solo se enseñan: se quitan desde el propio navegador).
enum Extensiones {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    static let grupoSalvapantallas = "Salvapantallas"
    static let grupoPaneles = "Paneles de Ajustes"
    static let grupoInternet = "Complementos de internet"
    static let grupoVista = "Vista rápida y Spotlight"
    static let grupoAudio = "Complementos de audio"
    static let grupoOtros = "Otros complementos"
    static let grupoNavegador = "Extensiones de navegador (se quitan en el navegador)"
    static let grupos = [grupoSalvapantallas, grupoPaneles, grupoInternet, grupoVista, grupoAudio, grupoOtros, grupoNavegador]

    static func iconoGrupo(_ g: String) -> String? {
        switch g {
        case grupoSalvapantallas: return "display"
        case grupoPaneles: return "switch.2"
        case grupoInternet: return "globe"
        case grupoVista: return "eye"
        case grupoAudio: return "waveform"
        case grupoOtros: return "puzzlepiece"
        case grupoNavegador: return "safari"
        default: return nil
        }
    }

    /// Carpeta dentro de Library, grupo y tipos de archivo que cuentan como complemento.
    static let carpetas: [(carpeta: String, grupo: String, tipos: Set<String>)] = [
        ("Screen Savers", grupoSalvapantallas, ["saver", "qtz", "slidesaver"]),
        ("PreferencePanes", grupoPaneles, ["prefpane"]),
        ("Internet Plug-Ins", grupoInternet, ["plugin", "webplugin", "bundle"]),
        ("QuickLook", grupoVista, ["qlgenerator"]),
        ("Spotlight", grupoVista, ["mdimporter"]),
        ("Audio/Plug-Ins/Components", grupoAudio, ["component"]),
        ("Audio/Plug-Ins/HAL", grupoAudio, ["driver", "plugin", "bundle"]),
        ("Audio/Plug-Ins/VST", grupoAudio, ["vst"]),
        ("Audio/Plug-Ins/VST3", grupoAudio, ["vst3"]),
        ("Audio/Plug-Ins/CLAP", grupoAudio, ["clap"]),
        ("Audio/Plug-Ins/MAS", grupoAudio, ["mas", "bundle"]),
        ("Services", grupoOtros, ["service", "workflow"]),
        ("Input Methods", grupoOtros, ["app", "bundle", "inputplugin"]),
        ("Widgets", grupoOtros, ["wdgt"]),
        ("ColorPickers", grupoOtros, ["colorpicker"]),
        ("Contextual Menu Items", grupoOtros, ["plugin"]),
        ("Address Book Plug-Ins", grupoOtros, ["bundle"]),
        ("Automator", grupoOtros, ["action", "caction", "definition"]),
        ("Mail/Bundles", grupoOtros, ["mailbundle"]),
    ]

    /// Se llama fuera del hilo principal.
    static func buscar(instaladas: [AppInfo]) -> [Resto] {
        let huellas = instaladas.map(Huella.init)
        var res: [Resto] = []
        for (base, ambito) in [(home + "/Library/", "Solo tu usuario"), ("/Library/", "Todo el Mac")] {
            for c in carpetas {
                for u in Buscador.contenido(URL(fileURLWithPath: base + c.carpeta))
                where c.tipos.contains(u.pathExtension.lowercased()) {
                    let d = Apps.plist(u)
                    let bid = (d?["CFBundleIdentifier"] as? String) ?? ""
                    if bid.lowercased().hasPrefix("com.apple.") { continue }
                    var r = Resto(url: u, categoria: .extensiones, confianza: .seguro, motivo: "")
                    r.dueno = c.grupo
                    r.titulo = u.deletingPathExtension().lastPathComponent
                    r.detalle = Formato.ruta(u)
                    r.etiqueta = ambito
                    r.sinMarcar = true
                    let version = (d?["CFBundleShortVersionString"] as? String).map { " · versión \($0)" } ?? ""
                    if let (app, deFabricante) = dueno(u, bid: bid, huellas) {
                        r.icono = app.url.path
                        r.motivo = (deFabricante ? "Del mismo fabricante que \(app.nombreVisible)" : "De \(app.nombreVisible)") + version
                    } else if let app = parecida(u, huellas) {
                        r.icono = app.url.path
                        r.motivo = "Puede ser de \(app.nombreVisible), por el nombre" + version
                    } else {
                        r.motivo = "Ninguna app instalada lo reconoce como suyo; puede ser un complemento independiente" + version
                    }
                    res.append(r)
                }
            }
        }
        return Buscador.terminar(res) + chromium() + firefox() + safari(instaladas)
    }

    /// La app a la que mejor corresponde. El segundo valor indica que solo coincide el fabricante.
    static func dueno(_ u: URL, bid: String, _ huellas: [Huella]) -> (AppInfo, Bool)? {
        var mejor: (h: Huella, r: ResultadoCoincidencia)?
        for h in huellas {
            for nombre in [bid, u.lastPathComponent] where !nombre.isEmpty {
                guard let r = Coincidencia.evaluar(nombre, h, informes: false), r.confianza >= .probable else { continue }
                if r.rango > (mejor?.r.rango ?? -1) { mejor = (h, r) }
            }
        }
        return mejor.map { ($0.h.app, $0.r.tipo.compartible) }
    }

    /// La app con el nombre más largo por el que empieza el del complemento («Claude - ask» → Claude).
    static func parecida(_ u: URL, _ huellas: [Huella]) -> AppInfo? {
        huellas.compactMap { h in Coincidencia.evaluar(u.lastPathComponent, h, informes: false).map { (h, $0) } }
            .filter { $0.1.tipo == .parecido }
            .max { $0.1.fuerza < $1.1.fuerza }?.0.app
    }

    /// Nombre que el usuario dio a cada perfil: «Local State» → profile.info_cache.<carpeta>.name
    static func perfiles(_ raiz: URL) -> [String: String] {
        let d = json(raiz.appendingPathComponent("Local State")) as? [String: Any]
        let cache = (d?["profile"] as? [String: Any])?["info_cache"] as? [String: Any] ?? [:]
        return cache.compactMapValues { ($0 as? [String: Any])?["name"] as? String }.filter { !$0.value.isEmpty }
    }

    // MARK: - Navegadores

    private static func deNavegador(_ url: URL, nombre: String, detalle: String, motivo: String, icono: String?) -> Resto {
        var r = Resto(url: url, categoria: .navegadores, confianza: .seguro, motivo: motivo)
        r.titulo = nombre
        r.detalle = detalle
        r.dueno = grupoNavegador
        r.soloInfo = true
        r.enFinder = true
        r.icono = icono
        return r
    }

    private static func appNavegador(_ bid: String) -> String? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid)?.path
    }

    /// Chrome y los que usan su motor: <navegador>/<perfil>/Extensions/<id>/<versión>/manifest.json
    static func chromium() -> [Resto] {
        let AS = home + "/Library/Application Support/"
        let navegadores: [(carpeta: String, nombre: String, bid: String)] = [
            ("Google/Chrome", "Chrome", "com.google.Chrome"),
            ("Google/Chrome Beta", "Chrome Beta", "com.google.Chrome.beta"),
            ("Google/Chrome Canary", "Chrome Canary", "com.google.Chrome.canary"),
            ("Chromium", "Chromium", "org.chromium.Chromium"),
            ("BraveSoftware/Brave-Browser", "Brave", "com.brave.Browser"),
            ("Microsoft Edge", "Edge", "com.microsoft.edgemac"),
            ("Vivaldi", "Vivaldi", "com.vivaldi.Vivaldi"),
            ("Arc/User Data", "Arc", "company.thebrowser.Browser"),
            ("com.operasoftware.Opera", "Opera", "com.operasoftware.Opera"),
        ]
        let internas: Set<String> = ["nmmhkkegccagdldgiimedpiccmgmieda"]   // pagos de la tienda, la pone Chrome
        var res: [Resto] = []
        for n in navegadores {
            let raiz = URL(fileURLWithPath: AS + n.carpeta)
            guard Buscador.esCarpeta(raiz) else { continue }
            let icono = appNavegador(n.bid)
            let nombres = perfiles(raiz)
            for perfil in [raiz] + Buscador.contenido(raiz) {
                let ext = perfil.appendingPathComponent("Extensions")
                guard Buscador.esCarpeta(ext) else { continue }
                for u in Buscador.contenido(ext) {
                    let id = u.lastPathComponent
                    guard id.count == 32, id.allSatisfy({ $0 >= "a" && $0 <= "p" }), !internas.contains(id) else { continue }
                    let versiones = Buscador.contenido(u).filter {
                        fm.fileExists(atPath: $0.appendingPathComponent("manifest.json").path)
                    }
                    guard let v = versiones.max(by: {
                        $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedAscending
                    }), let m = json(v.appendingPathComponent("manifest.json")) as? [String: Any], m["theme"] == nil else { continue }
                    let nombre = nombreChromium(m, v) ?? id
                    let p = perfil == raiz ? "" : " · perfil «\(nombres[perfil.lastPathComponent] ?? perfil.lastPathComponent)»"
                    res.append(deNavegador(u, nombre: nombre, detalle: "\(n.nombre)\(p) · versión \((m["version"] as? String) ?? "?")",
                                           motivo: "Se quita en \(n.nombre) › Extensiones", icono: icono))
                }
            }
        }
        return res.sorted(by: porNombre)
    }

    /// El nombre puede ser una clave traducida: «__MSG_appName__» → _locales/<idioma>/messages.json
    private static func nombreChromium(_ m: [String: Any], _ carpeta: URL) -> String? {
        guard let n = m["name"] as? String else { return nil }
        guard n.hasPrefix("__MSG_"), n.hasSuffix("__") else { return n }
        let clave = String(n.dropFirst(6).dropLast(2)).lowercased()
        for idioma in ["es", "es_ES", "es_419", (m["default_locale"] as? String) ?? "en", "en"] {
            let u = carpeta.appendingPathComponent("_locales/\(idioma)/messages.json")
            guard let d = json(u) as? [String: Any],
                  let e = d.first(where: { $0.key.lowercased() == clave })?.value as? [String: Any],
                  let t = e["message"] as? String, !t.isEmpty else { continue }
            return t
        }
        return nil
    }

    static func firefox() -> [Resto] {
        let AS = home + "/Library/Application Support/"
        var res: [Resto] = []
        for (carpeta, nombre, bid) in [("Firefox", "Firefox", "org.mozilla.firefox"), ("zen", "Zen", "app.zen-browser.zen"),
                                       ("LibreWolf", "LibreWolf", "org.mozilla.librewolf")] {
            for perfil in Buscador.contenido(URL(fileURLWithPath: AS + carpeta + "/Profiles")) {
                guard let d = json(perfil.appendingPathComponent("extensions.json")) as? [String: Any],
                      let lista = d["addons"] as? [[String: Any]] else { continue }
                for a in lista where (a["type"] as? String) == "extension" && (a["location"] as? String) == "app-profile" {
                    guard let id = a["id"] as? String else { continue }
                    let titulo = ((a["defaultLocale"] as? [String: Any])?["name"] as? String) ?? id
                    let ruta = (a["path"] as? String) ?? perfil.appendingPathComponent("extensions/\(id).xpi").path
                    let apagada = (a["active"] as? Bool) == false ? " · desactivada" : ""
                    res.append(deNavegador(URL(fileURLWithPath: ruta), nombre: titulo,
                                           detalle: "\(nombre) · versión \((a["version"] as? String) ?? "?")\(apagada)",
                                           motivo: "Se quita en \(nombre) › Complementos y temas", icono: appNavegador(bid)))
                }
            }
        }
        return res.sorted(by: porNombre)
    }

    /// Las de Safari van dentro de una app: `pluginkit` da identificador y ruta.
    static func safari(_ apps: [AppInfo]) -> [Resto] {
        var res: [Resto] = []
        var vistos = Set<String>()
        for punto in ["com.apple.Safari.web-extension", "com.apple.Safari.extension", "com.apple.Safari.content-blocker"] {
            let (_, out) = Buscador.ejecutar("/usr/bin/pluginkit", ["-m", "-v", "-p", punto])
            for linea in out.split(separator: "\n") {
                guard let ruta = linea.split(separator: "\t").last.map({ $0.trimmingCharacters(in: .whitespaces) }),
                      ruta.hasPrefix("/"), !ruta.hasPrefix("/System/"), vistos.insert(ruta).inserted else { continue }
                let u = URL(fileURLWithPath: ruta)
                let d = Apps.plist(u)
                if ((d?["CFBundleIdentifier"] as? String) ?? "").lowercased().hasPrefix("com.apple.") { continue }
                let nombre = (d?["CFBundleDisplayName"] as? String) ?? (d?["CFBundleName"] as? String)
                    ?? u.deletingPathExtension().lastPathComponent
                let app = apps.first { ruta.hasPrefix($0.url.path + "/") }
                let clase = punto.hasSuffix("content-blocker") ? "Safari · bloqueador de contenido" : "Safari"
                res.append(deNavegador(u, nombre: nombre, detalle: clase + (app.map { " · dentro de \($0.nombreVisible)" } ?? ""),
                                       motivo: "Se apaga en Safari › Ajustes › Extensiones y se quita al desinstalar su app",
                                       icono: app?.url.path))
            }
        }
        return res.sorted(by: porNombre)
    }

    private static func json(_ u: URL) -> Any? {
        guard let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONSerialization.jsonObject(with: d)
    }

    private static func porNombre(_ a: Resto, _ b: Resto) -> Bool {
        (a.titulo ?? "").localizedCaseInsensitiveCompare(b.titulo ?? "") == .orderedAscending
    }
}
