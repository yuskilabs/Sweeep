#!/bin/bash
# Dos apps de prueba: una con sandbox (contenedor) y otra sin él
set -euo pipefail
cat > /tmp/ap.swift <<'S'
import AppKit
let d = UserDefaults.standard, fm = FileManager.default
let casa = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(Bundle.main.bundleIdentifier!)
try? fm.createDirectory(at: casa, withIntermediateDirectories: true)
let nota = casa.appendingPathComponent("nota.txt")
let sesion = "pref=\(d.string(forKey: "valor") ?? "nada") nota=\((try? String(contentsOf: nota, encoding: .utf8)) ?? "nada")"
NSPasteboard(name: .init("copias.\(Bundle.main.bundleIdentifier!)")).clearContents()
NSPasteboard(name: .init("copias.\(Bundle.main.bundleIdentifier!)")).setString(sesion, forType: .string)
if let i = CommandLine.arguments.firstIndex(of: "poner"), i + 1 < CommandLine.arguments.count {
    let v = CommandLine.arguments[i + 1]
    d.set(v, forKey: "valor"); try! v.write(to: nota, atomically: true, encoding: .utf8)
}
NSApplication.shared.setActivationPolicy(.accessory)
NSApp.run()
S
hacer() { # nombre id sandbox
  local A="/Applications/$1.app"; mkdir -p "$A/Contents/MacOS"
  cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>$2</string><key>CFBundleName</key><string>$1</string><key>CFBundleExecutable</key><string>$1</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>2.0</string><key>CFBundleVersion</key><string>1</string></dict></plist>
P
  swiftc -Onone /tmp/ap.swift -o "$A/Contents/MacOS/$1"
  if [ "$3" = si ]; then
    echo '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/></dict></plist>' > /tmp/e.plist
    codesign --force --sign - --entitlements /tmp/e.plist "$A"
  else codesign --force --sign - "$A"; fi
}
hacer CajaPrueba com.pruebayus.caja si
hacer LibrePrueba com.pruebayus.libre no
# Los avisos cargan el icono de la app, y en los Mac de GitHub eso puede dejar parada la ventana
sed -i '' 's/get: { store.mensaje != nil }/get: { false }/' /tmp/S/VistaMenu.swift; grep -c 'get: { false }' /tmp/S/VistaMenu.swift
