#!/bin/bash
# Solo comprueba hallazgos de la auditoría en un Mac desechable de GitHub. No publica nada.
set -uo pipefail
curl -sS -m 90 -o /tmp/cask.json https://formulae.brew.sh/api/cask.json
python3 - <<'P'
import json,collections
L=json.load(open('/tmp/cask.json')); n=0; ej=[]; nombres=collections.defaultdict(list)
for c in L:
    rm=[]
    for a in c.get('artifacts',[]):
        if not isinstance(a,dict): continue
        for k in('zap','uninstall'):
            for e in a.get(k) or []:
                if isinstance(e,dict) and 'rmdir' in e: rm+= e['rmdir'] if isinstance(e['rmdir'],list) else [e['rmdir']]
        for x in a.get('app') or []:
            if isinstance(x,str) and '@' not in c['token']: nombres[x.split('/')[-1].lower()].append(c['token'])
    if rm: n+=1; ej.append((c['token'],rm))
print('casks',len(L),'con rmdir',n)
for t,r in ej:
    if t in('google-chrome','google-drive','microsoft-word','microsoft-excel','microsoft-teams','microsoft-edge','zoom','adobe-acrobat-reader','visual-studio-code','docker-desktop','logi-options+','affinity') : print('RMDIR',t,r)
d={k:v for k,v in nombres.items() if len(set(v))>1}; print('nombres .app repetidos',len(d)); print(list(d.items())[:40])
P
for q in 'net.shinyfrog.bear' 'net.shinyfrog.bear&entity=macSoftware' 'com.flexibits.fantastical2.mac' 'com.agiletortoise.Drafts-OSX' 'com.tapbots.Ivory' 'com.tapbots.Ivory&entity=macSoftware' 'com.readdle.PDFExpert-Mac'; do
  echo "LOOKUP $q"; curl -sS -m 20 "https://itunes.apple.com/lookup?country=es&bundleId=$q" | python3 -c 'import json,sys; print([(r.get("kind"),r.get("version"),r.get("trackName"),r.get("minimumOsVersion")) for r in json.load(sys.stdin)["results"]])'
done
hacer() { # nombre id [grupo]
  a="/Applications/$1.app"; mkdir -p "$a/Contents/MacOS"; cp /bin/ls "$a/Contents/MacOS/x"; plutil -create xml1 "$a/Contents/Info.plist"
  for kv in "CFBundleIdentifier=$2" "CFBundleName=$1" CFBundleExecutable=x CFBundlePackageType=APPL CFBundleShortVersionString=1.0; do plutil -insert "${kv%%=*}" -string "${kv#*=}" "$a/Contents/Info.plist"; done
  if [ -n "${3:-}" ]; then echo "<plist version=\"1.0\"><dict><key>com.apple.security.application-groups</key><array><string>$3</string></array></dict></plist>" > /tmp/e.plist; codesign -f -s - --entitlements /tmp/e.plist "$a"; else codesign -f -s - "$a"; fi
}
hacer "Texto Uno" com.ofis.texto TEAM123456.Oficina; hacer "Hoja Dos" com.ofis.hoja TEAM123456.Oficina
hacer Dia company.thebrowser.dia; ls -d "/Applications/Google Chrome.app" || hacer "Google Chrome" com.google.Chrome; ls -d "/Applications/Google Drive.app" || hacer "Google Drive" com.google.drivefs
hacer Permisos com.prueba.permisos
S="$HOME/Library/Application Support"; mkdir -p "$S/Google/Chrome" "$S/Google/DriveFS" "$HOME/Library/Group Containers/TEAM123456.Oficina" "$HOME/Library/Group Containers/group.com.apple.notes" "$HOME/Library/Containers/com.apple.Notes"
echo datos > "$S/Google/DriveFS/sincronizar.db"; echo d > "$HOME/Library/Group Containers/TEAM123456.Oficina/d"; echo x > "$HOME/Downloads/Diapositivas tema 3.zip"; echo x > "$HOME/Downloads/Diario de clase.zip"
echo "== tccutil"
LS=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister; $LS -f /Applications/Permisos.app; sleep 1
tccutil reset All com.prueba.permisos; echo "con la app: $?"
cat > /tmp/t.swift <<'T'
import Foundation
var d: NSURL?; try! FileManager.default.trashItem(at: URL(fileURLWithPath: "/Applications/Permisos.app"), resultingItemURL: &d); print("a", d!.path!)
T
swift /tmp/t.swift; for i in 0 1 3 8; do sleep $i; tccutil reset All com.prueba.permisos; echo "tras la Papelera (+$i s): $?"; done
tccutil reset All com.no.existe; echo "inexistente: $?"
mkdir -p /tmp/A /tmp/B/Sweeep.app/Contents/MacOS; cp $(ls Sources/*.swift | grep -v App.swift) prueba/auditoria/main.swift /tmp/A/; cp Info.plist /tmp/B/Sweeep.app/Contents/
swiftc -Onone -target $(uname -m)-apple-macos13.0 /tmp/A/*.swift -o /tmp/B/Sweeep.app/Contents/MacOS/Sweeep || exit 1
/tmp/B/Sweeep.app/Contents/MacOS/Sweeep & P=$!; ( sleep 240; kill -9 $P ) & wait $P
