"""Solo Mac: la prova del terminale com'è, con la 1.6.1 e con la 1.6.0 una dopo l'altra sulla stessa macchina, che si prende com'è: sana o malata.
Il 30/12/2026 il primo clic su «Tieni aperto» si è perso lì in due giri su tre con la 1.6.1, e mai nelle ripetizioni di tappe_tieni e tappe_ruba."""
from base import *
import tappe_terminale as T
from tappe_confronto import APP, NUOVA, metti, sana
from tappe_mac import comando


def prova():
    if not MAC: return di("   solo sul Mac")
    comando("ditto", str(APP), str(NUOVA), secondi=90); d = pathlib.Path("vecchia").resolve(); a = "aarch64" if os.uname().machine == "arm64" else "x86_64"
    subprocess.run(["gh", "release", "download", "nightly", "-R", os.environ["GITHUB_REPOSITORY"], "-p", f"rustdesk-1.6.0-{a}.dmg", "-D", str(d)], check=True, timeout=300)
    comando("hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", str(d / "disco"), str(next(d.glob("*.dmg"))), secondi=90)
    T.LAVORO.mkdir(exist_ok=True); T.LAVORO.chmod(0o777); (T.LAVORO / "ciao.txt").write_bytes(T.PAGINA)
    for giro, (quale, app) in enumerate((("1.6.1", NUOVA), ("1.6.0", d / "disco/CondividOS.app")) * 3):
        metti(app); di("=====", giro + 1, quale, comando("defaults", "read", str(APP / "Contents/Info"), "CFBundleShortVersionString"), "| la macchina è sana:", sana(.01)); apri_app()
        for parte in (T.comandi, T.piu_schede, T.resta_aperto):
            try: parte()
            except Exception: traceback.print_exc(file=sys.stdout)
            if not T.principale() or any(map(collegamento, qui.finestre())): apri_app()
