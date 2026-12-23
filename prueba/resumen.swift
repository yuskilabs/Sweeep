import SwiftUI
import AppKit
let fm = FileManager.default
let casa = Limpieza.home
func crear(_ r: String, _ d: Data) { let u = URL(fileURLWithPath: casa + "/" + r); try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); fm.createFile(atPath: u.path, contents: d) }
func datos(_ mb: Int, _ s: UInt8) -> Data { var d = Data(count: mb * 1_000_000); for i in stride(from: 0, to: d.count, by: 997) { d[i] = s &+ UInt8(truncatingIfNeeded: i) }; return d }
let a = datos(5, 1); var casi = a; casi[2_500_000] ^= 0xFF
crear("Documents/clase.mp4", a); crear("Downloads/clase (1).mp4", a); crear("Desktop/otro nombre.mp4", a); crear("Documents/casi.mp4", casi)
crear("Documents/chico.txt", Data([1])); crear("Downloads/chico.txt", Data([1]))
crear("Pictures/F.photoslibrary/originals/clase.mp4", a); crear("Movies/node_modules/x/clase.mp4", a)
crear("Movies/viaje.mov", datos(8, 9)); Buscador.ejecutar("/bin/cp", ["-c", casa + "/Movies/viaje.mov", casa + "/Movies/viaje copia.mov"])
try? fm.linkItem(atPath: casa + "/Movies/viaje.mov", toPath: casa + "/Movies/enlace.mov")
crear("Music/b.mp3", datos(3, 5)); crear("Music/b 2.mp3", datos(3, 5))

arrancar {
    let s = Store.shared, d = DuplicadosStore.shared
    await esperar(30) { !s.cargandoApps }
    s.modo = .espacio; EspacioStore.shared.vista = .duplicados; await captura("dup-inicio")
    d.buscar(); await esperar(60) { !d.buscando }
    for g in d.grupos { print("   ", Formato.tamano(g.tamano), Formato.tamano(g.sobra), g.copias.map { Formato.ruta(URL(fileURLWithPath: $0.ruta)) + " #\($0.clon)" }) }
    func grupo(_ r: String) -> GrupoDuplicados? { d.grupos.first { $0.copias.contains { $0.ruta == casa + "/" + r } } }
    let g = grupo("Documents/clase.mp4")
    ok(g?.copias.count == 3 && g?.sobra == 10_000_000, "3 copias con nombres distintos")
    ok(!(g?.copias.last?.ruta.hasSuffix("/Documents/clase.mp4") ?? true) && g?.copias.last?.ruta.hasSuffix("clase (1).mp4") == true, "la de Descargas es la que sobra")
    ok(grupo("Documents/casi.mp4") == nil, "un byte distinto no es copia")
    ok(!d.grupos.flatMap(\.copias).contains { $0.ruta.contains("photoslibrary") || $0.ruta.contains("node_modules") || $0.ruta.contains("chico") }, "sin fototeca, node_modules ni pequeños")
    let v = d.grupos.first { $0.copias.contains { $0.ruta.contains("viaje copia") } }
    ok(v?.copias.count == 2 && v?.sobra == 0, "clon del Finder: comparte espacio, y el enlace duro no cuenta")
    ok(d.marcados.isEmpty, "nada marcado")
    await captura("dup-lista")
    // Nunca se pueden marcar todas
    for c in g!.copias { d.marcar(c, g!, true) }
    ok(d.marcados.count == 2, "siempre queda una sin marcar")
    d.marcados = []; d.marcarCopias(d.grupos); await captura("dup-marcados")
    ok(s.seleccionados(.espacio).count == d.grupos.reduce(0) { $0 + $1.copias.count - 1 }, "marcar todas las copias")
    // La copia que se conserva cambia antes de borrar: ese grupo no se toca
    let b = grupo("Music/b.mp3")!; try! Data([1, 2]).write(to: URL(fileURLWithPath: b.copias[0].ruta))
    s.pedirConfirmacion(.espacio); s.confirmando = false; s.borrarConfirmado(); await esperar(30) { !s.borrando }
    print(s.mensaje?.texto ?? "-"); s.mensaje = nil
    ok(fm.fileExists(atPath: b.copias[1].ruta), "grupo cambiado, sin tocar")
    ok(fm.fileExists(atPath: g!.copias[0].ruta) && !fm.fileExists(atPath: g!.copias[1].ruta) && !fm.fileExists(atPath: g!.copias[2].ruta), "queda una de tres")
    ok(s.historial.last?.app == "Archivos duplicados", "Historial")
    s.restaurar(s.historial.last!); await esperar(20) { !s.borrando }; ok(fm.fileExists(atPath: g!.copias[2].ruta), "devolver"); s.mensaje = nil
    await esperar(30) { !s.cargandoApps }
    // Resumen
    s.modo = .resumen; await captura("resumen-inicio")
    s.revisarTodo(); await esperar(1); await captura("resumen-buscando")
    await esperar(110) { !s.buscandoLimpieza && !s.buscandoHuerfanos && !s.buscandoArranque && !NovedadesStore.shared.buscando }
    ok(s.limpiezaBuscada && s.huerfanosBuscados && s.arranqueBuscado && NovedadesStore.shared.buscado, "todo revisado")
    await captura("resumen"); NSApp.appearance = NSAppearance(named: .aqua); await captura("resumen-claro")
}
