"""Solo Mac, per capire: in due giri del 30/12/2026 le finestre restavano a metà fra la scrivania e lo schermo intero, in altri no. Sulla stessa macchina,
gli stessi passi con più versioni dell'app; quando una si ferma registra cosa stanno facendo l'app, il Dock e chi disegna le finestre."""
from base import *
import mani
from tappe_confronto import metti as installa
from tappe_intero import verde
from tappe_mac import PRONTA, comando, due_clic, metti, ora, piena, posto, preme, scorciatoia, vicino

VERSIONI, INTERO = pathlib.Path("versioni").resolve(), ("posto", "nomi", "zoom", "impostazioni", "nomi", "clic")


def ferma(nome, f):
    qui.foto(nome); (FOTO / f"{nome}-top.txt").write_text(comando("top", "-l", "2", "-n", "14", "-o", "cpu", "-stats", "pid,command,cpu,state,time", secondi=60))
    for chi, pid in (("app", f["pid"]), *((p, next(iter(comando("pgrep", "-x", p).split()), None)) for p in ("Dock", "WindowServer", "WindowManager"))):
        if pid: comando("sudo", "sample", str(pid), "2", "-mayDie", "-file", str(FOTO / f"{nome}-{chi}.txt"), secondi=60)
    comando("sudo", "chmod", "-R", "a+r", str(FOTO))


def giro(nome, f, premi):
    prima, r = posto(ora(f)), []
    for va, fatto in ((True, lambda: piena(f)), (False, lambda: vicino(ora(f), prima, 6))):
        t = time.time(); premi(va); bene = aspetta(fatto, 12, .1); s = round(time.time() - t, 1)
        if not bene:
            di("   ferma:", nome, "verso lo schermo intero" if va else "verso la finestra", posto(ora(f)), "| per macOS è intera:", mani._ax(mani._finestra(f), "AXFullScreen"), "| davanti:", comando("lsappinfo", "info", "-only", "name", comando("lsappinfo", "front")))
            ferma(f"meta-{nome}-{'va' if va else 'torna'}", f); s = None; di("   poi arriva dopo", round(time.time() - t, 1) if aspetta(fatto, 120, .5) else "MAI", "secondi")
        r.append(s); time.sleep(2)
    return r


def uno(nome, *passi):
    f = apri_app(**PRONTA)
    if not f: return esito(f"meta: {nome} si apre", False)
    for p in passi:
        if p == "posto": metti(f, 200, 120, 900, 700)
        if p == "nomi": qui.ritrai(f"meta-{nome}", f)
        if p == "zoom": due_clic(nome, f)
        if p == "impostazioni": qui.premi(f, "Impostazioni"); qui.aspetta_nome(f, "Quando mi collego", 10); time.sleep(1); qui.premi(f, "Impostazioni"); qui.aspetta_nome(f, "Il tuo ID", 10)
    premi = (lambda va: preme(f, 2) if va else scorciatoia("ctrl+cmd+f")) if "clic" in passi else (lambda va: verde(f))
    r = giro(nome, f, premi) + giro(nome + "-bis", f, premi); esito(f"meta: {nome}, va e torna due volte", None not in r, r)


def prova():
    if not MAC: return di("   solo sul Mac")
    VERSIONI.mkdir(); a = "aarch64" if os.uname().machine == "arm64" else "x86_64"; comando("ditto", "/Applications/CondividOS.app", str(VERSIONI / "nuova.app"), secondi=90)
    for nome, scarica in (("mattina", ["gh", "run", "download", "52729302848", "-n", f"prova-mac-{a}"]), ("sito", ["gh", "release", "download", "nightly", "-p", f"rustdesk-1.5.8-{a}.dmg"])):
        d = VERSIONI / f"dmg-{nome}"; subprocess.run([*scarica, "-R", os.environ["GITHUB_REPOSITORY"], "-D" if "run" not in scarica else "--dir", str(d)], check=True, timeout=300)
        comando("hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", str(d / "disco"), str(next(d.glob("*.dmg"))), secondi=90); comando("ditto", str(d / "disco/CondividOS.app"), str(VERSIONI / f"{nome}.app"), secondi=90)
        di("  ", nome, (VERSIONI / f"{nome}.app/Contents/MacOS/CondividOS").exists())
    uno("nuova-1", *INTERO); uno("nuova-niente"); uno("nuova-2", *INTERO)
    installa(VERSIONI / "mattina.app"); uno("mattina-1", *INTERO); uno("mattina-2", *INTERO)
    installa(VERSIONI / "sito.app"); uno("sito-1", "posto", "nomi", "zoom", "clic"); uno("sito-niente")
    installa(VERSIONI / "nuova.app"); uno("nuova-posto", "posto", "clic"); uno("nuova-zoom", "posto", "zoom", "clic"); uno("nuova-impostazioni", "posto", "impostazioni", "clic"); uno("nuova-3", *INTERO)
