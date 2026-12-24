#!/bin/bash
# Apps de mentira para prueba/correcciones.swift
set -euo pipefail
hacer() { # nombre id [grupo] [carpeta]
  a="${4:-/Applications}/$1.app"; mkdir -p "$a/Contents/MacOS"; cp /bin/sleep "$a/Contents/MacOS/x"; plutil -create xml1 "$a/Contents/Info.plist"
  for kv in "CFBundleIdentifier=$2" "CFBundleName=$1" CFBundleExecutable=x CFBundlePackageType=APPL CFBundleShortVersionString=1.0; do plutil -insert "${kv%%=*}" -string "${kv#*=}" "$a/Contents/Info.plist"; done
  if [ -n "${3:-}" ]; then echo "<plist version=\"1.0\"><dict><key>com.apple.security.application-groups</key><array><string>$3</string></array></dict></plist>" > /tmp/e.plist; codesign -f -s - --entitlements /tmp/e.plist "$a"; else codesign -f -s - "$a"; fi
}
G=TEAM123456.Oficina; S="$HOME/Library/Application Support"
hacer "Texto Uno" com.ofis.texto $G; hacer "Hoja Dos" com.ofis.hoja $G
hacer Dia company.thebrowser.dia; hacer "Google Drive" com.google.drivefs
[ -d "/Applications/Google Chrome.app" ] || hacer "Google Chrome" com.google.Chrome
hacer Protegida com.prueba.protegida; hacer Permisos com.prueba.permisos
hacer Doble com.prueba.doble; hacer Doble com.prueba.doble "" "$HOME/Applications"
mkdir -p "$S/Google/Chrome" "$S/Google/DriveFS" "$HOME/Library/Group Containers/$G" "$S/com.prueba.protegida" "$S/com.prueba.permisos"
echo d > "$HOME/Library/Group Containers/$G/d"; echo d > "$S/com.prueba.protegida/datos"; echo d > "$S/com.prueba.permisos/datos"
for z in "Diapositivas tema 3.zip" "Diario de clase.zip" "Dia 3.zip" "Dia de clase.zip" "Dia-1.2.3-arm64.zip" "Dia.dmg"; do echo x > "$HOME/Downloads/$z"; done
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Permisos.app
# Una app que se queda abierta, compilada de verdad
cat > /tmp/ab.swift <<'S'
import AppKit
NSApplication.shared.setActivationPolicy(.accessory); DispatchQueue.main.asyncAfter(deadline: .now() + 300) { exit(0) }; NSApplication.shared.run()
S
swiftc /tmp/ab.swift -o /tmp/ab
for d in /Applications "$HOME/Applications"; do cp /tmp/ab "$d/Doble.app/Contents/MacOS/x"; codesign -f -s - "$d/Doble.app"; done
cp -R /Applications/Doble.app /Applications/Tercera.app
o() { local t=$SECONDS; perl -e 'alarm 45; exec @ARGV' osascript -e "$1" 2>&1 || true; echo "   ($((SECONDS-t)) s) $1"; }
o 'tell application "System Events" to get the name of every login item'
o 'tell application "System Events" to make login item at end with properties {path:"/Applications/Tercera.app", hidden:false}'
o 'tell application "System Events" to get {name, path} of every login item'
o 'tell application "System Events" to count login items'
