"""Solo Windows: il file scaricato dal sito, usato come farebbe una persona. Prima si disinstalla quello che ha messo prova.py.
CondividOS-setup.exe non installa niente: si scompatta in COPIA e apre da lì rustdesk.exe, che lo propone. Una volta installato si chiama CondividOS.exe."""
from base import *
import base, ctypes

SETUP = pathlib.Path("CondividOS-setup.exe").resolve()
SOLITA = pathlib.Path(EXE).parent
SCELTA = pathlib.Path(r"C:\Programmi di prova\CondividOS")  # nella finestra di Windows si sceglie quella sopra: l'ultima la aggiunge l'app
COPIA = pathlib.Path(os.environ.get("LOCALAPPDATA", ""), "condividos")
MENU, ICONA, STAMPANTE = "Aggiungi al menu Start", "Metti l'icona sul desktop", "Installa la stampante CondividOS"


def ora(f): return next((x for x in qui.finestre() if x["id"] == f["id"]), None)
def chiedi(*a): return subprocess.run([str(x) for x in a], capture_output=True, text=True, errors="replace", timeout=60).stdout.strip()
def ps(c): return chiedi("powershell", "-NoProfile", "-Command", c)
def percorso(f): return pathlib.Path(ps(f"(Get-Process -Id {f['pid']}).Path"))  # di quale copia del programma è la finestra
def avvia(*a): subprocess.Popen([str(x) for x in a], stdout=log, stderr=log)
def ferma_copia(): chiedi("taskkill", "/F", "/IM", "rustdesk.exe"); time.sleep(2)


def registro(voce):
    """Quello che «App installate» sa del programma, vuoto se non lo conosce."""
    import winreg
    try:
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r"Software\Microsoft\Windows\CurrentVersion\Uninstall\CondividOS") as k: return str(winreg.QueryValueEx(k, voce)[0])
    except FileNotFoundError: return ""


def collegamenti():
    """{quale: dove sta}, solo quelli che ci sono."""
    menu = pathlib.Path(os.environ["PROGRAMDATA"], r"Microsoft\Windows\Start Menu\Programs")
    tutti = {"desktop": pathlib.Path(os.environ["PUBLIC"], r"Desktop\CondividOS.lnk"), "menu Start": menu / r"CondividOS\CondividOS.lnk",
             "disinstalla": menu / r"CondividOS\Uninstall CondividOS.lnk", "avvio": menu / r"Startup\CondividOS Tray.lnk"}
    return {k: p for k, p in tutti.items() if p.exists()}


def tracce(cartella):
    """Quello che del programma c'è nel computer."""
    return [*collegamenti(), *(["servizio"] if "SERVICE_NAME" in chiedi("sc", "query", "CondividOS") else []),
            *(["registro"] if registro("DisplayName") else []), *([str(cartella)] if cartella.exists() else [])]


def disinstalla(foto=""):
    """Come la voce in «App installate»; rende quello che resta. Il comando chiude anche se stesso: si aspetta che spariscano le cose, non lui."""
    dove, comando = pathlib.Path(registro("InstallLocation") or SOLITA), registro("UninstallString")
    if comando:
        subprocess.Popen(comando, stdout=log, stderr=log)
        if foto: time.sleep(3); qui.foto(foto)
        aspetta(lambda: not tracce(dove), 90, 2)
    return tracce(dove)


def davanti(f):
    """qui.davanti() preme Alt, che a una finestra già davanti toglie la tastiera."""
    if mani.u.GetForegroundWindow() != f["id"]: qui.davanti(f)


def principale(secondi=60):
    """La finestra principale, già disegnata; None se non arriva."""
    f = aspetta(lambda: next((f for f in qui.finestre() if f["titolo"] == "CondividOS" and f["w"] > 300), None), secondi)
    if f: qui.aspetta_nome(f, "Impostazioni", 20); davanti(f); time.sleep(1)
    return f


def installatore(secondi=60):
    """La finestra di installazione, già disegnata; None se non arriva. Si intitola «Installazione - CondividOS»; fino al 30/12/2026 «CondividOS - Install»."""
    f = qui.finestra("Install", secondi)
    if f: aspetta(lambda: qui.trova(f, "Installa CondividOS") or qui.trova(f, "Aggiorna CondividOS"), 30); davanti(f)
    return f


def riparti(): ferma_copia(); avvia(SETUP, "--install"); return installatore()  # la finestra di installazione da capo


def dialogo():
    """La finestra di sistema che sta davanti a tutte (un avviso, la scelta di una cartella), o 0."""
    h, c = mani.u.GetForegroundWindow(), ctypes.create_unicode_buffer(99); mani.u.GetClassNameW(h, c, 99)
    return h if c.value == "#32770" else 0


def cartella(f):
    """Quella scritta nelle opzioni."""
    m = re.search(r"^[A-Z]:\\.+$", qui.testo(f), re.M); return m and pathlib.Path(m[0])


def accesa(f, nome):
    """Com'è l'interruttore con quel nome, None se non c'è. 44 è il ruolo dell'interruttore, 0x18 «premuto» o «spuntato»."""
    p = qui.trova(f, nome, ruolo=44); return p and bool(p["stato"] & 0x18)


def fuori(f, *nomi):
    """Quali di questi non ci sono o escono di lato dalla finestra."""
    g, q = ora(f), {n: qui.trova(f, n) for n in nomi}
    return [n for n, p in q.items() if not p or p["x"] < g["x"] or p["x"] + p["w"] > g["x"] + g["w"]]


def scegli(f, sopra):
    """Cambia cartella dalla finestra di Windows, scrivendo il percorso nel suo campo (1152). Finché quella è aperta l'app non risponde: non si leggono nomi."""
    qui.premi(f, "Cambia, Cartella"); h = aspetta(dialogo, 15)
    if not h: return
    time.sleep(2); r = mani.w.RECT(); mani.u.GetWindowRect(mani.u.GetDlgItem(h, 1152), ctypes.byref(r))
    if r.right: qui.clic((r.left + r.right) // 2, (r.top + r.bottom) // 2)
    qui.tasto("ctrl+a"); qui.scrivi(str(sopra)); qui.foto("installazione-08-scelta-cartella")
    for t in ("Return", "Return", "Escape"):  # il primo Invio può solo entrare nella cartella
        if dialogo(): qui.tasto(t); time.sleep(2)


def installa(f, foto):
    """A pulsante già premuto: vero se finisce, cioè se la finestra si chiude da sola. Un avviso di Windows vuol dire che non ci è riuscita."""
    aspetta(lambda: qui.trova(f, "Sto installando CondividOS") or qui.trova(f, "In corso"), 8); qui.foto(foto, f)  # non ritrai(): può aver già finito, e di una finestra chiusa non si leggono i nomi
    aspetta(lambda: dialogo() or not ora(f), 150, 1)
    if not dialogo(): return not ora(f)
    qui.foto(f"{foto}-avviso"); qui.tasto("Return"); time.sleep(2)


def controlla(come, dove, voluti):
    """Quello che un'installazione riuscita lascia nel computer."""
    exe = dove / "CondividOS.exe"
    if not esito(f"installazione: {come}, il programma si chiama CondividOS.exe", aspetta(exe.exists, 20) and not (dove / "rustdesk.exe").exists(), exe): return
    acceso = aspetta(lambda: "RUNNING" in chiedi("sc", "query", "CondividOS"), 40)
    esito(f"installazione: {come}, il servizio è acceso e usa quel programma", acceso and str(exe) in chiedi("sc", "qc", "CondividOS"), acceso)
    c = collegamenti(); esito(f"installazione: {come}, i collegamenti sono quelli scelti", set(c) == voluti, list(c))
    portano = ps("$s = New-Object -ComObject WScript.Shell; " + "; ".join(f"$s.CreateShortcut('{p}').TargetPath" for p in c.values())).split("\n")
    esito(f"installazione: {come}, i collegamenti portano a quel programma", {pathlib.Path(p.strip()) for p in portano} == {exe}, portano)
    v = registro("DisplayVersion"), chiedi(exe, "--version"), registro("InstallLocation")
    esito(f"installazione: {come}, il registro ha la versione e la cartella giuste", v[0] and v[0] == v[1] and pathlib.Path(v[2]) == dove, v)


def senza_installare():
    c_era = tracce(SOLITA); resta = disinstalla("installazione-01-disinstallo")
    esito("installazione: disinstallando spariscono cartella, servizio, registro e collegamenti", c_era and not resta, (c_era, resta))
    shutil.rmtree(COPIA, ignore_errors=True)  # come la prima volta che si apre il file
    avvia(SETUP); aspetta(lambda: mani.u.FindWindowW("NativeWindowsGuiWindow", None), 3, .05); time.sleep(.3); qui.foto("installazione-02-preparazione")
    p = principale(90); propone = p and qui.aspetta_nome(p, "CondividOS non è ancora installato.", 10, parte=True); qui.ritrai("installazione-03-propone", p)
    esito("installazione: il file del sito si apre e propone di installare", propone)
    f = p and qui.premi(p, "Installa") and installatore(); qui.ritrai("installazione-04-finestra", f or None)
    esito("installazione: Installa apre la finestra di installazione", f, f and (f["w"], f["h"]))
    f = f or riparti(); p = qui.premi(f, "Usa senza installare") and principale(); qui.ritrai("installazione-05-senza-installare", p or None)
    esito("installazione: si può usare senza installare", p and percorso(p) == COPIA / "rustdesk.exe", p and percorso(p))
    esito("installazione: usandolo senza installare non resta niente nel computer", not tracce(SOLITA), tracce(SOLITA))


def cartella_scelta():
    dove = SCELTA; dove.mkdir(parents=True, exist_ok=True); (dove / "da tenere.txt").write_text("prova")
    f = riparti(); qui.premi(f, "Opzioni"); time.sleep(1); qui.ritrai("installazione-06-opzioni", f)
    qui.misura(f, 30, 40, 460, 760); qui.ritrai("installazione-07-stretta", f); no = fuori(f, "Installa", "Usa senza installare", "Opzioni", "Cambia, Cartella")
    w = ora(f)["w"]; esito("installazione: stretta a 460 ha ancora tutti i comandi", w == 460 and not no, (w, no))
    qui.misura(f, 30, 40, 860, 900); c, s = cartella(f), [accesa(f, n) for n in (MENU, ICONA, STAMPANTE)]
    esito("installazione: propone la cartella dei programmi", c == SOLITA, c)
    esito("installazione: di suo mette menu Start e icona, non la stampante", s == [True, True, False], s)
    scegli(f, dove.parent)
    if not esito("installazione: la cartella si cambia dalla finestra di Windows", aspetta(lambda: cartella(f) == dove, 8), cartella(f)):
        dove = SOLITA; dove.mkdir(exist_ok=True); (dove / "da tenere.txt").write_text("prova")  # il resto si prova lo stesso, in quella proposta
        f = riparti(); qui.premi(f, "Opzioni"); qui.misura(f, 30, 40, 860, 900)
    esito("installazione: avvisa subito che la cartella non è vuota", qui.aspetta_nome(f, "Questa cartella non è vuota", 5, parte=True))
    qui.premi(f, ICONA, ruolo=44); time.sleep(.5); s = accesa(f, ICONA); qui.ritrai("installazione-09-scelte", f)
    esito("installazione: l'icona sul desktop si può togliere", s is False, s)
    qui.premi(f, "Installa"); chiede = qui.aspetta_nome(f, "Installare in questa cartella?", 10); qui.ritrai("installazione-10-domanda", f)
    qui.premi(f, "Annulla"); time.sleep(3)
    esito("installazione: in una cartella non vuota chiede, e Annulla non tocca niente", chiede and [x.name for x in dove.iterdir()] == ["da tenere.txt"], chiede)
    qui.premi(f, "Installa"); qui.premi(f, "Installa qui", 10)
    esito("installazione: nella cartella scelta, finisce e si chiude da sola", installa(f, "installazione-11-installo"))
    controlla("nella cartella scelta", dove, {"menu Start", "disinstalla", "avvio"})
    p = principale(); qui.ritrai("installazione-12-si-apre-da-solo", p)
    esito("installazione: finito, il programma si apre da solo", p and percorso(p) == dove / "CondividOS.exe", p and percorso(p))
    chiudi_app(); os.startfile(collegamenti()["menu Start"]); p = principale()
    esito("installazione: dal menu Start si apre il programma installato", p and percorso(p) == dove / "CondividOS.exe", p and percorso(p))


def stessa_versione():
    """Chi riapre il file scaricato e ha già il programma deve trovare quello: a una copia il servizio non risponde, e direbbe «Non sei in linea»."""
    dove = SCELTA / "CondividOS.exe"; avvia(SETUP); p = principale(); n = set(qui.testo(p).split("\n")) & {"Installa", "Aggiorna"}
    esito("installazione: riaprendo il file del sito si apre il programma che c'è già", p and percorso(p) == dove and not n, (p and percorso(p), n))
    va = qui.aspetta_nome(p, "Copia la password, ", parte=True); qui.ritrai("installazione-13-gia-installata", p)  # quella la dà il servizio, che c'è
    esito("installazione: riaprendo il file del sito c'è la password", va, [r for r in ("Non sei in linea", "In preparazione", "Controlla Internet") if r in qui.testo(p)])
    qui.misura(p, 200, 150, 1000, 680); avvia(SETUP); time.sleep(10); ff = [f for f in qui.finestre() if f["titolo"] == "CondividOS" and f["w"] > 300]
    esito("installazione: riaprendolo ancora la finestra resta una, quella di prima", [f["id"] for f in ff] == [p["id"]], ff)


def cartella_solita():
    resta = disinstalla(); esito("installazione: disinstallando sparisce anche la cartella scelta", not resta, resta)
    copia = SCELTA.parent / "CondividOS-install.exe"; copia.parent.mkdir(exist_ok=True); shutil.copy(SETUP, copia); avvia(copia); f = installatore(90)
    esito("installazione: un file che finisce con install.exe apre subito la finestra di installazione", f)
    f = f or riparti(); qui.premi(f, "Opzioni"); qui.misura(f, 30, 40, 860, 900); c = cartella(f)
    esito("installazione: disinstallato, torna a proporre la cartella dei programmi", c == SOLITA, c)
    ps("Set-Service Spooler -StartupType Automatic; Start-Service Spooler")  # la coda di stampa in un computer normale è accesa
    qui.premi(f, STAMPANTE, ruolo=44); time.sleep(.5); qui.ritrai("installazione-14-stampante", f); qui.premi(f, "Installa")
    esito("installazione: nella cartella dei programmi, finisce e si chiude da sola", installa(f, "installazione-15-installo"))
    controlla("nella cartella dei programmi", SOLITA, {"desktop", "menu Start", "disinstalla", "avvio"})
    stampanti = lambda: ps("(Get-Printer).Name").split("\n")
    esito("installazione: c'è la stampante", aspetta(lambda: "CondividOS Printer" in stampanti(), 40, 3), stampanti())
    principale(); chiudi_app(); qui.foto("installazione-16-desktop")


def prova():
    if not WIN: return di("   la finestra di installazione c'è solo su Windows: qui non c'è niente da provare")
    chiudi_app(); locali()
    for parte in (senza_installare, cartella_scelta, stessa_versione, cartella_solita):
        try: parte()
        except Exception:
            traceback.print_exc(file=sys.stdout); esito(f"installazione: {parte.__name__.replace('_', ' ')} arriva in fondo", False, "interrotta"); qui.foto(f"installazione-errore-{parte.__name__}")
        ferma_copia(); chiudi_app()
