#!/bin/bash
set -euo pipefail
T=$(mktemp -d); KC="$T/k.keychain-db"; H=$(uname -m)
security create-keychain -p x "$KC"; security set-keychain-settings "$KC"; security unlock-keychain -p x "$KC"
for n in Prueba Otro; do
  openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=$n" -keyout "$T/$n.key" -out "$T/$n.pem" \
    -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null
  openssl pkcs12 -export -legacy -inkey "$T/$n.key" -in "$T/$n.pem" -out "$T/$n.p12" -passout pass:x 2>/dev/null || openssl pkcs12 -export -inkey "$T/$n.key" -in "$T/$n.pem" -out "$T/$n.p12" -passout pass:x
  security import "$T/$n.p12" -k "$KC" -P x -T /usr/bin/codesign
done
security set-key-partition-list -S apple-tool:,apple: -s -k x "$KC" >/dev/null
security list-keychains -d user -s "$KC" $(security list-keychains -d user | tr -d '"')
echo '#include <stdio.h>
int main(){FILE*f=fopen("/tmp/abierta.txt","w");fputs("si",f);fclose(f);return 0;}' > "$T/a.c"; cc "$T/a.c" -o "$T/a"
hacer() { # carpeta version cert id
  local a="$T/$1/Sweeep.app"; mkdir -p "$a/Contents/MacOS" "$a/Contents/Resources"; cp "$T/a" "$a/Contents/MacOS/Sweeep"; echo hola > "$a/Contents/Resources/x.txt"
  cp Info.plist "$a/Contents/"; /usr/libexec/PlistBuddy -c "Set CFBundleShortVersionString $2" "$a/Contents/Info.plist"; /usr/libexec/PlistBuddy -c "Set CFBundleIdentifier $4" "$a/Contents/Info.plist"
  # certificado no fiable, como en el Mac del usuario: se firma por huella
  codesign --force --sign "$(openssl x509 -in "$T/$3.pem" -noout -fingerprint -sha1 | sed 's/.*=//;s/://g')" --keychain "$KC" --identifier "$4" "$a"
}
zipear() { (cd "$T/$1" && ditto -c -k --keepParent Sweeep.app Sweeep_v9.1.zip && rm -rf Sweeep.app); }
ID=com.yuskilabs.sweeep
hacer instalada 9.0 Prueba $ID
hacer buena 9.1 Prueba $ID; zipear buena
hacer otrocert 9.1 Otro $ID; zipear otrocert
hacer otroid 9.1 Prueba com.otro.app; zipear otroid
hacer mentira 9.2 Prueba $ID; zipear mentira
hacer alterada 9.1 Prueba $ID; echo cambio > "$T/alterada/Sweeep.app/Contents/Resources/x.txt"; zipear alterada
mkdir "$T/nohay"
codesign -d -r- "$T/instalada/Sweeep.app"
swiftc -Onone -target $H-apple-macos13.0 $(ls Sources/*.swift | grep -v App.swift) prueba/act/main.swift -o "$T/prueba"
"$T/prueba" "$T"
ls ~/.Trash | grep Sweeep
