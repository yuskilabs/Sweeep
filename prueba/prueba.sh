#!/bin/bash
# prueba.sh NOMBRE: compila la app de verdad con prueba/NOMBRE.swift y la ejecuta
set -euo pipefail
A=/tmp/P/Sweeep.app; mkdir -p $A/Contents/MacOS $A/Contents/Resources /tmp/S; cp Info.plist $A/Contents/; cp Resources/*.png AppIcon.icns $A/Contents/Resources/
cp Sources/*.swift prueba/comun.swift /tmp/S/; sed -i '' '/^@main/d' /tmp/S/App.swift; cp prueba/$1.swift /tmp/S/main.swift
# Contraseña de administrador simulada: las pruebas deciden qué contesta
python3 - <<'P'
p='/tmp/S/Extras.swift'; s=open(p).read()
a="static func ejecutar(_ script: String, motivo: String) -> (salida: String?, error: Int?) {\n"
assert a in s
s=s.replace(a,"static var simulado: ((String) -> (String?, Int?))?\n    "+a+"        if let f = simulado { return f(script) }\n",1); open(p,'w').write(s)
P
[ ! -f prueba/$1.sh ] || bash prueba/$1.sh
swiftc -Onone -target $(uname -m)-apple-macos13.0 /tmp/S/*.swift -o $A/Contents/MacOS/Sweeep
( sleep ${LIMITE:-170}; echo "@@ se acabó el tiempo"; bash prueba/muestra.sh || true; pkill -9 -x Sweeep ) & V=$!
sudo killall iconservicesagent iconservicesd 2>&1 || true
C=0; $A/Contents/MacOS/Sweeep || C=$?
kill $V 2>/dev/null || true; exit $C
