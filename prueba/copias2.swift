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
    // 2. App sin sandbox: nombres raros, cachés de Electron, permisos, atributos, enlaces y conexiones
    _ = await lanzar(libre, poner: "Ñ1"); await cerrarApp(libre)
    let AS = H + "/Library/Application Support/com.pruebayus.libre"
    print(sh("""
    cd "\(AS)"; mkdir -p 'Code Cache' GPUCache Cache 'raro [x]*' ; echo b > Cache/basura; echo b > 'Code Cache/basura'; echo s > 'raro [x]*/canción ñ.txt'
    mkdir -p otra/Cache; echo si > otra/Cache/dato; ln -s nota.txt enlace; chmod 600 nota.txt; xattr -w com.prueba.x hola nota.txt
    python3 -c "import socket;s=socket.socket(socket.AF_UNIX);s.bind('sock')"; ls -la; mkdir -p ~/Library/Caches/com.pruebayus.libre; echo x > ~/Library/Caches/com.pruebayus.libre/a
    """))
    await elegir(libre)
    store.restos.forEach { print("  ", $0.categoria, $0.confianza, $0.id) }
    // Ilegible: ni copia ni borrado
    _ = sh("chmod 000 '\(AS)/otra/Cache/dato'")
    let c2 = URL(fileURLWithPath: "/tmp/libre.sweeep")
    store.pedirConfirmacion(.apps); await esperar(1); ok(store.ofrecerCopia, "ofrece copia al desinstalar"); await captura("copias-confirmar", hoja: true)
    store.confirmando = false; await esperar(1)
    copias.prepararGuardar(luegoBorrar: true); await midiendo(); await captura("copias-antes", hoja: true)
    copias.guardar(en: c2); await acabar()
    ok(!final.2 && !fm.fileExists(atPath: c2.path) && fm.fileExists(atPath: libre.path) && fm.fileExists(atPath: AS), "con un archivo ilegible no se guarda ni se borra nada")
    ok(sh("ls -A /tmp | grep parcial").isEmpty, "sin archivos a medias")
    await captura("copias-fallo", hoja: true); copias.cerrar(); _ = sh("chmod 644 '\(AS)/otra/Cache/dato'")
    // Cambia la selección mientras tanto: guarda y no borra
    store.pedirConfirmacion(.apps); await esperar(0.5); store.confirmando = false; await esperar(1)
    copias.prepararGuardar(luegoBorrar: true); await midiendo(); store.marcados.removeFirst()
    copias.guardar(en: c2); await acabar(); ok(final.2 && final.1.contains("No se ha borrado") && fm.fileExists(atPath: libre.path), "selección cambiada: no borra"); copias.cerrar()
    // De verdad, sustituyendo la copia anterior
    await elegir(libre); await esperar(1); await elegir(libre)
    store.pedirConfirmacion(.apps); await esperar(0.5); store.confirmando = false; await esperar(1)
    copias.prepararGuardar(luegoBorrar: true); await midiendo()
    copias.guardar(en: c2); await esperar(30) { store.mensaje != nil }
    print("   mensaje:", store.mensaje?.texto ?? "-"); store.mensaje = nil
    ok(!fm.fileExists(atPath: libre.path) && !fm.fileExists(atPath: AS) && fm.fileExists(atPath: c2.path), "guardada y desinstalada")
    let l = sh("tar -tzf \(c2.path)"); print(l)
    ok(!l.contains("basura") && l.contains("otra/Cache/dato"), "cachés de Electron fuera, carpeta «Cache» normal dentro")
    // Restaurar sin la app
    await esperar(1); copias.abrir(c2); await esperar(10) { copias.abierta }; await captura("copias-sinapp", hoja: true)
    copias.restaurar(); await acabar(); ok(final.2, "restaurada sin la app"); copias.cerrar()
    ok(texto(AS + "/nota.txt") == "Ñ1" && texto(AS + "/raro [x]*/canción ñ.txt") == "s\n", "contenido y nombres con acentos")
    ok(sh("xattr -p com.prueba.x '\(AS)/nota.txt'") == "hola" && sh("stat -f %Lp '\(AS)/nota.txt'") == "600" && sh("readlink '\(AS)/enlace'") == "nota.txt", "atributos, permisos y enlaces")
    ok(sh("defaults read com.pruebayus.libre valor").contains("1"), "preferencias: " + sh("defaults read com.pruebayus.libre valor"))

    // 3. Vuelta atrás si algo falla a medias
    try? "ACTUAL".write(toFile: AS + "/nota.txt", atomically: true, encoding: .utf8)
    let m = try! Copias.leer(c2)
    Ajustes.shared.exclusiones = [H + "/Library/Preferences/com.pruebayus.libre.plist"]
    do { _ = try Copias.restaurar(c2, m, elegidos: m.elementos, apps: [], control: .init()) { _ in }; ok(false, "debía fallar") }
    catch { print("  ", error.localizedDescription); ok(texto(AS + "/nota.txt") == "ACTUAL" && fm.fileExists(atPath: H + "/Library/Preferences/com.pruebayus.libre.plist"), "si algo falla, todo queda como estaba") }
    Ajustes.shared.exclusiones = []
    // 4. Copias dañadas o malintencionadas
    print(sh("head -c 700 \(c2.path) > /tmp/rota.sweeep; echo hola > /tmp/falsa.sweeep"))
    for f in ["rota", "falsa"] {
        let u = URL(fileURLWithPath: "/tmp/\(f).sweeep")
        do { let m = try Copias.leer(u); _ = try Copias.restaurar(u, m, elegidos: m.elementos, apps: [], control: .init()) { _ in }; ok(false, f) }
        catch { print("  ", error.localizedDescription); ok(texto(AS + "/nota.txt") == "ACTUAL", "\(f): no toca nada") }
    }
    for p in ["../x", "Library/LaunchAgents/a.plist", "Library/Application Support/com.apple.TCC", "Library/Application Support/../LaunchAgents/a", ".ssh", ".zshrc", ".config", ".local/bin/x", "Library/Keychains/a",
              "Library/Preferences/com.apple.finder.plist", "Library/Preferences", "Documents/a", "/etc/hosts", "Library/Group Containers/group.com.apple.notes", "Library/Preferences/ByHost", "Library/Preferences/a/b", ""] {
        ok(!Copias.rutaValida(p, bundleID: "com.mala.app"), "no permitida: \(p)")
    }
    for p in ["Library/Preferences/com.a.b.plist", "Library/Preferences/ByHost/com.a.b.X.plist", "Library/Application Support/Google/Chrome", ".config/x", ".local/share/x", ".unaapp", "Library/Containers/com.a.b"] { ok(Copias.rutaValida(p, bundleID: "com.a.b"), "permitida: \(p)") }
    print(sh("""
    rm -rf /tmp/mal; mkdir -p "/tmp/mal/Library/Application Support" /tmp/mal/fuera; cd /tmp/mal; echo x > fuera/com.mala.app; rmdir "Library/Application Support"; ln -s /tmp/mal/fuera "Library/Application Support"
    echo '{"formato":1,"app":"Mala","bundleID":"com.mala.app","version":"1","fecha":"2026-12-24T10:00:00Z","macOS":"x","carpeta":"/x","elementos":[{"ruta":"Library/Application Support/com.mala.app","categoria":"soporte","bytes":1,"compartido":false},{"ruta":".ssh","categoria":"ocultos","bytes":1,"compartido":false}]}' > manifiesto.json
    tar -czf /tmp/mala.sweeep manifiesto.json Library
    """))
    let mala = URL(fileURLWithPath: "/tmp/mala.sweeep")
    do { let m = try Copias.leer(mala); ok(m.elementos.count == 1, "descarta .ssh"); _ = try Copias.restaurar(mala, m, elegidos: m.elementos, apps: [], control: .init()) { _ in }; ok(false, "enlace") }
    catch { print("  ", error.localizedDescription); ok(!fm.fileExists(atPath: H + "/Library/Application Support/com.mala.app"), "no sigue enlaces de la copia") }
    store.modo = .apps; store.seleccionadas = []; await captura("copias-inicio")
}
