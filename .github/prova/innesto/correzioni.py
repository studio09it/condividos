"""correzioni.py <MainFlutterWindow.swift dell'app> <modello> <uscita> : mette nel modello, al posto di //CORREZIONI, proprio il codice per VoiceOver che va nell'app."""
import re, sys
app, modello = (open(f, encoding="utf-8").read() for f in sys.argv[1:3])
pezzi = [re.search(r"(?:    ///[^\n]*\n)+    private static let " + n + r": Void = \{\n.*?\n    \}\(\)\n", app, re.S)[0] for n in ("hidePasswords", "tellNewWindows")]
open(sys.argv[3], "w", encoding="utf-8").write(modello.replace("//CORREZIONI", "\n".join(pezzi) + "\n    static func correzioni() { _ = hidePasswords; _ = tellNewWindows }"))
