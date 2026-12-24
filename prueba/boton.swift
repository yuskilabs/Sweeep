import SwiftUI
import AppKit
arrancar(oscuro: false) {
    let s = Store.shared
    await esperar(40) { !s.cargandoApps }
    await captura("b-claro")
    s.buscandoLimpieza = true; await captura("b-girando"); await esperar(0.4); await captura("b-girando2"); NSApp.appearance = NSAppearance(named: .darkAqua); await captura("b-girando-o")
    s.buscandoLimpieza = false; await captura("b-oscuro"); s.fechaRevision = Date(); await captura("b-repetir")
}
