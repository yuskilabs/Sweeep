import SwiftUI
import AppKit
arrancar { for m in Store.Modo.allCases { print(m.rawValue); Store.shared.modo = m; esperar(3) } }
