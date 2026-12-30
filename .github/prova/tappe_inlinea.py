"""Col server vero ("vero": true nel giro): chi la installa risulta in linea. Non ci si collega a nessuno.
Nelle altre prove condividos.com punta a questa stessa macchina, quindi lì non si vede mai. L'ID non si scrive nel registro, che è pubblico."""
from base import *


def prova():
    f = apri_app(theme="dark", **{"first-run-done": "Y"}); qui.davanti(f); t0 = time.time()
    va = aspetta(lambda: qui.trova(f, "Pronto"), 90); s = round(time.time() - t0); t = qui.testo(f)
    esito("in linea: si registra e dice «Pronto»", va and "Non sei in linea" not in t, f"dopo {s} secondi")
    esito("in linea: ha un ID suo", re.search(r"Copia il tuo ID, [\d\s\xa0]{9,}", t))
    esito("in linea: letto il sito vero, non propone una versione nuova", "È uscita la versione" not in t)
    time.sleep(20); esito("in linea: venti secondi dopo lo è ancora", qui.trova(f, "Pronto") and not qui.trova(f, "Non sei in linea"))
