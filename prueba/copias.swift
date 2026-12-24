import SwiftUI
import AppKit
let fm = FileManager.default, H = NSHomeDirectory()
let copias = CopiasStore.shared, store = Store.shared
let caja = URL(fileURLWithPath: "/Applications/CajaPrueba.app"), libre = URL(fileURLWithPath: "/Applications/LibrePrueba.app")
func sh(_ s: String) -> String { Buscador.ejecutar("/bin/bash", ["-c", s]).1.trimmingCharacters(in: .whitespacesAndNewlines) }
func texto(_ p: String) -> String { (try? String(contentsOfFile: p, encoding: .utf8)) ?? "nada" }
func bid(_ u: URL) -> String { Bundle(url: u)!.bundleIdentifier! }
@MainActor func lanzar(_ u: URL, poner: String? = nil) async -> String {
    let pb = NSPasteboard(name: .init("copias.\(bid(u))")); pb.clearContents()
    Buscador.ejecutar("/usr/bin/open", [u.path] + (poner.map { ["--args", "poner", $0] } ?? []))
    var s = ""
    await esperar(20) { s = pb.string(forType: .string) ?? ""; return !s.isEmpty }
    await esperar(1.5)
    return s
}
@MainActor func cerrarApp(_ u: URL) async {
    NSRunningApplication.runningApplications(withBundleIdentifier: bid(u)).forEach { $0.terminate() }
    await esperar(8) { NSRunningApplication.runningApplications(withBundleIdentifier: bid(u)).isEmpty }
}
@MainActor func elegir(_ u: URL) async {
    store.modo = .apps; store.analizar(url: u, accion: .desinstalar)
    await esperar(0.5); await esperar(40) { store.appActual?.url.path == u.path && !store.analizando && !store.restos.isEmpty }
}
var final: (String, String, Bool) { if case .hecho(let t, let x, let b, _) = copias.fase { return (t, x, b) }; return ("", "", false) }
@MainActor func acabar() async { await esperar(40) { !copias.ocupado && !store.borrando } ; print("   fase:", final) }
@MainActor func midiendo() async { await esperar(20) { if case .guardar = copias.fase { return true }; return false } }

arrancar {
    await esperar(40) { !store.cargandoApps }
    print("acceso total:", store.accesoTotal)
    // 1. App con sandbox: guardar abierta, cambiar, restaurar, volver atrás
    _ = await lanzar(caja, poner: "UNO"); await cerrarApp(caja)
    let r1 = await lanzar(caja); print("antes:", r1); ok(r1 == "pref=UNO nota=UNO", "la app guarda en su contenedor")
    print(sh("ls -la ~/Library/Containers/com.pruebayus.caja"))
    try? fm.createDirectory(atPath: H + "/Library/Containers/com.pruebayus.caja/Data/Library/Caches/x", withIntermediateDirectories: true)
    try? "c".write(toFile: H + "/Library/Containers/com.pruebayus.caja/Data/Library/Caches/x/basura", atomically: true, encoding: .utf8)
    await elegir(caja)
    store.restos.forEach { print("  ", $0.categoria, $0.confianza, $0.id) }
    await captura("copias-boton")
    copias.prepararGuardar(); await midiendo()
    ok(copias.abierta && !copias.elegidos.isEmpty, "hoja de guardar con \(copias.elegidos.count) elementos")
    await captura("copias-guardar", hoja: true)
    let c1 = URL(fileURLWithPath: "/tmp/copia ñandú.sweeep")
    copias.guardar(en: c1); await acabar(); ok(final.2, "copia guardada con la app abierta")
    ok(NSRunningApplication.runningApplications(withBundleIdentifier: bid(caja)).isEmpty, "la app se cerró")
    await captura("copias-guardada", hoja: true); copias.cerrar()
    print(sh("tar -tzf '\(c1.path)' | head -40"))
    ok(!sh("tar -tzf '\(c1.path)'").contains("basura"), "sin cachés")
    ok(sh("tar -tzf '\(c1.path)'").contains("nota.txt"), "con los datos")
    _ = await lanzar(caja, poner: "DOS")
    store.abrir([c1]); await esperar(10) { copias.abierta }
    await captura("copias-restaurar", hoja: true)
    copias.restaurar(); await acabar(); ok(final.2, "copia restaurada")
    await captura("copias-restaurada", hoja: true); copias.cerrar()
    let r2 = await lanzar(caja); print("tras restaurar:", r2); ok(r2 == "pref=UNO nota=UNO", "la app con sandbox lee lo restaurado")
    if let e = store.historial.last { ok(store.sePuedeRestaurar(e), "se puede volver atrás"); store.restaurar(e); await esperar(1); await acabar(); print("   mensaje:", store.mensaje?.texto ?? "-") ; store.mensaje = nil }
    let r3 = await lanzar(caja); print("tras volver atrás:", r3); ok(r3 == "pref=DOS nota=DOS", "vuelta atrás")
    if let e = store.historial.last { print("   última:", e.app); store.restaurar(e); await esperar(1); await acabar(); store.mensaje = nil }
    let r4 = await lanzar(caja); ok(r4 == "pref=UNO nota=UNO", "y otra vez la copia: \(r4)"); await cerrarApp(caja)

}
