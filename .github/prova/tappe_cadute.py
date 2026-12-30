"""Mac: il programma regge chi legge i nomi delle finestre (VoiceOver, i correttori, le app che spostano le finestre)?
Per ogni finestra: prima li legge di continuo tenendoli accesi, poi li spegne e li riaccende, e intanto la si usa.
Vale anche per la 1.5.8 vecchia: non cerca nessun nome."""
from base import *
import signal


def cade(p, che):
    """Fa [che] finché il programma [p] è vivo: rende quante volte c'è riuscito e com'è finito."""
    for i in range(25):
        try: che(i)
        except Exception as e: di("   ", i, repr(e)[:160])
        if p.poll() is not None: return i, p.returncode
    return 25, None


def come(r): return "vivo" if r is None else signal.Signals(-r).name if r < 0 else f"uscito con {r}"


def prova():
    if not MAC: return di("   solo sul Mac")
    AS = mani.AS
    def accesi(fin, v): AS.AXUIElementSetAttributeValue(AS.AXUIElementCreateApplication(fin["pid"]), "AXEnhancedUserInterface", v)
    for cosa, titolo in (("", "CondividOS"), ("--file-transfer", " - "), ("--connect", " - "), ("--terminal", " - ")):
        for modo in ("sempre accesi", "accesi e spenti"):
            chiudi_app(); locali(); prima = qui.finestre(); p = lancia(); f = qui.nuova(prima, 60); aspetta(lambda: porta(21118), 60); time.sleep(4)
            if cosa:
                prima = qui.finestre(); lancia(cosa, IP, "--password", PW); f = qui.nuova(prima, 40) or f; time.sleep(8)
            def giro(i):
                fin = next((x for x in qui.finestre() if x["id"] == f["id"]), f)
                x, y = fin["x"] + 60 + (i * 97) % max(1, fin["w"] - 120), fin["y"] + 60 + (i * 53) % max(1, fin["h"] - 120)
                qui.muovi(x, y); n = len(qui.albero(fin, giri=1))
                if modo == "accesi e spenti": accesi(fin, False); time.sleep((i % 4) * .2)
                if i % 3 == 0: qui.clic(x, y); qui.tasto("Escape")
                if i % 5 == 4: qui.misura(fin, fin["x"], fin["y"], 700 if i % 2 else 1000, 640)
                if i in (0, 24): di(f"    {cosa or 'principale'}, {modo}, giro {i}: {n} nomi, {fin['titolo']!r}")
            quanti, r = cade(p, giro)
            esito(f"cadute: {cosa or 'principale'}, nomi {modo}, il programma resta vivo", r is None, f"dopo {quanti} letture: {come(r)}")
            if r is not None: qui.foto(f"cadute-{cosa or 'principale'}-{modo.split()[-1]}")
