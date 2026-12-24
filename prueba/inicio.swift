import Foundation
// Ítems de inicio: quita el que toca y no otro con el mismo nombre
setbuf(stdout, nil)
let casa = Buscador.home
for r in ["/Applications/Otra.app", "/Applications/Doble.app", casa + "/Applications/Doble.app"] {
    print(r, Buscador.ejecutar("/usr/bin/osascript", ["-e", "with timeout of 20 seconds\ntell application \"System Events\" to make login item at end with properties {path:\"\(r)\", hidden:false}\nend timeout"]))
}
var l: [(nombre: String, ruta: String)]? = []
for _ in 0..<8 { l = ItemsInicio.listar(); print("lista", l.map { "\($0)" } ?? "nil"); if (l?.count ?? 0) >= 3 { break }; sleep(3) }
guard let antes = l, let v = antes.last(where: { $0.nombre == "Doble" }) else { print("NO COMPROBABLE en este Mac"); exit(0) }
print("otra ruta:", ItemsInicio.borrar("Doble", ruta: "/otra"), ItemsInicio.listar()?.count ?? -1)
let bien = ItemsInicio.borrar(v.nombre, ruta: v.ruta), quedan = ItemsInicio.listar() ?? []
print("quita", v, bien, "quedan", quedan)
let ok = bien && quedan.count == antes.count - 1 && !quedan.contains { $0.ruta == v.ruta }
print(ok ? "TODO BIEN" : "FALLO"); exit(ok ? 0 : 1)
