import SwiftUI
import AppKit
let fm = FileManager.default
let casa = Limpieza.home
func crear(_ r: String, _ kb: Int = 700, dias: Double = 0) {
    let u = URL(fileURLWithPath: casa + "/" + r); try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
    fm.createFile(atPath: u.path, contents: Data(repeating: 7, count: kb * 1000), attributes: [.modificationDate: Date().addingTimeInterval(-dias * 86400)])
}
// Una app de mentira hecha con Electron
let foo = URL(fileURLWithPath: "/Applications/Foo Prueba.app")
try! fm.createDirectory(at: foo.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
fm.createFile(atPath: foo.path + "/Contents/MacOS/foo", contents: Data([1]))
NSDictionary(dictionary: ["CFBundleIdentifier": "com.prueba.foo", "CFBundleName": "Foo Prueba", "CFBundleExecutable": "foo", "CFBundleShortVersionString": "1.0", "CFBundlePackageType": "APPL"]).write(toFile: foo.path + "/Contents/Info.plist", atomically: true)
let S = "Library/Application Support/"
for c in ["Code Cache", "GPUCache", "Cache", "Datos", "IndexedDB"] { crear(S + "Foo Prueba/\(c)/x") }
crear(S + "com.prueba.foo/Cache/x")     // sin motor de Chromium: no es seguro que sea caché
crear("Library/Caches/com.prueba.foo/x"); crear("Library/Caches/Homebrew/x.tar.gz", 3000); crear("Library/Caches/ms-playwright/x", 3000)
crear(".claude/debug/a.txt"); crear(".claude/projects/conversacion.jsonl", 3000); crear(".ollama/models/m", 3000); crear(".npm/_cacache/x")
for v in ["1.9.0", "1.10.0", "2.0.1"] { crear(".local/share/claude/versions/\(v)", 1000) }
try? fm.createDirectory(atPath: casa + "/.local/bin", withIntermediateDirectories: true)
try? fm.createSymbolicLink(atPath: casa + "/.local/bin/claude", withDestinationPath: casa + "/.local/share/claude/versions/1.10.0")
crear("Downloads/peli.crdownload", 900, dias: 10); crear("Downloads/ahora.part", 900); crear("Downloads/Foo Prueba 1.0.dmg", 900); crear("Desktop/Otra.pkg", 900)
crear("Library/Mobile Documents/com~apple~CloudDocs/Foo Prueba.zip", 900)
let zsh = "export PATH=\"$PATH:/Applications/Borrada.app/Contents/bin\"\n# /Applications/Comentada.app/x\nalias f='/Applications/Foo\\ Prueba.app/Contents/MacOS/foo'\nexport A=\"$HOME/Applications/Otra Cosa.app/x\"\nCLAVE=secreta /Applications/Borrada.app/y\n"
try! zsh.write(toFile: casa + "/.zshrc", atomically: true, encoding: .utf8)
try! "{\"mcpServers\":{\"b\":{\"command\":\"\\/Applications\\/Borrada.app\\/Contents\\/MacOS\\/mcp\"}}}".write(toFile: casa + "/.claude.json", atomically: true, encoding: .utf8)

arrancar {
    let s = Store.shared
    await esperar(30) { !s.cargandoApps }
    ok(s.apps.contains { $0.bundleID == "com.prueba.foo" }, "app de prueba en la lista")
    s.modo = .limpieza; await captura("limpieza-inicio")
    s.buscarLimpieza(); await esperar(90) { !s.buscandoLimpieza }
    let l = s.limpieza
    for r in l.sorted(by: { ($0.dueno ?? "") < ($1.dueno ?? "") }) { print("   ", s.marcadosLimpieza.contains(r.id) ? "[x]" : "[ ]", r.dueno ?? "-", "|", r.titulo ?? "-", "|", Formato.ruta(r.url), "|", Formato.tamano(r.tamano), "|", r.detalle ?? "") }
    func hay(_ r: String) -> Resto? { l.first { $0.url.path == casa + "/" + r } }
    func marcado(_ r: String) -> Bool { s.marcadosLimpieza.contains(casa + "/" + r) }
    ok(Set(l.map(\.id)).count == l.count, "sin repetidos")
    for c in ["Code Cache", "GPUCache", "Cache"] { ok(marcado(S + "Foo Prueba/" + c), "caché interna \(c)") }
    for c in ["Datos", "IndexedDB"] { ok(hay(S + "Foo Prueba/" + c) == nil, "no toca \(c)") }
    ok(hay(S + "com.prueba.foo/Cache") == nil, "Cache suelta no")
    ok(hay("Library/Caches/Homebrew")?.dueno == LimpiezaExtra.grupoDesarrollo && marcado("Library/Caches/Homebrew"), "Homebrew")
    ok(hay("Library/Caches/ms-playwright") != nil && !marcado("Library/Caches/ms-playwright"), "Playwright sin marcar")
    ok(marcado(".claude/debug") && !l.contains { $0.url.path.contains(".claude/projects") }, "Claude: registros sí, conversaciones no")
    ok(hay(".ollama/models") != nil && !marcado(".ollama/models"), "modelos sin marcar")
    ok(marcado(".local/share/claude/versions/1.9.0") && hay(".local/share/claude/versions/1.10.0") == nil && hay(".local/share/claude/versions/2.0.1") == nil, "versiones de Claude: ni la que se usa ni la nueva")
    ok(marcado("Downloads/peli.crdownload"), "a medias antigua"); ok(hay("Downloads/ahora.part") != nil && !marcado("Downloads/ahora.part"), "a medias reciente sin marcar")
    ok(marcado("Downloads/Foo Prueba 1.0.dmg"), "dmg"); ok(hay("Desktop/Otra.pkg") != nil && !marcado("Desktop/Otra.pkg"), "pkg del Escritorio")
    let ic = "Library/Mobile Documents/com~apple~CloudDocs/Foo Prueba.zip"; ok(hay(ic) != nil && !marcado(ic), "iCloud sin marcar: \(hay(ic)?.detalle ?? "-")")
    await captura("limpieza-lista")
    ventana.setContentSize(NSSize(width: 1300, height: 700)); await captura("limpieza-ancha")
    ventana.setContentSize(NSSize(width: 900, height: 560)); await captura("limpieza-estrecha")
    // Borrado de verdad
    s.pedirConfirmacion(.limpieza); s.confirmando = false
    let n = s.seleccionados(.limpieza).count
    s.borrarConfirmado(); await esperar(60) { !s.borrando }
    print(s.mensaje?.texto ?? "-"); s.mensaje = nil
    ok(!fm.fileExists(atPath: casa + "/" + S + "Foo Prueba/GPUCache") && fm.fileExists(atPath: casa + "/" + S + "Foo Prueba/Datos/x") && n > 5, "borrado \(n)")
    ok(fm.fileExists(atPath: casa + "/.claude/projects/conversacion.jsonl"), "conversaciones intactas")
    // Menciones
    let m = Menciones.huerfanas()
    for r in m { print("   ", r.titulo ?? "-", "|", r.detalle ?? "-", "|", r.motivo) }
    ok(m.count == 3 && Set(m.map(\.id)).count == 3 && m.allSatisfy(\.soloInfo), "menciones: \(m.count)")
    ok(!m.contains { ($0.titulo! + $0.motivo + $0.detalle!).contains("secreta") || $0.titulo!.contains("Comentada") || $0.titulo!.contains("Foo") }, "ni secretos, ni comentarios, ni apps que existen")
    ok(m.first { $0.url.lastPathComponent == ".zshrc" && $0.titulo!.contains("Borrada") }?.detalle == "Líneas 1, 5", "líneas")
    s.modo = .huerfanos; s.buscarHuerfanos(); await esperar(90) { !s.buscandoHuerfanos }
    await captura("huerfanos")
    ok(s.huerfanos.filter { $0.clave != nil }.count == 3 && !s.seleccionados(.huerfanos).contains { $0.clave != nil }, "menciones en Huérfanos, nunca para borrar")
    // Reparaciones que no piden contraseña
    s.modo = .limpieza
    for r in [Reparacion.vistaRapida, .abrirCon] { s.reparar(r); await esperar(60) { s.reparando == nil }; print("   ", s.mensaje?.texto ?? "-"); ok(s.mensaje?.titulo == "Hecho", r.rawValue); s.mensaje = nil }
    s.repararPedido = .spotlight; await esperar(1); await captura("reparar"); s.repararPedido = nil
    // Las que la piden: las mismas órdenes con sudo
    print(Buscador.ejecutar("/usr/bin/sudo", ["-n", "/usr/bin/mdutil", "-E", "/"]), Buscador.ejecutar("/usr/bin/sudo", ["-n", "/usr/bin/mdutil", "-s", "/"]))
    print(Buscador.ejecutar("/usr/bin/sudo", ["-n", "/bin/ls", "-ld", "/Library/Caches/com.apple.iconservices.store"]))
    print(Buscador.ejecutar("/usr/bin/sudo", ["-n", "/bin/mv", "/Library/Caches/com.apple.iconservices.store", "/tmp/iconos"]))
}
