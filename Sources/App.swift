import SwiftUI
import AppKit

@main
struct SinRastroApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store.shared

    var body: some Scene {
        Window("SinRastro", id: "principal") {
            ContentView().environmentObject(store)
        }
        .defaultSize(width: 1020, height: 680)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let servicios = ServiciosFinder()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = servicios
        NSUpdateDynamicServices()
    }

    /// Apps soltadas sobre el icono del Dock o abiertas con «Abrir con › SinRastro».
    func application(_ application: NSApplication, open urls: [URL]) {
        for u in urls { Store.shared.analizar(url: u) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidBecomeActive(_ notification: Notification) {
        Store.shared.comprobarAcceso()
    }
}

/// Menú contextual del Finder (Servicios / Acciones rápidas): «Desinstalar con SinRastro» y «Restablecer con SinRastro».
final class ServiciosFinder: NSObject {
    @objc func desinstalar(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        abrir(pboard, .desinstalar)
    }

    @objc func restablecer(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        abrir(pboard, .restablecer)
    }

    private func abrir(_ pboard: NSPasteboard, _ accion: Store.Accion) {
        let urls = (pboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        Log.write("servicio del Finder (\(accion.rawValue)): \(urls.map(\.path).joined(separator: ", "))")
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            if let u = urls.first(where: { $0.pathExtension.lowercased() == "app" }) {
                Store.shared.analizar(url: u, accion: accion)
            }
        }
    }
}
