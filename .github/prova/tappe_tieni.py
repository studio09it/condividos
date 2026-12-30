"""Solo Mac: il primo clic su «Tieni aperto» in una finestra del terminale appena aperta, più volte di fila. Il 30/12/2026 si è perso su due Mac Intel di GitHub con la 1.6.1,
tutti e due di quelli dove nemmeno TextEdit va a schermo intero (vedi sana() in tappe_confronto). La finestra prima si chiude con la × della scheda, così il puntatore resta lì sopra."""
from base import *
import mani
from tappe_ricevo import acceso
from tappe_terminale import LAVORO, TIENI, apri, pronta, schede, sparita

VOLTE = 8


def sotto(x, y):
    """Le finestre in quel punto, da davanti a dietro."""
    q = [(w.get("kCGWindowOwnerName"), w.get("kCGWindowName"), w["kCGWindowLayer"], round(w["kCGWindowAlpha"], 2), tuple(int(w["kCGWindowBounds"][k]) for k in ("X", "Y", "Width", "Height"))) for w in mani.Q.CGWindowListCopyWindowInfo(mani.Q.kCGWindowListOptionOnScreenOnly, 0)]
    return [r for r in q if r[4][0] <= x < r[4][0] + r[4][2] and r[4][1] <= y < r[4][1] + r[4][3]]


def giro(quale):
    from AppKit import NSWorkspace
    LAVORO.mkdir(exist_ok=True); LAVORO.chmod(0o777); apri_app(); persi, fatti = [], 0
    for i in range(VOLTE):
        f = apri("--terminal"); pronta(f); p = qui.trova(f, TIENI)
        if not p: qui.foto(f"tieni-{quale}-{i}-non-si-vede"); persi.append((i, "non si vede")); continue
        for volta in (1, 2):  # acceso, e di nuovo spento
            q = mani.Q.CGEventGetLocation(mani.Q.CGEventCreate(None)); era = acceso(qui.trova(f, TIENI)); qui.premi(f, TIENI); time.sleep(1); fatti += 1
            if acceso(qui.trova(f, TIENI)) != era: continue
            persi.append((i, volta)); qui.foto(f"tieni-{quale}-{i}-{volta}")
            di("   clic perso: puntatore da", (int(q.x), int(q.y)), "| davanti", NSWorkspace.sharedWorkspace().frontmostApplication().localizedName(), "| lì sotto", sotto(p["x"] + p["w"] // 2, p["y"] + p["h"] // 2))
        if acceso(qui.trova(f, TIENI)): qui.premi(f, TIENI)
        for s in schede(f): qui.premi(f, "Scollega, " + s)
        if not sparita(f): qui.chiudi(f)
    esito(f"tieni: {quale}, in finestre appena aperte nessun clic si perde", fatti == 2 * VOLTE and not persi, (fatti, persi))


def prova(): giro("questa") if MAC else di("   solo sul Mac")
