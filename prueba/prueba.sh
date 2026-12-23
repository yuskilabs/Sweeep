#!/bin/bash
# prueba.sh NOMBRE: compila la app de verdad con prueba/NOMBRE.swift y la ejecuta
set -euo pipefail
A=/tmp/P/Sweeep.app; mkdir -p $A/Contents/MacOS $A/Contents/Resources /tmp/S; cp Info.plist $A/Contents/; cp Resources/*.png AppIcon.icns $A/Contents/Resources/
cp Sources/*.swift prueba/comun.swift /tmp/S/; sed -i '' '/^@main/d' /tmp/S/App.swift; cp prueba/$1.swift /tmp/S/main.swift
swiftc -Onone -target $(uname -m)-apple-macos13.0 /tmp/S/*.swift -o $A/Contents/MacOS/Sweeep
( sleep ${LIMITE:-150}; echo "@@ se acabó el tiempo"; sample Sweeep 1 -mayDie 2>/dev/null | grep -E "in (Sweeep|SwiftUI)" | cut -c1-220 | head -80; pkill -9 -x Sweeep ) & V=$!
C=0; $A/Contents/MacOS/Sweeep || C=$?
kill $V 2>/dev/null || true; exit $C
