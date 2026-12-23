#!/bin/bash
# arranques.sh vieja|nueva: abre la app varias veces, limpia y con datos de antes, y mira si se cuelga
A=/tmp/P/Sweeep.app; mkdir -p $A/Contents/MacOS $A/Contents/Resources /tmp/S; cp Info.plist $A/Contents/; cp Resources/*.png AppIcon.icns $A/Contents/Resources/
[ $1 = vieja ] && { git fetch -q --depth 1 origin 74b1e3f 2>/dev/null || git fetch -q origin main; git checkout -q FETCH_HEAD -- Sources; ls Sources; rm -f Sources/{Espacio,VistaEspacio,LimpiezaExtra,Novedades,VistaNovedades,Duplicados,VistaResumen}.swift; }
cp Sources/*.swift /tmp/S/; sed -i '' '/^@main/d' /tmp/S/App.swift; cp prueba/arranques.swift /tmp/S/main.swift
swiftc -Onone -target $(uname -m)-apple-macos13.0 /tmp/S/*.swift -o $A/Contents/MacOS/Sweeep || exit 1
M=0
for i in 1 2 3 4 5 6; do
  [ $((i % 2)) = 1 ] && { rm -rf ~/Library/Caches/com.yuskilabs.sweeep ~/Library/Saved\ Application\ State/com.yuskilabs.sweeep*; defaults delete com.yuskilabs.sweeep 2>/dev/null; echo "== $i limpia"; } || echo "== $i otra vez"
  $A/Contents/MacOS/Sweeep & P=$!
  for s in $(seq 1 14); do sleep 1; kill -0 $P 2>/dev/null || break; done
  if kill -0 $P 2>/dev/null; then echo "COLGADA"; [ $M = 0 ] && bash prueba/muestra.sh; M=1; kill -9 $P; fi
  wait $P 2>/dev/null
done
true
