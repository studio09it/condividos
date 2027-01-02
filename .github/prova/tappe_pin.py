"""Solo Mac: con VoiceOver acceso davvero, quello che si scrive in una finestrella appena aperta deve arrivare. Apre quella del PIN tante volte:
il motore ogni tanto rifà il campo da capo mentre la finestrella compare, e allora i tasti andavano persi (2/1/2027)."""
from base import *
from tappe_lettore import *


def prova():
    chiudi_app(); metti_pin(PIN); f, passi, posti, _ = strada(); accendi(); r = []
    for i in range(int(os.environ.get("VOLTE", "6"))):
        # niente elenchi prima: leggerli cambierebbe quello che si prova
        f = apri_app(**PRONTA); avanti(f); cammina(passi[:-1]); qui.foto(f"pin-{i}"); r.append(not qui.trova(f, "Scrivi il PIN") and bool(qui.aspetta_nome(f, "Proxy", 3)))
    esito("pin: scritto appena si apre la finestrella, sblocca sempre", all(r), r)
