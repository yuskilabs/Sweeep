#!/bin/bash
# Compila SinRastro.app. Requiere las Command Line Tools de Xcode (xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(uname -m)" != "arm64" ]; then
  echo "Esta versión es para Macs con Apple Silicon (M1/M2/M3/M4)."
  exit 1
fi

APP="build/SinRastro.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -parse-as-library \
  -target arm64-apple-macos13.0 \
  -framework SwiftUI -framework AppKit -framework Security -framework UniformTypeIdentifiers \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/SinRastro"

cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Firma: con el certificado estable si está disponible (SIGN_IDENTITY), si no, ad hoc.
if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --force --sign "$SIGN_IDENTITY" --identifier com.yuskilabs.sinrastro "$APP"
else
  codesign --force --sign - "$APP"
fi

echo ""
echo "Listo: $APP"
echo "Instalar:  cp -R $APP /Applications/ && open /Applications/SinRastro.app"
