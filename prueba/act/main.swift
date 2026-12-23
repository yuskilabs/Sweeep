import Foundation
var fallos = 0
func ok(_ c: Bool, _ t: String) { print(c ? "ok   " : "FALLO", t); if !c { fallos += 1 } }
let base = URL(fileURLWithPath: CommandLine.arguments[1])
let fm = FileManager.default
ok(Actualizacion.leerVersion("Sweeep v2.5.2 · commit 7eb3a4e") == "2.5.2", "leer versión")
ok(Actualizacion.leerVersion("Sweeep v2.6/../x · c") == nil, "versión rara rechazada")
ok(Actualizacion.esMayor("2.10", que: "2.9.1") && !Actualizacion.esMayor("2.6", que: "2.6.0") && !Actualizacion.esMayor("2.5.2", que: "2.6"), "comparar")
do { let v = try Actualizacion.ultimaVersion(); print("en GitHub:", v); ok(true, "leer la versión real de GitHub") } catch { ok(false, "GitHub: \(error)") }
func version(_ u: URL) -> String { (NSDictionary(contentsOf: u.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String) ?? "-" }
let app = base.appendingPathComponent("instalada/Sweeep.app")
for (caso, v) in [("otrocert", "9.1"), ("alterada", "9.1"), ("otroid", "9.1"), ("mentira", "9.1"), ("nohay", "9.1")] {
    do { try Actualizacion.instalar(version: v, en: app, desde: base.appendingPathComponent(caso)); ok(false, "\(caso) debía rechazarse") }
    catch { ok(version(app) == "9.0", "\(caso) rechazada: \((error as? Actualizacion.Fallo)?.texto ?? "\(error)")") }
}
do {
    try Actualizacion.instalar(version: "9.1", en: app, desde: base.appendingPathComponent("buena"))
    ok(version(app) == "9.1", "actualizada a la 9.1")
    try Actualizacion.comprobarFirma(app, como: app); ok(true, "firma válida ya instalada")
    ok(!Buscador.ejecutar("/usr/bin/xattr", ["-r", app.path]).1.contains("quarantine"), "sin cuarentena")
    let espera = Process(); espera.executableURL = URL(fileURLWithPath: "/bin/sleep"); espera.arguments = ["2"]; try espera.run()
    try Actualizacion.abrir(app, alTerminar: espera.processIdentifier)
    Thread.sleep(forTimeInterval: 1); ok(!fm.fileExists(atPath: "/tmp/abierta.txt"), "espera a que se cierre la anterior")
    espera.waitUntilExit()
    for _ in 0..<40 where !fm.fileExists(atPath: "/tmp/abierta.txt") { Thread.sleep(forTimeInterval: 0.5) }
    ok(fm.fileExists(atPath: "/tmp/abierta.txt"), "se vuelve a abrir")
} catch { ok(false, "buena: \(error)") }
print(fallos == 0 ? "TODO BIEN" : "\(fallos) FALLOS"); exit(fallos == 0 ? 0 : 1)
