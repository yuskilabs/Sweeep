import SwiftUI
import AppKit
import ApplicationServices

// MARK: - Ventana de Ajustes

enum SeccionAjustes: String, CaseIterable, Identifiable {
    case general = "General", actualizaciones = "Actualizaciones", apps = "Lista de apps", desinstalar = "Al desinstalar"
    case busqueda = "Búsqueda", exclusiones = "Exclusiones", permisos = "Permisos", acerca = "Acerca de"

    var id: String { rawValue }

    var icono: String {
        switch self {
        case .general: return "gearshape.fill"
        case .actualizaciones: return "arrow.down.circle.fill"
        case .apps: return "square.grid.2x2.fill"
        case .desinstalar: return "trash.fill"
        case .busqueda: return "magnifyingglass"
        case .exclusiones: return "nosign"
        case .permisos: return "lock.shield.fill"
        case .acerca: return "info"
        }
    }

    var color: Color {
        switch self {
        case .general: return Color(red: 0.42, green: 0.43, blue: 0.46)
        case .actualizaciones: return Color(red: 0.04, green: 0.45, blue: 0.90)
        case .apps: return Color(red: 0.12, green: 0.54, blue: 0.30)
        case .desinstalar: return Color(red: 0.78, green: 0.20, blue: 0.17)
        case .busqueda: return Color(red: 0.42, green: 0.29, blue: 0.85)
        case .exclusiones: return Color(red: 0.70, green: 0.37, blue: 0.0)
        case .permisos: return Color(red: 0.09, green: 0.49, blue: 0.56)
        case .acerca: return Color(red: 0.17, green: 0.37, blue: 0.85)
        }
    }
}

final class NavegacionAjustes: ObservableObject {
    @Published var seccion = SeccionAjustes.general
}

/// Se crea al abrirla y se libera al cerrarla.
final class VentanaAjustes: NSObject, NSWindowDelegate {
    static let shared = VentanaAjustes()
    let navegacion = NavegacionAjustes()
    private(set) var ventana: NSWindow?

    func mostrar(_ seccion: SeccionAjustes? = nil) {
        if let seccion { navegacion.seccion = seccion }
        if ventana == nil {
            let v = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            v.title = "Ajustes de Sweeep"
            v.titleVisibility = .hidden
            v.titlebarAppearsTransparent = true
            v.isReleasedWhenClosed = false
            v.contentView = NSHostingView(rootView: AjustesView()
                .environmentObject(Ajustes.shared)
                .environmentObject(Store.shared)
                .environmentObject(navegacion))
            v.contentMinSize = NSSize(width: 720, height: 460)
            v.delegate = self
            v.center()
            ventana = v
        }
        ventana?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { self.ventana = nil }
    }
}

// MARK: - Estructura

struct AjustesView: View {
    @EnvironmentObject var nav: NavegacionAjustes
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var store: Store
    @ObservedObject var act = Actualizador.shared

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(SeccionAjustes.allCases) { s in
                    FilaMenu(titulo: s.rawValue, activo: nav.seccion == s, dato: aviso(s), avisa: true, accion: { nav.seccion = s }) {
                        Ficha(icono: s.icono, color: s.color, lado: 24)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.top, 52)      // deja sitio a los botones de la ventana
            .frame(width: 226)
            .background(FondoLateral())
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(nav.seccion.rawValue)
                    .font(.title2.bold())
                    .padding(.horizontal, Medidas.margen).padding(.top, Medidas.arriba).padding(.bottom, 14)
                ScrollView {
                    contenido
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Medidas.margen).padding(.bottom, 24)
                }
                .id(nav.seccion)     // cada sección empieza arriba
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .animation(.easeOut(duration: 0.14), value: nav.seccion)
        .ignoresSafeArea()
        .toggleStyle(.switch)
        .onAppear {
            ajustes.aplicarMenuFinder()
            ajustes.fechaHomebrew = Homebrew.fecha
        }
    }

    func aviso(_ s: SeccionAjustes) -> String? {
        switch s {
        case .actualizaciones: return act.versionNueva == nil ? nil : "1"
        case .permisos: return store.accesoTotal ? nil : "!"
        default: return nil
        }
    }

    @ViewBuilder var contenido: some View {
        switch nav.seccion {
        case .general: AjustesGeneral()
        case .actualizaciones: AjustesActualizaciones()
        case .apps: AjustesApps()
        case .desinstalar: AjustesDesinstalar()
        case .busqueda: AjustesBusqueda()
        case .exclusiones: AjustesExclusiones()
        case .permisos: AjustesPermisos()
        case .acerca: AcercaDe()
        }
    }
}

// MARK: - Piezas

/// Título y explicación a la izquierda, control a la derecha.
struct FilaAjuste<C: View>: View {
    let titulo: String
    var detalle: String?
    var icono: String?
    var color: Color = .secondary
    @ViewBuilder var control: C

    init(_ titulo: String, _ detalle: String? = nil, icono: String? = nil, color: Color = .secondary, @ViewBuilder control: () -> C) {
        self.titulo = titulo; self.detalle = detalle; self.icono = icono; self.color = color; self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            if let icono { Image(systemName: icono).foregroundColor(color).frame(width: 20) }
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo).lineLimit(2).truncationMode(.middle)
                if let detalle {
                    Text(detalle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            control
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(minHeight: 44)
    }
}

struct Interruptor: View {
    let titulo: String
    var detalle: String?
    @Binding var activo: Bool

    init(_ titulo: String, _ detalle: String? = nil, activo: Binding<Bool>) {
        self.titulo = titulo; self.detalle = detalle; self._activo = activo
    }

    var body: some View {
        FilaAjuste(titulo, detalle) { Toggle(titulo, isOn: $activo).labelsHidden().tint(.turquesa) }
    }
}

struct Raya: View {
    var body: some View { Divider().padding(.leading, 14) }
}

struct Apunte: View {
    let texto: String
    init(_ t: String) { texto = t }
    var body: some View {
        Text(texto).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
    }
}

private func abrir(_ s: String) { if let u = URL(string: s) { NSWorkspace.shared.open(u) } }

// MARK: - General

struct AjustesGeneral: View {
    @EnvironmentObject var ajustes: Ajustes

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Tarjeta {
                Interruptor("Menú «Sweeep» en el Finder", "Al hacer clic derecho sobre una app, con dos opciones: Desinstalar y Restablecer.", activo: $ajustes.menuFinder)
                if !ajustes.estadoMenuFinder.isEmpty {
                    Raya()
                    FilaAjuste("Estado", ajustes.estadoMenuFinder) { Button("Abrir Ajustes del Sistema") { abrir(Sistema.ajustesExtensiones) } }
                }
            }
            Tarjeta {
                FilaAjuste("Registro de diagnóstico", "Lo que Sweeep va haciendo, en un archivo de texto. Sirve para averiguar qué ha pasado si algo falla.") {
                    Button("Mostrar en el Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Sweeep.log")])
                    }
                }
            }
        }
    }
}

// MARK: - Actualizaciones

struct AjustesActualizaciones: View {
    @EnvironmentObject var ajustes: Ajustes
    @EnvironmentObject var store: Store
    @ObservedObject var act = Actualizador.shared

    var titulo: String {
        switch act.estado {
        case .sinBuscar: return "Tienes la \(Actualizador.versionActual)"
        case .buscando: return "Buscando…"
        case .alDia: return "Tienes la última versión, la \(Actualizador.versionActual)"
        case .disponible(let v): return "Hay una versión nueva: la \(v)"
        case .instalando(let v): return "Instalando la \(v)…"
        case .fallo: return "No se ha podido comprobar"
        }
    }

    var detalle: String? {
        if case .fallo(let t) = act.estado { return t }
        if case .disponible = act.estado { return "Tienes la \(Actualizador.versionActual). Se instala y se vuelve a abrir sola. La anterior va a la Papelera." }
        guard let f = act.ultimaBusqueda else { return nil }
        return "Última comprobación: \(Formato.fecha.string(from: f))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Tarjeta {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(titulo).font(.headline)
                        if let detalle { Text(detalle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: 8)
                    switch act.estado {
                    case .buscando, .instalando: ProgressView().controlSize(.small)
                    case .disponible(let v):
                        Button("Actualizar") { act.instalar(v) }.buttonStyle(.borderedProminent).tint(.turquesa).disabled(store.borrando)
                    default: Button("Buscar ahora") { act.buscar(manual: true) }
                    }
                }
                .controlSize(.large)
                .padding(14)
            }
            if !act.notas.isEmpty { Tarjeta { NotasDeVersion(notas: act.notas).padding(16) } }
            Tarjeta {
                Interruptor("Avisar cuando haya una versión nueva de Sweeep", "Se mira en GitHub al abrir la app. No se instala nada hasta que pulses «Actualizar».", activo: $ajustes.buscarActualizaciones)
            }
        }
    }
}

// MARK: - Lista de apps

struct AjustesApps: View {
    @EnvironmentObject var ajustes: Ajustes

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Tarjeta {
                FilaAjuste("Una app está «sin usar» si no la abres en") {
                    Picker("Plazo", selection: $ajustes.mesesSinUso) {
                        ForEach(Ajustes.plazos, id: \.self) { m in Text(Ajustes.plazo(m)).tag(m) }
                    }
                    .labelsHidden().fixedSize()
                }
            }
            Text("Dónde busco apps").font(.headline).padding(.top, 4)
            Tarjeta {
                ForEach(Apps.carpetasFijas.map(\.path), id: \.self) { ruta in
                    FilaAjuste(Formato.ruta(URL(fileURLWithPath: ruta)), icono: "folder.fill", color: .turquesa) {
                        Text("Siempre").font(.caption).foregroundStyle(.secondary)
                    }
                    Raya()
                }
                ForEach(ajustes.carpetasApps, id: \.self) { ruta in
                    FilaAjuste(Formato.ruta(URL(fileURLWithPath: ruta)),
                               FileManager.default.fileExists(atPath: ruta) ? nil : "No disponible ahora", icono: "folder.fill", color: .turquesa) {
                        Button { ajustes.carpetasApps.removeAll { $0 == ruta } } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.borderless)
                            .help("Dejar de buscar apps aquí (no borra nada)")
                    }
                    Raya()
                }
                FilaAjuste("Añadir otra carpeta o disco") { Button("Añadir…") { ajustes.anadirCarpetasApps() } }
            }
            Apunte("Se miran esas carpetas y sus subcarpetas directas. Si una está en un disco externo desconectado, los datos de sus apps no salen como huérfanos.")
        }
    }
}

// MARK: - Al desinstalar

struct AjustesDesinstalar: View {
    @EnvironmentObject var ajustes: Ajustes

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Tarjeta {
                Interruptor("Quitar la app del Dock si estaba anclada", activo: $ajustes.quitarDelDock)
                Raya()
                Interruptor("Forzar el cierre si la app no se cierra", "Si está apagado y la app pide guardar cambios, Sweeep espera 15 s y, si sigue abierta, no toca nada suyo. Si está encendido, la cierra a la fuerza a los 5 s y se pierde lo que no hayas guardado.", activo: $ajustes.forzarCierre)
            }
            Apunte("Todo lo que se quita va a la Papelera, y puedes devolverlo a su sitio desde el Historial.")
        }
    }
}

// MARK: - Búsqueda

struct AjustesBusqueda: View {
    @EnvironmentObject var ajustes: Ajustes

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Restos de una app").font(.headline)
            Tarjeta {
                Interruptor("Usar las fichas de Homebrew", "Rutas exactas que deja cada app conocida. Se descargan de formulae.brew.sh y se actualizan cada semana.", activo: $ajustes.usarHomebrew)
                if ajustes.usarHomebrew {
                    Raya()
                    FilaAjuste("Fichas descargadas", ajustes.fechaHomebrew.map { "Actualizadas \(Formato.relativa.localizedString(for: $0, relativeTo: Date()))" } ?? "Todavía sin descargar") {
                        if ajustes.actualizandoHomebrew { ProgressView().controlSize(.small) }
                        Button("Actualizar ahora") { Homebrew.cargar(forzar: true) }.disabled(ajustes.actualizandoHomebrew)
                    }
                }
                Raya()
                Interruptor("Buscar también en la Librería de root", "Donde escriben algunos servicios del sistema. Pide la contraseña una vez cada vez que abres Sweeep.", activo: $ajustes.buscarEnRoot)
                Raya()
                Interruptor("Mostrar las extensiones del sistema, de red y VPN", activo: $ajustes.mostrarSistema)
            }
            Text("Restos huérfanos").font(.headline).padding(.top, 4)
            Tarjeta {
                Interruptor("Permisos de privacidad de apps que ya no existen", activo: $ajustes.huerfanosPermisos)
                Raya()
                Interruptor("Ítems de inicio de apps que ya no existen", "La primera vez macOS pedirá permiso para controlar «Eventos del Sistema».", activo: $ajustes.huerfanosInicio)
            }
        }
    }
}

// MARK: - Exclusiones

struct AjustesExclusiones: View {
    @EnvironmentObject var ajustes: Ajustes

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Tarjeta {
                if ajustes.exclusiones.isEmpty {
                    FilaAjuste("No hay ninguna", "Añade aquí lo que Sweeep no deba tocar nunca.") { EmptyView() }
                    Raya()
                }
                ForEach(ajustes.exclusiones, id: \.self) { ruta in
                    FilaAjuste(Formato.ruta(URL(fileURLWithPath: ruta)), icono: "nosign") {
                        Button { ajustes.exclusiones.removeAll { $0 == ruta } } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.borderless)
                            .help("Quitar de la lista")
                    }
                    Raya()
                }
                FilaAjuste("Añadir una carpeta o un archivo") { Button("Añadir…") { ajustes.anadirExclusiones() } }
            }
            Apunte("Lo que esté dentro de estas carpetas no aparecerá nunca en las listas ni se moverá a la Papelera. También puedes añadirlo con el clic derecho sobre cualquier resto, en «No tocar nunca».")
        }
    }
}

// MARK: - Permisos

/// Estado de los permisos que se pueden consultar sin que macOS pregunte nada.
final class EstadoPermisos: ObservableObject {
    enum Automatizacion { case comprobando, dado, denegado, sinPedir }
    @Published var automatizacion = Automatizacion.comprobando

    func comprobar() {
        Store.shared.comprobarAcceso()
        DispatchQueue.global(qos: .userInitiated).async {
            let destino = NSAppleEventDescriptor(bundleIdentifier: "com.apple.systemevents")
            let r = withExtendedLifetime(destino) {
                AEDeterminePermissionToAutomateTarget(destino.aeDesc, typeWildCard, typeWildCard, false)
            }
            let e: Automatizacion = r == noErr ? .dado : r == OSStatus(errAEEventNotPermitted) ? .denegado : .sinPedir
            DispatchQueue.main.async { self.automatizacion = e }
        }
    }
}

struct AjustesPermisos: View {
    @EnvironmentObject var store: Store
    @StateObject private var estado = EstadoPermisos()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Tarjeta {
                FilaAjuste("Acceso total al disco",
                           store.accesoTotal ? "Concedido." : "Falta. Sin él no puedo ver los contenedores ni los datos protegidos de otras apps. Actívalo para Sweeep en Ajustes del Sistema.",
                           icono: store.accesoTotal ? "checkmark.circle.fill" : "exclamationmark.triangle.fill", color: store.accesoTotal ? .green : .orange) {
                    Button("Abrir Ajustes") { store.abrirAjustesAcceso() }
                }
                Raya()
                FilaAjuste("Automatización", textoAutomatizacion, icono: iconoAutomatizacion, color: colorAutomatizacion) {
                    Button("Abrir Ajustes") { abrir(ItemsInicio.ajustesPermiso) }
                }
                Raya()
                FilaAjuste("Gestión de apps", "macOS no deja comprobarlo desde aquí. Si al desinstalar una app dice que no tiene permiso, actívalo para Sweeep.",
                           icono: "questionmark.circle.fill") {
                    Button("Abrir Ajustes") { abrir("x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") }
                }
            }
            HStack {
                Apunte("La contraseña del Mac solo se pide cuando hay que mover algo del sistema, y no se guarda.")
                Spacer(minLength: 8)
                Button("Volver a comprobar") { estado.comprobar() }
            }
        }
        .onAppear { estado.comprobar() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in estado.comprobar() }
    }

    var textoAutomatizacion: String {
        let para = "Para ver y quitar los ítems de inicio con «Eventos del Sistema»."
        switch estado.automatizacion {
        case .comprobando: return "Comprobando…"
        case .dado: return "Concedido. \(para)"
        case .denegado: return "Denegado. \(para)"
        case .sinPedir: return "\(para) macOS te lo preguntará la primera vez que haga falta."
        }
    }

    var iconoAutomatizacion: String {
        switch estado.automatizacion {
        case .dado: return "checkmark.circle.fill"
        case .denegado: return "exclamationmark.triangle.fill"
        default: return "circle.dashed"
        }
    }

    var colorAutomatizacion: Color {
        switch estado.automatizacion {
        case .dado: return .green
        case .denegado: return .orange
        default: return .secondary
        }
    }
}

// MARK: - Acerca de

struct AcercaDe: View {
    @Environment(\.colorScheme) var esquema

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96).accessibilityHidden(true)
                Marca(tamano: 30)
                Text("Versión \(Actualizador.versionActual)").foregroundStyle(.secondary)
                Text("Borra las apps enteras, con todo lo que dejan.").padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            if !NotasVersion.instalada.isEmpty {
                Tarjeta { NotasDeVersion(notas: NotasVersion.instalada).padding(16) }
            }
            Tarjeta {
                FilaAjuste("Código y versiones", "Sweeep es de código abierto.") { Button("Ver en GitHub") { NSWorkspace.shared.open(Actualizacion.web) } }
            }
            if let u = Bundle.main.url(forResource: esquema == .dark ? "yuskilabs-oscuro" : "yuskilabs-claro", withExtension: "svg"),
               let img = NSImage(contentsOf: u) {
                Image(nsImage: img).resizable().scaledToFit().frame(height: 30).accessibilityLabel("yuskilabs").padding(.top, 4)
            }
        }
    }
}
