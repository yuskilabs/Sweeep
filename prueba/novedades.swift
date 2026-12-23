import SwiftUI
import AppKit
for (a, b, r) in [("1.10.2", "1.9", 1), ("2.0b3", "2.0", -1), ("2.0", "2.0.0", 0), ("5.4 (12)", "5.4 (11)", 1), ("v1.2", "1.2", 0), ("1.0-beta", "1.0", -1), ("2.0b3", "1.9", 1), ("24.12.1", "24.2", 1), ("1.0rc1", "1.0b9", 1)] {
    ok(Versiones.comparar(a, b).rawValue == r, "\(a) frente a \(b): \(Versiones.comparar(a, b).rawValue)")
}
func x(_ s: String) -> Data { ("<?xml version=\"1.0\"?><rss xmlns:sparkle=\"http://www.andymatuschak.org/xml-namespaces/sparkle\"><channel>" + s + "</channel></rss>").data(using: .utf8)! }
let ap = x("""
<item><sparkle:version>100</sparkle:version><sparkle:shortVersionString>1.0</sparkle:shortVersionString><enclosure url="a"/></item>
<item><enclosure url="b" sparkle:version="120" sparkle:shortVersionString="1.2"/></item>
<item><sparkle:version>130</sparkle:version><sparkle:channel>beta</sparkle:channel></item>
<item><sparkle:version>140</sparkle:version><sparkle:minimumSystemVersion>99.0</sparkle:minimumSystemVersion></item>
<item><enclosure url="c" sparkle:version="150" sparkle:os="windows"/></item>
""")
ok(LectorAppcast.ultima(ap)?.visible == "1.2", "appcast: sin betas, ni Windows, ni macOS futuros")
ok(LectorAppcast.ultima("no soy xml".data(using: .utf8)!) == nil, "respuesta que no es un appcast")
ok(!Novedades.hayNueva("7.0.1", visible: "7.0", interna: "7.0.1") && Novedades.hayNueva("7.0.2", visible: "7.0", interna: "7.0.1") && !Novedades.hayNueva("abc", visible: "1", interna: ""), "Homebrew con número interno")
// Iconos: el mapa de bits sale igual que el original (rojo arriba, azul abajo), dibujado fuera del hilo principal
let doble = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { r in
    NSColor.red.setFill(); NSRect(x: 0, y: 32, width: 64, height: 32).fill(); NSColor.blue.setFill(); NSRect(x: 0, y: 0, width: 64, height: 32).fill(); return true
}
var dib: NSImage?; let sem = DispatchSemaphore(value: 0); DispatchQueue.global().async { dib = Iconos.dibujar(doble); sem.signal() }; sem.wait()
let rep = dib!.representations[0] as! NSBitmapImageRep
let ar = rep.colorAt(x: 64, y: 10)!, ab = rep.colorAt(x: 64, y: 118)!
ok(dib!.size.width == 64 && rep.pixelsWide == 128 && ar.redComponent > 0.8 && ar.blueComponent < 0.4 && ab.blueComponent > 0.8 && ab.redComponent < 0.4, "icono dibujado: \(ar) \(ab)")
// Apps de mentira con fuentes de verdad
func app(_ n: String, _ id: String, _ v: String, _ feed: String? = nil, mas: Bool = false) {
    let c = "/Applications/\(n).app/Contents"; try! FileManager.default.createDirectory(atPath: c + "/MacOS", withIntermediateDirectories: true)
    var d: [String: Any] = ["CFBundleIdentifier": id, "CFBundleName": n, "CFBundleExecutable": "x", "CFBundleShortVersionString": v, "CFBundleVersion": v, "CFBundlePackageType": "APPL"]
    if let feed { d["SUFeedURL"] = feed }
    NSDictionary(dictionary: d).write(toFile: c + "/Info.plist", atomically: true)
    FileManager.default.createFile(atPath: c + "/MacOS/x", contents: Data([1]))
    if mas { try! FileManager.default.createDirectory(atPath: c + "/_MASReceipt", withIntermediateDirectories: true); FileManager.default.createFile(atPath: c + "/_MASReceipt/receipt", contents: Data([1])) }
}
app("IINA", "com.colliderli.iina", "0.0.1", "https://www.iina.io/appcast.xml")
app("Spotify", "com.spotify.client", "1.0")
app("VLC", "org.videolan.vlc", "999.0")
app("The Unarchiver", "com.macpaw.site.theunarchiver", "1.0", nil, mas: true)
app("Magnet", "com.crowdcafe.windowmagnet", "1.0", nil, mas: true)
app("Desconocida", "com.nadie.nada", "1.0")
app("Rota", "com.rota.rota", "1.0", "https://no-existe.invalid/appcast.xml")

arrancar {
    let s = Store.shared, n = NovedadesStore.shared
    await esperar(30) { !s.cargandoApps }
    s.modo = .actualizaciones; await captura("novedades-inicio")
    let t = Date(); n.buscar(s.apps); await esperar(120) { !n.buscando }
    print("tardó \(Int(Date().timeIntervalSince(t))) s")
    for a in n.resultado.nuevas { print("   ", a.app.nombreVisible, a.app.version, "→", a.nueva, "|", a.origen, "|", a.destino?.absoluteString ?? "-") }
    print("al día \(n.resultado.alDia); sin fuente: \(n.resultado.sinFuente.map(\.nombreVisible)); sin respuesta: \(n.resultado.sinRespuesta.map(\.nombreVisible))")
    func nueva(_ x: String) -> AppConNovedad? { n.resultado.nuevas.first { $0.app.nombreVisible == x } }
    ok(nueva("IINA") != nil, "IINA"); ok(nueva("Spotify")?.fuente == .homebrew, "Spotify por Homebrew")
    ok(nueva("Magnet")?.fuente == .appStore, "Magnet por la App Store")
    ok(nueva("VLC") == nil, "VLC al día"); ok(n.resultado.sinFuente.contains { $0.nombreVisible == "Desconocida" }, "sin fuente a la vista")
    ok(n.resultado.sinRespuesta.contains { $0.nombreVisible == "Rota" }, "sin respuesta a la vista")
    ok(n.resultado.nuevas.count + n.resultado.alDia + n.resultado.sinFuente.count + n.resultado.sinRespuesta.count == n.total, "no se pierde ninguna")
    n.verSinFuente = true; await captura("novedades"); ventana.setContentSize(NSSize(width: 960, height: 560)); await captura("novedades-estrecha")
    let i0 = Date(); s.modo = .apps
    await esperar(60) { Iconos.shared.icono("/Applications/Safari.app") != nil }
    print("icono de Safari: \(Iconos.shared.icono("/Applications/Safari.app") != nil) en \(Int(Date().timeIntervalSince(i0))) s"); await captura("apps")
}
