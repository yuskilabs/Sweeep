import SwiftUI
import AppKit

/// Iconos de apps y archivos. Se piden por detrás: macOS puede tardar segundos en prepararlos (tras instalar,
/// actualizar el sistema o rehacer la caché de iconos) y, si se piden al dibujar, la ventana se queda parada.
final class Iconos: ObservableObject {
    static let shared = Iconos()
    private static let lado = 128       // píxeles: 64 puntos en pantallas Retina

    private var listos: [String: NSImage] = [:]
    private var pedidos = Set<String>()
    private var avisoPendiente = false
    private let cola: OperationQueue = {
        let c = OperationQueue()
        c.maxConcurrentOperationCount = 4
        c.qualityOfService = .userInitiated
        return c
    }()

    /// El icono si ya está; si no, lo pide y avisa cuando llegue. Solo desde el hilo principal.
    func icono(_ ruta: String) -> NSImage? {
        if let i = listos[ruta] { return i }
        guard pedidos.insert(ruta).inserted else { return nil }
        cola.addOperation {
            let i = Self.preparar(ruta)
            DispatchQueue.main.async {
                self.listos[ruta] = i
                self.avisar()
            }
        }
        return nil
    }

    /// Junta los que llegan a la vez para no redibujar por cada uno.
    private func avisar() {
        guard !avisoPendiente else { return }
        avisoPendiente = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            self.avisoPendiente = false
            self.objectWillChange.send()
        }
    }

    /// Lo dibuja ya en un mapa de bits, porque NSImage deja ese trabajo para cuando se enseña.
    private static func preparar(_ ruta: String) -> NSImage { dibujar(NSWorkspace.shared.icon(forFile: ruta)) }

    static func dibujar(_ original: NSImage) -> NSImage {
        guard let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: lado, pixelsHigh: lado, bitsPerSample: 8, samplesPerPixel: 4,
                                       hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let g = NSGraphicsContext(bitmapImageRep: r) else { return original }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = g
        g.imageInterpolation = .high
        original.draw(in: NSRect(x: 0, y: 0, width: lado, height: lado))
        NSGraphicsContext.restoreGraphicsState()
        let i = NSImage(size: NSSize(width: lado / 2, height: lado / 2))
        i.addRepresentation(r)
        return i
    }
}

/// El icono de una app o un archivo, con un hueco gris mientras llega.
struct IconoArchivo: View {
    @ObservedObject private var iconos = Iconos.shared
    let ruta: String

    init(_ ruta: String) { self.ruta = ruta }

    var body: some View {
        if let i = iconos.icono(ruta) {
            Image(nsImage: i).resizable()
        } else {
            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.primary.opacity(0.08)).padding(1)
        }
    }
}
