import SwiftUI
import AppKit

// MARK: - Revisar todo

/// Lanza las búsquedas de las demás pestañas y enseña el resultado junto. No borra nada: cada tarjeta lleva a su pestaña.
struct VistaResumen: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ajustes: Ajustes
    @ObservedObject var nov = NovedadesStore.shared
    @ObservedObject var esp = EspacioStore.shared

    var ocupado: Bool {
        store.cargandoApps || store.buscandoHuerfanos || store.buscandoLimpieza || store.buscandoArranque || nov.buscando
    }
    var empezado: Bool { store.revisado }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Revisar todo").font(.title2.bold())
                    Text("Todas las búsquedas de una vez. Aquí no se borra nada: tú decides en cada pestaña.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { store.revisarTodo() } label: {
                    Label(empezado ? "Volver a revisar" : "Revisar", systemImage: "wand.and.stars")
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .tint(.turquesa)
                .disabled(ocupado || store.borrando)
            }
            .padding(16)
            Divider()
            ScrollView {
                VStack(spacing: 18) {
                    disco
                    if empezado { total }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 12)], spacing: 12) {
                        TarjetaResumen(icono: "sparkles", titulo: "Limpieza", buscando: store.buscandoLimpieza, listo: store.limpiezaBuscada,
                                       valor: Formato.tamano(marcado(store.limpieza, store.marcadosLimpieza)),
                                       detalle: "Cachés, registros e instaladores marcados") { store.modo = .limpieza }
                        TarjetaResumen(icono: "questionmark.folder", titulo: "Huérfanos", buscando: store.buscandoHuerfanos, listo: store.huerfanosBuscados,
                                       valor: Formato.tamano(marcado(store.huerfanos, store.marcadosHuerfanos)),
                                       detalle: huerfanos) { store.modo = .huerfanos }
                        TarjetaResumen(icono: "moon.zzz", titulo: "Apps sin usar", buscando: store.cargandoApps || store.completandoApps, listo: true,
                                       valor: "\(store.olvidadas.count)",
                                       detalle: "Sin abrir en \(Ajustes.plazo(ajustes.mesesSinUso)) · \(Formato.tamano(store.olvidadas.compactMap(\.tamano).reduce(0, +)))") {
                            store.filtro = .olvidadas; store.orden = .tamano; store.modo = .apps
                        }
                        TarjetaResumen(icono: "power", titulo: "Arranque", buscando: store.buscandoArranque, listo: store.arranqueBuscado,
                                       valor: "\(store.arranque.filter(\.activo).count)", detalle: arranque) { store.modo = .arranque }
                        TarjetaResumen(icono: "arrow.down.app", titulo: "Actualizaciones", buscando: nov.buscando, listo: nov.buscado,
                                       valor: "\(nov.resultado.nuevas.count)", detalle: "Apps con una versión nueva") { store.modo = .actualizaciones }
                        TarjetaResumen(icono: "chart.bar.xaxis", titulo: "Espacio y duplicados", buscando: false, listo: true,
                                       valor: "Ver", detalle: "Son tus archivos: se miran aparte, en su pestaña") { store.modo = .espacio }
                    }
                }
                .padding(16)
            }
        }
        .onAppear { esp.medirDisco() }
    }

    func marcado(_ l: [Resto], _ m: Set<String>) -> Int64 {
        l.filter { !$0.soloInfo && m.contains($0.id) }.sinAnidados.reduce(0) { $0 + $1.tamano }
    }

    var huerfanos: String {
        let n = store.huerfanos.filter { !$0.soloInfo }.count, i = store.huerfanos.count - n
        return (n == 1 ? "1 resto" : "\(n) restos") + " de apps borradas" + (i > 0 ? " · \(i) \(i == 1 ? "aviso" : "avisos")" : "")
    }

    var arranque: String {
        let rotos = store.arranque.filter { !$0.programaExiste }.count
        return "Se abren o funcionan solos" + (rotos > 0 ? " · \(rotos) \(rotos == 1 ? "apunta" : "apuntan") a algo que ya no existe" : "")
    }

    var total: some View {
        let t = marcado(store.limpieza, store.marcadosLimpieza) + marcado(store.huerfanos, store.marcadosHuerfanos)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            if store.buscandoLimpieza || store.buscandoHuerfanos {
                ProgressView().controlSize(.small)
                Text("Revisando… va sumando \(Formato.tamano(t))").foregroundStyle(.secondary)
            } else {
                Text(Formato.tamano(t)).font(.system(size: 34, weight: .bold, design: .rounded)).foregroundColor(.turquesa).monospacedDigit()
                Text("puedes liberar con Limpieza y Huérfanos").foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    var disco: some View {
        VStack(alignment: .leading, spacing: 6) {
            if esp.capacidad > 0 {
                HStack {
                    Text("Tu disco").fontWeight(.medium)
                    Spacer()
                    Text("\(Formato.tamano(esp.libre)) libres de \(Formato.tamano(esp.capacidad))").foregroundStyle(.secondary).monospacedDigit()
                }
                BarraProporcion(valor: 1 - Double(esp.libre) / Double(esp.capacidad)).frame(height: 10)
            }
        }
    }
}

struct TarjetaResumen: View {
    let icono: String
    let titulo: String
    let buscando: Bool
    let listo: Bool
    let valor: String
    let detalle: String
    let abrir: () -> Void

    var body: some View {
        Button(action: abrir) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icono).foregroundColor(.turquesa)
                    Text(titulo).fontWeight(.medium)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
                if buscando {
                    ProgressView().controlSize(.small).frame(height: 28)
                } else {
                    Text(listo ? valor : "—").font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit().frame(height: 28)
                }
                Text(listo || buscando ? detalle : "Sin revisar").font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .topLeading)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.10), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
