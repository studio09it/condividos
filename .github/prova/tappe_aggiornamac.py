"""Solo Mac: con la versione del sito installata e il suo servizio acceso, quella nuova si apre dal .dmg e la aggiorna col suo pulsante.
macOS chiederebbe la password a chi sta davanti: qui la macchina è usa e getta, e il permesso di amministratore si dà prima."""
from base import *
import hashlib
from tappe_mac import AGENTE, DEMONE, comando, dal_disco, finito, ora, servizio

APP = pathlib.Path("/Applications/CondividOS.app")
PARTI = "Contents/Frameworks/App.framework/Versions/A/App", "Contents/Frameworks/liblibrustdesk.dylib", "Contents/MacOS/CondividOS", "Contents/MacOS/service"


def impronte(app): return [hashlib.md5((app / p).read_bytes()).hexdigest() for p in PARTI]
def di_chi(f): return comando("ps", "-o", "comm=", "-p", str(f["pid"]))
def in_funzione(): return dict(reversed(r.split(" ", 1)) for r in comando("sudo", "pgrep", "-lf", f"^{APP}/Contents/MacOS/(service|CondividOS --server)").split("\n") if r)
def principale(): return next((f for f in qui.finestre() if f["titolo"] == "CondividOS" and f["w"] >= 440 and di_chi(f).startswith(str(APP))), None)
def due(): return len(in_funzione()) == 2 and porta(21118)


def vecchia():
    """La versione del sito al posto di quella nuova, col servizio come lo mette lei."""
    servizio(False); chiudi_app(); a = "aarch64" if os.uname().machine == "arm64" else "x86_64"; d = pathlib.Path("vecchia").resolve()
    if not d.exists(): subprocess.run(["gh", "release", "download", "nightly", "-R", os.environ["GITHUB_REPOSITORY"], "-p", f"rustdesk-1.6.1-{a}.dmg", "-D", str(d)], check=True, timeout=300)
    comando("hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", str(d / "disco"), str(next(d.glob("*.dmg"))), secondi=90)
    comando("sudo", "rm", "-rf", str(APP)); comando("sudo", "ditto", str(d / "disco/CondividOS.app"), str(APP), secondi=90); comando("hdiutil", "detach", "-quiet", str(d / "disco"))
    servizio(True); return aspetta(due, 60)


def doppio_clic(app, foto):
    """Sull'icona nella finestra del .dmg, come fa una persona: «open -n» ne aprirebbe un'altra anche se macOS portasse davanti quella già aperta."""
    Q, prima = mani.Q, qui.finestre(); comando("open", str(app.parent)); time.sleep(3)
    d = next((w["kCGWindowBounds"] for w in Q.CGWindowListCopyWindowInfo(Q.kCGWindowListOptionOnScreenOnly, 0) if w.get("kCGWindowOwnerName") == "Finder" and w.get("kCGWindowName") == "CondividOS"), None)
    if not d: return qui.foto(foto + "-niente-disco")
    x, y = d["X"] + 200, d["Y"] + 222; qui.muovi(x, y); qui.foto(foto)
    for n in (1, 2): mani._mouse(Q.kCGEventLeftMouseDown, x, y, 0, n); mani._mouse(Q.kCGEventLeftMouseUp, x, y, 0, n)
    f = qui.nuova(prima, 40); time.sleep(2); return f and ora(f)


def prova():
    if not MAC: return di("   solo sul Mac")
    disco = next(pathlib.Path.cwd().glob("rustdesk-*.dmg")); comando("open", str(disco)); app = aspetta(dal_disco, 40); nuove = impronte(app)
    esito("aggiornamac: c'è la versione del sito, col servizio acceso", vecchia() and impronte(APP) != nuove, in_funzione())
    comando("sudo", "security", "authorizationdb", "write", "system.privilege.admin", "allow"); id, prima = comando(EXE, "--get-id"), in_funzione()
    for come in ("chiusa", "aperta"):
        if come == "aperta": vecchia(); prima = in_funzione(); comando("open", "-a", str(APP)); esito("aggiornamac: la vecchia è aperta", aspetta(principale, 40)); time.sleep(5); qui.foto("aggiornamac-0-vecchia")
        f = doppio_clic(app, f"aggiornamac-{come}-0-disco"); qui.ritrai(f"aggiornamac-{come}-1-dal-disco", f)
        if not esito(f"aggiornamac: {come}, dal disco propone di aggiornare", f and qui.premi(f, "Aggiorna", 20)): return
        inizio = time.time(); time.sleep(.5); qui.foto(f"aggiornamac-{come}-1b-in-corso"); va = aspetta(lambda: impronte(APP) == nuove, 120); qui.foto(f"aggiornamac-{come}-2-dopo")
        esito(f"aggiornamac: {come}, quella installata diventa la nuova", va, f"{time.time() - inizio:.0f} secondi")
        p = aspetta(principale, 90); time.sleep(6); qui.ritrai(f"aggiornamac-{come}-3-riaperta", p)
        esito(f"aggiornamac: {come}, si riapre da sola e quella del disco si chiude", p and finito(f), p and di_chi(p))
        esito(f"aggiornamac: {come}, servizio e agente ripartono dalla nuova", aspetta(due, 60) and not set(in_funzione().values()) & set(prima.values()), (prima, in_funzione()))
        esito(f"aggiornamac: {come}, la firma è a posto e non resta niente di vecchio", subprocess.run(["codesign", "--verify", "--deep", "--strict", str(APP)]).returncode == 0 and not list(pathlib.Path("/Applications").glob("CondividOS.app.*")))
        esito(f"aggiornamac: {come}, l'ID è lo stesso", id and comando(EXE, "--get-id") == id, id)
        c = [w["titolo"] for w in qui.finestre() if w["w"] > 300]; esito(f"aggiornamac: {come}, resta una finestra sola", c.count("CondividOS") == 1, c)
    s = collega("--connect")
    if s:  # una finestra nuova dice i suoi nomi solo quando questo cambia
        a = mani.AS.AXUIElementCreateApplication(s["pid"])
        for va in (False, True): mani.AS.AXUIElementSetAttributeValue(a, "AXEnhancedUserInterface", va); time.sleep(1.5)
    esito("aggiornamac: dopo l'aggiornamento ci si collega con la password di prima", s and aspetta(lambda: "Scollega" in qui.testo(s) or "Mostra i comandi" in qui.testo(s), 30)); qui.ritrai("aggiornamac-4-collegamento", s)
