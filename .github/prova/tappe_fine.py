"""Mac: chi riceve finisce senza cadere? Ci si collega e si chiude tante volte: ogni volta nasce e finisce un processo «--cm».
Vale anche per la 1.5.8 vecchia: non cerca nessun nome."""
from base import *


def cm(): return set(subprocess.run(["pgrep", "-f", "CondividOS --cm"], capture_output=True, text=True).stdout.split())


def prova():
    if not MAC: return di("   solo sul Mac")
    apri_app(); inizio = time.time(); i = 0
    while time.time() - inizio < 420:
        tipo = ("--terminal", "--file-transfer", "--connect")[i % 3]; prima = {f["id"] for f in qui.finestre()}
        p = lancia(tipo, IP, "--password", PW)
        f = aspetta(lambda: next((f for f in qui.finestre() if f["id"] not in prima and collegamento(f)), None), 40)
        chi = aspetta(cm, 20) or set(); time.sleep(2 + i % 4)
        if f: qui.chiudi(f)
        da = time.time(); via = aspetta(lambda: not cm() & chi, 40, .1)
        di(f"    {time.strftime('%H:%M:%S')} giro {i} {tipo}: finestra {bool(f)}, chi lancia esce con {p.poll()}, chi riceve {sorted(chi)} {'finito' if via else 'ANCORA LÌ'} dopo {time.time() - da:.1f} s")
        time.sleep(1); i += 1
    esito("fine: la principale resta viva", next((f for f in qui.finestre() if f["titolo"] == "CondividOS"), None), f"{i} giri")
