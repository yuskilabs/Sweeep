import SwiftUI
import AppKit
import CoreText
import UniformTypeIdentifiers
import QuickLook

extension Color {
    /// Color de acento (el azul del remolino). Se llama «turquesa» por herencia de SinRastro.
    static let turquesa = Color(red: 0.04, green: 0.52, blue: 1.0)
    static let marcaAzulOscuro = Color(red: 0.12, green: 0.28, blue: 0.84)
    static let marcaAzul = Color(red: 0.04, green: 0.52, blue: 1.0)
    static let marcaTurquesa = Color(red: 0.18, green: 0.70, blue: 0.78)
}

/// El remolino sin recuadro (vale para fondo claro y oscuro). `tamano` es el alto.
struct Logo: View {
    var tamano: CGFloat = 24

    var body: some View {
        Group {
            if let img = NSImage(named: "Logo") {
                Image(nsImage: img).resizable().interpolation(.high).antialiased(true)
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(nsImage: NSApp.applicationIconImage).resizable()
                    .aspectRatio(contentMode: .fit)
            }
        }
        .frame(height: tamano)
    }
}

/// «Sweeep» con el remolino, como en la marca. Va como imagen (versión clara u oscura) porque
/// las tres «e» son un trazo enlazado dibujado a mano que ninguna fuente tiene.
struct Marca: View {
    var tamano: CGFloat = 24

    var body: some View {
        MarcaCompleta(alto: tamano * 1.4)
    }
}

struct ContentView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationSplitView {
            BarraLateral()
                .navigationSplitViewColumnWidth(min: 340, ideal: 360, max: 420)
        } detail: {
            VStack(spacing: 0) {
                if !store.accesoTotal { AvisoAcceso() }
                switch store.modo {
                case .resumen: VistaResumen()
                case .apps: DetalleApp()
                case .huerfanos: VistaHuerfanos()
                case .limpieza: VistaLimpieza()
                case .arranque: VistaArranque()
                case .espacio: VistaEspacio()
                case .actualizaciones: VistaNovedades()
                case .extensiones: VistaExtensiones()
                case .historial: VistaHistorial()
                }
            }
            .frame(minWidth: 600)
            .navigationTitle("")
        }
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            store.recibirArrastre(providers)
        }
        .confirmationDialog(store.tituloConfirmacion,
                            isPresented: $store.confirmando,
                            titleVisibility: .visible) {
            Button(store.accion == .restablecer && store.modo == .apps ? "Restablecer" : "Mover a la Papelera",
                   role: .destructive) { store.borrarConfirmado() }
            if store.ofrecerCopia {
                // La hoja no puede salir hasta que se cierre este aviso.
                Button("Guardar antes una copia…") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { CopiasStore.shared.prepararGuardar(luegoBorrar: true) }
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(store.textoConfirmacion)
        }
        .modifier(HojaCopias())
        .alert(store.mensaje?.titulo ?? "",
               isPresented: Binding(get: { store.mensaje != nil }, set: { if !$0 { store.mensaje = nil } })) {
            Button("Aceptar") { store.mensaje = nil }
        } message: {
            Text(store.mensaje?.texto ?? "")
        }
        .frame(minWidth: 960, minHeight: 560)
    }
}

// MARK: - Barra lateral

struct BarraLateral: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ajustes: Ajustes   // el filtro depende del plazo de «sin usar»

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Marca()
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 8)

            SelectorModo()
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            if store.modo == .apps {
                HStack(spacing: 6) {
                    CampoBusqueda()
                    Picker("", selection: $store.orden) {
                        ForEach(Store.Orden.allCases) { o in Text(o.rawValue).tag(o) }
                    }
                    .labelsHidden()
                    .frame(width: 112)
                    .help("Ordenar la lista")
                    Menu {
                        Picker("Mostrar", selection: $store.filtro) {
                            ForEach(Store.Filtro.allCases) { f in Text(f.titulo).tag(f) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Image(systemName: store.filtro == .todas ? "line.3.horizontal.decrease.circle"
                                                                 : "line.3.horizontal.decrease.circle.fill")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .foregroundColor(store.filtro == .todas ? .secondary : .turquesa)
                    .help("Filtrar: apps solo para Intel, sin usar o duplicadas")
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
                if store.cargandoApps {
                    Spacer()
                    ProgressView("Leyendo apps…")
                    Spacer()
                } else {
                    List(selection: $store.seleccionadas) {
                        ForEach(store.appsFiltradas) { a in
                            FilaApp(app: a, orden: store.orden)
                                .tag(a.id)
                                .contextMenu {
                                    Button("Mostrar en el Finder") { NSWorkspace.shared.activateFileViewerSelecting([a.url]) }
                                }
                        }
                    }
                    .listStyle(.sidebar)
                }
                Text(store.completandoApps ? "Calculando tamaños y uso…"
                     : store.calculandoDatos && store.orden == .total ? "Calculando lo que ocupan los datos…"
                     : store.filtro != .todas ? store.resumenFiltro
                     : "⌘ clic para elegir varias. También puedes arrastrar apps aquí o al Dock.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
            } else if store.modo == .resumen {
                TextoLateral(icono: "wand.and.stars",
                             texto: "Un vistazo a todo el Mac: qué puedes limpiar, qué apps no usas y cuáles se han quedado atrás.")
            } else if store.modo == .limpieza {
                TextoLateral(icono: "sparkles",
                             texto: "Cachés y registros de tus apps, herramientas de desarrollo e IA, instaladores y descargas a medias. No toca ajustes ni datos.")
            } else if store.modo == .espacio {
                TextoLateral(icono: "chart.bar.xaxis",
                             texto: "Las cachés vuelven a crecer. Lo que de verdad libera espacio son las carpetas y los archivos grandes que ya no usas.")
            } else if store.modo == .actualizaciones {
                TextoLateral(icono: "arrow.down.app",
                             texto: "Las apps que no se actualizan solas se quedan con fallos ya corregidos. Aquí ves cuáles y dónde actualizarlas.")
            } else if store.modo == .extensiones {
                TextoLateral(icono: "puzzlepiece.extension",
                             texto: "Complementos que las apps añaden a macOS y extensiones de tus navegadores. Las de navegador solo se enseñan.")
            } else if store.modo == .arranque {
                TextoLateral(icono: "power",
                             texto: "Agentes, servicios e ítems de inicio de otras apps. Puedes desactivarlos sin borrarlos, verlos en el Finder o mandarlos a la Papelera.")
            } else if store.modo == .huerfanos {
                TextoLateral(icono: "questionmark.folder",
                             texto: "Busca restos de apps que ya no están instaladas, por ejemplo las que borraste arrastrándolas a la Papelera.")
            } else {
                TextoLateral(icono: "clock.arrow.circlepath",
                             texto: "Lo que Sweeep ha movido a la Papelera. Mientras no la vacíes, puedes devolverlo a su sitio.")
            }
            AvisoActualizacion()
            BotonAjustes()
                .padding(10)
        }
    }
}

/// Aviso de versión nueva, al pie de la barra lateral.
struct AvisoActualizacion: View {
    @ObservedObject var act = Actualizador.shared
    @EnvironmentObject var store: Store

    var body: some View {
        switch act.estado {
        case .disponible(let v):
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill").foregroundColor(.turquesa)
                Text("Sweeep \(v) disponible").font(.callout).lineLimit(1)
                Spacer()
                Button("Actualizar") { act.instalar(v) }
                    .controlSize(.small)
                    .disabled(store.borrando)
                    .help("Descarga la versión nueva, comprueba su firma y vuelve a abrir Sweeep. La anterior va a la Papelera.")
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
        case .instalando(let v):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Instalando Sweeep \(v)…").font(.callout)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
        default: EmptyView()
        }
    }
}

/// Las pestañas, en filas de tres.
struct SelectorModo: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let columnas = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)
        LazyVGrid(columns: columnas, spacing: 4) {
            ForEach(Store.Modo.allCases) { m in
                let activo = store.modo == m
                Button { store.modo = m } label: {
                    Text(m.rawValue)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(activo ? Color.turquesa : Color.primary.opacity(0.07)))
                        .foregroundColor(activo ? .white : .primary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(activo ? .isSelected : [])
            }
        }
    }
}

/// Buscador de apps. ⌘F pone el cursor aquí.
struct CampoBusqueda: View {
    @EnvironmentObject var store: Store
    @FocusState private var enfocado: Bool

    var body: some View {
        TextField("Buscar app (⌘F)", text: $store.busqueda)
            .textFieldStyle(.roundedBorder)
            .focused($enfocado)
            .onChange(of: store.pedirFocoBusqueda) { _ in enfocar() }
            .onAppear { if store.focoPendiente { enfocar() } }
    }

    func enfocar() {
        store.focoPendiente = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { enfocado = true }
    }
}

struct FilaApp: View {
    @EnvironmentObject var store: Store
    let app: AppInfo
    let orden: Store.Orden

    var body: some View {
        HStack(spacing: 9) {
            IconoArchivo(app.url.path)
                .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(app.nombreVisible).lineLimit(1)
                    if app.arquitectura == .intel {
                        Text("Intel")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.orange)
                            .help("Solo para Intel: funciona con Rosetta y dejará de abrirse a partir de macOS 28")
                    }
                    if !copias.isEmpty {
                        Text("Duplicada")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .help("Otra copia: " + copias.map { Formato.ruta($0.url) + ($0.version.isEmpty ? "" : " (\($0.version))") }.joined(separator: ", "))
                    }
                }
                if store.filtro == .duplicadas {
                    Text(Formato.ruta(app.url.deletingLastPathComponent()) + (app.version.isEmpty ? "" : " · \(app.version)"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else if orden != .nombre || store.filtro == .olvidadas {
                    Text(detalle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 1)
    }

    var copias: [AppInfo] { store.otrasCopias(app) }

    var detalle: String {
        let t = app.tamano.map { Formato.tamano($0) } ?? "…"
        if orden == .total {
            let d = app.tamanoDatos.map { Formato.tamano($0) } ?? "…"
            return "\(app.tamanoTotal.map { Formato.tamano($0) } ?? "…") en total · app \(t) + datos \(d)"
        }
        return orden == .tamano ? "\(t) · \(Formato.uso(app.ultimoUso))" : "\(Formato.uso(app.ultimoUso)) · \(t)"
    }
}

struct BotonAjustes: View {
    var body: some View {
        Group {
            if #available(macOS 14.0, *) {
                SettingsLink {
                    Label("Ajustes", systemImage: "gearshape")
                        .frame(maxWidth: .infinity)
                }
            } else {
                Button {
                    NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                } label: {
                    Label("Ajustes", systemImage: "gearshape")
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .controlSize(.large)
    }
}

struct TextoLateral: View {
    let icono: String
    let texto: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icono).font(.system(size: 30)).foregroundStyle(.secondary)
            Text(texto).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
        }
        .padding(16)
        .padding(.top, 20)
    }
}

// MARK: - Aviso de Acceso total al disco

struct AvisoAcceso: View {
    @EnvironmentObject var store: Store
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.lock.fill").foregroundColor(.orange)
            Text("Sin **Acceso total al disco** no puedo ver los contenedores ni los datos protegidos de otras apps.")
                .font(.callout)
            Spacer()
            Button("Abrir Ajustes") { store.abrirAjustesAcceso() }
            Button("Comprobar") { store.comprobarAcceso() }
        }
        .padding(10)
        .background(Color.orange.opacity(0.12))
    }
}

// MARK: - Detalle de una o varias apps

struct DetalleApp: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if store.seleccionadas.isEmpty {
            Bienvenida()
        } else {
            VStack(spacing: 0) {
                Cabecera()
                Divider()
                if store.analizando {
                    Spacer()
                    ProgressView(store.varias ? "Buscando restos de \(store.seleccionadas.count) apps…" : "Buscando restos…")
                    Spacer()
                } else {
                    ListaRestos(restos: store.restosVisibles, marcados: $store.marcados, porDueno: store.varias)
                }
                Divider()
                BarraAccion(restos: store.restosVisibles, marcados: $store.marcados, modo: .apps)
            }
        }
    }
}

struct Cabecera: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                if let app = store.appActual {
                    IconoArchivo(app.url.path)
                        .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.nombreVisible).font(.title2.bold())
                        Text(app.version.isEmpty ? app.bundleID : "Versión \(app.version) · \(app.bundleID)")
                            .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        Text(lineaExtra(app)).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                } else {
                    HStack(spacing: -14) {
                        ForEach(store.appsSeleccionadas.prefix(6)) { a in
                            IconoArchivo(a.url.path).frame(width: 46, height: 46)
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(store.seleccionadas.count) apps").font(.title2.bold())
                        Text(store.appsSeleccionadas.map(\.nombreVisible).joined(separator: ", "))
                            .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    Picker("", selection: $store.accion) {
                        ForEach(Store.Accion.allCases) { a in Text(a.rawValue).tag(a) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 230)
                    HStack(spacing: 8) {
                        if let app = store.appActual {
                            Button { NSWorkspace.shared.activateFileViewerSelecting([app.url]) } label: {
                                Label("Mostrar", systemImage: "magnifyingglass")
                            }
                            Button { CopiasStore.shared.prepararGuardar() } label: {
                                Label("Guardar copia…", systemImage: "archivebox")
                            }
                            .disabled(!store.sePuedeCopiar)
                            .help("Guarda sus ajustes y datos en un archivo para restaurarlos más adelante")
                        }
                        Button { store.reanalizar() } label: {
                            Label("Volver a buscar", systemImage: "arrow.clockwise")
                        }
                        .disabled(store.analizando)
                    }
                    .controlSize(.small)
                    .fixedSize()
                }
            }
            .padding(16)
            if store.appActual != nil { TarjetaSeguridad(ficha: store.ficha) }
            if store.accion == .restablecer {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.counterclockwise.circle.fill").foregroundColor(.turquesa)
                    Text("Restablecer borra sus datos y ajustes. La app se queda instalada y se abrirá como recién instalada.")
                        .font(.callout)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.turquesa.opacity(0.10))
            }
            if let app = store.appActual, let otra = store.otrasCopias(app).first {
                HStack(spacing: 8) {
                    Image(systemName: "square.on.square").foregroundColor(.turquesa)
                    Text("Tienes otra copia de esta app en \(Formato.ruta(otra.url))\(otra.version.isEmpty ? "" : " (versión \(otra.version))"). Sus datos y ajustes se quedan sin marcar porque los usa también la otra copia.")
                        .font(.callout)
                    Spacer()
                    Button("Ver la otra") { store.seleccionadas = [otra.id] }
                        .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.turquesa.opacity(0.10))
            }
            if let app = store.appActual, app.arquitectura == .intel {
                HStack(spacing: 8) {
                    Image(systemName: "cpu").foregroundColor(.orange)
                    Text("Esta app solo es para Intel y funciona gracias a Rosetta. Dejará de abrirse a partir de macOS 28: busca si hay versión para Apple Silicon o una alternativa.")
                        .font(.callout)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.12))
            }
        }
    }

    func lineaExtra(_ app: AppInfo) -> String {
        var partes: [String] = []
        if let t = app.teamID { partes.append("Team ID \(t)") }
        if let s = app.tamano { partes.append(Formato.tamano(s) + (app.tamanoDatos.map { " + \(Formato.tamano($0)) de datos" } ?? "")) }
        partes.append(Formato.uso(app.ultimoUso))
        if Homebrew.ficha(app) != nil { partes.append("con ficha de Homebrew") }
        return partes.joined(separator: " · ")
    }
}

/// Logo con el nombre (como el banner), en versión clara u oscura.
struct MarcaCompleta: View {
    @Environment(\.colorScheme) var esquema
    var alto: CGFloat = 90

    var body: some View {
        let nombre = esquema == .dark ? "SweeepOscuro" : "SweeepClaro"
        return Group {
            if let img = NSImage(named: nombre) {
                Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                Logo(tamano: alto)
            }
        }
        .frame(height: alto)
    }
}

struct Bienvenida: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            MarcaCompleta(alto: 92)
                .padding(.bottom, 10)
            Text("Elige una o varias apps, o arrástralas aquí").font(.title3)
            Text("Sweeep busca sus preferencias, contenedores, agentes de arranque, cachés, permisos, recibos de instalación y demás restos, y lo manda todo a la Papelera.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            if store.numeroIntel > 0 && store.filtro != .intel {
                Button {
                    store.filtro = .intel
                } label: {
                    Label(store.numeroIntel == 1 ? "1 app solo para Intel: dejará de abrirse en macOS 28"
                                                 : "\(store.numeroIntel) apps solo para Intel: dejarán de abrirse en macOS 28",
                          systemImage: "cpu")
                }
                .buttonStyle(.link)
                .foregroundColor(.orange)
                .padding(.top, 6)
            }
            let repetidas = Set(store.apps.filter { store.duplicadas.contains($0.id) }.map { $0.bundleID.lowercased() }).count
            if repetidas > 0 && store.filtro != .duplicadas {
                Button {
                    store.filtro = .duplicadas
                } label: {
                    Label(repetidas == 1 ? "1 app repetida en varios sitios" : "\(repetidas) apps repetidas en varios sitios",
                          systemImage: "square.on.square")
                }
                .buttonStyle(.link)
            }
            Button { CopiasStore.shared.elegirCopia() } label: { Label("Restaurar una copia de seguridad…", systemImage: "archivebox") }
                .buttonStyle(.link)
                .padding(.top, 6)
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Lista de restos

struct GrupoRestos: Identifiable {
    let id: String
    let titulo: String
    let icono: String
    let restos: [Resto]
    var total: Int64 { restos.sinAnidados.reduce(0) { $0 + $1.tamano } }
}

struct ListaRestos: View {
    @EnvironmentObject var store: Store
    let restos: [Resto]
    @Binding var marcados: Set<String>
    let porDueno: Bool
    var ordenTamano = false     // grupos del que más ocupa al que menos
    var ordenGrupos: [String] = []   // orden fijo de los grupos; dentro, del que más ocupa al que menos (Limpieza)

    var grupos: [GrupoRestos] {
        if porDueno {
            let dic = Dictionary(grouping: restos) { $0.dueno ?? "?" }
            let total: (String) -> Int64 = { k in dic[k]!.reduce(Int64(0)) { $0 + $1.tamano } }
            if !ordenGrupos.isEmpty {
                let pos: (String) -> Int = { ordenGrupos.firstIndex(of: $0) ?? Int.max }
                return dic.keys.sorted { pos($0) < pos($1) }.map { k in
                    GrupoRestos(id: k, titulo: k, icono: Limpieza.iconoGrupo(k),
                                restos: dic[k]!.sorted { $0.tamano > $1.tamano })
                }
            }
            let claves = ordenTamano
                ? dic.keys.sorted { total($0) > total($1) }
                : dic.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            return claves.map { k in
                GrupoRestos(id: k, titulo: k, icono: "square.stack.3d.up", restos: dic[k]!.sorted {
                    $0.categoria != $1.categoria ? $0.categoria < $1.categoria : $0.id < $1.id
                })
            }
        }
        let dic = Dictionary(grouping: restos) { $0.categoria }
        return dic.keys.sorted().map { c in
            GrupoRestos(id: "\(c.rawValue)", titulo: c.titulo, icono: c.icono, restos: dic[c]!)
        }
    }

    var body: some View {
        if restos.isEmpty {
            VStack {
                Spacer()
                Text("No hay restos").foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            List {
                ForEach(grupos) { g in
                    Section {
                        ForEach(g.restos) { r in
                            FilaResto(resto: r, marcado: Binding(
                                get: { marcados.contains(r.id) },
                                set: { v in if v { marcados.insert(r.id) } else { marcados.remove(r.id) } }))
                            .contextMenu { MenuResto(resto: r, marcados: $marcados) }
                        }
                    } header: {
                        CabeceraGrupo(grupo: g, marcados: $marcados)
                    }
                }
            }
            .listStyle(.inset)
            .quickLookPreview($store.vistaRapida)
        }
    }
}

/// Menú del clic derecho de un resto.
struct MenuResto: View {
    @EnvironmentObject var store: Store
    let resto: Resto
    @Binding var marcados: Set<String>

    var body: some View {
        let archivo = resto.esArchivo && !resto.deRoot
        Button("Vista rápida") { store.vistaRapida = resto.url }
            .disabled(!archivo)
        Button("Mostrar en el Finder") { NSWorkspace.shared.activateFileViewerSelecting([resto.url]) }
            .disabled(!archivo && !resto.enFinder)
        Button("Copiar ruta") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(resto.esArchivo || resto.enFinder ? resto.url.path : (resto.titulo ?? resto.url.path), forType: .string)
        }
        if resto.esArchivo && !resto.soloInfo {
            Divider()
            Button("No tocar nunca (excluir)") { store.excluir(resto) }
        }
    }
}

struct CabeceraGrupo: View {
    let grupo: GrupoRestos
    @Binding var marcados: Set<String>

    var body: some View {
        let borrables = grupo.restos.filter { !$0.soloInfo }
        let todos = !borrables.isEmpty && borrables.allSatisfy { marcados.contains($0.id) }
        return HStack {
            Label(grupo.titulo, systemImage: grupo.icono)
            Spacer()
            if !borrables.isEmpty {
                Button(todos ? "Desmarcar" : "Marcar") {
                    let ids = borrables.map(\.id)
                    if todos { marcados.subtract(ids) } else { marcados.formUnion(ids) }
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
            // Los grupos solo informativos (extensiones de navegador) no miden nada.
            if !borrables.isEmpty || grupo.total > 0 { Text(Formato.tamano(grupo.total)).monospacedDigit() }
        }
    }
}

struct FilaResto: View {
    @EnvironmentObject var store: Store
    let resto: Resto
    @Binding var marcado: Bool

    var body: some View {
        HStack(spacing: 10) {
            if resto.soloInfo {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(.orange)
                    .frame(width: 16)
                    .help("Solo informativo: no se borra desde aquí")
            } else {
                Toggle("", isOn: $marcado)
                    .labelsHidden()
                    .toggleStyle(.checkbox)
            }
            if let i = resto.icono {
                IconoArchivo(i)
                    .frame(width: 22, height: 22)
            } else if resto.esArchivo {
                IconoArchivo(resto.url.path)
                    .frame(width: 18, height: 18)
            } else {
                Image(systemName: resto.categoria.icono)
                    .foregroundStyle(.secondary)
                    .frame(width: 18, height: 18)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(resto.titulo ?? resto.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text(resto.detalle ?? Formato.ruta(resto.url.deletingLastPathComponent()))
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                Text(resto.motivo)
                    .font(.caption2).foregroundStyle(.secondary)
                    .lineLimit(1)
                if resto.abierta {
                    Label("Está abierta", systemImage: "circle.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .labelStyle(.titleAndIcon)
                        .imageScale(.small)
                }
                if let aviso = resto.aviso {
                    Label(aviso, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundColor(.orange)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            if let a = resto.ajustesURL, let u = URL(string: a) {
                Button("Abrir Ajustes") { NSWorkspace.shared.open(u) }
                    .controlSize(.small)
            }
            if resto.requiereAdmin || resto.deRoot {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.secondary)
                    .help("Es del sistema: hará falta tu contraseña")
            }
            if !resto.soloInfo {
                Insignia(confianza: resto.confianza, compartido: resto.compartido, etiqueta: resto.etiqueta)
            }
            Text(resto.esArchivo || resto.deRoot ? Formato.tamano(resto.tamano) : "")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 78, alignment: .trailing)
            Button { NSWorkspace.shared.activateFileViewerSelecting([resto.url]) } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Mostrar en el Finder")
            .disabled(!(resto.esArchivo || resto.enFinder) || resto.deRoot)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if resto.esArchivo && !resto.deRoot { store.vistaRapida = resto.url }
        }
    }
}

struct Insignia: View {
    let confianza: Confianza
    let compartido: Bool
    var etiqueta: String? = nil

    var body: some View {
        let (texto, color): (String, Color) = compartido ? ("Compartido", .gray) : etiqueta.map { ($0, Color.orange) } ?? {
            switch confianza {
            case .seguro: return ("Seguro", .green)
            case .probable: return ("Probable", .blue)
            case .dudoso: return ("Dudoso", .orange)
            }
        }()
        return Text(texto)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.18))
            .foregroundColor(color)
            .clipShape(Capsule())
            .help(compartido ? "Puede ser de otra app del mismo fabricante: no se marca por defecto" : "Nivel de confianza")
    }
}

// MARK: - Barra inferior

struct BotonMarcar: View {
    let titulo: String
    let icono: String
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            HStack(spacing: 7) {
                Image(systemName: icono)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.turquesa)
                Text(titulo)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.primary.opacity(0.10), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct BarraAccion: View {
    @EnvironmentObject var store: Store
    let restos: [Resto]
    @Binding var marcados: Set<String>
    let modo: Store.Modo

    /// Si no cabe entera, pasa a la versión corta: nunca se parte el texto.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            barra(corta: false)
            barra(corta: true)
        }
    }

    func barra(corta: Bool) -> some View {
        let borrables = restos.filter { !$0.soloInfo }
        let sel = borrables.filter { marcados.contains($0.id) }.sinAnidados
        let total = sel.reduce(Int64(0)) { $0 + $1.tamano }
        let restablecer = modo == .apps && store.accion == .restablecer
        let cifra = Font.system(size: corta ? 22 : 28, weight: .bold, design: .rounded)
        return HStack(spacing: corta ? 8 : 12) {
            BotonMarcar(titulo: corta ? "Todo" : "Marcar todo", icono: "checkmark.square.fill") {
                marcados.formUnion(borrables.map(\.id))
            }
            .help("Marcar todo")
            .disabled(borrables.isEmpty)
            BotonMarcar(titulo: corta ? "Nada" : "Desmarcar todo", icono: "square") {
                marcados.subtract(borrables.map(\.id))
            }
            .help("Desmarcar todo")
            .disabled(sel.isEmpty)
            Button { store.copiarLista(restos, marcados: marcados, modo: modo) } label: {
                let icono = store.listaCopiada ? "checkmark" : "doc.on.doc"
                if corta { Image(systemName: icono) } else { Label(store.listaCopiada ? "Copiada" : "Copiar lista", systemImage: icono) }
            }
            .buttonStyle(.borderless)
            .help("Copia la lista de restos como texto, con rutas y tamaños")
            .disabled(restos.isEmpty)

            Spacer(minLength: 0)

            if store.borrando { ProgressView().controlSize(.small) }

            HStack(spacing: corta ? 12 : 18) {
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(sel.count)")
                            .font(cifra)
                            .monospacedDigit()
                        Text("de \(borrables.count)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Text(sel.count == 1 ? "elemento" : "elementos")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Rectangle()
                    .fill(Color.secondary.opacity(0.25))
                    .frame(width: 1, height: 38)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Formato.tamano(total))
                        .font(cifra)
                        .monospacedDigit()
                        .foregroundStyle(LinearGradient(colors: [Color.turquesa, Color.turquesa.opacity(0.7)],
                                                        startPoint: .top, endPoint: .bottom))
                    Text("a liberar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .fixedSize()
            .padding(.horizontal, corta ? 12 : 18)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.turquesa.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.turquesa.opacity(0.35), lineWidth: 1)
            )

            Button(role: .destructive) { store.pedirConfirmacion(modo) } label: {
                Label(restablecer ? "Restablecer" : corta ? "A la Papelera" : "Mover a la Papelera",
                      systemImage: restablecer ? "arrow.counterclockwise" : "trash")
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(restablecer ? Color.turquesa : .red)
            .disabled(sel.isEmpty || store.borrando || store.analizando || store.buscandoHuerfanos || store.buscandoLimpieza || store.buscandoExtensiones)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Huérfanos

struct VistaHuerfanos: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Restos huérfanos").font(.title2.bold())
                    Text("Archivos, permisos e ítems de inicio de apps que ya no están instaladas en este Mac.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { store.buscarHuerfanos() } label: {
                    Label(store.huerfanosBuscados ? "Volver a buscar" : "Buscar", systemImage: "magnifyingglass")
                }
                .controlSize(.large)
                .disabled(store.buscandoHuerfanos || store.cargandoApps)
            }
            .padding(16)
            Divider()
            if store.buscandoHuerfanos {
                Spacer()
                ProgressView("Buscando restos huérfanos…")
                Spacer()
            } else if !store.huerfanosBuscados {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "questionmark.folder").font(.system(size: 46)).foregroundStyle(.secondary)
                    Text("Pulsa «Buscar» para revisar la Librería.").foregroundStyle(.secondary)
                    Text("Se agrupan por el identificador de la app a la que pertenecían. Revisa la lista antes de borrar.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ListaRestos(restos: store.huerfanos, marcados: $store.marcadosHuerfanos, porDueno: true)
            }
            Divider()
            BarraAccion(restos: store.huerfanos, marcados: $store.marcadosHuerfanos, modo: .huerfanos)
        }
    }
}

// MARK: - Limpieza

struct VistaLimpieza: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Limpieza").font(.title2.bold())
                    Text("Cachés, registros, instaladores olvidados y descargas a medias. Lo que cuesta recuperar sale sin marcar.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if store.reparando != nil { ProgressView().controlSize(.small) }
                Menu {
                    ForEach(Reparacion.allCases) { r in
                        Button { store.repararPedido = r } label: { Label(r.rawValue, systemImage: r.icono) }
                    }
                } label: {
                    Label("Reparar", systemImage: "wrench.and.screwdriver")
                }
                .fixedSize()
                .help("Arreglos concretos de macOS: «Abrir con», iconos, Vista rápida y Spotlight")
                .disabled(store.reparando != nil || store.borrando)
                .confirmationDialog(store.repararPedido?.rawValue ?? "",
                                    isPresented: Binding(get: { store.repararPedido != nil }, set: { if !$0 { store.repararPedido = nil } }),
                                    titleVisibility: .visible, presenting: store.repararPedido) { r in
                    Button("Reparar") { store.reparar(r) }
                    Button("Cancelar", role: .cancel) {}
                } message: { r in
                    Text(r.explicacion)
                }
                Button { store.buscarLimpieza() } label: {
                    Label(store.limpiezaBuscada ? "Volver a buscar" : "Buscar", systemImage: "magnifyingglass")
                }
                .controlSize(.large)
                .disabled(store.buscandoLimpieza || store.cargandoApps)
            }
            .padding(16)
            Divider()
            if store.buscandoLimpieza {
                Spacer()
                ProgressView("Calculando cachés, registros e instaladores…")
                Spacer()
            } else if !store.limpiezaBuscada {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "sparkles").font(.system(size: 46)).foregroundStyle(.secondary)
                    Text("Pulsa «Buscar» para ver cuánto espacio puedes recuperar.").foregroundStyle(.secondary)
                    Text("Las cachés se vuelven a crear solas cuando la app las necesita. Las copias del iPhone, los adjuntos de Mail y los instaladores que no reconozco salen sin marcar.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ListaRestos(restos: store.limpieza, marcados: $store.marcadosLimpieza, porDueno: true, ordenGrupos: Limpieza.grupos)
                if store.limpieza.contains(where: { $0.abierta }) {
                    Divider()
                    Label("Las apps abiertas se limpian sin cerrarlas: no pasa nada, porque vuelven a crear su caché. El espacio se libera del todo cuando las cierres y vacíes la Papelera.",
                          systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }
            }
            Divider()
            BarraAccion(restos: store.limpieza, marcados: $store.marcadosLimpieza, modo: .limpieza)
        }
    }
}

// MARK: - Historial

struct VistaHistorial: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Historial").font(.title2.bold())
                Spacer()
                Button {
                    NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
                } label: { Label("Abrir la Papelera", systemImage: "trash") }
                Button("Vaciar historial") { store.borrarHistorial() }
                    .disabled(store.historial.isEmpty)
            }
            .padding(16)
            Divider()
            if store.historial.isEmpty {
                VStack { Spacer(); Text("Todavía no has desinstalado nada con Sweeep.").foregroundStyle(.secondary); Spacer() }
                    .frame(maxWidth: .infinity)
            } else {
                List {
                    ForEach(Array(store.historial.reversed())) { e in
                        FilaHistorial(entrada: e)
                    }
                }
                .listStyle(.inset)
            }
        }
    }
}

struct FilaHistorial: View {
    @EnvironmentObject var store: Store
    let entrada: EntradaHistorial

    var body: some View {
        let e = entrada
        let restaurable = store.sePuedeRestaurar(e)
        return DisclosureGroup {
            ForEach(Array(e.elementos.enumerated()), id: \.offset) { _, p in
                Text(p.hasPrefix("/") ? Formato.ruta(URL(fileURLWithPath: p)) : p)
                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.app).bold()
                    Text(Formato.fecha.string(from: e.fecha)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(e.elementos.count) \(e.elementos.count == 1 ? "elemento" : "elementos") · \(Formato.tamano(e.bytes))")
                    .monospacedDigit().foregroundStyle(.secondary)
                if e.restaurado == true {
                    Label("Devuelto", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.turquesa)
                } else {
                    Button {
                        store.restaurar(e)
                    } label: {
                        Label("Devolver a su sitio", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(!restaurable || store.borrando)
                    .help(restaurable ? "Saca de la Papelera lo que movió Sweeep y lo deja donde estaba" : "Ya no está en la Papelera")
                }
            }
        }
    }
}

// MARK: - Arranque

struct VistaArranque: View {
    @EnvironmentObject var store: Store

    func buscarSiHaceFalta() {
        if !store.arranqueBuscado && !store.buscandoArranque && !store.cargandoApps { store.buscarArranque() }
    }

    var grupos: [(ElementoArranque.Tipo, [ElementoArranque])] {
        let dic = Dictionary(grouping: store.arranque) { $0.tipo }
        return dic.keys.sorted().map { t in
            (t, dic[t]!.sorted { $0.nombre.localizedCaseInsensitiveCompare($1.nombre) == .orderedAscending })
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Arranque").font(.title2.bold())
                    Text("Lo que se abre al iniciar sesión o se queda funcionando en segundo plano. Desactívalo sin borrarlo, o mándalo a la Papelera.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { store.buscarArranque() } label: {
                    Label("Volver a buscar", systemImage: "arrow.clockwise")
                }
                .controlSize(.large)
                .disabled(store.buscandoArranque || store.cargandoApps)
            }
            .padding(16)
            Divider()
            if store.arranqueSinItems && !store.buscandoArranque {
                HStack {
                    Label(ItemsInicio.sinPermiso, systemImage: "exclamationmark.triangle").font(.callout)
                    Spacer()
                    Button("Abrir Ajustes") { if let u = URL(string: ItemsInicio.ajustesPermiso) { NSWorkspace.shared.open(u) } }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                Divider()
            }
            if store.buscandoArranque || !store.arranqueBuscado {
                Spacer()
                ProgressView("Buscando agentes, servicios e ítems de inicio…")
                Spacer()
            } else if store.arranque.isEmpty && store.perfiles.isEmpty {
                Spacer()
                Text("No hay nada de otras apps que arranque solo.").foregroundStyle(.secondary)
                Spacer()
            } else {
                List {
                    ForEach(grupos, id: \.0) { g in
                        Section {
                            ForEach(g.1) { e in FilaArranque(e: e) }
                        } header: {
                            Label(g.0.titulo, systemImage: g.0.icono)
                        }
                    }
                    if !store.perfiles.isEmpty {
                        Section {
                            ForEach(store.perfiles) { p in
                                HStack(spacing: 10) {
                                    Image(systemName: "checkmark.seal").resizable().scaledToFit()
                                        .foregroundStyle(.secondary).padding(3).frame(width: 26, height: 26)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(p.nombre).lineLimit(1)
                                        Text(p.organizacion.isEmpty ? p.identificador : "\(p.organizacion) · \(p.identificador)")
                                            .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                            .textSelection(.enabled)
                                    }
                                    Spacer()
                                    Text(p.deSistema ? "Para todo el Mac" : "Tu usuario").font(.caption2).foregroundStyle(.secondary)
                                    Button("Abrir Ajustes") {
                                        if let u = URL(string: Perfiles.ajustesURL) { NSWorkspace.shared.open(u) }
                                    }
                                    .controlSize(.small)
                                }
                                .padding(.vertical, 2)
                            }
                        } header: {
                            Label("Perfiles de configuración (se quitan en Ajustes)", systemImage: "checkmark.seal")
                        }
                    }
                }
                .listStyle(.inset)
                .quickLookPreview($store.vistaRapida)
                Divider()
                Label("Desactivar no borra nada: el agente deja de arrancar hasta que lo vuelvas a activar. También sale como desactivado lo que apagaste en Ajustes › Ítems de inicio. Lo de Apple no sale en la lista. Para ver los perfiles de todo el Mac, activa la Librería de root en Ajustes.",
                      systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onAppear(perform: buscarSiHaceFalta)
        .onChange(of: store.cargandoApps) { _ in buscarSiHaceFalta() }
        .confirmationDialog(store.arranqueABorrar.map { $0.tipo == .itemInicio ? "¿Quitar «\($0.nombre)» de los ítems de inicio?" : "¿Mover «\($0.etiqueta)» a la Papelera?" } ?? "",
                            isPresented: Binding(get: { store.arranqueABorrar != nil }, set: { if !$0 { store.arranqueABorrar = nil } }),
                            titleVisibility: .visible) {
            Button(store.arranqueABorrar?.tipo == .itemInicio ? "Quitar" : "Mover a la Papelera", role: .destructive) {
                if let e = store.arranqueABorrar { store.borrarArranque(e) }
                store.arranqueABorrar = nil
            }
            Button("Cancelar", role: .cancel) { store.arranqueABorrar = nil }
        } message: {
            Text(store.arranqueABorrar?.tipo == .itemInicio
                 ? "La app no se borra: solo deja de abrirse al iniciar sesión."
                 : "Se detiene y su archivo va a la Papelera. Puedes devolverlo desde el Historial (volverá a arrancar al reiniciar).\(store.arranqueABorrar?.tipo.admin == true ? " Hará falta tu contraseña." : "")")
        }
    }
}

struct FilaArranque: View {
    @EnvironmentObject var store: Store
    let e: ElementoArranque

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let a = e.app {
                    IconoArchivo(a.url.path)
                } else if let i = e.iconoPrograma {
                    IconoArchivo(i)
                } else if e.tipo == .itemInicio && e.programaExiste {
                    IconoArchivo(e.url.path)
                } else {
                    Image(systemName: e.tipo.icono).resizable().scaledToFit().foregroundStyle(.secondary).padding(3)
                }
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(e.nombre).lineLimit(1)
                    if e.enMarcha && e.activo {
                        Text("En marcha").font(.caption2.weight(.semibold)).foregroundColor(.green)
                    }
                    if !e.activo && !e.sinPrograma {
                        Text(e.desactivadoEnAjustes ? "Desactivado en Ajustes" : "Desactivado")
                            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            .help(e.desactivadoEnAjustes ? "Lo desactivaste en Ajustes › General › Ítems de inicio › Actividad en segundo plano" : "Desactivado con Sweeep (launchctl)")
                    }
                    if !e.fabricante.isEmpty {
                        Text("Compartido").font(.caption2).foregroundStyle(.secondary)
                            .help("Es del fabricante de " + e.fabricante.joined(separator: ", ") + ". Lo usan todas sus apps (por ejemplo, para actualizarse).")
                    }
                }
                Text(e.tipo == .itemInicio ? Formato.ruta(e.url)
                     : e.fabricante.isEmpty ? e.etiqueta
                     : (e.nombre == e.etiqueta ? "De " : "\(e.etiqueta) · de ") + e.fabricante.joined(separator: ", "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled)
                if e.sinPrograma {
                    Label("No arranca nada: su archivo no indica ningún programa. Suele ser un resto de una versión antigua", systemImage: "info.circle")
                        .font(.caption2).foregroundStyle(.secondary)
                } else if !e.programaExiste {
                    Label(e.tipo == .itemInicio ? "La app ya no existe" : "Su programa ya no existe: es un resto de una app borrada",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2).foregroundColor(.orange)
                } else if e.tipo != .itemInicio, let p = e.programa {
                    Text(Formato.ruta(URL(fileURLWithPath: p)))
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength: 8)
            if e.tipo.admin {
                Image(systemName: "lock.fill").foregroundStyle(.secondary)
                    .help("Es del sistema: hará falta tu contraseña")
            }
            if store.cambiandoArranque.contains(e.id) {
                ProgressView().controlSize(.small)
            }
            Toggle("", isOn: Binding(get: { e.activo }, set: { store.cambiarArranque(e, activar: $0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(store.cambiandoArranque.contains(e.id) || e.sinPrograma || (!e.activo && !e.programaExiste && e.tipo == .itemInicio))
                .help(e.activo ? "Desactivar (no borra nada)" : "Volver a activar")
            Button { NSWorkspace.shared.activateFileViewerSelecting([e.url]) } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help(e.tipo == .itemInicio ? "Mostrar la app en el Finder" : "Mostrar su archivo en el Finder")
            .disabled(!FileManager.default.fileExists(atPath: e.url.path))
            Button { store.arranqueABorrar = e } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help(e.tipo == .itemInicio ? "Quitar de los ítems de inicio (la app no se borra)" : "Mover a la Papelera")
            .disabled(store.borrando)
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("Mostrar en el Finder") { NSWorkspace.shared.activateFileViewerSelecting([e.url]) }
            if e.tipo != .itemInicio {
                Button("Vista rápida") { store.vistaRapida = e.url }
            }
            Button("Copiar ruta") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(e.url.path, forType: .string)
            }
            if let a = e.app {
                Button("Ver \(a.nombreVisible) en Apps") { store.modo = .apps; store.seleccionadas = [a.id] }
            }
        }
    }
}

// MARK: - Extensiones

struct VistaExtensiones: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Extensiones").font(.title2.bold())
                    Text("Salvapantallas, paneles de Ajustes, complementos de audio, de Vista rápida y de internet, y extensiones de navegador.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { store.buscarExtensiones() } label: {
                    Label("Volver a buscar", systemImage: "arrow.clockwise")
                }
                .controlSize(.large)
                .disabled(store.buscandoExtensiones || store.cargandoApps)
            }
            .padding(16)
            Divider()
            if store.buscandoExtensiones || !store.extensionesBuscadas {
                Spacer()
                ProgressView("Buscando extensiones…")
                Spacer()
            } else if store.extensiones.isEmpty {
                Spacer()
                Text("No hay extensiones de otras apps.").foregroundStyle(.secondary)
                Spacer()
            } else {
                ListaRestos(restos: store.extensiones, marcados: $store.marcadosExtensiones, porDueno: true, ordenGrupos: Extensiones.grupos)
            }
            Divider()
            Label("Nada sale marcado: borra solo lo que no uses. Las extensiones que van dentro de una app (widgets, compartir, Vista rápida) no salen aquí y se quitan al desinstalarla.",
                  systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            BarraAccion(restos: store.extensiones, marcados: $store.marcadosExtensiones, modo: .extensiones)
        }
        .onAppear(perform: buscarSiHaceFalta)
        .onChange(of: store.cargandoApps) { _ in buscarSiHaceFalta() }
    }

    func buscarSiHaceFalta() {
        if !store.extensionesBuscadas && !store.buscandoExtensiones && !store.cargandoApps { store.buscarExtensiones() }
    }
}

// MARK: - Ficha de seguridad

struct TarjetaSeguridad: View {
    let ficha: FichaSeguridad?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let f = ficha {
                HStack(spacing: 8) {
                    Image(systemName: f.verificacion.icono).foregroundColor(color(f.verificacion))
                    Text(f.verificacion.titulo).fontWeight(.medium).help(f.verificacion.ayuda)
                    Text(f.firmante + (f.aislada ? " · Aislada del resto del sistema" : ""))
                        .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    Spacer(minLength: 0)
                }
                .font(.callout)
                permisos(f)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Comprobando la firma y los permisos…").font(.callout).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    func permisos(_ f: FichaSeguridad) -> some View {
        if let lista = f.permisos {
            if lista.isEmpty {
                Text("No ha pedido permisos de privacidad.").font(.caption).foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 5) {
                    ForEach(lista) { p in
                        Button { if let s = p.panel, let u = URL(string: s) { NSWorkspace.shared.open(u) } } label: {
                            Label {
                                Text(p.nombre).lineLimit(1)
                            } icon: {
                                Image(systemName: p.concedido ? "checkmark.circle.fill" : "minus.circle")
                                    .foregroundColor(p.concedido ? .green : .secondary)
                            }
                        }
                        .buttonStyle(.borderless)
                        .foregroundColor(p.concedido ? .primary : .secondary)
                        .disabled(p.panel == nil)
                        .help((p.concedido ? "Permitido" : "Denegado") + (p.panel == nil ? "" : ". Pulsa para cambiarlo en Ajustes"))
                    }
                }
                .font(.caption)
            }
        } else {
            Text("No se pueden leer sus permisos sin el Acceso total al disco.").font(.caption).foregroundStyle(.secondary)
        }
    }

    func color(_ v: FichaSeguridad.Verificacion) -> Color {
        switch v {
        case .appStore, .notarizada, .apple: return .green
        case .sinVerificar, .danada: return .orange
        case .desconocida: return .secondary
        }
    }
}
