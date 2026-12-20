import SwiftUI
import AppKit

@main
struct SinRastroApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store.shared
    @StateObject private var ajustes = Ajustes.shared

    var body: some Scene {
        Window("SinRastro", id: "principal") {
            ContentView()
                .environmentObject(store)
                .environmentObject(ajustes)
        }
        .defaultSize(width: 1060, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        Settings {
            AjustesView()
                .environmentObject(ajustes)
                .environmentObject(store)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Ajustes.shared.prepararMenuFinder()
        if Ajustes.shared.usarHomebrew { Homebrew.cargar() }
    }

    /// Apps soltadas sobre el icono del Dock, «Abrir con › SinRastro» y enlaces sinrastro:// del menú del Finder.
    func application(_ application: NSApplication, open urls: [URL]) {
        let enlaces = urls.filter { $0.scheme == "sinrastro" }
        let archivos = urls.filter { $0.isFileURL }
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            enlaces.forEach { Store.shared.abrirEnlace($0) }
            if !archivos.isEmpty { Store.shared.analizar(urls: archivos) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidBecomeActive(_ notification: Notification) {
        Store.shared.comprobarAcceso()
    }
}
