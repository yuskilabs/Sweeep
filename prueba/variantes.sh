#!/bin/bash
A=/tmp/P/Sweeep.app/Contents/MacOS/Sweeep
defaults read -g AppleShowScrollBars
prueba() { echo "== $1 ($2)"; $A $1 & P=$!; ( sleep 14; if kill -0 $P 2>/dev/null; then echo "COLGADA $1 ($2)"; [ -n "${3:-}" ] && sample $P 1 -mayDie 2>/dev/null | sed -E "s/^ *[+!:| ]*//" | grep -v '^$' | sed -n '25,2000p' | grep -vE "NSPerformVisually|_layoutSubtree|^[0-9]+ \?\?\?  \(in SwiftUI\)" | cut -c1-200 | head -120; kill -9 $P; fi ); wait $P 2>/dev/null; }
for v in minima lateral altura apps limpieza; do prueba $v normal; done
prueba app normal muestra
defaults write -g AppleShowScrollBars WhenScrolling
for v in minima app; do prueba $v "barras al desplazar"; done
true
