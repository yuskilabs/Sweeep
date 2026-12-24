import SwiftUI
import AppKit

// MARK: - Resumen (pantalla de inicio)

/// Lanza las búsquedas de las demás secciones y enseña el resultado junto. No borra nada: cada tarjeta lleva a su sección.
struct VistaResumen: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ajustes: Ajustes
    @ObservedObject var nov = NovedadesStore.shared
    @ObservedObject var esp = EspacioStore.shared

    var revisando: Bool {
        store.buscandoHuerfanos || store.buscandoLimpieza || store.buscandoArranque || nov.buscando
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                AvisoVersion()
                principal
                if esp.capacidad > 0 { disco }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 14) { tarjetas }
            }
            .padding(.horizontal, Medidas.margen)
            .padding(.top, Medidas.arriba)
            .padding(.bottom, 24)
        }
        .onAppear { esp.medirDisco() }
    }

    // MARK: Lo que se puede liberar

    var principal: some View {
        let t = store.liberable(.limpieza) + store.liberable(.huerfanos)
        return HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 5) {
                if store.revisado || store.limpiezaBuscada || store.huerfanosBuscados {
                    Text(revisando ? "De momento puedes liberar" : "Puedes liberar").font(.headline).foregroundStyle(.secondary)
                    Text(Formato.tamano(t))
                        .font(.system(size: 50, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(LinearGradient(colors: [.marcaAzul, .marcaTurquesa], startPoint: .leading, endPoint: .trailing))
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.4), value: t)
                } else {
                    Text("Revisa tu Mac").font(.system(size: 36, weight: .bold, design: .rounded))
                }
                Text(pie).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            BotonRevisar(revisando: revisando, desactivado: store.cargandoApps || store.borrando) { store.revisarTodo() }
        }
        .padding(24)
        .background(FondoTarjeta(radio: 16))
    }

    var pie: String {
        if revisando { return "Buscando en todas las secciones. Puedes seguir usando Sweeep mientras tanto." }
        guard let f = store.fechaRevision else { return "Todas las búsquedas de una vez. Aquí no se borra nada: tú decides en cada sección." }
        let hace = Date().timeIntervalSince(f) < 60 ? "hace un momento" : Formato.relativa.localizedString(for: f, relativeTo: Date())
        return "Revisado \(hace). Aquí no se borra nada: tú decides en cada sección."
    }

    // MARK: Disco

    var disco: some View {
        let r = store.reparto(capacidad: esp.capacidad, libre: esp.libre)
        let partes: [(String, Int64, Color)] = [
            ("Apps", r.apps, .marcaAzul), ("Datos de apps", r.datos, .marcaTurquesa),
            ("Se puede liberar", r.liberable, .orange), ("Todo lo demás", r.resto, Color(red: 0.45, green: 0.47, blue: 0.53))
        ].filter { $0.1 > 0 }
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Tu disco").fontWeight(.semibold)
                if store.completandoApps || store.calculandoDatos { ProgressView().controlSize(.mini).help("Midiendo las apps y sus datos") }
                Spacer()
                Text("\(Formato.tamano(esp.libre)) libres de \(Formato.tamano(esp.capacidad))").foregroundStyle(.secondary).monospacedDigit()
            }
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(partes, id: \.0) { p in
                        Rectangle().fill(p.2)
                            .frame(width: max(3, g.size.width * Double(p.1) / Double(esp.capacidad) - 2))
                            .help("\(p.0): \(Formato.tamano(p.1))")
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
                .background(Color.primary.opacity(0.09))
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .frame(height: 14)
            .animation(.easeOut(duration: 0.4), value: partes.map(\.1))
            .accessibilityHidden(true)
            HStack(spacing: 18) {
                ForEach(partes, id: \.0) { p in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 3).fill(p.2).frame(width: 10, height: 10)
                        Text(p.0)
                        Text(Formato.tamano(p.1)).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 0)
            }
            .font(.callout)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(18)
        .background(FondoTarjeta(radio: 16))
        .help("Aproximado: las apps y sus datos se miden al abrir Sweeep")
    }

    // MARK: Secciones

    @ViewBuilder var tarjetas: some View {
        TarjetaResumen(modo: .limpieza, buscando: store.buscandoLimpieza, listo: store.limpiezaBuscada,
                       valor: Formato.tamano(store.liberable(.limpieza)), detalle: "Cachés, registros e instaladores marcados") { store.modo = .limpieza }
        TarjetaResumen(modo: .huerfanos, buscando: store.buscandoHuerfanos, listo: store.huerfanosBuscados,
                       valor: Formato.tamano(store.liberable(.huerfanos)), detalle: huerfanos) { store.modo = .huerfanos }
        TarjetaResumen(modo: .apps, titulo: "Apps sin usar", icono: "moon.zzz.fill", color: Store.Modo.sinUsar,
                       buscando: store.cargandoApps || store.completandoApps, listo: true, valor: "\(store.olvidadas.count)",
                       detalle: "Sin abrir en \(Ajustes.plazo(ajustes.mesesSinUso)) · \(Formato.tamano(store.olvidadas.compactMap(\.tamano).reduce(0, +)))") {
            store.filtro = .olvidadas; store.orden = .tamano; store.modo = .apps
        }
        TarjetaResumen(modo: .actualizaciones, buscando: nov.buscando, listo: nov.buscado,
                       valor: "\(nov.resultado.nuevas.count)", detalle: "Apps con una versión nueva") { store.modo = .actualizaciones }
        TarjetaResumen(modo: .arranque, buscando: store.buscandoArranque, listo: store.arranqueBuscado,
                       valor: "\(store.arranque.filter(\.activo).count)", detalle: arranque) { store.modo = .arranque }
        TarjetaResumen(modo: .espacio, buscando: false, listo: true,
                       valor: "Ver", detalle: "Carpetas, archivos grandes y duplicados") { store.modo = .espacio }
    }

    var huerfanos: String {
        guard store.huerfanosBuscados else { return "Restos de apps que ya no están" }
        let n = store.huerfanos.filter { !$0.soloInfo }.count, i = store.huerfanos.count - n
        return (n == 1 ? "1 resto" : "\(n) restos") + " de apps borradas" + (i > 0 ? " · \(i) \(i == 1 ? "aviso" : "avisos")" : "")
    }

    var arranque: String {
        let rotos = store.arranque.filter { !$0.programaExiste }.count
        return "Se abren o funcionan solos" + (rotos > 0 ? " · \(rotos) \(rotos == 1 ? "apunta" : "apuntan") a algo que ya no existe" : "")
    }
}

/// El remolino de la marca sobre un disco claro, como el icono de la app. Mientras busca, da vueltas.
struct BotonRevisar: View {
    @EnvironmentObject var store: Store
    let revisando: Bool
    let desactivado: Bool
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            Text(revisando ? "Revisando" : store.revisado ? "Repetir" : "Revisar")
                .font(.system(size: 14, weight: .semibold))
        }
        .buttonStyle(EstiloRemolino(girando: revisando))
        .disabled(desactivado || revisando)
        .help(store.revisado ? "Vuelve a lanzar todas las búsquedas. No borra nada." : "Lanza todas las búsquedas. No borra nada.")
    }
}

/// Lleva la cuenta del giro para que el remolino se pare donde está y siga desde ahí la próxima vez.
final class Giro: ObservableObject {
    private var base = 0.0
    private var inicio: Date?

    func angulo(_ d: Date) -> Double { base + (inicio.map { max(d.timeIntervalSince($0), 0) } ?? 0) * 200 }

    func cambiar(_ girando: Bool) {
        if girando { if inicio == nil { inicio = Date() } }
        else { base = angulo(Date()).truncatingRemainder(dividingBy: 360); inicio = nil }
    }
}

struct RemolinoQueGira: View {
    let girando: Bool
    let lado: CGFloat
    @StateObject private var giro = Giro()
    @Environment(\.accessibilityReduceMotion) var quieto

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !girando || quieto)) { t in
            Logo(tamano: lado).rotationEffect(.degrees(quieto ? 0 : giro.angulo(t.date)))
        }
        .frame(width: lado, height: lado)
        .onAppear { giro.cambiar(girando) }
        .onChange(of: girando) { giro.cambiar($0) }
        .accessibilityHidden(true)
    }
}

struct EstiloRemolino: ButtonStyle {
    let girando: Bool
    func makeBody(configuration: Configuration) -> some View { Cuerpo(c: configuration, girando: girando) }

    struct Cuerpo: View {
        let c: ButtonStyle.Configuration
        let girando: Bool
        @StateObject private var raton = Raton()
        @Environment(\.isEnabled) var activo
        @Environment(\.accessibilityReduceMotion) var quieto

        var body: some View {
            let encima = raton.encima && activo
            VStack(spacing: 10) {
                RemolinoQueGira(girando: girando, lado: 82)
                    .frame(width: 114, height: 114)
                    .background(
                        Circle()
                            .fill(LinearGradient(colors: [.white, Color(red: 0.91, green: 0.91, blue: 0.93)], startPoint: .top, endPoint: .bottom))
                            .overlay(Circle().strokeBorder(Color.black.opacity(0.07)))
                            .brightness(c.isPressed ? -0.05 : 0)
                            .shadow(color: encima ? .marcaAzul.opacity(0.45) : .black.opacity(0.18), radius: encima ? 13 : 8, y: encima ? 3 : 4)
                    )
                    .scaleEffect(quieto ? 1 : c.isPressed ? 0.96 : encima ? 1.04 : 1)
                c.label.foregroundColor(encima ? .turquesa : .primary)
            }
            .frame(minWidth: 126)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.18), value: raton.encima)
            .animation(.easeOut(duration: 0.12), value: c.isPressed)
            .onHover { raton.encima = $0 }
        }
    }
}

struct TarjetaResumen: View {
    let modo: Store.Modo
    var titulo: String?
    var icono: String?
    var color: Color?
    let buscando: Bool
    let listo: Bool
    let valor: String
    let detalle: String
    let abrir: () -> Void

    var body: some View {
        Button(action: abrir) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    Ficha(icono: icono ?? modo.icono, color: color ?? modo.color)
                    Text(titulo ?? modo.rawValue).fontWeight(.semibold).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                Group {
                    if buscando { ProgressView().controlSize(.small) }
                    else { Text(listo ? valor : "Sin revisar").font(.system(size: listo ? 25 : 17, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundColor(listo ? .primary : .secondary) }
                }
                .frame(height: 30)
                Text(detalle).font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .topLeading)
            }
            .padding(15)
        }
        .buttonStyle(EstiloTarjeta())
    }
}

// MARK: - Versión nueva de Sweeep

/// Qué ventanita está abierta (aquí no se usa el estado propio de las vistas).
final class Desplegable: ObservableObject {
    @Published var abierto = false
}

struct AvisoVersion: View {
    @ObservedObject var act = Actualizador.shared
    @EnvironmentObject var store: Store
    @StateObject private var notas = Desplegable()

    var body: some View {
        if let v = act.versionNueva {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 46, height: 46).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hay una versión nueva: Sweeep \(v)").font(.headline)
                    Text(act.instalando ? "Descargando y comprobando la firma…" : "Se instala y se vuelve a abrir sola. La anterior va a la Papelera.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if !act.notas.isEmpty {
                    Button("Qué hay de nuevo") { notas.abierto = true }
                        .popover(isPresented: $notas.abierto, arrowEdge: .bottom) {
                            ScrollView { NotasDeVersion(notas: act.notas).padding(18) }
                                .frame(width: 380).frame(maxHeight: 380)
                        }
                }
                Button { act.instalar(v) } label: { Text(act.instalando ? "Actualizando…" : "Actualizar").fontWeight(.medium) }
                    .buttonStyle(.borderedProminent)
                    .tint(.turquesa)
                    .disabled(act.instalando || store.borrando)
            }
            .controlSize(.large)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.turquesa.opacity(0.13)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.turquesa.opacity(0.30)))
        }
    }
}

struct NotasDeVersion: View {
    let notas: [NotasVersion]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(notas) { n in
                VStack(alignment: .leading, spacing: 7) {
                    Text("Sweeep \(n.version)").font(.headline)
                    ForEach(Array(n.lineas.enumerated()), id: \.offset) { _, l in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle().fill(Color.turquesa).frame(width: 5, height: 5).offset(y: -2)
                            Text(.init(l)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
