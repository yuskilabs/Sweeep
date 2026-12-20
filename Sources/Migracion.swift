import Foundation

/// Sweeep se llamaba SinRastro (com.yuskilabs.sinrastro). La primera vez que se abre, se traen
/// sus ajustes, exclusiones e historial. Lo antiguo se deja donde estaba: Sweeep lo encontrará
/// como restos de SinRastro cuando borres la app vieja.
enum Migracion {
    static let antiguo = "com.yuskilabs.sinrastro" as CFString
    static let claves = ["menuFinder", "quitarDelDock", "forzarCierre", "usarHomebrew", "buscarEnRoot",
                         "mostrarSistema", "huerfanosPermisos", "huerfanosInicio", "exclusiones"]

    static func desdeSinRastro() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "migradoDesdeSinRastro") else { return }
        var traidas = 0
        for k in claves where d.object(forKey: k) == nil {
            if let v = CFPreferencesCopyAppValue(k as CFString, antiguo) {
                d.set(v, forKey: k); traidas += 1
            }
        }
        let fm = FileManager.default
        let AS = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let viejo = AS.appendingPathComponent("SinRastro/historial.json")
        let nuevo = AS.appendingPathComponent("Sweeep/historial.json")
        var historial = false
        if fm.fileExists(atPath: viejo.path) && !fm.fileExists(atPath: nuevo.path) {
            try? fm.createDirectory(at: nuevo.deletingLastPathComponent(), withIntermediateDirectories: true)
            historial = (try? fm.copyItem(at: viejo, to: nuevo)) != nil
        }
        d.set(true, forKey: "migradoDesdeSinRastro")
        Log.write("migración desde SinRastro: \(traidas) ajustes\(historial ? " e historial" : "")")
    }
}
