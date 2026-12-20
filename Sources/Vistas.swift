import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationSplitView {
            BarraLateral()
                .navigationSplitViewColumnWidth(min: 230, ideal: 270, max: 360)
        } detail: {
            VStack(spacing: 0) {
                if !store.accesoTotal { AvisoAcceso() }
                switch store.modo {
                case .apps: DetalleApp()
                case .huerfanos: VistaHuerfanos()
                case .historial: VistaHistorial()
                }
            }
            .frame(minWidth: 560)
            .navigationTitle("")
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    HStack(spacing: 9) {
                        Image(nsImage: NSApp.applicationIconImage)
                            .resizable()
                            .frame(width: 30, height: 30)
                        Text("SinRastro")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                    }
                }
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            store.recibirArrastre(providers)
        }
        .confirmationDialog(store.tituloConfirmacion,
                            isPresented: $store.confirmando,
                            titleVisibility: .visible) {
            Button("Mover a la Papelera", role: .destructive) { store.borrarConfirmado() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(store.textoConfirmacion)
        }
        .alert(store.mensaje?.titulo ?? "",
               isPresented: Binding(get: { store.mensaje != nil }, set: { if !$0 { store.mensaje = nil } })) {
            Button("Aceptar") { store.mensaje = nil }
        } message: {
            Text(store.mensaje?.texto ?? "")
        }
        .frame(minWidth: 860, minHeight: 540)
    }
}

// MARK: - Barra lateral

struct BarraLateral: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $store.modo) {
                ForEach(Store.Modo.allCases) { m in Text(m.rawValue).tag(m) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(10)

            if store.modo == .apps {
                TextField("Buscar app", text: $store.busqueda)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                if store.cargandoApps {
                    Spacer()
                    ProgressView("Leyendo apps…")
                    Spacer()
                } else {
                    List(selection: $store.seleccion) {
                        ForEach(store.appsFiltradas) { a in
                            HStack(spacing: 8) {
                                Image(nsImage: store.icono(a.url))
                                    .resizable()
                                    .frame(width: 22, height: 22)
                                Text(a.nombreVisible).lineLimit(1)
                            }
                            .tag(Optional(a.id))
                            .contextMenu {
                                Button("Mostrar en el Finder") { NSWorkspace.shared.activateFileViewerSelecting([a.url]) }
                            }
                        }
                    }
                    .listStyle(.sidebar)
                }
                Text("También puedes arrastrar una app aquí o al icono del Dock.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(10)
            } else if store.modo == .huerfanos {
                TextoLateral(icono: "questionmark.folder",
                             texto: "Busca restos de apps que ya no están instaladas, por ejemplo las que borraste arrastrándolas a la Papelera.")
            } else {
                TextoLateral(icono: "clock.arrow.circlepath",
                             texto: "Lo que SinRastro ha movido a la Papelera. Mientras no la vacíes, puedes recuperarlo.")
            }
        }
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

// MARK: - Detalle de una app

struct DetalleApp: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if let app = store.appActual {
            VStack(spacing: 0) {
                Cabecera(app: app)
                Divider()
                if store.analizando {
                    Spacer()
                    ProgressView("Buscando restos…")
                    Spacer()
                } else {
                    ListaRestos(restos: store.restosVisibles, marcados: $store.marcados, porDueno: false)
                }
                Divider()
                BarraAccion(restos: store.restosVisibles, marcados: $store.marcados, modo: .apps)
            }
        } else {
            Bienvenida()
        }
    }
}

struct Cabecera: View {
    @EnvironmentObject var store: Store
    let app: AppInfo

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(nsImage: store.icono(app.url))
                .resizable()
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(app.nombreVisible).font(.title2.bold())
                Text(app.version.isEmpty ? app.bundleID : "Versión \(app.version) · \(app.bundleID)")
                    .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                if let t = app.teamID {
                    Text("Desarrollador (Team ID): \(t)").font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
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
                    Button { NSWorkspace.shared.activateFileViewerSelecting([app.url]) } label: {
                        Label("Mostrar", systemImage: "magnifyingglass")
                    }
                    Button { store.reanalizar() } label: {
                        Label("Volver a buscar", systemImage: "arrow.clockwise")
                    }
                    .disabled(store.analizando)
                }
                .controlSize(.small)
            }
        }
        .padding(16)
        if store.accion == .restablecer {
            HStack(spacing: 8) {
                Image(systemName: "arrow.counterclockwise.circle.fill").foregroundColor(Color.turquesa)
                Text("Restablecer borra sus datos y ajustes. La app se queda instalada y se abrirá como recién instalada.")
                    .font(.callout)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.turquesa.opacity(0.10))
        }
    }
}

struct Bienvenida: View {
    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 110, height: 110)
            Text("Elige una app de la lista o arrástrala aquí").font(.title3)
            Text("SinRastro busca sus preferencias, contenedores, agentes de arranque, cachés, recibos de instalación y demás restos, y lo manda todo a la Papelera.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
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
    var total: Int64 { restos.reduce(0) { $0 + $1.tamano } }
}

struct ListaRestos: View {
    let restos: [Resto]
    @Binding var marcados: Set<String>
    let porDueno: Bool

    var grupos: [GrupoRestos] {
        if porDueno {
            let dic = Dictionary(grouping: restos) { $0.dueno ?? "?" }
            return dic.keys.sorted().map { k in
                GrupoRestos(id: k, titulo: k, icono: "questionmark.folder", restos: dic[k]!)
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
                        }
                    } header: {
                        HStack {
                            Label(g.titulo, systemImage: g.icono)
                            Spacer()
                            Button(g.restos.allSatisfy({ marcados.contains($0.id) }) ? "Desmarcar" : "Marcar") {
                                let ids = g.restos.map(\.id)
                                if g.restos.allSatisfy({ marcados.contains($0.id) }) { marcados.subtract(ids) } else { marcados.formUnion(ids) }
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                            Text(Formato.tamano(g.total)).monospacedDigit()
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
    }
}

struct FilaResto: View {
    let resto: Resto
    @Binding var marcado: Bool

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: $marcado)
                .labelsHidden()
                .toggleStyle(.checkbox)
            if resto.esArchivo {
                Image(nsImage: NSWorkspace.shared.icon(forFile: resto.url.path))
                    .resizable()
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
                if let aviso = resto.aviso {
                    Label(aviso, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2)
                        .foregroundColor(.orange)
                }
            }
            Spacer(minLength: 8)
            if resto.requiereAdmin {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.secondary)
                    .help("Es del sistema: hará falta tu contraseña")
            }
            Insignia(confianza: resto.confianza, compartido: resto.compartido)
            Text(resto.esArchivo ? Formato.tamano(resto.tamano) : "")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 78, alignment: .trailing)
            Button { NSWorkspace.shared.activateFileViewerSelecting([resto.url]) } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Mostrar en el Finder")
            .disabled(!resto.esArchivo)
        }
        .padding(.vertical, 2)
    }
}

struct Insignia: View {
    let confianza: Confianza
    let compartido: Bool

    var body: some View {
        let (texto, color): (String, Color) = compartido ? ("Compartido", .gray) : {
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

struct BarraAccion: View {
    @EnvironmentObject var store: Store
    let restos: [Resto]
    @Binding var marcados: Set<String>
    let modo: Store.Modo

    var body: some View {
        let sel = restos.filter { marcados.contains($0.id) }
        let total = sel.reduce(Int64(0)) { $0 + $1.tamano }
        let restablecer = modo == .apps && store.accion == .restablecer
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Button("Marcar todo") { marcados.formUnion(restos.map(\.id)) }
                    .disabled(restos.isEmpty)
                Button("Desmarcar todo") { marcados.subtract(restos.map(\.id)) }
                    .disabled(sel.isEmpty)
            }
            .buttonStyle(.borderless)
            .font(.callout)

            Spacer()

            if store.borrando { ProgressView().controlSize(.small) }

            HStack(spacing: 18) {
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(sel.count)")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("de \(restos.count)")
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
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(LinearGradient(colors: [Color.turquesa, Color.turquesa.opacity(0.7)],
                                                        startPoint: .top, endPoint: .bottom))
                    Text("a liberar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 18)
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
                Label(restablecer ? "Restablecer" : "Mover a la Papelera",
                      systemImage: restablecer ? "arrow.counterclockwise" : "trash")
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(restablecer ? Color.turquesa : .red)
            .disabled(sel.isEmpty || store.borrando || store.analizando || store.buscandoHuerfanos)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

extension Color {
    /// El turquesa del icono.
    static let turquesa = Color(red: 0.22, green: 0.82, blue: 0.72)
}

// MARK: - Huérfanos

struct VistaHuerfanos: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Restos huérfanos").font(.title2.bold())
                    Text("Archivos con identificador de una app que ya no está instalada en este Mac.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { store.buscarHuerfanos() } label: {
                    Label(store.huerfanosBuscados ? "Volver a buscar" : "Buscar", systemImage: "magnifyingglass")
                }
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
                VStack { Spacer(); Text("Todavía no has desinstalado nada con SinRastro.").foregroundStyle(.secondary); Spacer() }
                    .frame(maxWidth: .infinity)
            } else {
                List {
                    ForEach(Array(store.historial.reversed())) { e in
                        DisclosureGroup {
                            ForEach(e.elementos, id: \.self) { p in
                                Text(Formato.ruta(URL(fileURLWithPath: p)))
                                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.app).bold()
                                    Text(Formato.fecha.string(from: e.fecha)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(e.elementos.count) elementos · \(Formato.tamano(e.bytes))")
                                    .monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }
}
