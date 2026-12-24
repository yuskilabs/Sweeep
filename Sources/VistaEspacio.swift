import SwiftUI
import AppKit
import QuickLook

// MARK: - Espacio

struct VistaEspacio: View {
    @EnvironmentObject var store: Store
    @ObservedObject var esp = EspacioStore.shared

    var body: some View {
        VStack(spacing: 0) {
            cabecera
            if esp.vista == .duplicados {
                controles
                ListaDuplicados()
            } else if esp.analizando {
                Buscando(texto: "Midiendo carpetas…", detalle: esp.avance) { Button("Cancelar") { esp.cancelar() } }
            } else if esp.raiz == nil {
                PantallaVacia(icono: Store.Modo.espacio.icono, color: Store.Modo.espacio.color,
                              titulo: "Mira qué ocupa más en tu Mac",
                              texto: "Solo se mide: no se abre ni se borra nada. Puede tardar un minuto si tienes muchos archivos.") {
                    Button("Analizar") { esp.analizar() }.buttonStyle(.borderedProminent).tint(.turquesa).disabled(store.borrando)
                    Button("Buscar archivos repetidos…") { esp.vista = .duplicados }
                }
            } else {
                controles
                if esp.vista == .carpetas { ListaCarpetas() } else { ListaGrandes() }
            }
            if esp.vista == .duplicados || (esp.raiz != nil && !esp.analizando) { BarraEspacio() }
        }
        .quickLookPreview($store.vistaRapida)
    }

    var cabecera: some View {
        Encabezado(modo: .espacio, texto: "Qué carpetas y archivos ocupan más. Nada sale marcado: decides tú.",
                   nota: esp.capacidad > 0 ? "\(Formato.tamano(esp.libre)) libres de \(Formato.tamano(esp.capacidad))"
                       + (esp.purgable > 1_000_000_000 ? " · \(Formato.tamano(esp.purgable)) los libera macOS solo cuando hacen falta" : "") : nil) {
            if esp.vista != .duplicados {
                Menu {
                    Button("Tu carpeta") { esp.analizar(AnalisisEspacio.home) }
                    Button("Todo el Mac") { esp.analizar("/") }
                    Divider()
                    Button("Otra carpeta o disco…") { esp.elegirCarpeta() }
                } label: {
                    Text(esp.origen == AnalisisEspacio.home ? "Tu carpeta" : esp.origen == "/" ? "Todo el Mac" : (esp.origen as NSString).lastPathComponent)
                }
                .fixedSize()
                .disabled(esp.analizando || store.borrando)
                if esp.raiz != nil {
                    Button { esp.analizar() } label: { Label("Volver a analizar", systemImage: "arrow.clockwise") }
                        .disabled(esp.analizando || store.borrando)
                }
            }
        }
    }

    var controles: some View {
        HStack(spacing: 12) {
            Picker("", selection: $esp.vista) {
                ForEach(EspacioStore.Vista.allCases) { v in Text(v.rawValue).tag(v) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            if esp.vista == .carpetas {
                if esp.raiz != nil { Migas() } else { Spacer() }
            } else if esp.vista == .duplicados {
                Spacer()
            } else {
                Spacer()
                Picker("", selection: $esp.mesesAntiguo) {
                    Text("De cualquier fecha").tag(0)
                    Text("Sin usar en 6 meses").tag(6)
                    Text("Sin usar en 1 año").tag(12)
                    Text("Sin usar en 2 años").tag(24)
                }
                .labelsHidden()
                .help("Cuenta la última vez que se abrió o se cambió")
                .fixedSize()
            }
        }
        .padding(.horizontal, Medidas.margen)
        .padding(.bottom, 12)
    }
}

/// Camino hasta la carpeta que se está viendo; cada parte lleva a ella.
struct Migas: View {
    @ObservedObject var esp = EspacioStore.shared

    var body: some View {
        let c = esp.camino
        HStack(spacing: 6) {
            Button { esp.actual = esp.actual?.padre } label: { Image(systemName: "chevron.left") }
                .disabled(c.count < 2)
                .help("Volver a la carpeta anterior")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(c) { n in
                        if n.ruta != c.first?.ruta {
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                        }
                        Button(n.ruta == AnalisisEspacio.home ? "Tu carpeta" : n.nombre) { esp.actual = n }
                            .buttonStyle(.plain)
                            .foregroundColor(n === esp.actual ? .primary : .turquesa)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
            if let a = esp.actual {
                Text(Formato.tamano(a.tamano)).monospacedDigit().fontWeight(.medium)
            }
        }
    }
}

struct ListaCarpetas: View {
    @ObservedObject var esp = EspacioStore.shared

    var body: some View {
        if let a = esp.actual {
            let maximo = max(a.hijos.first?.tamano ?? 1, a.tamanoMenudo, 1)
            if a.hijos.isEmpty && a.tamanoMenudo == 0 {
                PantallaVacia(icono: "folder", color: .gray, titulo: "Está vacía")
            } else {
                ListaTarjetas {
                    ForEach(a.hijos) { n in
                        FilaEspacio(nodo: n, proporcion: Double(n.tamano) / Double(maximo), total: a.tamano, conRuta: false)
                            .enTarjeta(primera: n.id == a.hijos.first?.id, ultima: n.id == a.hijos.last?.id && a.tamanoMenudo == 0)
                    }
                    if a.tamanoMenudo > 0 {
                        HStack(spacing: 10) {
                            Image(systemName: "ellipsis.circle").foregroundStyle(.secondary).frame(width: 46)
                            Text("Archivos y carpetas de menos de 1 MB").foregroundStyle(.secondary)
                            Spacer()
                            Text(Formato.tamano(a.tamanoMenudo)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .enTarjeta(primera: a.hijos.isEmpty, ultima: true)
                    }
                }
                .id(a.ruta)     // cada carpeta empieza arriba
            }
        }
    }
}

struct ListaGrandes: View {
    @ObservedObject var esp = EspacioStore.shared

    var body: some View {
        let lista = esp.grandesFiltrados
        if lista.isEmpty {
            PantallaVacia(icono: "checkmark", color: .green,
                          titulo: esp.mesesAntiguo == 0 ? "No hay archivos de más de 50 MB" : "No hay archivos de más de 50 MB tan antiguos")
        } else {
            let maximo = max(lista.first?.tamano ?? 1, 1)
            ListaTarjetas {
                ForEach(lista) { n in
                    FilaEspacio(nodo: n, proporcion: Double(n.tamano) / Double(maximo), total: 0, conRuta: true)
                        .enTarjeta(primera: n.id == lista.first?.id, ultima: n.id == lista.last?.id)
                }
            }
        }
    }
}

struct FilaEspacio: View {
    @EnvironmentObject var store: Store
    @ObservedObject var esp = EspacioStore.shared
    let nodo: NodoEspacio
    let proporcion: Double
    let total: Int64            // tamaño de la carpeta que se ve, para el porcentaje
    let conRuta: Bool

    var url: URL { URL(fileURLWithPath: nodo.ruta) }

    var detalle: String {
        if nodo.sinPermiso { return "Sin permiso para leerla" }
        if conRuta {
            let uso = esp.usos[nodo.ruta].map { "abierto \(Formato.relativa.localizedString(for: $0, relativeTo: Date()))" }
                ?? "cambiado \(Formato.relativa.localizedString(for: nodo.modificado, relativeTo: Date()))"
            return "\(Formato.ruta(url.deletingLastPathComponent())) · \(uso)"
        }
        let parte = total > 0 ? Int((Double(nodo.tamano) / Double(total) * 100).rounded()) : 0
        let p = parte < 1 ? "menos del 1 %" : "\(parte) %"
        return nodo.sePuedeAbrir ? "\(p) · \(nodo.archivos.formatted()) \(nodo.archivos == 1 ? "archivo" : "archivos")" : p
    }

    var body: some View {
        let motivo = esp.motivo(nodo)
        HStack(spacing: 10) {
            if let motivo {
                Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary).frame(width: 16).help(motivo)
            } else {
                Toggle("", isOn: Binding(get: { esp.marcados[nodo.ruta] != nil }, set: { esp.marcar(nodo, $0) }))
                    .labelsHidden()
                    .toggleStyle(.checkbox)
                    .frame(width: 16)
            }
            IconoArchivo(url.path).frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(nodo.nombre).lineLimit(1).truncationMode(.middle)
                Text(detalle).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            BarraProporcion(valor: proporcion).frame(width: 150, height: 7)
            Text(Formato.tamano(nodo.tamano)).monospacedDigit().frame(width: 78, alignment: .trailing)
            Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "magnifyingglass") }
                .buttonStyle(.borderless)
                .help("Mostrar en el Finder")
            Button { esp.actual = nodo } label: { Image(systemName: "chevron.right") }
                .buttonStyle(.borderless)
                .help("Ver lo que hay dentro")
                .opacity(nodo.sePuedeAbrir && !conRuta && !nodo.sinPermiso ? 1 : 0)
                .disabled(!nodo.sePuedeAbrir || conRuta || nodo.sinPermiso)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .help(motivo ?? "")
        .onTapGesture(count: 2) {
            if nodo.sePuedeAbrir && !conRuta && !nodo.sinPermiso { esp.actual = nodo } else { store.vistaRapida = url }
        }
        .contextMenu {
            Button("Vista rápida") { store.vistaRapida = url }
            Button("Mostrar en el Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("Copiar ruta") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(nodo.ruta, forType: .string)
            }
            if nodo.ruta.hasSuffix(".app") {
                Divider()
                Button("Desinstalar con Sweeep") { store.analizar(url: url, accion: .desinstalar) }
            }
        }
    }
}

/// Barra horizontal de 0 a 1.
struct BarraProporcion: View {
    let valor: Double

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: [.marcaAzul, .marcaTurquesa], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(g.size.height, g.size.width * min(max(valor, 0), 1)))
            }
        }
        .accessibilityHidden(true)
    }
}

struct BarraEspacio: View {
    @EnvironmentObject var store: Store
    @ObservedObject var esp = EspacioStore.shared
    @ObservedObject var dup = DuplicadosStore.shared

    var body: some View {
        let sel = store.seleccionados(.espacio)
        let total = sel.reduce(Int64(0)) { $0 + $1.tamano }
        PieAccion(bytes: total,
                  detalle: sel.isEmpty ? "Nada marcado" : "\(sel.count) \(sel.count == 1 ? "elemento" : "elementos") para la Papelera",
                  boton: "Mover a la Papelera",
                  desactivado: sel.isEmpty || store.borrando || (esp.vista == .duplicados ? dup.buscando : esp.analizando),
                  ocupado: store.borrando,
                  accion: { store.pedirConfirmacion(.espacio) }) {
            if esp.sinPermiso > 0 && !esp.analizando && esp.vista != .duplicados {
                Text(esp.sinPermiso == 1 ? "1 carpeta no se pudo leer" : "\(esp.sinPermiso) carpetas no se pudieron leer")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Button("Desmarcar todo") { if esp.vista == .duplicados { dup.marcados = [] } else { esp.marcados = [:] } }
                .buttonStyle(.borderless).tint(.turquesa).fixedSize()
                .disabled(sel.isEmpty)
        }
    }
}
