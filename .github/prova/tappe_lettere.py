"""Quante lettere si raddoppiano nel terminale secondo quanto si scrive in fretta. xterm svuota il campo del sistema dopo ogni lettera: se la successiva
arriva prima, arrivano tutte e due e la prima si ripete. Visto il 30/12/2026 su Linux; il componente è lo stesso nella 1.5.8, e qui si misurano alla pari."""
import difflib
from base import *
from tappe_terminale import LAVORO, apri, comando, in_mezzo, letto, pronta

FRASE = " ".join(["la volpe marrone salta sopra il cane pigro e poi torna indietro a guardare"] * 3)


def prova():
    LAVORO.mkdir(exist_ok=True); LAVORO.chmod(0o777); apri_app(); f = apri("--terminal"); in_mezzo(f); esito("lettere: il terminale risponde", pronta(f))
    for giro in (1, 2):
        for ms in (120, 90, 60, 40):
            nome = f"lettere{ms}giro{giro}"; comando(f"Read-Host > {nome}.txt" if WIN else f"cat > {nome}.txt")
            if not WIN: aspetta(lambda: (LAVORO / f"{nome}.txt").exists(), 10)
            time.sleep(1); qui.scrivi(FRASE, ms); qui.tasto("Return")
            if not WIN: qui.tasto("ctrl+d")
            aspetta(lambda: letto(nome), 10); time.sleep(1); r = letto(nome)
            o = difflib.SequenceMatcher(None, FRASE, r, autojunk=False).get_opcodes()
            piu, meno = sum(d - c for t, a, b, c, d in o if t != "equal"), sum(b - a for t, a, b, c, d in o if t != "equal")
            di(f"   MISURA {ms} ms fra una lettera e l'altra: {piu} in più, {meno} perse, su {len(FRASE)}", repr(r[:90]))
    qui.ritrai("lettere", f)
