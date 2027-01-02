#!/bin/bash
# prova.sh <MainFlutterWindow.swift dell'app> [VARIABILE=valore…] : le correzioni per VoiceOver col motore vero di Flutter, da rifare quando cambia versione.
# Costruisce un programmino invisibile, che in meno di un minuto scrive nei campi, elenca quello che riceve il lettore e si chiude da solo.
# QUALE=vecchio senza le correzioni (deve dire NO); LETTORE=spento come su un Mac che non usa VoiceOver; MOTORE=24 salta quello che il 3.24.5 non regge.
# Da fuori: FLUTTER=un altro flutter, CARTELLA=dove costruire (se c'è già si riusa)
set -e
Q="$(cd "$(dirname "$0")" && pwd)"; APP="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; shift
D="${CARTELLA:-$(mktemp -d)}"; F="${FLUTTER:-flutter}"; R="$D/macos/Runner"
if [ ! -d "$R" ]; then
  "$F" create --platforms=macos --project-name=flutter_hbb --org=prova.motore "$D" > /dev/null
  for k in LSUIElement LSBackgroundOnly; do plutil -replace $k -bool true "$R/Info.plist"; done  # niente icona nel Dock
  plutil -replace FLTEnableImpeller -bool false "$R/Info.plist"
  # il 3.24.5 parte da macOS 10.14, che l'Xcode di oggi non accetta più
  sed -i '' -E 's/MACOSX_DEPLOYMENT_TARGET = 10\.[0-9]+/MACOSX_DEPLOYMENT_TARGET = 12.0/' "$D/macos/Runner.xcodeproj/project.pbxproj"
fi
cp "$Q/main.dart" "$D/lib/main.dart"
python3 - "$APP" "$Q/MainFlutterWindow.modello.swift" "$R/MainFlutterWindow.swift" <<'P'
import re, sys
app, modello = (open(f, encoding="utf-8").read() for f in sys.argv[1:3])  # proprio il codice che va nell'app
pezzi = [re.search(r"(?:    ///[^\n]*\n)+    private static let " + n + r": Void = \{\n.*?\n    \}\(\)\n", app, re.S)[0] for n in ("hidePasswords", "tellNewWindows")]
open(sys.argv[3], "w", encoding="utf-8").write(modello.replace("//CORREZIONI", "\n".join(pezzi) + "\n    static func correzioni() { _ = hidePasswords; _ = tellNewWindows }"))
P
cd "$D"; "$F" build macos --release > costruzione.txt 2>&1 || { grep error costruzione.txt; exit 1; }
env "$@" build/macos/Build/Products/Release/flutter_hbb.app/Contents/MacOS/flutter_hbb > uscita.txt 2>&1 & P=$!
for i in $(seq 1 45); do sleep 1; kill -0 $P 2>/dev/null || break; done; kill $P 2>/dev/null && echo "fermato dopo 45 secondi"
grep -c "NO:" uscita.txt || true; grep "NO:" uscita.txt | sort | uniq -c || true; tail -1 uscita.txt; echo "tutto in $D/uscita.txt"
