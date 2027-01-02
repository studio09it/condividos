"""Dopo la pubblicazione, con la 1.6.1 e il sito vero ("origine": "nightly", "vero": true): all'apertura avvisa che è uscita la versione nuova."""
from base import *
NUOVA = "1.6.2"


def prova():
    f = apri_app(theme="dark", **{"first-run-done": "Y"}); qui.davanti(f)
    va = aspetta(lambda: next((r.strip() for r in qui.testo(f).split("\n") if f"versione {NUOVA}" in r), None), 90); qui.ritrai("avvisovero-1", f)
    esito(f"la 1.6.1 dice che è uscita la {NUOVA}", va, va)
