import SwiftUI
import AppKit
setbuf(stdout, nil)
let fm = FileManager.default
let casa = AnalisisEspacio.home
// Árbol de prueba
let base = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("esp-\(UUID().uuidString)")
func crear(_ r: String, _ mb: Int) { let u = base.appendingPathComponent(r); try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); fm.createFile(atPath: u.path, contents: Data(repeating: 7, count: mb * 1_000_000)) }
crear("Vídeos/clase.mp4", 60); crear("Vídeos/corto.mov", 3); crear("Docs/a.pdf", 2); crear("Cosa.app/Contents/x", 55); crear("mini.txt", 0)
try! fm.linkItem(at: base.appendingPathComponent("Vídeos/clase.mp4"), to: base.appendingPathComponent("Docs/mismo.mp4"))
try! fm.createSymbolicLink(at: base.appendingPathComponent("bucle"), withDestinationURL: base)
let a = AnalisisEspacio()
let n = a.recorrer(base.path) { _, _, _ in }!
ok(n.tamano > 119_000_000 && n.tamano < 122_000_000, "enlace duro contado una vez y sin seguir enlaces: \(n.tamano)")
ok(Set(a.grandes.map(\.nombre)).contains("Cosa.app") && a.grandes.count == 2, "archivos grandes: \(a.grandes.map(\.nombre))")
ok(n.hijos.map(\.tamano) == n.hijos.map(\.tamano).sorted(by: >), "ordenado")
ok(n.hijos.first { $0.nombre == "Cosa.app" }?.hijos.isEmpty == true, "la app no se abre")
let antes = n.tamano; let v = n.hijos.first { $0.nombre == "Vídeos" }!; let tv = v.tamano; v.quitar(); ok(n.tamano == antes - tv, "quitar descuenta")
// Protecciones
for r in ["", "/Library", "/Library/Preferences/x.plist", "/Library/Application Support/com.apple.TCC", "/Library/Mobile Documents/x/y", "/Library/Containers/com.foo/Data", "/Library/Keychains/a/b", "/Documents", "/.ssh/id", "/.Trash/x", "/.zshrc", "/Pictures/Fotos.photoslibrary", "/Pictures/F.photoslibrary/originals/1", "/Library/Application Support/Sweeep/historial.json"] { ok(AnalisisEspacio.intocable(casa + r) != nil, "protegido ~\(r)") }
for r in ["/", "/System/x", "/Library/Caches/x", "/Applications/Foo.app", "/Users/otro/x", "/Volumes/Disco", "/private/var/x"] { ok(AnalisisEspacio.intocable(r) != nil, "protegido \(r)") }
for r in ["/Downloads/peli.mkv", "/Documents/Clase/v.mp4", "/Library/Caches/com.foo", "/Library/Application Support/Foo/modelos", "/.ollama/models"] { ok(AnalisisEspacio.intocable(casa + r) == nil, "se puede ~\(r)") }
ok(AnalisisEspacio.intocable("/Volumes/Disco/pelis") == nil, "disco externo")
// Todo el Mac: velocidad
let t0 = Date(); let b = AnalisisEspacio(); let todo = b.recorrer("/") { _, _, _ in }
print("todo el Mac: \(Formato.tamano(todo?.tamano ?? 0)), \(todo?.archivos ?? 0) archivos, \(Date().timeIntervalSince(t0)) s, sin permiso \(b.carpetasSinPermiso)")
print(todo?.hijos.prefix(6).map { "\($0.ruta) \(Formato.tamano($0.tamano))" } ?? [])
// Cancelar
let c = AnalisisEspacio(); c.cancelar(); ok(c.recorrer("/") { _, _, _ in } == nil, "cancelar")
// Pantallas y borrado de verdad con la interfaz
abrirVentana()
Store.shared.modo = .espacio
let e = EspacioStore.shared
captura("espacio-inicio")
e.analizar(casa); esperar(200) { !e.analizando }; esperar(3)
captura("espacio-carpetas")
let prueba = casa + "/Sweeep-prueba"
try? fm.createDirectory(atPath: prueba, withIntermediateDirectories: true); fm.createFile(atPath: prueba + "/grande.bin", contents: Data(repeating: 1, count: 80_000_000))
e.analizar(prueba); esperar(20) { !e.analizando }; esperar(1)
e.marcar(e.grandes[0], true)
ok(Store.shared.seleccionados(.espacio).count == 1, "marcado")
e.vista = .grandes; captura("espacio-grandes")
Store.shared.pedirConfirmacion(.espacio); print(Store.shared.tituloConfirmacion, "|", Store.shared.textoConfirmacion); Store.shared.confirmando = false
Store.shared.borrarConfirmado(); esperar(20) { !Store.shared.borrando }
ok(!fm.fileExists(atPath: prueba + "/grande.bin") && e.grandes.isEmpty && e.marcados.isEmpty && e.raiz!.tamano < 1000, "movido a la Papelera y descontado")
print(Store.shared.mensaje?.texto ?? "-"); Store.shared.mensaje = nil
ok(Store.shared.historial.last?.app == "Espacio", "queda en el Historial")
print(fallos == 0 ? "TODO BIEN" : "\(fallos) FALLOS"); exit(fallos == 0 ? 0 : 1)
