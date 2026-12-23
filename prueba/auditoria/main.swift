import AppKit
setbuf(stdout, nil)
let casa = Buscador.home
func esperar(_ s: Double, _ c: () -> Bool = { false }) { let f = Date().addingTimeInterval(s); while Date() < f && !c() { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) } }
func ver(_ t: String, _ l: [Resto]) { print("--", t); for r in l { print("  ", r.marcadoPorDefecto ? "[x]" : "[ ]", r.confianza.etiqueta, r.compartido ? "COMPARTIDO" : "", r.id, "|", r.motivo) } }
// 1. Arranque en frío desde el menú del Finder: analizar antes de que haya lista
let s = Store.shared
s.abrirEnlace(URL(string: "sweeep://desinstalar?app=/Applications/Texto%20Uno.app")!)
esperar(60) { !s.analizando && !s.cargandoApps }
print("apps cargadas:", s.apps.count)
ver("frío", s.restos.filter { $0.id.contains("Oficina") })
esperar(5); ver("frío, 5 s después sin tocar nada", s.restos.filter { $0.id.contains("Oficina") })
let sinTerminar = s.completandoApps
s.reanalizar(); esperar(60) { !s.analizando }
ver("volver a buscar con la segunda pasada \(sinTerminar ? "SIN terminar" : "terminada")", s.restos.filter { $0.id.contains("Oficina") })
esperar(150) { !s.completandoApps && !s.calculandoDatos }
s.reanalizar(); esperar(60) { !s.analizando }
ver("con todo terminado (completandoApps=\(s.completandoApps))", s.restos.filter { $0.id.contains("Oficina") })
// 2. rmdir de Homebrew
Homebrew.cargar(); esperar(60) { !Ajustes.shared.actualizandoHomebrew }; esperar(1) ; esperar(60) { !Ajustes.shared.actualizandoHomebrew }
let completas = Apps.instaladas().map { Apps.completar($0, conTamano: false) }
let chrome = completas.first { $0.bundleID == "com.google.Chrome" }!
print("Drive instalado:", completas.contains { $0.bundleID == "com.google.drivefs" }, "ficha:", Homebrew.ficha(chrome)?.token ?? "-", Homebrew.ficha(chrome)?.rutas ?? [])
let otras = completas.filter { $0.id != chrome.id }
ver("Chrome con fichas", Buscador.terminar(Buscador.restos(de: chrome, otras: otras)).filter { $0.id.contains("Google") })
Ajustes.shared.usarHomebrew = false
ver("Chrome sin fichas", Buscador.terminar(Buscador.restos(de: chrome, otras: otras)).filter { $0.id.contains("Google") })
Ajustes.shared.usarHomebrew = true
// 3. App de Apple
let notas = Apps.completar(Apps.info(URL(fileURLWithPath: "/System/Applications/Notes.app"))!, conTamano: false)
ver("Notas de Apple", Buscador.terminar(Buscador.restos(de: notas, otras: completas)))
s.accion = .restablecer; s.analizar(url: notas.url, accion: .restablecer); esperar(60) { !s.analizando }
print("Restablecer Notas, listo para mover:", s.seleccionados(.apps).map(\.id))
// 4. Instaladores
ver("instaladores", Limpieza.instaladores(completas))
// 5. Espacio: borrar la carpeta que se está viendo
let b = casa + "/aud"; try! FileManager.default.createDirectory(atPath: b + "/dentro", withIntermediateDirectories: true)
FileManager.default.createFile(atPath: b + "/dentro/x", contents: Data(repeating: 1, count: 3_000_000))
let e = EspacioStore.shared; e.analizar(b); esperar(20) { !e.analizando }
let n = e.raiz!.hijos[0]; e.marcar(n, true); e.actual = n
s.modo = .espacio; s.pedirConfirmacion(.espacio); s.confirmando = false; s.borrarConfirmado(); esperar(20) { !s.borrando }
print("Espacio: viendo", e.actual?.ruta ?? "-", "existe:", FileManager.default.fileExists(atPath: e.actual?.ruta ?? ""), "camino:", e.camino.map(\.nombre))
exit(0)
