"""Solo Mac: quanto dopo un collegamento la finestra di chi riceve, che è di un altro processo, si riprende il primo piano, e che fine fa un clic dato subito dopo.
Per ripresentarsi si riduce a icona e torna (showCmWindow in main.dart, è di RustDesk): col Dock bloccato quel «riduci» resta fermo 20 secondi, e il primo piano lo prende allora.
Il clic sulla finestra che era davanti serve solo ad attivarla. Il 30/12/2026 un clic su «Tieni aperto» è caduto due volte proprio lì, con la 1.6.1."""
from base import *
import mani
from tappe_confronto import APP, NUOVA, metti, sana
from tappe_mac import comando
from tappe_ricevo import acceso
from tappe_terminale import LAVORO, TIENI, apri, schede, sparita


def primo_piano():
    e = mani._ax(mani.AS.AXUIElementCreateSystemWide(), "AXFocusedApplication")
    return e is not None and mani.AS.AXUIElementGetPid(e, None)[1]


class Guarda(threading.Thread):
    """Segna ogni cambio del programma in primo piano, coi secondi dal collegamento."""
    def __init__(self): super().__init__(daemon=True); self.inizio, self.cambi, self.va = time.time(), [], True; self.start()
    def run(self):
        while self.va:
            p = primo_piano()
            if p and (not self.cambi or self.cambi[-1][1] != p): self.cambi.append((round(time.time() - self.inizio, 1), p))
            time.sleep(.05)


def giro(quale):
    LAVORO.mkdir(exist_ok=True); LAVORO.chmod(0o777); apri_app()
    for i in range(4):
        g = Guarda(); f = apri("--terminal"); mia = f["pid"]; dopo = time.time() - g.inizio
        ruba = aspetta(lambda: g.cambi[-1][1] != mia, 32 - dopo, .05); quando = round(time.time() - g.inizio, 1); era = acceso(qui.trova(f, TIENI)); esiti_clic = []
        for _ in (1, 2): qui.premi(f, TIENI); time.sleep(1); ora = acceso(qui.trova(f, TIENI)); esiti_clic.append(ora != era); era = ora
        g.va = False; di(f"   {quale}, collegamento {i + 1}: primo piano a", [(t, "app" if p == mia else "chi riceve" if "--cm" in comando("ps", "-o", "args=", "-p", str(p)) else p) for t, p in g.cambi], "| clic dati a", quando, "secondi, preso il primo piano:" , bool(ruba), "| arrivati:", esiti_clic)
        if acceso(qui.trova(f, TIENI)): qui.premi(f, TIENI)
        for s in schede(f) or [None]: qui.premi(f, "Scollega, " + s) if s else qui.chiudi(f)
        sparita(f)


def prova():
    if not MAC: return di("   solo sul Mac")
    comando("ditto", str(APP), str(NUOVA), secondi=90); d = pathlib.Path("vecchia").resolve(); a = "aarch64" if os.uname().machine == "arm64" else "x86_64"
    subprocess.run(["gh", "release", "download", "nightly", "-R", os.environ["GITHUB_REPOSITORY"], "-p", f"rustdesk-1.6.0-{a}.dmg", "-D", str(d)], check=True, timeout=300)
    comando("hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", str(d / "disco"), str(next(d.glob("*.dmg"))), secondi=90)
    for quale, app in (("1.6.1", NUOVA), ("1.6.0", d / "disco/CondividOS.app")) * 2: metti(app); di("   la macchina è sana:", sana(.01)); giro(quale)
