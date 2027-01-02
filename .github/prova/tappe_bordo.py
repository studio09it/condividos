"""Solo Mac: chi riceve, attaccata al bordo destro e trascinata verso il centro, resta indietro di 70-80 punti in orizzontale (31/12/2026, macOS 15, 26 e 27). La trattiene macOS:
TextEdit fa uguale (-78, +120), e da lontano si muovono tutte e due per intero. Lo stesso se il bordo destro è sopra a quello di un'altra finestra: con lo schermo largo 1600,
a 300 punti si finisce allineati alla principale (da 300 a 1300). Per questo la principale è aperta dall'inizio, anche per TextEdit."""
from base import *
import mani
import tappe_primoclic as pc
import tappe_ricevo as tr
from tappe_mac import comando


def prova():
    if not MAC: return di("   solo sul Mac")
    A, Q = mani.AS, mani.Q; largo = Q.CGDisplayPixelsWide(Q.CGMainDisplayID()); r = {}

    def giro(chi, e, da):
        """Messa a [da] punti dal bordo destro e trascinata di -150, +120: di quanto si è mossa davvero."""
        for nome, v in (("AXSize", A.AXValueCreate(A.kAXValueCGSizeType, Q.CGSizeMake(380, 640))), ("AXPosition", A.AXValueCreate(A.kAXValueCGPointType, Q.CGPointMake(largo - 380 - da, 69)))): A.AXUIElementSetAttributeValue(e, nome, v); time.sleep(.6)
        a = mani._posto(e); pc.finder(); pc.trascina(a[0] + 310, a[1] + 8, -150, 120); b = mani._posto(e); r.setdefault((chi, da), []).append((b[0] - a[0], b[1] - a[1])); di("  ", chi, da, a, "->", b)

    tr.principale = apri_app()["pid"]; time.sleep(3); di("   finestre:", [(f["titolo"], f["x"], f["y"], f["w"], f["h"]) for f in qui.finestre()])
    p = pathlib.Path("/tmp/bordo.txt"); p.write_text("prova"); comando("open", "-e", str(p)); time.sleep(5)
    e = (mani._ax(A.AXUIElementCreateApplication(int(comando("pgrep", "-x", "TextEdit") or 0)), "AXWindows", []) or [None])[0]
    for da in (0, 300, 400) * 2: giro("TextEdit", e, da)
    comando("killall", "TextEdit"); tr.s = tr.entra(); aspetta(lambda: tr.riceve(striscia=False), 15); aspetta(lambda: tr.riceve(striscia=True), 20); time.sleep(1.5)
    tr.premi(qui, tr.riceve(), "Apri i dettagli"); f = aspetta(lambda: tr.riceve(striscia=False), 10); time.sleep(1.5)
    for da in (0, 300, 400) * 2: giro("chi riceve", mani._finestra(f), da)
    for da in (0, 300, 400): esito(f"bordo: a {da} punti dal bordo chi riceve si muove come TextEdit", all(abs(a - b) <= 15 for x, y in zip(r["TextEdit", da], r["chi riceve", da]) for a, b in zip(x, y)), (r["TextEdit", da], r["chi riceve", da]))
