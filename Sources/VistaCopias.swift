import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Estado de la ventana de copias de seguridad (guardar y restaurar).
final class CopiasStore: ObservableObject {
    static let shared = CopiasStore()

    enum Fase {
        case midiendo, guardar, restaurar
        case trabajando(String)
        case hecho(titulo: String, texto: String, bien: Bool, archivo: URL?)
    }

    @Published var abierta = false
    @Published var fase = Fase.midiendo
    @Published var elementos: [Copias.Elemento] = []
    @Published var marcados = Set<String>()
    @Published var fuera: [Resto] = []
    @Published private(set) var app: AppInfo?
    @Published private(set) var manifiesto: Copias.Manifiesto?
    @Published private(set) var cancelable = true
    /// Se está guardando una copia antes de desinstalar o restablecer.
    @Published private(set) var luegoBorrar = false

    private var archivo: URL?
    private var control = Copias.Control()
    private var ronda = 0
    private var previsto: Store.Previsto?

    var elegidos: [Copias.Elemento] { elementos.filter { marcados.contains($0.id) } }
    var bytes: Int64 { elegidos.reduce(0) { $0 + $1.bytes } }
    var ocupado: Bool { if case .trabajando = fase { return true }; return false }
    private var store: Store { Store.shared }

    // MARK: - Guardar

    func prepararGuardar(luegoBorrar: Bool = false) {
        guard !ocupado, !store.borrando, let a = store.appActual else { return }
        let (dentro, fuera) = Copias.candidatos(store.restos, bundleID: a.bundleID)
        guard !dentro.isEmpty else {
            store.mensaje = Mensaje(titulo: "No hay nada que guardar", texto: "Sweeep no ha encontrado ajustes ni datos de \(a.nombreVisible) en tu carpeta de usuario.")
            return
        }
        app = a
        manifiesto = nil
        self.luegoBorrar = luegoBorrar
        previsto = luegoBorrar ? store.previsto : nil
        self.fuera = fuera
        elementos = dentro
        // Si después se borra, entra también lo compartido que el usuario haya marcado.
        marcados = Set(dentro.filter { !$0.compartido || (luegoBorrar && store.marcados.contains($0.url.path)) }.map(\.id))
        fase = .midiendo
        abierta = true
        ronda += 1
        let r = ronda
        DispatchQueue.global(qos: .userInitiated).async {
            let medidos = dentro.map { e -> Copias.Elemento in var e = e; e.bytes = Copias.medir(e.ruta).bytes; return e }
            DispatchQueue.main.async {
                guard r == self.ronda else { return }
                self.elementos = medidos
                self.fase = .guardar
            }
        }
    }

    func elegirDestino() {
        guard let a = app else { return }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let p = NSSavePanel()
        p.title = "Guardar copia de \(a.nombreVisible)"
        p.prompt = "Guardar"
        p.nameFieldStringValue = "\(a.nombreVisible.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")) \(f.string(from: Date())).\(Copias.tipo)"
        if let t = UTType(filenameExtension: Copias.tipo) { p.allowedContentTypes = [t] }
        p.canCreateDirectories = true
        guard p.runModal() == .OK, let u = p.url else { return }
        guardar(en: u)
    }

    func guardar(en destino: URL) {
        guard let a = app, !elegidos.isEmpty else { return }
        let lista = elegidos
        trabajar({ control, avance in
            try Copias.guardar(app: a, elementos: lista, en: destino, control: control, avance: avance)
        }, bien: { _ in
            var aviso = ""
            if self.luegoBorrar {
                // La copia ya está comprobada: ahora sí, si sigue marcado lo mismo que se confirmó.
                if self.previsto == self.store.previsto {
                    self.fase = .midiendo       // si no, seguiría ocupado y no dejaría abrir otra copia
                    self.abierta = false
                    self.store.borrarConfirmado()
                    return
                }
                aviso = "\n\nNo se ha borrado nada, porque la selección ha cambiado mientras tanto."
            }
            let t = Int64((try? destino.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            self.fase = .hecho(titulo: "Copia guardada", texto: "\(destino.lastPathComponent), \(Formato.tamano(t)). Puede llevar datos privados y sesiones: guárdala en un sitio seguro.\n\nPara restaurarla, ábrela con doble clic." + aviso, bien: true, archivo: destino)
        })
    }

    // MARK: - Restaurar

    func elegirCopia() {
        guard !ocupado else { return }
        let p = NSOpenPanel()
        p.title = "Restaurar una copia"
        p.prompt = "Abrir"
        if let t = UTType(filenameExtension: Copias.tipo) { p.allowedContentTypes = [t] }
        guard p.runModal() == .OK, let u = p.url else { return }
        abrir(u)
    }

    func abrir(_ u: URL) {
        guard !ocupado, !store.borrando else { return }
        ronda += 1
        let r = ronda
        DispatchQueue.global(qos: .userInitiated).async {
            let leida = Result { try Copias.leer(u) }
            DispatchQueue.main.async {
                guard r == self.ronda, !self.ocupado else { return }
                switch leida {
                case .failure(let e):
                    self.store.mensaje = Mensaje(titulo: "No se puede abrir la copia", texto: e.localizedDescription)
                case .success(let m):
                    self.archivo = u
                    self.manifiesto = m
                    self.app = self.store.apps.first { $0.bundleID.lowercased() == m.bundleID.lowercased() }
                    self.luegoBorrar = false
                    self.fuera = []
                    self.elementos = m.elementos
                    self.marcados = Set(m.elementos.filter { !$0.compartido && !Ajustes.shared.estaExcluido($0.url.path) }.map(\.id))
                    self.fase = .restaurar
                    self.abierta = true
                }
            }
        }
    }

    func restaurar() {
        guard let m = manifiesto, let u = archivo, !elegidos.isEmpty else { return }
        if case .instalando = Actualizador.shared.estado { return }
        let lista = elegidos
        let apps = store.apps.filter { $0.bundleID.lowercased() == m.bundleID.lowercased() }
        trabajar({ control, avance in
            try Copias.restaurar(u, m, elegidos: lista, apps: apps, control: control, avance: avance)
        }, bien: { r in
            let hubo = !r.movidos.isEmpty
            if hubo { self.anotar(r, m, puestos: lista.map(\.url.path)) }
            self.fase = .hecho(titulo: "Copia restaurada",
                               texto: (apps.isEmpty ? "Los datos están en su sitio: instala \(m.app) y los encontrará." : "Ya puedes abrir \(m.app).")
                                   + (hubo ? "\n\nLo que tenías antes está en la Papelera. Si quieres volver atrás, usa «Devolver a su sitio» en el Historial." : ""),
                               bien: true, archivo: apps.first?.url)
            if self.store.modo == .apps { self.store.reanalizar() }
        })
    }

    private func anotar(_ r: Borrador.Resultado, _ m: Copias.Manifiesto, puestos: [String]?) {
        store.anotar(EntradaHistorial(fecha: Date(), app: "\(m.app) (copia restaurada)", elementos: r.movidos.map(\.id),
                                      bytes: r.movidos.reduce(0) { $0 + $1.tamano }, destinos: r.destinos, restaurado: false,
                                      inodos: r.inodos, puestos: puestos, bundleID: m.bundleID))
    }

    // MARK: - Trabajo por detrás

    private func trabajar<T>(_ tarea: @escaping (Copias.Control, @escaping (String) -> Void) throws -> T, bien: @escaping (T) -> Void) {
        guard !store.borrando else { return }
        let c = Copias.Control(), antes = fase
        control = c
        cancelable = true
        fase = .trabajando("Empezando…")
        store.borrando = true       // Sweeep no se cierra a medias
        store.cola.async {
            let r = Result { try tarea(c) { t in DispatchQueue.main.async { if self.ocupado { self.fase = .trabajando(t); self.cancelable = !t.hasPrefix("Colocando") } } } }
            DispatchQueue.main.async {
                self.store.borrando = false
                switch r {
                case .success(let v): bien(v)
                case .failure(let e):
                    Log.write("copia: \(e.localizedDescription)")
                    if let q = (e as? Copias.Fallo)?.movidos, let m = self.manifiesto { self.anotar(q, m, puestos: nil) }
                    self.fase = c.cancelado ? antes
                        : .hecho(titulo: self.manifiesto == nil ? "No se ha guardado la copia" : "No se ha restaurado la copia",
                                 texto: e.localizedDescription + (self.luegoBorrar ? "\n\nNo se ha borrado nada." : ""), bien: false, archivo: nil)
                }
            }
        }
    }

    func cancelar() {
        if ocupado { control.cancelar() } else { cerrar() }
    }

    func cerrar() {
        ronda += 1
        abierta = false
    }
}

// MARK: - Ventana

/// Observa CopiasStore aparte para no redibujar toda la ventana con cada avance.
struct HojaCopias: ViewModifier {
    @ObservedObject var copias = CopiasStore.shared

    func body(content: Content) -> some View {
        content.sheet(isPresented: $copias.abierta) { VistaCopias().interactiveDismissDisabled() }
    }
}

struct VistaCopias: View {
    @ObservedObject var c = CopiasStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch c.fase {
            case .trabajando(let t):
                cabecera
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(t).monospacedDigit()
                }
                .frame(maxWidth: .infinity, minHeight: 90)
                HStack { Spacer(); Button("Cancelar") { c.cancelar() }.keyboardShortcut(.cancelAction).disabled(!c.cancelable) }
            case .hecho(let titulo, let texto, let bien, let archivo):
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: bien ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 34))
                        .foregroundColor(bien ? .turquesa : .orange)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(titulo).font(.title3.bold())
                        Text(texto).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    }
                }
                HStack {
                    Spacer()
                    if let archivo {
                        if c.manifiesto == nil {
                            Button("Mostrar en el Finder") { NSWorkspace.shared.activateFileViewerSelecting([archivo]) }
                        } else {
                            Button("Abrir la app") { NSWorkspace.shared.openApplication(at: archivo, configuration: .init()); c.cerrar() }
                        }
                    }
                    Button("Aceptar") { c.cerrar() }.keyboardShortcut(.defaultAction)
                }
            default:
                cabecera
                lista
                ForEach(avisos, id: \.self) { a in
                    Label(a, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundColor(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(nota).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                botones
            }
        }
        .padding(20)
        .frame(width: 560)
    }

    private var guardando: Bool { c.manifiesto == nil }

    private var cabecera: some View {
        HStack(spacing: 12) {
            if let a = c.app { IconoArchivo(a.url.path).frame(width: 44, height: 44) }
            else { Image(systemName: "archivebox").font(.system(size: 30)).foregroundColor(.turquesa).frame(width: 44, height: 44) }
            VStack(alignment: .leading, spacing: 2) {
                if let m = c.manifiesto {
                    Text("Restaurar copia de \(m.app)").font(.title3.bold())
                    Text("Del \(Formato.fecha.string(from: m.fecha))\(m.version.isEmpty ? "" : ", versión \(m.version)")")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("Guardar copia de \(c.app?.nombreVisible ?? "la app")").font(.title3.bold())
                    Text(c.luegoBorrar ? "Cuando la copia esté guardada y comprobada, lo que has marcado irá a la Papelera." : "Sus ajustes y datos, en un solo archivo.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
    }

    private var lista: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(c.elementos) { e in fila(e) }
            }
            .padding(10)
        }
        .frame(height: min(CGFloat(c.elementos.count) * 42 + 14, 260))
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }

    private func fila(_ e: Copias.Elemento) -> some View {
        let excluido = !guardando && Ajustes.shared.estaExcluido(e.url.path)
        return HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { c.marcados.contains(e.id) },
                                     set: { if $0 { c.marcados.insert(e.id) } else { c.marcados.remove(e.id) } }))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .disabled(excluido)
            Image(systemName: e.tipo.icono).foregroundStyle(.secondary).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text(detalle(e, excluido)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Text(Formato.tamano(e.bytes)).monospacedDigit().foregroundStyle(.secondary)
        }
        .frame(height: 34)
        .help("~/" + e.ruta)
    }

    private func detalle(_ e: Copias.Elemento, _ excluido: Bool) -> String {
        var p = [Formato.ruta(e.url.deletingLastPathComponent())]
        if excluido { p.append("está en tus Exclusiones") }
        else if e.compartido { p.append("compartido con otras apps") }
        else if !guardando { p.append(e.existe ? "sustituye a lo que hay ahora" : "ahora no está") }
        return p.joined(separator: " · ")
    }

    private var avisos: [String] {
        guard let m = c.manifiesto else { return [] }
        var a: [String] = []
        if let app = c.app {
            if !m.version.isEmpty, !app.version.isEmpty, Versiones.esMayor(m.version, que: app.version) {
                a.append("Tienes la versión \(app.version) y la copia es de la \(m.version). Actualiza la app antes: puede no entender datos más nuevos.")
            }
        } else { a.append("\(m.app) no está instalada. Puedes restaurar los datos ahora e instalarla después.") }
        if m.carpeta != Copias.home { a.append("La copia es de otro usuario o de otro Mac: la app puede no encontrar algunos archivos.") }
        return a
    }

    private var nota: String {
        if guardando {
            let n = c.fuera.count
            return "\(c.app?.nombreVisible ?? "La app") se cerrará antes. No se guardan las cachés, las contraseñas del llavero ni los permisos de privacidad: al restaurarla, quizá tengas que volver a iniciar sesión o poner la licencia."
                + (n == 0 ? "" : " Tampoco se \(n == 1 ? "guarda 1 elemento" : "guardan \(n) elementos") de iCloud, del sistema o de fuera de tu carpeta de usuario.")
        }
        return "\(c.app == nil ? "Lo" : "\(c.app!.nombreVisible) se cerrará antes, y lo") que haya ahora irá a la Papelera: podrás volver atrás desde el Historial."
    }

    private var botones: some View {
        HStack(spacing: 10) {
            if case .midiendo = c.fase {
                ProgressView().controlSize(.small)
                Text("Calculando lo que ocupa…").foregroundStyle(.secondary)
            } else {
                Text("\(Formato.tamano(c.bytes)) \(guardando ? "antes de comprimir" : "")").monospacedDigit().bold()
            }
            Spacer()
            Button("Cancelar") { c.cancelar() }.keyboardShortcut(.cancelAction)
            if guardando {
                Button(c.luegoBorrar ? "Guardar y borrar…" : "Guardar…") { c.elegirDestino() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(c.marcados.isEmpty || { if case .midiendo = c.fase { return true }; return false }())
            } else {
                Button("Restaurar") { c.restaurar() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(c.marcados.isEmpty)
            }
        }
    }
}
