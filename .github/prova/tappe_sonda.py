"""Perché, riaperta la finestra di chi riceve dalla striscia, «…, file» non ha risposto."""
from base import *
import base, tappe_ricevo as R


def prova():
    la = base.la
    def scelta(): return next((p["nome"] for p in la.pezzi(r) if re.search(r", (schermo|file)$", p["nome"]) and "selected" in str(p["stato"]).split(",")), None)
    def cambia(nome):
        prima = scelta(); altra = ", file" if prima and prima.endswith("schermo") else ", schermo"
        p = la.trova(r, altra, parte=True); di("  ", nome, "da", repr(prima), "a", altra, "pezzo", p and (p["nome"], p["x"], p["y"], p["w"], p["h"]), "finestra", R.riceve())
        la.premi(r, altra, parte=True); visti = []
        for t in range(4): visti.append(scelta()); la.foto(f"sonda-{nome}-{t}"); time.sleep(.4)
        esito(f"sonda: {nome} cambia scheda", visti[-1] and visti[-1].endswith(altra), visti)
    R.da_capo(); R.s = R.entra(); time.sleep(3); R.entra("--file-transfer"); r = R.grande()
    for n in range(3): cambia(f"ferma-{n}")
    for n, attesa in enumerate((0, 0, 0, 1, 3)):
        R.premi(la, r, "Riduci a una striscia"); aspetta(lambda: R.riceve(striscia=True), 8, .1); time.sleep(1)
        R.premi(la, r, "Apri i dettagli"); aspetta(lambda: R.riceve(striscia=False), 8, .1); time.sleep(attesa)
        cambia(f"striscia-{n}-attesa-{attesa}")
