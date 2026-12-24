import SwiftUI
import AppKit
import CoreText
import UniformTypeIdentifiers
import QuickLook

extension Color {
    /// Color de acento (el azul del remolino). Se llama «turquesa» porque la primera marca era de ese color.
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

/// Buscador de apps. ⌘F pone el cursor aquí.
struct CampoBusqueda: View {
    @EnvironmentObject var store: Store
    @FocusState private var enfocado: Bool

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Buscar app (⌘F)", text: $store.busqueda)
                .textFieldStyle(.plain)
                .focused($enfocado)
            if !store.busqueda.isEmpty {
                Button { store.busqueda = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
                    .help("Borrar la búsqueda")
            }
        }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(enfocado ? Color.turquesa.opacity(0.7) : .clear, lineWidth: 1.5))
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
                .frame(width: 32, height: 32)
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
                } else {
                    Text(Formato.uso(app.ultimoUso))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Text((orden == .total ? app.tamanoTotal : app.tamano).map { Formato.tamano($0) } ?? "")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .padding(.vertical, 3)
        .help(orden == .total ? detalle : "")
    }

    var copias: [AppInfo] { store.otrasCopias(app) }

    var detalle: String {
        "App \(app.tamano.map { Formato.tamano($0) } ?? "…") + datos \(app.tamanoDatos.map { Formato.tamano($0) } ?? "…")"
    }
}

// MARK: - Aviso de Acceso total al disco

struct AvisoAcceso: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Franja(icono: "exclamationmark.lock.fill", color: .orange,
               texto: "Sin **Acceso total al disco** no puedo ver los contenedores ni los datos protegidos de otras apps.") {
            Button("Abrir Ajustes") { store.abrirAjustesAcceso() }
            Button("Comprobar") { store.comprobarAcceso() }
        }
        .padding(.top, Medidas.arriba)
        .padding(.bottom, -16)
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
                if store.analizando {
                    Buscando(texto: store.varias ? "Buscando restos de \(store.seleccionadas.count) apps…" : "Buscando restos…")
                } else {
                    ListaRestos(restos: store.restosVisibles, marcados: $store.marcados, porDueno: store.varias) { AvisosApp() }
                }
                BarraAccion(restos: store.restosVisibles, marcados: $store.marcados, modo: .apps)
            }
        }
    }
}

struct Cabecera: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 15) {
                if let app = store.appActual {
                    IconoArchivo(app.url.path)
                        .frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.nombreVisible).font(.title.bold()).lineLimit(1)
                        Text(app.version.isEmpty ? app.bundleID : "Versión \(app.version) · \(app.bundleID)")
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                        Text(lineaExtra(app)).font(.caption).foregroundStyle(.secondary).lineLimit(1).textSelection(.enabled)
                    }
                } else {
                    HStack(spacing: -16) {
                        ForEach(store.appsSeleccionadas.prefix(5)) { a in
                            IconoArchivo(a.url.path).frame(width: 50, height: 50)
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(store.seleccionadas.count) apps").font(.title.bold())
                        Text(store.appsSeleccionadas.map(\.nombreVisible).joined(separator: ", "))
                            .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Picker("", selection: $store.accion) {
                    ForEach(Store.Accion.allCases) { a in Text(a.rawValue).tag(a) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer(minLength: 0)
                if let app = store.appActual {
                    Button { CopiasStore.shared.prepararGuardar() } label: { Label("Guardar copia…", systemImage: "archivebox") }
                        .disabled(!store.sePuedeCopiar)
                        .help("Guarda sus ajustes y datos en un archivo para restaurarlos más adelante")
                    Button { NSWorkspace.shared.activateFileViewerSelecting([app.url]) } label: { Label("Mostrar", systemImage: "magnifyingglass") }
                        .help("Mostrar en el Finder")
                }
                Button { store.reanalizar() } label: { Image(systemName: "arrow.clockwise") }
                    .disabled(store.analizando)
                    .help("Volver a buscar")
                    .accessibilityLabel("Volver a buscar")
            }
        }
        .padding(.horizontal, Medidas.margen)
        .padding(.top, Medidas.arriba)
        .padding(.bottom, 14)
    }

    func lineaExtra(_ app: AppInfo) -> String {
        var partes: [String] = []
        if let t = app.teamID { partes.append("Team ID \(t)") }
        if let s = app.tamano { partes.append(Formato.tamano(s) + (app.tamanoDatos.map { " + \(Formato.tamano($0)) de datos" } ?? "")) }
        partes.append(Formato.uso(app.ultimoUso).lowercased())
        if Homebrew.ficha(app) != nil { partes.append("con ficha de Homebrew") }
        return partes.joined(separator: " · ")
    }
}

/// Lo que conviene saber de la app antes de borrar. Se desplaza con la lista.
struct AvisosApp: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if store.appActual != nil {
            TarjetaSeguridad(ficha: store.ficha)
        }
        if store.accion == .restablecer {
            Franja(icono: "arrow.counterclockwise.circle.fill",
                   texto: "Restablecer borra sus datos y ajustes. La app se queda instalada y se abrirá como recién instalada.")
        }
        if let app = store.appActual, let otra = store.otrasCopias(app).first {
            Franja(icono: "square.on.square",
                   texto: "Tienes otra copia de esta app en \(Formato.ruta(otra.url))\(otra.version.isEmpty ? "" : " (versión \(otra.version))"). Sus datos y ajustes se quedan sin marcar porque los usa también la otra copia.") {
                Button("Ver la otra") { store.seleccionadas = [otra.id] }.controlSize(.small)
            }
        }
        if let app = store.appActual, app.arquitectura == .intel {
            Franja(icono: "cpu", color: .orange,
                   texto: "Esta app solo es para Intel y funciona gracias a Rosetta. Dejará de abrirse a partir de macOS 28: busca si hay versión para Apple Silicon o una alternativa.")
        }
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

struct ListaRestos<Encima: View>: View {
    @EnvironmentObject var store: Store
    let restos: [Resto]
    @Binding var marcados: Set<String>
    let porDueno: Bool
    var ordenTamano = false     // grupos del que más ocupa al que menos
    var ordenGrupos: [String] = []   // orden fijo de los grupos; dentro, del que más ocupa al que menos (Limpieza)
    @ViewBuilder var encima: Encima  // lo que va antes de los grupos y se desplaza con ellos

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
        ListaTarjetas {
            encima
            if restos.isEmpty {
                PantallaVacia(icono: "checkmark", color: .green, titulo: "No hay nada que quitar").frame(height: 300)
            }
            ForEach(grupos) { g in
                CabeceraGrupo(grupo: g, marcados: $marcados).enTarjeta(primera: true, ultima: g.restos.isEmpty)
                ForEach(g.restos) { r in
                    FilaResto(resto: r, marcado: Binding(
                        get: { marcados.contains(r.id) },
                        set: { v in if v { marcados.insert(r.id) } else { marcados.remove(r.id) } }))
                        .enTarjeta(ultima: r.id == g.restos.last?.id)
                        .contextMenu { MenuResto(resto: r, marcados: $marcados) }
                }
            }
        }
        .quickLookPreview($store.vistaRapida)
    }
}

extension ListaRestos where Encima == EmptyView {
    init(restos: [Resto], marcados: Binding<Set<String>>, porDueno: Bool, ordenTamano: Bool = false, ordenGrupos: [String] = []) {
        self.init(restos: restos, marcados: marcados, porDueno: porDueno, ordenTamano: ordenTamano, ordenGrupos: ordenGrupos) { EmptyView() }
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
            Image(systemName: grupo.icono).foregroundColor(.turquesa).frame(width: 18)
            Text(grupo.titulo).fontWeight(.semibold)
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
        return PieAccion(bytes: total,
                         detalle: corta ? "\(sel.count) de \(borrables.count) marcados" : "\(sel.count) de \(borrables.count) \(borrables.count == 1 ? "elemento" : "elementos") para la Papelera",
                         boton: restablecer ? "Restablecer" : corta ? "A la Papelera" : "Mover a la Papelera",
                         icono: restablecer ? "arrow.counterclockwise" : "trash",
                         color: restablecer ? .turquesa : .red,
                         desactivado: sel.isEmpty || store.borrando || store.analizando || store.buscandoHuerfanos || store.buscandoLimpieza || store.buscandoExtensiones,
                         ocupado: store.borrando,
                         accion: { store.pedirConfirmacion(modo) }) {
            HStack(spacing: 14) {
                Button(corta ? "Todo" : "Marcar todo") { marcados.formUnion(borrables.map(\.id)) }
                    .help("Marcar todo")
                    .disabled(borrables.allSatisfy { marcados.contains($0.id) })
                Button(corta ? "Nada" : "Desmarcar todo") { marcados.subtract(borrables.map(\.id)) }
                    .help("Desmarcar todo")
                    .disabled(sel.isEmpty)
                Button { store.copiarLista(restos, marcados: marcados, modo: modo) } label: {
                    Image(systemName: store.listaCopiada ? "checkmark" : "doc.on.doc")
                }
                .help(store.listaCopiada ? "Copiada" : "Copia la lista de restos como texto, con rutas y tamaños")
                .accessibilityLabel("Copiar lista")
                .disabled(restos.isEmpty)
            }
            .buttonStyle(.borderless)
            .tint(.turquesa)
            .fixedSize()
            .padding(.trailing, 4)
        }
    }
}

// MARK: - Huérfanos

struct VistaHuerfanos: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            Encabezado(modo: .huerfanos, titulo: "Restos huérfanos",
                       texto: "Archivos, permisos e ítems de inicio de apps que ya no están instaladas en este Mac.") {
                if store.huerfanosBuscados {
                    Button { store.buscarHuerfanos() } label: { Label("Volver a buscar", systemImage: "arrow.clockwise") }
                        .disabled(store.buscandoHuerfanos || store.cargandoApps)
                }
            }
            if store.buscandoHuerfanos {
                Buscando(texto: "Buscando restos huérfanos…")
            } else if !store.huerfanosBuscados {
                PantallaVacia(icono: Store.Modo.huerfanos.icono, color: Store.Modo.huerfanos.color,
                              titulo: "Mira si quedan restos de apps borradas",
                              texto: "Se agrupan por el identificador de la app a la que pertenecían. Revisa la lista antes de borrar.") {
                    Button("Buscar") { store.buscarHuerfanos() }
                        .buttonStyle(.borderedProminent).tint(.turquesa).disabled(store.cargandoApps)
                }
            } else {
                ListaRestos(restos: store.huerfanos, marcados: $store.marcadosHuerfanos, porDueno: true)
            }
            if store.huerfanosBuscados && !store.buscandoHuerfanos {
                BarraAccion(restos: store.huerfanos, marcados: $store.marcadosHuerfanos, modo: .huerfanos)
            }
        }
    }
}

// MARK: - Limpieza

struct VistaLimpieza: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            Encabezado(modo: .limpieza,
                       texto: "Cachés, registros, instaladores olvidados y descargas a medias. Lo que cuesta recuperar sale sin marcar.") {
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
                if store.limpiezaBuscada {
                    Button { store.buscarLimpieza() } label: { Label("Volver a buscar", systemImage: "arrow.clockwise") }
                        .disabled(store.buscandoLimpieza || store.cargandoApps)
                }
            }
            if store.buscandoLimpieza {
                Buscando(texto: "Calculando cachés, registros e instaladores…")
            } else if !store.limpiezaBuscada {
                PantallaVacia(icono: Store.Modo.limpieza.icono, color: Store.Modo.limpieza.color,
                              titulo: "Mira cuánto espacio puedes recuperar",
                              texto: "Las cachés se vuelven a crear solas cuando la app las necesita. Las copias del iPhone, los adjuntos de Mail y los instaladores que no reconozco salen sin marcar.") {
                    Button("Buscar") { store.buscarLimpieza() }
                        .buttonStyle(.borderedProminent).tint(.turquesa).disabled(store.cargandoApps)
                }
            } else {
                ListaRestos(restos: store.limpieza, marcados: $store.marcadosLimpieza, porDueno: true, ordenGrupos: Limpieza.grupos)
                if store.limpieza.contains(where: { $0.abierta }) {
                    NotaPie("Las apps abiertas se limpian sin cerrarlas: no pasa nada, porque vuelven a crear su caché. El espacio se libera del todo cuando las cierres y vacíes la Papelera.")
                }
                BarraAccion(restos: store.limpieza, marcados: $store.marcadosLimpieza, modo: .limpieza)
            }
        }
    }
}

// MARK: - Historial

struct VistaHistorial: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            Encabezado(modo: .historial, texto: "Lo que has quitado con Sweeep. Mientras siga en la Papelera, puedes devolverlo a su sitio.") {
                Button {
                    NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
                } label: { Label("Abrir la Papelera", systemImage: "trash") }
                Button("Vaciar historial") { store.borrarHistorial() }
                    .disabled(store.historial.isEmpty)
            }
            if store.historial.isEmpty {
                PantallaVacia(icono: Store.Modo.historial.icono, color: Store.Modo.historial.color,
                              titulo: "Todavía no has quitado nada con Sweeep", texto: "Aquí saldrá cada cosa que muevas a la Papelera.")
            } else {
                ListaTarjetas {
                    ForEach(Array(store.historial.reversed().enumerated()), id: \.element.id) { i, e in
                        FilaHistorial(entrada: e).enTarjeta(primera: i == 0, ultima: i == store.historial.count - 1)
                    }
                }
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
            Encabezado(modo: .arranque,
                       texto: "Lo que se abre al iniciar sesión o se queda funcionando en segundo plano. Desactívalo sin borrarlo, o mándalo a la Papelera.") {
                Button { store.buscarArranque() } label: {
                    Label("Volver a buscar", systemImage: "arrow.clockwise")
                }
                .disabled(store.buscandoArranque || store.cargandoApps)
            }
            if store.arranqueSinItems && !store.buscandoArranque {
                Franja(icono: "exclamationmark.triangle.fill", color: .orange, texto: ItemsInicio.sinPermiso) {
                    Button("Abrir Ajustes") { if let u = URL(string: ItemsInicio.ajustesPermiso) { NSWorkspace.shared.open(u) } }
                }
            }
            if store.buscandoArranque || !store.arranqueBuscado {
                Buscando(texto: "Buscando agentes, servicios e ítems de inicio…")
            } else if store.arranque.isEmpty && store.perfiles.isEmpty {
                PantallaVacia(icono: "checkmark", color: .green, titulo: "No hay nada de otras apps que arranque solo")
            } else {
                ListaTarjetas {
                    ForEach(grupos, id: \.0) { g in
                        TituloGrupo(titulo: g.0.titulo, icono: g.0.icono).enTarjeta(primera: true)
                        ForEach(g.1) { e in FilaArranque(e: e).enTarjeta(ultima: e.id == g.1.last?.id) }
                    }
                    if !store.perfiles.isEmpty {
                        TituloGrupo(titulo: "Perfiles de configuración (se quitan en Ajustes)", icono: "checkmark.seal").enTarjeta(primera: true)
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
                                .enTarjeta(ultima: p.id == store.perfiles.last?.id)
                            }
                    }
                }
                .quickLookPreview($store.vistaRapida)
                NotaPie("Desactivar no borra nada: el agente deja de arrancar hasta que lo vuelvas a activar. También sale como desactivado lo que apagaste en Ajustes › Ítems de inicio. Lo de Apple no sale en la lista. Para ver los perfiles de todo el Mac, activa la Librería de root en Ajustes.")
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

/// Cabecera de una tarjeta de la lista.
struct TituloGrupo: View {
    let titulo: String
    let icono: String
    var body: some View {
        HStack {
            Image(systemName: icono).foregroundColor(.turquesa).frame(width: 18)
            Text(titulo).fontWeight(.semibold)
        }
        .accessibilityAddTraits(.isHeader)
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
            Encabezado(modo: .extensiones,
                       texto: "Salvapantallas, paneles de Ajustes, complementos de audio, de Vista rápida y de internet, y extensiones de navegador.") {
                Button { store.buscarExtensiones() } label: { Label("Volver a buscar", systemImage: "arrow.clockwise") }
                    .disabled(store.buscandoExtensiones || store.cargandoApps)
            }
            if store.buscandoExtensiones || !store.extensionesBuscadas {
                Buscando(texto: "Buscando extensiones…")
            } else if store.extensiones.isEmpty {
                PantallaVacia(icono: "checkmark", color: .green, titulo: "No hay extensiones de otras apps")
            } else {
                ListaRestos(restos: store.extensiones, marcados: $store.marcadosExtensiones, porDueno: true, ordenGrupos: Extensiones.grupos)
                NotaPie("Nada sale marcado: borra solo lo que no uses. Las extensiones que van dentro de una app (widgets, compartir, Vista rápida) no salen aquí y se quitan al desinstalarla.")
                BarraAccion(restos: store.extensiones, marcados: $store.marcadosExtensiones, modo: .extensiones)
            }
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
        .padding(14)
        .background(FondoTarjeta())
        .padding(.horizontal, Medidas.margen)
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
