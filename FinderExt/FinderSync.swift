import Cocoa
import FinderSync

/// Extensión del Finder: clic derecho sobre una app › SinRastro › Desinstalar / Restablecer.
/// Abre la app principal con un enlace sinrastro://accion?app=ruta
@objc(FinderSync)
final class FinderSync: FIFinderSync {
    override init() {
        super.init()
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForItems else { return nil }
        let apps = seleccion()
        guard !apps.isEmpty else { return nil }

        let menu = NSMenu(title: "")
        let principal = NSMenuItem(title: "SinRastro", action: nil, keyEquivalent: "")
        principal.image = FinderSync.logo
        let sub = NSMenu(title: "SinRastro")

        let d = NSMenuItem(title: apps.count > 1 ? "Desinstalar \(apps.count) apps…" : "Desinstalar…",
                           action: #selector(desinstalar(_:)), keyEquivalent: "")
        d.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
        sub.addItem(d)

        let r = NSMenuItem(title: apps.count > 1 ? "Restablecer \(apps.count) apps…" : "Restablecer…",
                           action: #selector(restablecer(_:)), keyEquivalent: "")
        r.image = NSImage(systemSymbolName: "arrow.counterclockwise", accessibilityDescription: nil)
        sub.addItem(r)

        principal.submenu = sub
        menu.addItem(principal)
        return menu
    }

    @objc func desinstalar(_ sender: AnyObject?) { abrir("desinstalar") }
    @objc func restablecer(_ sender: AnyObject?) { abrir("restablecer") }

    private func seleccion() -> [URL] {
        (FIFinderSyncController.default().selectedItemURLs() ?? []).filter { $0.pathExtension.lowercased() == "app" }
    }

    private func abrir(_ accion: String) {
        var c = URLComponents()
        c.scheme = "sinrastro"
        c.host = accion
        c.queryItems = seleccion().map { URLQueryItem(name: "app", value: $0.path) }
        if let u = c.url { NSWorkspace.shared.open(u) }
    }

    /// El icono de la app en versión clara u oscura según el modo del sistema.
    /// Se dibuja a la resolución de la pantalla desde un PNG de 512 px, así que sale nítido en Retina.
    static let logo: NSImage = {
        let lado: CGFloat = 18
        let img = NSImage(size: NSSize(width: lado, height: lado), flipped: false) { rect in
            let oscuro = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                || UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
            let b = Bundle(for: FinderSync.self)
            if let i = b.image(forResource: oscuro ? "MenuOscuro" : "MenuClaro") {
                NSGraphicsContext.current?.imageInterpolation = .high
                i.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            }
            return true
        }
        img.isTemplate = false
        return img
    }()
}
