"""Solo Mac: il clic su «Tieni aperto» con la 1.6.1 e con la 1.6.0, una dopo l'altra sulla stessa macchina, che si prende com'è: sana o malata."""
from base import *
from tappe_confronto import APP, NUOVA, metti, sana
from tappe_mac import comando
from tappe_tieni import giro


def prova():
    if not MAC: return di("   solo sul Mac")
    comando("ditto", str(APP), str(NUOVA), secondi=90); d = pathlib.Path("vecchia").resolve(); a = "aarch64" if os.uname().machine == "arm64" else "x86_64"
    subprocess.run(["gh", "release", "download", "nightly", "-R", os.environ["GITHUB_REPOSITORY"], "-p", f"rustdesk-1.6.0-{a}.dmg", "-D", str(d)], check=True, timeout=300)
    comando("hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", str(d / "disco"), str(next(d.glob("*.dmg"))), secondi=90)
    for quale, app in (("1.6.1", NUOVA), ("1.6.0", d / "disco/CondividOS.app")) * 2:
        metti(app); di("   la macchina è sana:", sana(.01), "|", quale, "installata:", comando("defaults", "read", str(APP / "Contents/Info"), "CFBundleShortVersionString")); giro(quale)
