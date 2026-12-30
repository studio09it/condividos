"""Le mani di mani.py sull'altro computer (l'altro utente, con un altro schermo): una richiesta JSON per riga, una risposta per riga."""
import json, sys
import mani
uscita, sys.stdout = sys.stdout, sys.stderr
for riga in sys.stdin:
    nome, a, k = json.loads(riga)
    try: r = {"ok": getattr(mani, nome)(*a, **k)}
    except Exception as e: r = {"errore": repr(e)}
    print(json.dumps(r, default=str), file=uscita, flush=True)
