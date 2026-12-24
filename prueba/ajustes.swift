import SwiftUI
import AppKit
arrancar {
    let act = Actualizador.shared
    let doc = "# T\nnada\n## 4.10\n- **a** b\n- c\n## 4.0\n- d\n## 3.9\n"
    ok(NotasVersion.leer(doc) == [NotasVersion(version: "4.10", lineas: ["**a** b", "c"]), NotasVersion(version: "4.0", lineas: ["d"])], "leer notas")
    act.versionNueva = "4.1"; act.estado = .disponible("4.1"); act.notas = NotasVersion.instalada
    Ajustes.shared.exclusiones = ["/Users/Shared/no tocar"]
    let principal = ventana!
    for (i, sec) in SeccionAjustes.allCases.enumerated() {
        VentanaAjustes.shared.mostrar(sec); ventana = VentanaAjustes.shared.ventana!
        await captura("aj\(i)")
    }
    NSApp.appearance = NSAppearance(named: .aqua)
    VentanaAjustes.shared.mostrar(.actualizaciones); await captura("ajc1")
    VentanaAjustes.shared.mostrar(.acerca); await captura("ajc7")
    ventana.performClose(nil); await esperar(1); ok(VentanaAjustes.shared.ventana == nil && principal.isVisible, "se cierra y se libera")
    ok(NSApp.mainMenu?.items.first?.submenu?.items.contains { $0.title == "Ajustes…" && $0.keyEquivalent == "," } == true, "⌘, en el menú")
    // La búsqueda de verdad en GitHub: la publicada es anterior, así que no avisa
    act.estado = .sinBuscar; act.buscar(manual: true); await esperar(40) { act.estado != .buscando }
    print(act.estado); ok(act.estado == .alDia && act.versionNueva == nil, "al día")
}
