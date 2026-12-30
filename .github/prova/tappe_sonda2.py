"""Che eventi arrivano alla finestra di chi riceve quando cambia misura sotto al puntatore: quali clic valgono."""
from base import *
import base, tappe_ricevo as R


def prova():
    la = base.la; ora = lambda: f"[{time.monotonic() * 1000:.0f}]"
    def scelta(): return next((p["nome"] for p in la.pezzi(r) if re.search(r", (schermo|file)$", p["nome"]) and "selected" in str(p["stato"]).split(",")), None)
    def com_e(): f = next((x for x in la.finestre() if x["id"] == r["id"]), None); return f and ("striscia" if f["h"] < 160 else scelta())
    def clic(nome, atteso):
        p = la.trova(r, nome, parte=nome.startswith(",")); di("  ", ora(), "premo", repr(nome), p and (p["x"], p["y"], p["w"], p["h"]))
        if not p: return esito(f"sonda2: {n} {nome}", False, "non c'è")
        la.clic(p["x"] + p["w"] // 2, p["y"] + p["h"] // 2); time.sleep(1.2); c = com_e(); di("  ", ora(), "adesso", c)
        return esito(f"sonda2: {n} {nome}", c and c.endswith(atteso), c)
    def fuori(): la.muovi(300, 850); time.sleep(.5)
    R.da_capo(); R.s = R.entra(); time.sleep(3); R.entra("--file-transfer"); r = R.grande(); time.sleep(2)
    for giro in (1, 2):
        n = f"giro {giro}, puntatore fermo:"
        clic(", schermo", "schermo"); clic("Riduci a una striscia", "striscia")
        if com_e() != "striscia": clic("Riduci a una striscia", "striscia")
        clic("Apri i dettagli", "schermo") or clic("Apri i dettagli", "schermo")
        clic(", file", "file") or clic(", file", "file") or clic(", file", "file")
        n = f"giro {giro}, puntatore via ogni volta:"
        fuori(); clic(", schermo", "schermo"); fuori(); clic("Riduci a una striscia", "striscia"); fuori(); clic("Apri i dettagli", "schermo"); fuori(); clic(", file", "file"); fuori()
