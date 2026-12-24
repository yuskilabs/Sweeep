import SwiftUI
import AppKit

// Piezas comunes del diseño (4.0). Todas las pestañas usan estas: encabezado, tarjetas, pantalla vacía y barra inferior.

extension Store.Modo {
    var icono: String {
        switch self {
        case .resumen: return "gauge.medium"
        case .apps: return "square.grid.2x2.fill"
        case .actualizaciones: return "arrow.down.circle.fill"
        case .arranque: return "power"
        case .extensiones: return "puzzlepiece.extension.fill"
        case .limpieza: return "sparkles"
        case .huerfanos: return "questionmark.folder.fill"
        case .espacio: return "chart.bar.fill"
        case .historial: return "clock.arrow.circlepath"
        }
    }

    var color: Color {
        switch self {
        case .resumen, .limpieza: return .turquesa
        case .apps: return Color(red: 0.23, green: 0.43, blue: 0.91)
        case .actualizaciones: return Color(red: 0.13, green: 0.62, blue: 0.35)
        case .arranque: return Color(red: 0.42, green: 0.44, blue: 0.50)
        case .extensiones: return Color(red: 0.75, green: 0.30, blue: 0.55)
        case .huerfanos: return Color(red: 0.88, green: 0.48, blue: 0.08)
        case .espacio: return Color(red: 0.10, green: 0.58, blue: 0.66)
        case .historial: return Color(red: 0.45, green: 0.35, blue: 0.86)
        }
    }

    static let sinUsar = Color(red: 0.45, green: 0.35, blue: 0.86)
}

enum Medidas {
    static let margen: CGFloat = 24
    /// La barra de título es transparente: los botones empiezan por debajo para que se puedan pulsar.
    static let arriba: CGFloat = 30
}

// MARK: - Fondos

/// Fondo translúcido de barra lateral, como en Ajustes del Sistema.
struct FondoLateral: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .sidebar
        v.blendingMode = .behindWindow
        return v
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct FondoTarjeta: View {
    var radio: CGFloat = 13
    var body: some View {
        RoundedRectangle(cornerRadius: radio, style: .continuous).fill(Color.primary.opacity(0.045))
            .overlay(RoundedRectangle(cornerRadius: radio, style: .continuous).strokeBorder(Color.primary.opacity(0.07)))
    }
}

struct Tarjeta<C: View>: View {
    @ViewBuilder var contenido: C
    var body: some View {
        VStack(spacing: 0) { contenido }.background(FondoTarjeta())
    }
}

extension View {
    /// Una fila de una tarjeta. Cada fila lleva su trozo de fondo para que las listas largas se carguen poco a poco.
    func enTarjeta(primera: Bool = false, ultima: Bool = false) -> some View {
        let forma = UnevenRoundedRectangle(topLeadingRadius: primera ? 13 : 0, bottomLeadingRadius: ultima ? 13 : 0,
                                           bottomTrailingRadius: ultima ? 13 : 0, topTrailingRadius: primera ? 13 : 0, style: .continuous)
        return self
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(forma.fill(Color.primary.opacity(0.045)))
            .overlay(alignment: .top) { if !primera { Divider().opacity(0.7).padding(.leading, 14) } }
            .padding(.bottom, ultima ? 14 : 0)
            .padding(.horizontal, Medidas.margen)
    }
}

/// Lista de tarjetas con desplazamiento. Las filas van con `enTarjeta`.
struct ListaTarjetas<C: View>: View {
    @ViewBuilder var contenido: C
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) { contenido }.padding(.top, 2).padding(.bottom, 4)
        }
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Iconos y encabezado

/// Icono blanco en un recuadro de color.
struct Ficha: View {
    let icono: String
    let color: Color
    var lado: CGFloat = 30

    var body: some View {
        Image(systemName: icono)
            .font(.system(size: lado * 0.5, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: lado, height: lado)
            .background(RoundedRectangle(cornerRadius: lado * 0.27, style: .continuous)
                .fill(LinearGradient(colors: [color.opacity(0.82), color], startPoint: .top, endPoint: .bottom)))
            .accessibilityHidden(true)
    }
}

struct Encabezado<B: View>: View {
    let modo: Store.Modo
    var titulo: String?
    let texto: String
    var nota: String?
    @ViewBuilder var botones: B

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Ficha(icono: modo.icono, color: modo.color, lado: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo ?? modo.rawValue).font(.title2.bold())
                Text(texto).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let nota { Text(nota).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) { botones }.controlSize(.large).fixedSize()
        }
        .padding(.horizontal, Medidas.margen)
        .padding(.top, Medidas.arriba)
        .padding(.bottom, 16)
    }
}

// MARK: - Pantallas vacías y esperas

struct PantallaVacia<B: View>: View {
    let icono: String
    let color: Color
    let titulo: String
    var texto: String?
    @ViewBuilder var botones: B

    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            ZStack {
                Circle().fill(color.opacity(0.07)).frame(width: 148, height: 148)
                Circle().fill(color.opacity(0.11)).frame(width: 108, height: 108)
                Ficha(icono: icono, color: color, lado: 64)
            }
            .padding(.bottom, 4)
            Text(titulo).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
            if let texto {
                Text(texto).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 440)
            }
            HStack(spacing: 10) { botones }.controlSize(.large).padding(.top, 4)
            Spacer()
        }
        .padding(.horizontal, Medidas.margen)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension PantallaVacia where B == EmptyView {
    init(icono: String, color: Color, titulo: String, texto: String? = nil) {
        self.init(icono: icono, color: color, titulo: titulo, texto: texto) { EmptyView() }
    }
}

/// El remolino de la marca, girando mientras se busca.
struct Remolino: View {
    @Environment(\.accessibilityReduceMotion) var quieto
    var lado: CGFloat = 54

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: quieto)) { t in
            Logo(tamano: lado)
                .rotationEffect(.degrees(quieto ? 0 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4 * 360))
        }
        .frame(width: lado, height: lado)
        .accessibilityHidden(true)
    }
}

struct Buscando<B: View>: View {
    let texto: String
    var detalle: String?
    var progreso: Double?
    @ViewBuilder var botones: B

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Remolino()
            Text(texto).foregroundStyle(.secondary)
            if let progreso { ProgressView(value: min(max(progreso, 0), 1)).frame(width: 260).tint(.turquesa) }
            if let detalle {
                Text(detalle).font(.caption).foregroundStyle(.secondary).monospacedDigit().multilineTextAlignment(.center)
                    .lineLimit(2).truncationMode(.middle).frame(maxWidth: 480, minHeight: 30)
            }
            botones
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension Buscando where B == EmptyView {
    init(texto: String, detalle: String? = nil, progreso: Double? = nil) {
        self.init(texto: texto, detalle: detalle, progreso: progreso) { EmptyView() }
    }
}

/// Aviso en una franja de color, dentro del margen.
struct Franja<B: View>: View {
    let icono: String
    var color: Color = .turquesa
    let texto: String
    @ViewBuilder var botones: B

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icono).foregroundColor(color)
            Text(.init(texto)).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            botones
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(color.opacity(0.11)))
        .padding(.horizontal, Medidas.margen)
        .padding(.bottom, 10)
    }
}

extension Franja where B == EmptyView {
    init(icono: String, color: Color = .turquesa, texto: String) { self.init(icono: icono, color: color, texto: texto) { EmptyView() } }
}

/// Explicación en pequeño, al pie de una lista.
struct NotaPie: View {
    let texto: String
    init(_ t: String) { texto = t }
    var body: some View {
        Label(texto, systemImage: "info.circle")
            .font(.caption).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Medidas.margen)
            .padding(.vertical, 8)
    }
}

// MARK: - Barra inferior

/// Cuánto hay marcado a la izquierda, acciones secundarias y el botón principal.
struct PieAccion<Extra: View>: View {
    let bytes: Int64
    let detalle: String
    let boton: String
    var icono = "trash"
    var color: Color = .red
    let desactivado: Bool
    let ocupado: Bool
    let accion: () -> Void
    @ViewBuilder var extra: Extra

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Formato.tamano(bytes))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(bytes > 0 ? .turquesa : .secondary)
                Text(detalle).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            .fixedSize()
            Spacer(minLength: 0)
            if ocupado { ProgressView().controlSize(.small) }
            extra
            Button(role: .destructive, action: accion) {
                Label(boton, systemImage: icono).lineLimit(1).fixedSize().padding(.horizontal, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(color)
            .disabled(desactivado)
        }
        .padding(.horizontal, Medidas.margen)
        .padding(.vertical, 12)
        .background(Color.primary.opacity(0.025))
        .overlay(alignment: .top) { Divider() }
    }
}

// MARK: - Botones

/// Si el ratón está encima. En un objeto aparte porque aquí no se usa el estado propio de las vistas.
final class Raton: ObservableObject {
    @Published var encima = false
}

/// Se hunde un poco al pulsar y se aclara al pasar por encima.
struct EstiloTarjeta: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Cuerpo(c: configuration) }

    struct Cuerpo: View {
        let c: ButtonStyle.Configuration
        @StateObject private var raton = Raton()
        @Environment(\.accessibilityReduceMotion) var quieto

        var body: some View {
            c.label
                .background(FondoTarjeta())
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.primary.opacity(raton.encima ? 0.04 : 0)))
                .contentShape(RoundedRectangle(cornerRadius: 13))
                .scaleEffect(c.isPressed && !quieto ? 0.98 : 1)
                .animation(.easeOut(duration: 0.15), value: c.isPressed)
                .animation(.easeOut(duration: 0.15), value: raton.encima)
                .onHover { raton.encima = $0 }
        }
    }
}

/// Fila del menú lateral (también en Ajustes).
struct FilaMenu<Icono: View>: View {
    let titulo: String
    let activo: Bool
    var dato: String?
    var avisa = false           // el dato va en un globo azul
    let accion: () -> Void
    @ViewBuilder var icono: Icono
    @StateObject private var raton = Raton()

    var body: some View {
        Button(action: accion) {
            HStack(spacing: 10) {
                icono
                Text(titulo).fontWeight(activo ? .semibold : .regular).lineLimit(1)
                Spacer(minLength: 4)
                if let dato {
                    Text(dato)
                        .font(.caption.weight(avisa ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundColor(activo || avisa ? .white : .secondary)
                        .padding(.horizontal, avisa ? 7 : 0)
                        .padding(.vertical, avisa ? 1 : 0)
                        .background(Capsule().fill(avisa ? (activo ? Color.white.opacity(0.25) : Color.turquesa) : .clear))
                }
            }
            .foregroundColor(activo ? .white : .primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(activo ? Color.turquesa : Color.primary.opacity(raton.encima ? 0.07 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { raton.encima = $0 }
        .accessibilityAddTraits(activo ? .isSelected : [])
    }
}
