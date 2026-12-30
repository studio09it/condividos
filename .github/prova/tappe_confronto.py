"""Solo Mac: sulla stessa macchina vanno a schermo intero TextEdit, l'app nuova e quella del sito. Se non ci riesce nemmeno TextEdit, è la macchina.
Il 30/12/2026, su due Mac Intel di GitHub, le finestre diventavano grandi quanto lo schermo ma macOS restava sulla scrivania di prima."""
from base import *
import mani
from tappe_intero import giri, verde
from tappe_mac import comando

APP, NUOVA = pathlib.Path("/Applications/CondividOS.app"), pathlib.Path("nuova/CondividOS.app").resolve()


def in_vista(nome):
    """La finestra più grande di quel programma fra quelle che si vedono."""
    f = [w["kCGWindowBounds"] for w in mani.Q.CGWindowListCopyWindowInfo(mani.Q.kCGWindowListOptionOnScreenOnly, mani.Q.kCGNullWindowID) if w.get("kCGWindowOwnerName") == nome and not w.get("kCGWindowLayer")]
    return max(((int(b["Width"]), int(b["Height"])) for b in f), default=None)


def a_icona(chi, nome, f):
    """Ridotta nel Dock e rimessa due volte, coi secondi che ci mette: su queste macchine il Dock può essere lento."""
    r = []
    for va in (True, False) * 2:
        t = time.time(); mani.AS.AXUIElementSetAttributeValue(f, "AXMinimized", va)
        r.append(round(time.time() - t, 1) if aspetta(lambda: bool(in_vista(nome)) != va, 40, .1) else None); time.sleep(1)
    esito(f"confronto: {chi} si riduce a icona e torna", f is not None and None not in r, r)


def textedit(volte):
    p = pathlib.Path("/tmp/prova-intero.txt"); p.write_text("prova"); comando("open", "-e", str(p)); aspetta(lambda: in_vista("TextEdit"), 30); time.sleep(3)
    f = (mani._ax(mani.AS.AXUIElementCreateApplication(int(comando("pgrep", "-x", "TextEdit"))), "AXWindows", []) or [None])[0]; a_icona("TextEdit", "TextEdit", f); prima, r = in_vista("TextEdit"), []
    for va in (True, False) * volte:
        t = time.time(); mani.AS.AXUIElementSetAttributeValue(f, "AXFullScreen", va)
        r.append(round(time.time() - t, 1) if aspetta(lambda: in_vista("TextEdit") and bool(mani._ax(f, "AXFullScreen")) == va, 40, .1) else None); time.sleep(2)
    esito("confronto: TextEdit va e torna sempre", f is not None and None not in r, (prima, r, in_vista("TextEdit"))); qui.foto(f"confronto-textedit-{len(esiti)}"); comando("killall", "TextEdit"); time.sleep(2)


def guarisci(n):
    """Il Dock malato aspetta il servizio delle icone, che non risponde nemmeno al primo messaggio (dock-fermo.txt del giro 52857527737): si guarda dov'è fermo e si fa ripartire. Solo qui, la macchina è usa e getta."""
    di("  ", " | ".join(r for r in comando("ps", "-axo", "pid,user,etime,time,comm").splitlines() if "iconservices" in r))
    for p in ("iconservicesagent", "iconservicesd"): subprocess.run(["sudo", "sample", p, "1", "-file", str(FOTO / f"{p}-{n}.txt")], capture_output=True, timeout=60)
    for p in ("iconservicesagent", "iconservicesd"): comando("sudo", "killall", "-9", p)
    comando("killall", "-9", "Dock"); time.sleep(8)


def sana(minuti=8):
    """Vero quando TextEdit va nel Dock e a schermo intero, e ritorna. Certi Mac di GitHub all'inizio non ci riescono (uno è guarito dopo 20 minuti, uno mai): finchè sono così si perdono anche clic e finestre dell'app,
    con la 1.5.8, la 1.6.0 e la 1.6.1 allo stesso modo, e le prove fatte lì non dicono niente (30/12/2026)."""
    inizio, n = time.time(), 0
    while time.time() - inizio < minuti * 60:
        p = pathlib.Path("/tmp/sana.txt"); p.write_text("prova"); comando("open", "-e", str(p)); aspetta(lambda: in_vista("TextEdit"), 30); time.sleep(2); r = []
        f = (mani._ax(mani.AS.AXUIElementCreateApplication(int(comando("pgrep", "-x", "TextEdit") or 0)), "AXWindows", []) or [None])[0]
        for come, va in (("AXMinimized", True), ("AXMinimized", False), ("AXFullScreen", True), ("AXFullScreen", False)) if f is not None else ():
            t = time.time(); mani.AS.AXUIElementSetAttributeValue(f, come, va)
            fatto = (lambda: bool(in_vista("TextEdit")) != va) if come == "AXMinimized" else (lambda: in_vista("TextEdit") and bool(mani._ax(f, come)) == va)
            r.append(round(time.time() - t, 1) if aspetta(fatto, 8, .1) else None); time.sleep(1.5)
            if r[-1] is None: break
        comando("killall", "TextEdit"); n += 1; di("   TextEdit nel Dock, fuori, a schermo intero, indietro:", r, "dopo", round(time.time() - inizio), "secondi")
        if len(r) == 4 and None not in r: return True
        if n == 1: subprocess.run(["sample", "Dock", "2", "-file", str(FOTO / "dock-fermo.txt")], capture_output=True, timeout=60)
        if minuti >= 1 and n < 6: guarisci(n)
        time.sleep(20)
    return False


def metti(app): chiudi_app(); comando("sudo", "rm", "-rf", str(APP)); comando("sudo", "ditto", str(app), str(APP), secondi=90)


def principale(quale):
    f = apri_app(theme="dark", **{"first-run-done": "Y"}); qui.davanti(f); a_icona(quale, "CondividOS", mani._finestra(f)); r = giri(3, quale, f, lambda: verde(f))
    esito(f"confronto: {quale}, la principale va e torna sempre", None not in sum(r, []), r)


def prova():
    if not MAC: return di("   solo sul Mac")
    comando("ditto", str(APP), str(NUOVA), secondi=90); d = pathlib.Path("vecchia").resolve(); a = "aarch64" if os.uname().machine == "arm64" else "x86_64"
    subprocess.run(["gh", "release", "download", "nightly", "-R", os.environ["GITHUB_REPOSITORY"], "-p", f"rustdesk-1.5.8-{a}.dmg", "-D", str(d)], check=True, timeout=300)
    comando("hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", str(d / "disco"), str(next(d.glob("*.dmg"))), secondi=90)
    textedit(2); principale("nuova"); metti(d / "disco/CondividOS.app"); principale("vecchia"); textedit(1); metti(NUOVA); principale("di nuovo la nuova")
