import SwiftUI
import AppKit

@main
struct SweeepApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store.shared
    @StateObject private var ajustes = Ajustes.shared

    var body: some Scene {
        Window("Sweeep", id: "principal") {
            ContentView()
                .environmentObject(store)
                .environmentObject(ajustes)
        }
        .defaultSize(width: 1200, height: 780)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appSettings) {
                Button("Ajustes…") { VentanaAjustes.shared.mostrar() }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(after: .appInfo) {
                Button("Buscar actualizaciones de Sweeep") {
                    Actualizador.shared.buscar(manual: true)
                    VentanaAjustes.shared.mostrar(.actualizaciones)
                }
            }
            CommandMenu("Acciones") {
                Button("Buscar app") { store.enfocarBusqueda() }
                    .keyboardShortcut("f", modifiers: .command)
                Button("Volver a buscar") { store.volverABuscar() }
                    .keyboardShortcut("r", modifiers: .command)
                Divider()
                Button("Guardar copia de la app…") { CopiasStore.shared.prepararGuardar() }
                    .disabled(!store.sePuedeCopiar)
                Button("Restaurar una copia…") { CopiasStore.shared.elegirCopia() }
                    .disabled(store.borrando)
                Divider()
                Button("Desinstalar o mover a la Papelera") { store.atajoBorrar() }
                    .keyboardShortcut(.delete, modifiers: .command)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Ajustes.shared.prepararMenuFinder()
        if Ajustes.shared.usarHomebrew { Homebrew.cargar() }
        Actualizador.shared.buscarSiToca()
    }

    /// Apps soltadas sobre el icono del Dock, «Abrir con › Sweeep» y enlaces sweeep:// del menú del Finder.
    func application(_ application: NSApplication, open urls: [URL]) {
        let enlaces = urls.filter { $0.scheme == "sweeep" }
        let archivos = urls.filter { $0.isFileURL }
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            enlaces.forEach { Store.shared.abrirEnlace($0) }
            if !archivos.isEmpty { Store.shared.abrir(archivos) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Store.shared.puedeSalir() ? .terminateNow : .terminateCancel
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        Store.shared.comprobarAcceso()
        Actualizador.shared.buscarSiToca()
    }
}
