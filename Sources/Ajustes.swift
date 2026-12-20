import Foundation
import AppKit

/// Preferencias de Sweeep (UserDefaults).
final class Ajustes: ObservableObject {
    static let shared = Ajustes()
    static let idExtension = "com.yuskilabs.sweeep.finder"
    private let d = UserDefaults.standard
    private var cargando = true

    @Published var menuFinder = true { didSet { guardar(menuFinder, "menuFinder"); if !cargando { aplicarMenuFinder() } } }
    @Published var estadoMenuFinder = ""
    @Published var quitarDelDock = true { didSet { guardar(quitarDelDock, "quitarDelDock") } }
    @Published var forzarCierre = false { didSet { guardar(forzarCierre, "forzarCierre") } }
    @Published var usarHomebrew = true { didSet { guardar(usarHomebrew, "usarHomebrew"); if usarHomebrew && !cargando { Homebrew.cargar() } } }
    @Published var buscarEnRoot = false { didSet { guardar(buscarEnRoot, "buscarEnRoot"); if !cargando { Root.reiniciar() } } }
    @Published var mostrarSistema = true { didSet { guardar(mostrarSistema, "mostrarSistema") } }
    @Published var huerfanosPermisos = true { didSet { guardar(huerfanosPermisos, "huerfanosPermisos") } }
    @Published var huerfanosInicio = true { didSet { guardar(huerfanosInicio, "huerfanosInicio") } }
    @Published var exclusiones: [String] = [] { didSet { d.set(exclusiones, forKey: "exclusiones") } }
    @Published var fechaHomebrew: Date?
    @Published var actualizandoHomebrew = false

    init() {
        Migracion.desdeSinRastro()
        func leer(_ k: String, _ def: Bool) -> Bool { d.object(forKey: k) == nil ? def : d.bool(forKey: k) }
        menuFinder = leer("menuFinder", true)
        quitarDelDock = leer("quitarDelDock", true)
        forzarCierre = leer("forzarCierre", false)
        usarHomebrew = leer("usarHomebrew", true)
        buscarEnRoot = leer("buscarEnRoot", false)
        mostrarSistema = leer("mostrarSistema", true)
        huerfanosPermisos = leer("huerfanosPermisos", true)
        huerfanosInicio = leer("huerfanosInicio", true)
        exclusiones = d.stringArray(forKey: "exclusiones") ?? []
        cargando = false
    }

    private func guardar(_ v: Bool, _ k: String) { d.set(v, forKey: k) }

    // MARK: - Exclusiones

    func estaExcluido(_ ruta: String) -> Bool {
        exclusiones.contains { ruta == $0 || ruta.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") }
    }

    func anadirExclusiones() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = true
        p.allowsMultipleSelection = true
        p.showsHiddenFiles = true
        p.prompt = "Excluir"
        p.message = "Elige las carpetas o archivos que Sweeep no debe tocar nunca"
        p.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        guard p.runModal() == .OK else { return }
        for u in p.urls where !exclusiones.contains(u.path) { exclusiones.append(u.path) }
        exclusiones.sort()
    }

    // MARK: - Menú contextual del Finder (extensión Finder Sync)

    var rutaExtension: String? {
        Bundle.main.builtInPlugInsURL?.appendingPathComponent("SweeepFinder.appex").path
    }

    /// Registra la extensión y le aplica el ajuste guardado. Se llama al abrir la app.
    func prepararMenuFinder() {
        DispatchQueue.global(qos: .utility).async {
            if let r = self.rutaExtension { Buscador.ejecutar("/usr/bin/pluginkit", ["-a", r]) }
            self.aplicarMenuFinder()
        }
    }

    func aplicarMenuFinder() {
        let activar = menuFinder
        DispatchQueue.global(qos: .utility).async {
            Buscador.ejecutar("/usr/bin/pluginkit", ["-e", activar ? "use" : "ignore", "-i", Ajustes.idExtension])
            let (_, out) = Buscador.ejecutar("/usr/bin/pluginkit", ["-m", "-i", Ajustes.idExtension])
            let linea = out.trimmingCharacters(in: .whitespacesAndNewlines)
            let estado: String
            if linea.isEmpty { estado = "macOS todavía no ha registrado la extensión. Abre Sweeep desde Aplicaciones." }
            else if linea.hasPrefix("+") { estado = "Activo" }
            else if linea.hasPrefix("-") { estado = "Desactivado" }
            else { estado = "Pendiente: actívalo en Ajustes del Sistema › General › Elementos de inicio y extensiones" }
            Log.write("menú del Finder: \(activar ? "activar" : "desactivar") → \(linea)")
            DispatchQueue.main.async { self.estadoMenuFinder = estado }
        }
    }
}
