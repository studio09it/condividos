"""Solo Mac: dopo una finestrella con un campo di testo, la tastiera torna alla finestra dei file? Il 30/12/2026, leggendo i nomi, Esc non chiudeva più il menu.
Si fa due volte: coi nomi accesi (come con un lettore di schermo) e senza accenderli mai, cliccando negli stessi punti e guardando le foto."""
from base import *
from PIL import Image, ImageChops
import mani

DOVE = CASA / "prova-tastiera"
QUI = (60, 60, 1000, 640)


def metti(f):
    """Sposta e ridimensiona senza accendere i nomi, come invece fa mani.py."""
    AS, Q = mani.AS, mani.Q
    e = next((e for e in mani._ax(AS.AXUIElementCreateApplication(f["pid"]), "AXWindows", []) or [] if mani._ax(e, "AXTitle") == f["titolo"]), None)
    for _ in range(2):
        AS.AXUIElementSetAttributeValue(e, "AXPosition", AS.AXValueCreate(AS.kAXValueCGPointType, Q.CGPointMake(*QUI[:2])))
        AS.AXUIElementSetAttributeValue(e, "AXSize", AS.AXValueCreate(AS.kAXValueCGSizeType, Q.CGSizeMake(*QUI[2:]))); time.sleep(1)
    r = next((x for x in qui.finestre() if x["id"] == f["id"]), None); return r and tuple(r[k] for k in "xywh")


def cambiato(a, b):
    """Quanti punti ha il rettangolo che cambia fra due foto."""
    with Image.open(FOTO / f"{a}.png") as x, Image.open(FOTO / f"{b}.png") as y:
        q = ImageChops.difference(x.convert("RGB"), y.convert("RGB")).point(lambda v: 255 if v > 24 else 0).getbbox()
    return (q[2] - q[0]) * (q[3] - q[1]) if q else 0


def apri():
    f = apri_app(**{"first-run-done": "Y"}); qui.muovi(5, 500); collega("--file-transfer"); time.sleep(3)
    s = qui.finestra("Scambia file"); return s, s and metti(s)  # riletta: appena aperta nel titolo aveva l'indirizzo


def giro(come, s, punti):
    cambia, scrivi, riga = punti; n = lambda x: f"tastiera-{come}-{x}"
    qui.clic(*cambia); time.sleep(.8); qui.foto(n("1-menu"), s); qui.clic(*scrivi); time.sleep(1); qui.foto(n("2-domanda"), s)
    qui.tasto("cmd+a"); qui.scrivi(str(DOVE)); qui.foto(n("3-scritto"), s); qui.tasto("Return"); time.sleep(2.5); qui.foto(n("4-dopo"), s)
    qui.clic(*riga, True); time.sleep(.8); qui.foto(n("5-tasto-destro"), s); qui.tasto("Escape"); time.sleep(.8); qui.foto(n("6-esc"), s)
    esito(f"tastiera: {come}, il tasto destro apre il menu", cambiato(n("4-dopo"), n("5-tasto-destro")) > 20000, cambiato(n("4-dopo"), n("5-tasto-destro")))
    esito(f"tastiera: {come}, Esc lo chiude", cambiato(n("5-tasto-destro"), n("6-esc")) > 20000, cambiato(n("5-tasto-destro"), n("6-esc")))
    qui.tasto("cmd+a"); time.sleep(.8); qui.foto(n("7-tutti"), s); esito(f"tastiera: {come}, cmd A sceglie tutto", cambiato(n("6-esc"), n("7-tutti")) > 20000, cambiato(n("6-esc"), n("7-tutti")))


def prova():
    if not MAC: return di("   solo sul Mac")
    shutil.rmtree(DOVE, True); DOVE.mkdir(); [(DOVE / f"file {i}.txt").write_text("x") for i in range(1, 7)]
    s, dove = apri()
    if not esito("tastiera: si apre lo scambio dei file", s and dove, dove): return
    centro = lambda p: (p["x"] + p["w"] // 2, p["y"] + p["h"] // 2)
    c = aspetta(lambda: min((p for p in qui.pezzi(s) if (p["nome"] + str(p["valore"])).startswith("Cambia cartella, ")), key=lambda p: p["x"], default=None), 20)
    if not esito("tastiera: c'è il pulsante della cartella", c): return qui.ritrai("tastiera-errore", s)
    qui.clic(*centro(c)); p = qui.aspetta_nome(s, "Scrivi il percorso", 8)
    if not esito("tastiera: il menu ha «Scrivi il percorso»", p): return qui.ritrai("tastiera-errore", s)
    qui.tasto("Escape"); punti = centro(c), centro(p), (c["x"] + 60, 60 + 330)
    di("   finestra", dove, "punti", punti); giro("coi nomi", s, punti)
    s, poi = apri()
    if esito("tastiera: senza nomi, la finestra è nello stesso posto", poi == dove, (dove, poi)):
        di("   nomi accesi?", mani._ax(mani.AS.AXUIElementCreateApplication(s["pid"]), "AXEnhancedUserInterface")); giro("senza nomi", s, punti)
