"""correzioni.py <MainFlutterWindow.swift dell'app> <modello> <uscita> : mette nel modello, al posto di //CORREZIONI, proprio il codice per VoiceOver che va nell'app."""
import re, sys
app, modello = (open(f, encoding="utf-8").read() for f in sys.argv[1:3])
trova = lambda n: re.search(r"(?:    ///[^\n]*\n)+    private static let " + n + r": Void = \{\n.*?\n    \}\(\)\n", app, re.S)
nomi = [n for n in ("hidePasswords", "mirrorFields", "tellNewWindows", "spia") if trova(n)]; print("dentro:", *nomi)  # la spia e le prove con una correzione sola le prepara spia.py
open(sys.argv[3], "w", encoding="utf-8").write(modello.replace("//CORREZIONI", "\n".join(trova(n)[0] for n in nomi) + "\n    static func correzioni() { " + "; ".join("_ = " + n for n in nomi) + " }"))
