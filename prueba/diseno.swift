import SwiftUI
import AppKit
let casa = Limpieza.home
func crear(_ r: String, _ mb: Int) { let u = URL(fileURLWithPath: casa + "/" + r); try! FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); FileManager.default.createFile(atPath: u.path, contents: Data(count: mb * 1_000_000)) }
crear("Library/Containers/net.antigua.lector/Data/a.bin", 40); crear("Library/Caches/net.antigua.lector/b", 12); crear("Library/Preferences/net.antigua.lector.plist", 1)
crear("Library/Application Support/org.vieja.notas/c", 25); crear("Downloads/Instalador.dmg", 60); crear("Library/Logs/com.google.Chrome/r.log", 3)
let claro = CommandLine.arguments.contains("claro") || ProcessInfo.processInfo.environment["CLARO"] != nil
let x = claro ? "c-" : "o-"

arrancar(oscuro: !claro) {
    let s = Store.shared, nov = NovedadesStore.shared, act = Actualizador.shared
    ok(s.modo == .resumen, "abre en Resumen"); print("ventana", ventana.frame)
    act.versionNueva = nil; await captura(x + "resumen0")
    await esperar(60) { !s.cargandoApps }
    s.revisarTodo(); await esperar(1); await captura(x + "resumen1")
    await esperar(80) { !s.buscandoLimpieza && !s.buscandoHuerfanos && !s.buscandoArranque && !nov.buscando && !s.completandoApps }
    ok(s.limpiezaBuscada && s.huerfanosBuscados && s.arranqueBuscado, "revisado")
    let r = s.reparto(capacidad: EspacioStore.shared.capacidad, libre: EspacioStore.shared.libre)
    print("reparto", r); ok(r.apps + r.datos + r.liberable + r.resto == EspacioStore.shared.capacidad - EspacioStore.shared.libre, "el reparto suma lo usado")
    act.versionNueva = "4.1"; act.estado = .disponible("4.1"); act.notas = NotasVersion.instalada
    ok(!NotasVersion.instalada.isEmpty, "notas dentro de la app"); await captura(x + "resumen2")
    for m in [Store.Modo.limpieza, .huerfanos, .actualizaciones, .arranque] { s.modo = m; await captura(x + "\(m)") }
    s.modo = .historial; await captura(x + "historial")
    s.modo = .extensiones; await esperar(20) { s.extensionesBuscadas && !s.buscandoExtensiones }; await captura(x + "extensiones")
    s.modo = .apps; await captura(x + "apps0")
    s.seleccionadas = [s.apps.first { $0.nombreVisible.contains("Chrome") }?.id ?? s.apps[0].id]
    await esperar(30) { !s.analizando }; await captura(x + "apps1")
    ventana.setContentSize(NSSize(width: 1080, height: 640)); await captura(x + "apps2")
    s.modo = .espacio; await captura(x + "espacio0")
    EspacioStore.shared.analizar(casa + "/Library"); await esperar(25) { !EspacioStore.shared.analizando }; await captura(x + "espacio1")
    s.modo = .resumen; await captura(x + "resumen3")
}
