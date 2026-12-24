import SwiftUI
import AppKit
var fallos = 0
func ok(_ c: Bool, _ t: String) { print(c ? "ok   " : "FALLO", t); if !c { fallos += 1 } }
/// Espera sin bloquear el hilo principal.
@MainActor func esperar(_ s: Double, hasta: () -> Bool = { false }) async {
    let f = Date().addingTimeInterval(s)
    while Date() < f && !hasta() { try? await Task.sleep(nanoseconds: 50_000_000) }
}
var ventana: NSWindow!
/// Arranca la app de verdad y lanza las pruebas con su ventana ya abierta.
func arrancar(oscuro: Bool = true, _ pruebas: @escaping @MainActor () async -> Void) {
    setbuf(stdout, nil)
    Task { @MainActor in
        await esperar(3)
        NSApp.appearance = NSAppearance(named: oscuro ? .darkAqua : .aqua)
        // El servicio de iconos de los Mac de GitHub no contesta y los avisos esperan al icono de la app.
        NSApp.applicationIconImage = NSImage(contentsOfFile: Bundle.main.resourcePath! + "/Logo.png")
        NSApp.activate(ignoringOtherApps: true)
        ventana = NSApp.windows.first { $0.isVisible && $0.frame.width > 500 }
        ok(ventana != nil, "ventana abierta")
        await pruebas()
        print(fallos == 0 ? "TODO BIEN" : "\(fallos) FALLOS"); exit(fallos == 0 ? 0 : 1)
    }
    SweeepApp.main()
}
@MainActor func captura(_ nombre: String, hoja: Bool = false) async {
    let ventana: NSWindow = hoja ? (ventana.attachedSheet ?? ventana) : ventana
    print("capturando \(nombre)")
    await esperar(1)
    let png = "/tmp/\(nombre).png", jpg = "/tmp/\(nombre).jpg"
    Buscador.ejecutar("/usr/bin/perl", ["-e", "alarm 8; exec @ARGV", "/usr/sbin/screencapture", "-x", "-o", "-l\(ventana.windowNumber)", png])
    if !FileManager.default.fileExists(atPath: png) {
        print("captura por cacheDisplay")
        let v = ventana.contentView!, r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
        v.cacheDisplay(in: v.bounds, to: r)
        try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: png))
    }
    Buscador.ejecutar("/usr/bin/sips", ["-s", "format", "jpeg", "-s", "formatOptions", "60", "--resampleWidth", "1100", png, "--out", jpg])
    guard let d = try? Data(contentsOf: URL(fileURLWithPath: jpg)) else { ok(false, "captura \(nombre)"); return }
    print("@@INI \(nombre)"); print(d.base64EncodedString(options: .lineLength76Characters)); print("@@FIN")
}
