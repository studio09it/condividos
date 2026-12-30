"""Solo Mac: quello che una volta è andato storto, ripetuto. Il 30/12/2026, su due Mac Intel di GitHub, la finestra non era andata nel Dock e un clic sulla × di un tunnel non era arrivato.
Nel Dock ci vanno, sulla stessa macchina, TextEdit, l'app nuova e la 1.5.8: se non ci riesce nemmeno TextEdit, è la macchina."""
from base import *
import mani
import tappe_terminale as t
from tappe_confronto import NUOVA, APP, in_vista, metti
from tappe_mac import comando, ora, posto, vicino

RIGA, TOGLI = "porta {} dell'altro computer", "Togli questo tunnel"


def dock(quale, e, si_vede, volte):
    """Ridotta col pulsante giallo e riportata: i secondi di ogni passaggio, None se non succede."""
    r = []
    for va in (True, False) * volte:
        i = time.time()
        if va: mani.AS.AXUIElementPerformAction(mani._ax(e, "AXMinimizeButton"), "AXPress")
        else: mani.AS.AXUIElementSetAttributeValue(e, "AXMinimized", False)
        bene = aspetta(lambda: bool(si_vede()) != va, 20, .1); r.append(round(time.time() - i, 1) if bene else None); time.sleep(1)
        if not bene: di("   per macOS è ridotta:", mani._ax(e, "AXMinimized")); qui.foto(f"ripeti-dock-{len(esiti)}-{len(r)}")
    esito(f"ripeti: {quale}, va nel Dock e torna sempre", None not in r, r)


def textedit(volte):
    p = pathlib.Path("/tmp/prova-dock.txt"); p.write_text("prova"); comando("open", "-e", str(p)); aspetta(lambda: in_vista("TextEdit"), 30); time.sleep(3)
    dock("TextEdit", mani._ax(mani.AS.AXUIElementCreateApplication(int(comando("pgrep", "-x", "TextEdit"))), "AXWindows")[0], lambda: in_vista("TextEdit"), volte); comando("killall", "TextEdit"); time.sleep(2)


def nostra(quale, volte):
    f = apri_app(theme="dark", **{"first-run-done": "Y"}); qui.davanti(f); prima = posto(ora(f)); dock(quale, mani._finestra(f), lambda: ora(f), volte)
    esito(f"ripeti: {quale}, dal Dock torna dov'era", vicino(ora(f), prima), (prima, posto(ora(f))))


def in_quel_punto(x, y):
    """Le finestre in quel punto, da quella davanti: il clic va alla prima."""
    r = []
    for w in mani.Q.CGWindowListCopyWindowInfo(mani.Q.kCGWindowListOptionOnScreenOnly, 0) or []:
        b = w["kCGWindowBounds"]
        if b["X"] <= x < b["X"] + b["Width"] and b["Y"] <= y < b["Y"] + b["Height"]: r.append((w.get("kCGWindowOwnerName"), w.get("kCGWindowLayer"), (w.get("kCGWindowName") or "")[-28:]))
    return r[:4]


def clic(volte):
    """Il tunnel tolto da una finestra appena riaperta, coi passi di quando il clic non è arrivato."""
    t.LAVORO.mkdir(exist_ok=True); (t.LAVORO / "ciao.txt").write_bytes(t.PAGINA); di_la, di_qui = t.libere(2); spegni = t.accendi(di_la); riga = RIGA.format(di_la); apri_app()
    f = t.apri("--port-forward"); t.aggiungi(f, di_qui, di_la); esito("ripeti: il tunnel entra nell'elenco", qui.aspetta_nome(f, riga, 8)); t.chiudi(f); persi, aperte = [], []
    for n in range(volte):
        f = t.apri("--port-forward")
        if not (t.arriva(di_qui) and qui.trova(f, TOGLI)): di("   giro", n, "saltato: il tunnel non c'è"); t.chiudi(f); continue
        qui.ritrai(f"ripeti-clic-{n}", f); porta(di_qui); p = qui.trova(f, TOGLI); x, y = p["x"] + p["w"] // 2, p["y"] + p["h"] // 2
        app = mani.AS.AXUIElementCreateApplication(f["pid"]); prima = in_quel_punto(x, y), mani._ax(app, "AXFrontmost"), (w := mani._ax(app, "AXFocusedWindow")) is not None and mani._ax(w, "AXTitle")
        qui.clic(x, y)
        if not aspetta(lambda: not qui.trova(f, riga), 5):
            persi.append(n); di("   PERSO", n, "punto", (x, y), "prima", prima, "dopo", in_quel_punto(x, y), "finestra", posto(f), posto(ora(f))); qui.foto(f"ripeti-perso-{n}")
            qui.premi(f, TOGLI); di("   il secondo clic arriva:", bool(aspetta(lambda: not qui.trova(f, riga), 5)))
        if not aspetta(lambda: not porta(di_qui), 10): aperte.append(n)
        t.aggiungi(f, di_qui, di_la); t.chiudi(f)
    esito("ripeti: il clic sulla × arriva sempre", not persi, (persi, "su", volte)); esito("ripeti: tolto il tunnel la porta si chiude sempre", not aperte, (aperte, "su", volte)); spegni()


def prova():
    if not MAC: return di("   solo sul Mac")
    clic(12); comando("ditto", str(APP), str(NUOVA), secondi=90); d = pathlib.Path("vecchia").resolve(); a = "aarch64" if os.uname().machine == "arm64" else "x86_64"
    subprocess.run(["gh", "release", "download", "nightly", "-R", os.environ["GITHUB_REPOSITORY"], "-p", f"rustdesk-1.5.8-{a}.dmg", "-D", str(d)], check=True, timeout=300)
    comando("hdiutil", "attach", "-quiet", "-nobrowse", "-mountpoint", str(d / "disco"), str(next(d.glob("*.dmg"))), secondi=90)
    textedit(6); nostra("nuova", 6); metti(d / "disco/CondividOS.app"); nostra("vecchia", 6); textedit(3); metti(NUOVA); nostra("di nuovo la nuova", 6)
