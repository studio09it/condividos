"""Solo Mac: dopo lo schermo intero la finestra riprende il suo posto? TextEdit, la 1.6.1 e la 1.6.0 una dopo l'altra sulla stessa macchina, tutte allo stesso modo.
Il 31/12/2026 su macOS 26 (Apple Silicon) la 1.6.1 tornava a 400,134 800x632 invece che a 200,120 900x700."""
from base import *
import mani
from tappe_confronto import APP, NUOVA, metti
from tappe_mac import comando

QUI = 200, 120, 900, 700


def sposta(e):
    A, Q = mani.AS, mani.Q
    for _ in range(2):
        for nome, v in (("AXPosition", A.AXValueCreate(A.kAXValueCGPointType, Q.CGPointMake(*QUI[:2]))), ("AXSize", A.AXValueCreate(A.kAXValueCGSizeType, Q.CGSizeMake(*QUI[2:])))): A.AXUIElementSetAttributeValue(e, nome, v)
        time.sleep(.7)


def torna(chi, e, volte=3):
    r = []
    for _ in range(volte):
        sposta(e); prima = mani._posto(e)
        for va in (True, False): mani.AS.AXUIElementSetAttributeValue(e, "AXFullScreen", va); aspetta(lambda: bool(mani._ax(e, "AXFullScreen")) == va, 20, .1); time.sleep(4)
        r.append((prima, mani._posto(e)))
    return esito(f"posto: {chi} dopo lo schermo intero torna dov'era", all(max(abs(a - b) for a, b in zip(p, d)) <= 3 for p, d in r), r)


def prova():
    if not MAC: return di("   solo sul Mac")
    comando("ditto", str(APP), str(NUOVA), secondi=90); d = pathlib.Path("vecchia").resolve(); a = "aarch64" if os.uname().machine == "arm64" else "x86_64"
    subprocess.run(["gh", "release", "download", "nightly", "-R", os.environ["GITHUB_REPOSITORY"], "-p", f"rustdesk-1.6.0-{a}.dmg", "-D", str(d), "--clobber"], check=True, timeout=300)
    comando("hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", str(d / "disco"), str(next(d.glob("*.dmg"))), secondi=90)
    p = pathlib.Path("/tmp/posto.txt"); p.write_text("prova"); comando("open", "-e", str(p)); time.sleep(5)
    e = (mani._ax(mani.AS.AXUIElementCreateApplication(int(comando("pgrep", "-x", "TextEdit") or 0)), "AXWindows", []) or [None])[0]
    if e is not None: torna("TextEdit", e)
    comando("killall", "TextEdit")
    for quale, app in (("1.6.1", NUOVA), ("1.6.0", d / "disco/CondividOS.app")) * 2:
        metti(app); f = apri_app(theme="dark", **{"first-run-done": "Y"}); qui.davanti(f); torna(quale, mani._finestra(f))
    metti(NUOVA); apri_app()  # le tappe dopo provano la versione nuova
