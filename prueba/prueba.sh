#!/bin/bash
set -euo pipefail
# paquete de verdad para que las imágenes de la marca se encuentren
A=/tmp/P/Sweeep.app; mkdir -p $A/Contents/MacOS $A/Contents/Resources; cp Info.plist $A/Contents/; cp Resources/*.png AppIcon.icns $A/Contents/Resources/
swiftc -Onone -target $(uname -m)-apple-macos13.0 $(ls Sources/*.swift | grep -v App.swift) prueba/comun.swift prueba/main.swift -o $A/Contents/MacOS/Sweeep
( sleep ${LIMITE:-150}; echo "@@ se acabó el tiempo"; sample Sweeep 1 -mayDie 2>/dev/null | head -60; pkill -9 -x Sweeep ) & V=$!
$A/Contents/MacOS/Sweeep; C=$?
kill $V 2>/dev/null || true; exit $C
