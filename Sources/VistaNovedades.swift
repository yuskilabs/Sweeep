import SwiftUI
import AppKit

final class NovedadesStore: ObservableObject {
    static let shared = NovedadesStore()
    @Published var resultado = Novedades.Resultado()
    @Published var buscando = false
    @Published var buscado = false
    @Published var hechas = 0
    @Published var total = 0
    @Published var verSinFuente = false

    func buscar(_ apps: [AppInfo]) {
        guard !buscando else { return }
        // De las apps duplicadas basta con mirar una por versión.
        var vistas = Set<String>()
        let lista = apps.filter { vistas.insert($0.bundleID.lowercased() + "@" + $0.version).inserted }
        buscando = true; hechas = 0; total = lista.count
        DispatchQueue.global(qos: .userInitiated).async {
            if Ajustes.shared.usarHomebrew { Homebrew.ponerAlDia() }
            let r = Novedades.buscar(lista) { n in DispatchQueue.main.async { self.hechas = n } }
            Log.write("actualizaciones: \(r.nuevas.count) nuevas, \(r.alDia) al día, \(r.sinFuente.count) sin fuente, \(r.sinRespuesta.count) sin respuesta")
            DispatchQueue.main.async {
                self.resultado = r
                self.buscando = false
                self.buscado = true
            }
        }
    }
}

// MARK: - Actualizaciones

struct VistaNovedades: View {
    @EnvironmentObject var store: Store
    @ObservedObject var nov = NovedadesStore.shared

    var body: some View {
        VStack(spacing: 0) {
            Encabezado(modo: .actualizaciones, texto: "Qué apps tienen una versión nueva. Sweeep solo avisa: cada una se actualiza en su sitio.") {
                if nov.buscado {
                    Button { nov.buscar(store.apps) } label: { Label("Volver a buscar", systemImage: "arrow.clockwise") }
                        .disabled(nov.buscando || store.cargandoApps)
                }
            }
            if nov.buscando {
                Buscando(texto: "Preguntando por cada app…", detalle: "\(nov.hechas) de \(nov.total) apps",
                         progreso: Double(nov.hechas) / Double(max(nov.total, 1)))
            } else if !nov.buscado {
                PantallaVacia(icono: Store.Modo.actualizaciones.icono, color: Store.Modo.actualizaciones.color,
                              titulo: "Mira qué apps se han quedado atrás",
                              texto: "Se pregunta a la App Store, a la web de cada autor y a la lista de Homebrew. Solo se envía el identificador de las apps de la App Store, y solo cuando pulsas.") {
                    Button("Buscar") { nov.buscar(store.apps) }
                        .buttonStyle(.borderedProminent).tint(.turquesa).disabled(store.cargandoApps)
                }
            } else {
                if nov.resultado.nuevas.isEmpty {
                    PantallaVacia(icono: "checkmark", color: .green, titulo: "No he encontrado versiones nuevas")
                } else {
                    let nuevas = nov.resultado.nuevas
                    ListaTarjetas {
                        ForEach(nuevas) { n in
                            FilaNovedad(n: n).enTarjeta(primera: n.id == nuevas.first?.id, ultima: n.id == nuevas.last?.id)
                        }
                    }
                }
                Divider()
                pie
            }
        }
    }

    var pie: some View {
        let r = nov.resultado
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(resumen(r)).font(.callout).foregroundStyle(.secondary)
                Spacer()
                if !r.sinFuente.isEmpty || !r.sinRespuesta.isEmpty {
                    Button(nov.verSinFuente ? "Ocultar" : "Ver cuáles") { nov.verSinFuente.toggle() }.controlSize(.small)
                }
            }
            if nov.verSinFuente {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        if !r.sinFuente.isEmpty { Text("No sé dónde mirar: ").bold() + Text(nombres(r.sinFuente)) }
                        if !r.sinRespuesta.isEmpty { Text("No han contestado: ").bold() + Text(nombres(r.sinRespuesta)) }
                    }
                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 90)
            }
        }
        .padding(.horizontal, Medidas.margen)
        .padding(.vertical, 12)
    }

    /// Sin repetir las que tienen el mismo nombre.
    func nombres(_ l: [AppInfo]) -> String {
        var vistos = Set<String>()
        return l.map(\.nombreVisible).filter { vistos.insert($0).inserted }.joined(separator: ", ")
    }

    func resumen(_ r: Novedades.Resultado) -> String {
        var t = "\(r.nuevas.count) por actualizar · \(r.alDia) al día"
        let resto = r.sinFuente.count + r.sinRespuesta.count
        if resto > 0 { t += " · \(resto) sin comprobar" }
        return t
    }
}

struct FilaNovedad: View {
    let n: AppConNovedad

    var body: some View {
        HStack(spacing: 10) {
            IconoArchivo(n.app.url.path).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(n.app.nombreVisible).lineLimit(1)
                Text(n.origen).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 6) {
                Text(n.app.version).foregroundStyle(.secondary)
                Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                Text(n.nueva).fontWeight(.medium)
            }
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            HStack(spacing: 8) {
                if let e = n.enlace { Button(e.titulo) { NSWorkspace.shared.open(e.url) }.help(e.ayuda) }
                if let a = n.ayudaAbrir { Button("Abrir la app") { NSWorkspace.shared.open(n.app.url) }.help(a) }
            }
            .fixedSize()
            .frame(width: 215, alignment: .trailing)
        }
        .padding(.vertical, 3)
    }
}
