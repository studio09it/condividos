"""Quello che serve a tutte le tappe. `qui` è il computer di chi si collega, `la` quello a cui ci si collega:
su Linux sono due utenti con due schermi (`:99` e `:98`), su Windows e Mac è la stessa macchina e `la is qui`.

Visto davvero sulle macchine di GitHub (30/12/2026, con la 1.5.8 vecchia):
- Linux: i nomi arrivano, ma il VALORE dei campi di testo no (p["valore"] è vuoto) e i fumetti (Tooltip) nemmeno: valgono solo testo visibile ed etichette (Semantics label). Il contenuto di un campo si controlla dall'effetto, non leggendolo.
- Windows: nomi, fumetti e valori ci sono tutti; i nomi uniti stanno su più righe, oppure separati da ". " se vengono da etichetta e fumetto insieme.
- Tutte le finestre dell'app hanno barra propria: la finestra di sistema non ha titolo né pulsanti da premere, i comandi riduci/ingrandisci/chiudi sono pezzi dell'interfaccia (sul Mac no: sono quelli di sistema).
- La finestra di chi riceve, quando ci si collega con la password giusta, può comparire già ridotta a icona: allora finestre() di `la` non la dà.
- Le finestre nuove si aprono tutte quasi sopra le altre: prima di cliccare in una che non è l'ultima aperta serve davanti(fin).

Visto davvero con l'ASPETTO NUOVO (Linux, 30/12/2026):
- Titoli: la principale "CondividOS"; una sessione "<nome del computer> - CondividOS" (l'IP al posto del nome solo la prima volta che ci si collega); file, tunnel e terminale
  "<nome> - Scambia file - CondividOS", "<nome> - Tunnel - CondividOS", "<nome> - Terminale - CondividOS"; chi riceve "<ID di chi si collega, a gruppi con spazi \\xa0> - CondividOS".
  L'IP nel titolo quindi NON c'è: per riconoscere la finestra di un collegamento c'è collegamento(f).
- La principale si apre 1000x680, chi riceve 380x640 in alto a destra; "Mostra i comandi" è la barra della sessione quando si è ritirata da sola.
- L'ID si legge nel nome del pulsante "Copia il tuo ID, 90 828 492"; la password in "Copia la password, 8 e t 5 i z" (una lettera alla volta)."""
import json, os, pathlib, re, select, shutil, socket, subprocess, sys, threading, time, traceback
import mani
from mani import WIN, MAC, FOTO
LINUX = not WIN and not MAC
DUE = LINUX  # due schermi diversi: solo qui il mouse e la tastiera mandati di là non tornano addosso alla prova
PW = "Prova-1234"
IP = "127.0.0.1"
CASA = pathlib.Path.home()
CONF = pathlib.Path(os.environ["APPDATA"], "CondividOS", "config") if WIN else CASA / ("Library/Preferences/it.condividos.CondividOS" if MAC else ".config/condividos")
EXE = r"C:\Program Files\CondividOS\CondividOS.exe" if WIN else "/Applications/CondividOS.app/Contents/MacOS/CondividOS" if MAC else "/usr/bin/rustdesk"
log = open(FOTO / "app.log", "ab")
esiti = []


def di(*a): print(*a, flush=True)
def esito(cosa, va, nota=""):
    """Un controllo: si segna e si va avanti, non ferma mai la prova. Rende [va] vero o falso."""
    esiti.append((cosa, bool(va), nota)); di(("  SÌ " if va else "  NO ") + cosa, nota); return bool(va)
STALLO = {"LD_PRELOAD": "/tmp/niente_stallo.so"} if LINUX else {"DYLD_INSERT_LIBRARIES": "/tmp/innesto.dylib"} if os.path.exists("/tmp/innesto.dylib") else {}  # la seconda: innesto/innesta.sh
def lancia(*a, **amb): return subprocess.Popen([EXE, *a], stdout=log, stderr=log, env={**os.environ, **STALLO, **amb})


def aspetta(f, secondi=30, passo=.5):
    """Il primo valore vero di [f], o None se non arriva in tempo."""
    fine = time.time() + secondi
    while True:
        try:
            r = f()
            if r: return r
        except Exception: pass
        if time.time() >= fine: return None
        time.sleep(passo)


def porta(p, h=IP):
    s = socket.socket(); s.settimeout(1)
    try: return s.connect_ex((h, p)) == 0
    finally: s.close()


class Computer:
    """Le funzioni di mani.py (finestre, albero, clic, muovi, rotella, scrivi, tasto, misura, davanti, chiudi, foto) più quelle qui sotto."""
    def __init__(self, servo=None): self.servo = servo
    def __getattr__(self, nome):
        f = getattr(mani, nome)
        if not self.servo: return f
        def chiedi(*a, **k):
            self.servo.stdin.write(json.dumps([nome, a, k]) + "\n"); self.servo.stdin.flush()
            if not select.select([self.servo.stdout], [], [], 120)[0]: raise RuntimeError("l'altro computer non risponde da due minuti")
            r = json.loads(self.servo.stdout.readline())
            if "errore" in r: raise RuntimeError(r["errore"])
            return r["ok"]
        return chiedi

    def finestra(self, parte="", secondi=0):
        """La finestra dell'app col titolo che contiene [parte] (la più recente non è garantita), aspettandola se serve."""
        f = lambda: next((x for x in self.finestre() if parte in x["titolo"] and x["w"] > 100 and x["x"] > -30000), None)
        return f() or (aspetta(f, secondi) if secondi else None)

    def nuova(self, prima, secondi=40):
        """La finestra comparsa dopo l'elenco [prima] = computer.finestre()."""
        noti = {f["id"] for f in prima}
        return aspetta(lambda: next((f for f in self.finestre() if f["id"] not in noti and f["w"] > 100 and f["x"] > -30000), None), secondi)

    def pezzi(self, fin):
        return [dict(zip(("liv", "ruolo", "nome", "valore", "stato", "x", "y", "w", "h"), r)) for r in self.albero(fin)] if fin else []

    def testo(self, fin): return "\n".join(filter(None, (t for p in self.pezzi(fin) for t in (p["nome"], p["valore"]))))

    def trova(self, fin, nome, n=0, parte=False, ruolo=None):
        """L'n-esimo pezzo che si chiama [nome] (una riga intera del suo nome o valore; con parte=True basta che lo contenga). Fra due uno dentro l'altro vince il più piccolo."""
        def va(p):
            t = p["nome"] + "\n" + str(p["valore"])
            return (nome in t if parte else nome in t.split("\n")) and p["w"] > 0 and p["h"] > 0 and (ruolo is None or p["ruolo"] == ruolo)
        q = [p for p in self.pezzi(fin) if va(p)]
        dentro = lambda a, b: a is not b and b["x"] <= a["x"] and b["y"] <= a["y"] and a["x"] + a["w"] <= b["x"] + b["w"] and a["y"] + a["h"] <= b["y"] + b["h"] and (a["w"], a["h"]) != (b["w"], b["h"])
        q = [p for p in q if not any(dentro(o, p) for o in q)]
        return q[n] if -len(q) <= n < len(q) else None

    def aspetta_nome(self, fin, nome, secondi=15, **k): return aspetta(lambda: self.trova(fin, nome, **k), secondi)

    def premi(self, fin, nome, secondi=5, destro=False, dx=0, dy=0, **k):
        """Clic al centro di quel pezzo (più dx, dy). Falso, e una riga nel registro, se non c'è."""
        p = self.aspetta_nome(fin, nome, secondi, **k)
        if not p: di("   non trovo", repr(nome), "in", repr(fin and fin["titolo"])); return False
        x, y = p["x"] + p["w"] // 2 + dx, p["y"] + p["h"] // 2 + dy; self.scansa(fin, x, y); self.clic(x, y, destro); return True

    def scansa(self, fin, x, y):
        """Sul Mac chi riceve sta sopra a tutte: su uno schermo piccolo coprirebbe quello che si sta premendo."""
        for f in self.finestre() if MAC else []:
            if f["sopra"] and f["id"] != fin["id"] and f["x"] <= x < f["x"] + f["w"] and f["y"] <= y < f["y"] + f["h"]:
                s = mani.Q.CGMainDisplayID(); alto = mani.Q.CGDisplayPixelsHigh(s)
                # in basso a sinistra; su uno schermo basso (Apple Silicon di GitHub, 1600x900) lì ci sono i pulsanti della finestra dei file: quasi tutta fuori a destra
                di("   chi riceve copre quel punto: lo sposto"); self.misura(f, 10 if alto >= 1000 else mani.Q.CGDisplayPixelsWide(s) - 40, alto - 70, f["w"], f["h"])

    def ritrai(self, nome, fin=None):
        """Foto più l'elenco dei nomi in foto/<nome>.txt: da usare a ogni passo che si vuole poter guardare dopo."""
        self.foto(nome, fin)
        if fin:
            r = self.albero(fin)
            (FOTO / f"{nome}.txt").write_text("\n".join("  " * q[0] + f"{q[1]} | {q[2]!r} | {q[3]!r} | {q[4]} | {tuple(q[5:])}" for q in r), encoding="utf-8")


qui = la = Computer()


def locali(**k):
    """Le opzioni dell'interfaccia (CondividOS_local.toml) di chi si collega, ad app chiusa. Senza altro: italiano."""
    CONF.mkdir(parents=True, exist_ok=True)
    (CONF / "CondividOS_local.toml").write_text("[options]\n" + "".join(f"{a} = '{b}'\n" for a, b in {"lang": "it", **k}.items()), encoding="utf-8")


def chiudi_app():
    """Ferma l'app di chi si collega (non il servizio, non l'altro computer)."""
    if WIN: subprocess.run(["powershell", "-NoProfile", "-Command", "Get-CimInstance Win32_Process | ? { $_.Name -eq 'CondividOS.exe' -and $_.CommandLine -notmatch '--service|--server|--tray|--cm' } | % { Stop-Process -Id $_.ProcessId -Force }"], capture_output=True, timeout=60)
    elif MAC: subprocess.run(["pkill", "-x", "CondividOS"])
    else: subprocess.run(["pkill", "-u", str(os.getuid()), "-x", "rustdesk"])
    time.sleep(2)


def apri_app(**opzioni):
    """L'app da capo con queste opzioni: rende la finestra principale, ferma e disegnata."""
    chiudi_app(); locali(**opzioni); prima = qui.finestre(); lancia(); f = qui.nuova(prima, 60)
    if f: time.sleep(6)
    if MAC: aspetta(lambda: porta(21118), 60)  # lì chi riceve è l'app stessa, appena riaperta
    return f and next((x for x in qui.finestre() if x["id"] == f["id"]), f)


def collegamento(f):
    """Se [f] è la finestra di un collegamento, cioè non la principale né quella di chi riceve (che si intitola con l'ID di chi si collega)."""
    nome = f["titolo"].split(" - ")[0]
    return " - " in f["titolo"] and "Connection Manager" not in f["titolo"] and not re.fullmatch(r"[\d\s\u2066\u2069]+", nome)


def collega(tipo="--connect", *altro, password=PW, secondi=40):
    """Apre un collegamento dalla riga di comando, con l'app già aperta: --connect, --file-transfer, --terminal, --port-forward, --view-camera. Rende la sua finestra.
    Su Windows e Mac può comparire anche quella di chi riceve: collegamento(f) le distingue."""
    noti = {f["id"] for f in qui.finestre()}
    lancia(tipo, IP, *(["--password", password] if password else []), *altro)
    f = aspetta(lambda: next((f for f in qui.finestre() if f["id"] not in noti and collegamento(f)), None), secondi)
    if f: time.sleep(5)
    return f
