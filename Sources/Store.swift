import Foundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct Mensaje {
    let titulo: String
    let texto: String
}

final class Store: ObservableObject {
    static let shared = Store()

    enum Modo: String, CaseIterable, Identifiable {
        case apps = "Apps", huerfanos = "Huérfanos", historial = "Historial"
        var id: String { rawValue }
    }

    @Published var modo: Modo = .apps
    @Published var apps: [AppInfo] = []
    @Published var cargandoApps = false
    @Published var busqueda = ""
    @Published var seleccion: String? {
        didSet { if seleccion != oldValue { analizarSeleccion() } }
    }

    enum Accion: String, CaseIterable, Identifiable {
        case desinstalar = "Desinstalar", restablecer = "Restablecer"
        var id: String { rawValue }
    }

    @Published var accion: Accion = .desinstalar
    @Published var restos: [Resto] = []
    @Published var marcados: Set<String> = []
    @Published var analizando = false

    @Published var huerfanos: [Resto] = []
    @Published var marcadosHuerfanos: Set<String> = []
    @Published var buscandoHuerfanos = false
    @Published var huerfanosBuscados = false

    @Published var historial: [EntradaHistorial] = []
    @Published var accesoTotal = true

    @Published var confirmando = false
    @Published var borrando = false
    @Published var mensaje: Mensaje?

    private var modoConfirmacion: Modo = .apps
    private var generacion = 0
    private var iconos: [String: NSImage] = [:]
    private let cola = DispatchQueue(label: "sinrastro.trabajo", qos: .userInitiated)

    init() {
        cargarHistorial()
        comprobarAcceso()
        cargarApps()
        Log.write("SinRastro \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?") abierto")
    }

    // MARK: - Apps

    var appActual: AppInfo? { apps.first { $0.id == seleccion } }

    /// Al restablecer solo se ven los datos y ajustes; la app y lo que instaló se quedan.
    var restosVisibles: [Resto] {
        accion == .restablecer ? restos.filter { $0.categoria.esDato } : restos
    }

    var appsFiltradas: [AppInfo] {
        let b = busqueda.trimmingCharacters(in: .whitespaces)
        guard !b.isEmpty else { return apps }
        return apps.filter { $0.nombreVisible.localizedCaseInsensitiveContains(b) || $0.bundleID.localizedCaseInsensitiveContains(b) }
    }

    func icono(_ u: URL) -> NSImage {
        if let i = iconos[u.path] { return i }
        let i = NSWorkspace.shared.icon(forFile: u.path)
        iconos[u.path] = i
        return i
    }

    func cargarApps() {
        cargandoApps = true
        cola.async {
            let rapida = Apps.instaladas()
            DispatchQueue.main.async {
                self.apps = rapida
                self.cargandoApps = false
            }
            // Segunda pasada: firma y componentes de todas (para detectar lo compartido).
            let completas = rapida.map(Apps.completar)
            DispatchQueue.main.async {
                var porID: [String: AppInfo] = [:]
                completas.forEach { porID[$0.id] = $0 }
                self.apps = self.apps.map { porID[$0.id] ?? $0 }
            }
        }
    }

    func analizarSeleccion() {
        guard let app = appActual else { restos = []; marcados = []; analizando = false; return }
        generacion += 1
        let gen = generacion
        analizando = true
        restos = []
        marcados = []
        let otras = apps
        cola.async {
            let completa = Apps.completar(app)
            let r = Buscador.restos(de: completa, otras: otras)
            Log.write("analizada \(completa.bundleID): \(r.count) restos (team \(completa.teamID ?? "-"), grupos \(completa.grupos.count), componentes \(completa.idsInternos.count))")
            DispatchQueue.main.async {
                guard gen == self.generacion else { return }
                if let i = self.apps.firstIndex(where: { $0.id == completa.id }) { self.apps[i] = completa }
                self.restos = r
                self.marcados = Set(r.filter { $0.marcadoPorDefecto }.map(\.id))
                self.analizando = false
            }
        }
    }

    func reanalizar() { analizarSeleccion() }

    /// App arrastrada a la ventana o al icono del Dock.
    func analizar(url: URL, accion nueva: Accion? = nil) {
        if let nueva { accion = nueva }
        guard url.pathExtension.lowercased() == "app" else {
            mensaje = Mensaje(titulo: "No es una app", texto: "Arrastra un archivo .app para buscar sus restos.")
            return
        }
        modo = .apps
        busqueda = ""
        if apps.contains(where: { $0.id == url.path }) {
            seleccion = url.path
            return
        }
        guard let a = Apps.info(url) else {
            mensaje = Mensaje(titulo: "No se puede leer la app", texto: "No encuentro su Info.plist ni su Bundle ID.")
            return
        }
        apps.append(a)
        apps.sort { $0.nombreVisible.localizedCaseInsensitiveCompare($1.nombreVisible) == .orderedAscending }
        seleccion = a.id
    }

    func recibirArrastre(_ providers: [NSItemProvider]) -> Bool {
        var alguno = false
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            alguno = true
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                var url: URL?
                if let d = item as? Data { url = URL(dataRepresentation: d, relativeTo: nil) }
                else if let u = item as? URL { url = u }
                guard let url else { return }
                DispatchQueue.main.async { self.analizar(url: url) }
            }
        }
        return alguno
    }

    // MARK: - Huérfanos

    func buscarHuerfanos() {
        buscandoHuerfanos = true
        huerfanos = []
        marcadosHuerfanos = []
        let instaladas = apps
        cola.async {
            let completas = instaladas.map(Apps.completar)
            let r = Huerfanos.buscar(instaladas: completas)
            Log.write("huérfanos: \(r.count) restos")
            DispatchQueue.main.async {
                self.huerfanos = r
                self.marcadosHuerfanos = Set(r.filter { $0.marcadoPorDefecto }.map(\.id))
                self.buscandoHuerfanos = false
                self.huerfanosBuscados = true
            }
        }
    }

    // MARK: - Borrado

    func seleccionados(_ m: Modo) -> [Resto] {
        m == .huerfanos ? huerfanos.filter { marcadosHuerfanos.contains($0.id) } : restosVisibles.filter { marcados.contains($0.id) }
    }

    func pedirConfirmacion(_ m: Modo) {
        modoConfirmacion = m
        confirmando = true
    }

    var tituloConfirmacion: String {
        let n = seleccionados(modoConfirmacion).count
        if modoConfirmacion == .apps && accion == .restablecer, let app = appActual {
            return "¿Restablecer \(app.nombreVisible)?"
        }
        return n == 1 ? "¿Mover 1 elemento a la Papelera?" : "¿Mover \(n) elementos a la Papelera?"
    }

    var textoConfirmacion: String {
        let sel = seleccionados(modoConfirmacion)
        let total = sel.reduce(Int64(0)) { $0 + $1.tamano }
        var t = "Se liberarán unos \(Formato.tamano(total)). Podrás recuperarlos desde la Papelera."
        let restablecer = modoConfirmacion == .apps && accion == .restablecer
        if restablecer {
            t = "Se moverán a la Papelera \(sel.count) elementos con sus datos y ajustes (\(Formato.tamano(total))). La app se queda instalada y se abrirá como recién instalada."
        }
        if modoConfirmacion == .apps, let app = appActual, restablecer || sel.contains(where: { $0.categoria == .app }),
           !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty {
            t += "\n\n\(app.nombreVisible) está abierta: se cerrará antes."
        }
        if sel.contains(where: { $0.aviso != nil }) {
            t += "\n\nHas marcado datos de iCloud: se borrarán en todos tus dispositivos."
        }
        if sel.contains(where: { $0.requiereAdmin || $0.recibo != nil }) {
            t += "\n\nAlgunos archivos son del sistema: macOS te pedirá la contraseña una sola vez."
        }
        return t
    }

    func borrarConfirmado() {
        let m = modoConfirmacion
        let sel = seleccionados(m)
        guard !sel.isEmpty else { return }
        let restablecer = m == .apps && accion == .restablecer
        let app = (m == .apps && (restablecer || sel.contains(where: { $0.categoria == .app }))) ? appActual : nil
        let base = appActual?.nombreVisible ?? "App"
        let nombre = m == .apps ? (restablecer ? "\(base) (restablecida)" : base) : "Restos huérfanos"
        borrando = true
        cola.async {
            let r = Borrador.borrar(sel, app: app)
            DispatchQueue.main.async { self.terminarBorrado(r, modo: m, nombre: nombre) }
        }
    }

    private func terminarBorrado(_ r: Borrador.Resultado, modo m: Modo, nombre: String) {
        borrando = false
        let bytes = r.movidos.reduce(Int64(0)) { $0 + $1.tamano }
        if !r.movidos.isEmpty {
            historial.append(EntradaHistorial(fecha: Date(), app: nombre, elementos: r.movidos.map(\.id), bytes: bytes))
            guardarHistorial()
        }

        var texto = r.movidos.count == 1
            ? "Se ha movido 1 elemento a la Papelera (\(Formato.tamano(bytes)))."
            : "Se han movido \(r.movidos.count) elementos a la Papelera (\(Formato.tamano(bytes)))."
        if !r.fallos.isEmpty && !r.cancelado {
            texto += "\n\nNo se pudieron mover \(r.fallos.count):"
            for (resto, e) in r.fallos.prefix(6) { texto += "\n• \(resto.url.lastPathComponent): \(e)" }
            if r.fallos.count > 6 { texto += "\n…" }
        } else if r.cancelado {
            texto += "\n\nLos \(r.fallos.count) archivos del sistema no se han tocado porque cancelaste la contraseña."
        }
        mensaje = Mensaje(titulo: r.fallos.isEmpty ? "Hecho" : "Terminado con avisos", texto: texto)

        let movidos = Set(r.movidos.map(\.id))
        if m == .huerfanos {
            huerfanos.removeAll { movidos.contains($0.id) }
            marcadosHuerfanos.subtract(movidos)
        } else if let app = appActual {
            if movidos.contains(app.id) || !FileManager.default.fileExists(atPath: app.url.path) {
                apps.removeAll { $0.id == app.id }
                seleccion = nil
            } else {
                analizarSeleccion()
            }
        }
    }

    // MARK: - Permisos

    func comprobarAcceso() {
        let p = FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Application Support/com.apple.TCC/TCC.db"
        let fd = open(p, O_RDONLY)
        if fd >= 0 { close(fd); accesoTotal = true; return }
        accesoTotal = !(errno == EPERM || errno == EACCES)
    }

    func abrirAjustesAcceso() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(u)
        }
    }

    // MARK: - Historial

    private var urlHistorial: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/SinRastro/historial.json")
    }

    private func cargarHistorial() {
        guard let d = try? Data(contentsOf: urlHistorial) else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        historial = (try? dec.decode([EntradaHistorial].self, from: d)) ?? []
    }

    private func guardarHistorial() {
        try? FileManager.default.createDirectory(at: urlHistorial.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = .prettyPrinted
        if let d = try? enc.encode(historial) { try? d.write(to: urlHistorial) }
    }

    func borrarHistorial() {
        historial = []
        guardarHistorial()
    }
}
