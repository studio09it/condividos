"""Solo Mac: l'icona vicino all'orologio. A turno la nuova e la 1.5.8, sulla stessa macchina: quanti clic per aprirne il menu, e se «Apri» apre la finestra.
Il 30/12/2026, su un Mac Apple Silicon di GitHub con macOS 27, il clic sull'icona non aveva aperto niente."""
from base import *
import mani
from tappe_confronto import APP, NUOVA, metti
from tappe_mac import PRONTA, apre_menu, comando, ferma, figli, finito, icona, mezzo, preme, principale, servizio


def giro(quale):
    chiudi_app(); locali(**PRONTA); servizio(True); i = ferma(); q = i and mani._posto(i); r = []
    if not esito(f"icona: {quale}, compare vicino all'orologio", q and 0 <= q[1] + 1 < 40, q): qui.foto(f"icona-{len(esiti)}"); return servizio(False)
    for volta in range(3):
        n = apre_menu(i); qui.foto(f"icona-{len(esiti)}-{volta}"); voci = [v for m in figli(i) for v in figli(m)]; di("   voci:", [(mani._ax(v, "AXTitle"), mani._posto(v)) for v in voci])
        if n and voci: qui.clic(*mezzo(mani._posto(voci[0])))
        f = n and aspetta(principale, 25); r.append((n, bool(f))); qui.foto(f"icona-{len(esiti)}-{volta}-dopo")
        if f: time.sleep(3); preme(f, 0); aspetta(lambda: finito(f), 15); time.sleep(2)
        else: qui.tasto("Escape")
    esito(f"icona: {quale}, un clic apre il menu e «Apri» apre la finestra", all(n == 1 and f for n, f in r), r); servizio(False); time.sleep(2)


def prova():
    if not MAC: return di("   solo sul Mac")
    comando("ditto", str(APP), str(NUOVA), secondi=90); d = pathlib.Path("vecchia").resolve(); a = "aarch64" if os.uname().machine == "arm64" else "x86_64"
    if not list(d.glob("*.dmg")): subprocess.run(["gh", "release", "download", "nightly", "-R", os.environ["GITHUB_REPOSITORY"], "-p", f"rustdesk-1.5.8-{a}.dmg", "-D", str(d)], check=True, timeout=300)
    comando("hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", str(d / "disco"), str(next(d.glob("*.dmg"))), secondi=90)
    giro("nuova"); metti(d / "disco/CondividOS.app"); giro("vecchia"); metti(NUOVA); giro("di nuovo la nuova"); comando("hdiutil", "detach", "-quiet", str(d / "disco"))
