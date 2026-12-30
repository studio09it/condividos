"""Collaudo degli attrezzi: apre tutto e legge i nomi, senza giudicare l'aspetto."""
from base import *
import base


def prova():
    la = base.la
    f = apri_app(); esito("prima: si apre la finestra principale", f, f and (f["w"], f["h"])); qui.ritrai("prima-1", f)
    esito("prima: i nomi si leggono", len(qui.pezzi(f)) > 8, len(qui.pezzi(f)))
    for t, n in (("--connect", "sessione"), ("--file-transfer", "file"), ("--terminal", "terminale"), ("--port-forward", "tunnel")):
        s = collega(t); esito(f"prima: si apre {n}", s, s and s["titolo"])
        if s: time.sleep(4); qui.ritrai(f"prima-2-{n}", s)
        qui.foto(f"prima-2-{n}-tutto"); di("   nomi:", len(qui.pezzi(s)) if s else "-")
        if DUE: la.foto(f"prima-3-di-la-{n}"); [la.ritrai(f"prima-3-di-la-{n}-{i}", x) for i, x in enumerate(la.finestre())]; di("   di là:", [(x["titolo"], x["w"], x["h"]) for x in la.finestre()])
        if s and n != "sessione": qui.chiudi(s)
