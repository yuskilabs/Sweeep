import SwiftUI
import AppKit
let casa = Limpieza.home, fm = FileManager.default
func crear(_ r: String, _ d: Data) { let u = URL(fileURLWithPath: casa + "/" + r); try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); fm.createFile(atPath: u.path, contents: d) }
let v = Data(repeating: 7, count: 5_000_000)
crear("Movies/a/clase.mp4", v); crear("Movies/a/clase copia.mp4", v); crear("Movies/b/grande.mov", Data(count: 70_000_000)); crear("Movies/b/chico.txt", Data([1])); crear("Movies/suelto.mov", Data(count: 20_000_000))
crear("Library/Application Support/org.vieja.notas/c", v)
arrancar(oscuro: false) {
    let s = Store.shared, act = Actualizador.shared, e = EspacioStore.shared, d = DuplicadosStore.shared
    await esperar(60) { !s.cargandoApps }
    act.versionNueva = nil; await captura("n-resumen")
    s.modo = .espacio; e.analizar(casa + "/Movies"); await esperar(20) { !e.analizando }; await captura("n-espacio")
    if let n = e.actual?.hijos.first { e.marcar(n, true) }; e.vista = .grandes; await captura("n-grandes")
    NSApp.appearance = NSAppearance(named: .darkAqua)
    e.vista = .duplicados; d.carpeta = casa + "/Movies"; d.buscar(); await esperar(20) { !d.buscando }; d.marcarCopias(d.grupos); await captura("n-dup")
    ok(s.seleccionados(.espacio).count == 1, "duplicado marcado")
    s.modo = .huerfanos; s.buscarHuerfanos(); await esperar(40) { !s.buscandoHuerfanos }
    s.marcadosHuerfanos = Set(s.huerfanos.filter { $0.id.contains("org.vieja") }.map(\.id)); ok(s.marcadosHuerfanos.count == 1, "huérfano marcado")
    s.pedirConfirmacion(.huerfanos); s.confirmando = false; s.borrarConfirmado(); await esperar(30) { !s.borrando }; s.mensaje = nil
    ok(!fm.fileExists(atPath: casa + "/Library/Application Support/org.vieja.notas"), "movido a la Papelera")
    s.modo = .historial; await captura("n-historial")
    s.accesoTotal = false; s.modo = .apps; s.busqueda = "fire"; s.accion = .restablecer
    s.seleccionadas = [s.appsFiltradas[0].id]; await esperar(20) { !s.analizando }; await esperar(8) { s.ficha != nil }; s.accesoTotal = false; await captura("n-apps")
    s.modo = .arranque; await esperar(20) { s.arranqueBuscado && !s.buscandoArranque }; await esperar(2); s.accesoTotal = false; await captura("n-arranque")
    await esperar(30) { !s.calculandoDatos && !s.completandoApps }
    s.modo = .resumen; await captura("n-resumen2")
}
