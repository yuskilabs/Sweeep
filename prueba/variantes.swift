import SwiftUI
import AppKit
setbuf(stdout, nil)
let q = CommandLine.arguments.last!
func con<V: View>(_ v: V) {
    let w = NSWindow(contentRect: NSRect(x: 40, y: 60, width: 700, height: 600), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    w.contentView = NSHostingView(rootView: v.environmentObject(Store.shared).environmentObject(Ajustes.shared)); w.makeKeyAndOrderFront(nil)
}
Timer.scheduledTimer(withTimeInterval: 9, repeats: false) { _ in print("VIVE \(q)"); exit(0) }
if q == "app" { SweeepApp.main() }
_ = NSApplication.shared; NSApp.setActivationPolicy(.regular)
switch q {
case "minima": con(List { ForEach(0..<50) { Text("fila \($0)") } }.listStyle(.inset))
case "lateral": con(List { ForEach(0..<50) { Text("fila \($0)") } }.listStyle(.sidebar))
case "altura": con(List { ForEach(0..<50) { Text("fila \($0)").frame(height: 30) } }.listStyle(.inset))
case "apps": con(List { ForEach(Store.shared.apps) { FilaApp(app: $0, orden: .nombre) } }.listStyle(.inset))
default: con(VistaLimpieza())
}
NSApp.run()
