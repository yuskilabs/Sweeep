#!/bin/bash
# Compila SinRastro.app (con la extensión del Finder). Requiere las Command Line Tools de Xcode.
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(uname -m)" != "arm64" ]; then
  echo "Esta versión es para Macs con Apple Silicon (M1/M2/M3/M4)."
  exit 1
fi

APP="build/SinRastro.app"
APPEX="$APP/Contents/PlugIns/SinRastroFinder.appex"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APPEX/Contents/MacOS" "$APPEX/Contents/Resources"

# App principal
swiftc -O -parse-as-library \
  -target arm64-apple-macos13.0 \
  -framework SwiftUI -framework AppKit -framework Security -framework UniformTypeIdentifiers -framework CoreServices \
  Sources/*.swift \
  -o "$APP/Contents/MacOS/SinRastro"

# Extensión del Finder (menú contextual)
swiftc -O -parse-as-library -application-extension \
  -module-name SinRastroFinder \
  -target arm64-apple-macos13.0 \
  -framework Cocoa -framework FinderSync \
  FinderExt/*.swift \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -o "$APPEX/Contents/MacOS/SinRastroFinder"

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" Info.plist)
cp Info.plist "$APP/Contents/Info.plist"
cp FinderExt/Info.plist "$APPEX/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set CFBundleShortVersionString $VERSION" "$APPEX/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set CFBundleVersion $BUILD" "$APPEX/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/LogoClaro.png Resources/LogoOscuro.png Resources/SinRastroClaro.png Resources/SinRastroOscuro.png "$APP/Contents/Resources/"
cp assets/fonts/BalooSR-*.ttf "$APP/Contents/Resources/"
cp Resources/MenuClaro.png Resources/MenuOscuro.png "$APPEX/Contents/Resources/"

# Firma: con el certificado estable si está disponible (SIGN_IDENTITY), si no, ad hoc. Primero la extensión.
ID="${SIGN_IDENTITY:--}"
codesign --force --sign "$ID" --entitlements FinderExt/Finder.entitlements \
  --identifier com.yuskilabs.sinrastro.finder "$APPEX"
codesign --force --sign "$ID" --identifier com.yuskilabs.sinrastro "$APP"

echo ""
echo "Listo: $APP (versión $VERSION)"
