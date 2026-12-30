"""Usa l'app vera, installata, come una persona: finestra principale, collegamento a questa stessa macchina,
file, terminale, tunnel. Il server vero non viene mai contattato (nel file hosts punta qui).
uso: python prova.py <tappa>…   le foto e gli alberi dei nomi vanno in foto/"""
import json, os, pathlib, shutil, socket, subprocess, sys, threading, time, traceback
from mani import *
PW = "Prova-1234"
CONF = pathlib.Path(os.environ["APPDATA"], "CondividOS", "config") if WIN else pathlib.Path.home() / ".config/condividos"
EXE = r"C:\Program Files\CondividOS\CondividOS.exe" if WIN else "/usr/bin/rustdesk"
log = open(FOTO / "app.log", "ab")
esiti = []


def di(*a): print(*a, flush=True)
def esito(cosa, va, nota=""): esiti.append((cosa, bool(va), nota)); di(("  SÌ " if va else "  NO ") + cosa, nota)
def lancia(*a): return subprocess.Popen([EXE, *a], stdout=log, stderr=log)


def aspetta(f, secondi=30, passo=.5):
    fine = time.time() + secondi
    while time.time() < fine:
        try:
            r = f()
            if r: return r
        except Exception: pass
        time.sleep(passo)
    return None


def nuova(prima, secondi=40):
    """La finestra dell'app comparsa dopo [prima]."""
    noti = {f["id"] for f in prima}
    return aspetta(lambda: next((f for f in finestre() if f["id"] not in noti and f["w"] > 100), None), secondi)


def porta(p):
    s = socket.socket(); s.settimeout(1)
    try: return s.connect_ex(("127.0.0.1", p)) == 0
    finally: s.close()


def impostazioni_locali(**k):
    CONF.mkdir(parents=True, exist_ok=True)
    righe = "".join(f"{a} = '{b}'\n" for a, b in {"lang": "it", **k}.items())
    (CONF / "CondividOS_local.toml").write_text("[options]\n" + righe, encoding="utf-8")


def installa():
    if WIN:
        setup = pathlib.Path("CondividOS-setup.exe").resolve()
        subprocess.Popen([str(setup), "--silent-install"], stdout=log, stderr=log)
        esito("installazione silenziosa", aspetta(lambda: os.path.exists(EXE), 90)); time.sleep(12)
        r = subprocess.run(["sc", "query", "CondividOS"], capture_output=True, text=True).stdout
        esito("servizio attivo", "RUNNING" in r)
        for a in (["--password", PW], ["--option", "direct-server", "Y"]):
            subprocess.run([EXE, *a], timeout=40, stdout=log, stderr=log)
    else:
        subprocess.run(["sudo", "systemctl", "disable", "--now", "condividos"], capture_output=True)
        CONF.mkdir(parents=True, exist_ok=True)
        (CONF / "CondividOS.toml").write_text(f"password = '{PW}'\nsalt = 'abcdef'\n")
        (CONF / "CondividOS2.toml").write_text("[options]\ndirect-server = 'Y'\n")
        os.chmod(CONF / "CondividOS.toml", 0o600)
        lancia("--server")
    esito("accesso diretto in ascolto", aspetta(lambda: porta(21118), 60))


def principale():
    prima = finestre(); lancia(); f = nuova(prima)
    esito("si apre la finestra principale", f, f and (f["w"], f["h"]))
    time.sleep(8); foto("01-principale"); foto("01-principale-sola", f); scrivi_albero("01-principale", f)
    return f


def apri(tipo, nome):
    prima = finestre(); lancia(tipo, "127.0.0.1", "--password", PW); f = nuova(prima)
    esito(f"si apre {nome}", f, f and (f["titolo"], f["w"], f["h"]))
    time.sleep(12); foto(f"{nome}")
    for i, q in enumerate(finestre()):
        di("   finestra", i, q); foto(f"{nome}-finestra-{i}", q); scrivi_albero(f"{nome}-finestra-{i}", q)
    return f


def tutto_vecchio():
    installa(); principale()
    for t, n in (("--connect", "02-sessione"), ("--file-transfer", "03-file"), ("--terminal", "04-terminale"), ("--port-forward", "05-tunnel")): apri(t, n)


impostazioni_locali()
for tappa in sys.argv[1:]:
    di("==", tappa)
    try: globals()[tappa]()
    except Exception: traceback.print_exc(); esito(tappa, False, "interrotta"); foto(f"errore-{tappa}")
log.flush()
t = (FOTO / "app.log").read_text(errors="replace")
di("registro:", len(t), "caratteri; eccezioni:", sum(x in t for x in ("EXCEPTION", "Another exception", "Unhandled Exception")))
di("ESITO:", sum(e[1] for e in esiti), "sì,", sum(not e[1] for e in esiti), "no"); sys.exit(any(not e[1] for e in esiti))
