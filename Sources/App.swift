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
    /// Apps soltadas sobre el icono del Dock o abiertas con «Abrir con › SinRastro».
    func application(_ application: NSApplication, open urls: [URL]) {
        for u in urls { Store.shared.analizar(url: u) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidBecomeActive(_ notification: Notification) {
        Store.shared.comprobarAcceso()
    }
}
