import SwiftUI
import AppKit
arrancar(oscuro: false) {
    let s = Store.shared
    print("reducir movimiento:", NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    let g = Giro(); let t0 = Date(); ok(g.angulo(t0) == 0, "en reposo, 0"); g.cambiar(true); await esperar(0.5)
    ok(g.angulo(Date()) > 80, "gira"); g.cambiar(false); let a = g.angulo(Date()); await esperar(0.5); ok(g.angulo(Date()) == a && a > 80, "se para donde está (\(Int(a))°)")
    g.cambiar(true); ok(abs(g.angulo(Date()) - a) < 5, "sigue desde ahí")
    await esperar(40) { !s.cargandoApps }
    s.buscandoLimpieza = true; await captura("b-g1"); await esperar(0.3); await captura("b-g2")
    s.buscandoLimpieza = false; await captura("b-p1"); await captura("b-p2")
}
