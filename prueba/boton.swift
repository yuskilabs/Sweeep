import SwiftUI
import AppKit
let d = UserDefaults.standard
d.set(["/Users/Shared/no tocar"], forKey: "exclusiones"); d.set(12, forKey: "mesesSinUso"); d.set(true, forKey: "forzarCierre")
let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Sweeep")
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
try! enc.encode([EntradaHistorial(fecha: Date(), app: "Una app", elementos: ["/tmp/x"], bytes: 5)]).write(to: dir.appendingPathComponent("historial.json"))
arrancar(oscuro: false) {
    let s = Store.shared, a = Ajustes.shared
    ok(a.exclusiones == ["/Users/Shared/no tocar"] && a.mesesSinUso == 12 && a.forzarCierre, "ajustes guardados")
    ok(s.historial.first?.app == "Una app", "historial guardado")
    await esperar(40) { !s.cargandoApps }; ok(!s.apps.isEmpty, "apps leídas")
}
