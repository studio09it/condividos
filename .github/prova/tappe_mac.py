"""Quello che è solo del Mac: i tre pulsanti della finestra, lo schermo intero, la barra dei menu, come si riapre, l'icona vicino all'orologio,
il disco .dmg e i permessi. Va da sola: alla fine toglie i permessi all'app e lascia aperte le richieste di macOS."""
from base import *
import base, ctypes
from PIL import Image

NOME, PACCHETTO = "it.condividos.CondividOS", "it.condividos.app"
AGENTE, DEMONE = f"/Library/LaunchAgents/{NOME}_server.plist", f"/Library/LaunchDaemons/{NOME}_service.plist"
PRONTA = {"theme": "system", "first-run-done": "Y"}  # segue i colori del Mac, e non è la prima volta
RIGA = 26  # a questa altezza stanno i tre pulsanti, e le scritte con loro: nella barra della principale (52) e nelle schede (44)


# --- finestre

def comando(*a, secondi=30):
    try: return subprocess.run(a, capture_output=True, text=True, timeout=secondi).stdout.strip()
    except subprocess.TimeoutExpired: return ""


def ora(f): return next((x for x in qui.finestre() if x["id"] == f["id"]), None)
def posto(f): return f and tuple(f[k] for k in "xywh")
def vicino(f, q, tanto=3): return bool(f) and all(abs(a - b) <= tanto for a, b in zip(posto(f), q))
def principale(): return next((f for f in qui.finestre() if f["titolo"] == "CondividOS" and f["w"] >= 440 and f["h"] > 400), None)  # non quella di chi riceve
def aperta(): return principale() or apri_app(**PRONTA)
def dei_file(): return next((f for f in qui.finestre() if "Scambia file" in f["titolo"]), None) or apri("--file-transfer")
def finito(f): return comando("ps", "-o", "stat=", "-p", str(f["pid"]))[:1] in ("", "Z")
def schermo(): s = mani.Q.CGDisplayBounds(mani.Q.CGMainDisplayID()).size; return int(s.width), int(s.height)
def piena(f): a, (w, h) = ora(f), schermo(); return a and a["w"] >= w and a["h"] >= h - 40
def figli(e): return [] if e is None else mani._ax(e, "AXChildren", []) or []
def mezzo(q): return q[0] + q[2] / 2, q[1] + q[3] / 2
def vuoto(f): return min(ora(f)["w"] - 100, 1000)  # in questo punto della barra non c'è scritto niente: a metà arriva il nome del computer, a destra chi riceve
def nomi(f, si): mani.AS.AXUIElementSetAttributeValue(mani.AS.AXUIElementCreateApplication(f["pid"]), "AXEnhancedUserInterface", si)
def parla(f): return figli(next(iter(figli(mani._finestra(f))), None))  # se questa finestra dice i suoi nomi


def metti(f, *q):
    """La finestra in questo posto: coi nomi accesi il Mac ce la può portare un pezzo alla volta."""
    for _ in range(3):
        prima = posto(ora(f)); qui.misura(f, *q); adesso = ora(f)
        if vicino(adesso, q) or vicino(adesso, prima, 0): return


def apri(tipo):
    """Un collegamento a questo stesso Mac. Il puntatore aspetta sul bordo: sopra l'immagine remota si tirerebbe addosso sé stesso.
    I nomi si riaccendono dopo: una finestra li dice solo se li sente accendere, e farlo più volte con due aperte l'ha fatta cadere (vedi voce)."""
    nomi(aperta(), False); aspetta(lambda: porta(21118), 40); qui.muovi(5, 500); s = collega(tipo)
    if s: nomi(s, True); aspetta(lambda: parla(s), 10)
    return s


def con_open(app):
    """L'app aperta da macOS, come dal Finder: lanciata dalla prova, per macOS i permessi sono quelli della prova."""
    prima = qui.finestre(); comando("open", "-n", str(app)); f = qui.nuova(prima, 40); time.sleep(2); return f and ora(f)


# --- i tre pulsanti

def pulsanti(f):
    """Dove stanno sullo schermo chiudi, riduci e ingrandisci: li disegna macOS, l'app gli lascia il posto."""
    e = mani._finestra(f)
    if e is None: return [(0, 0, 0, 0)] * 3
    tre = mani._ax(e, "AXCloseButton"), mani._ax(e, "AXMinimizeButton"), mani._ax(e, "AXFullScreenButton", mani._ax(e, "AXZoomButton"))
    return [(0, 0, 0, 0) if b is None else mani._posto(b) for b in tre]


def preme(f, n):
    """0 chiudi, 1 riduci, 2 ingrandisci."""
    qui.davanti(f); b = pulsanti(f)[n]
    if b[2]: qui.clic(*mezzo(b))
    else: di("   non trovo il pulsante", n)


def controlla(dove, f, alta=52):
    """I tre pulsanti stanno nella barra alta [alta], in riga con le scritte, e l'app non ci scrive sotto."""
    qui.davanti(f); a, tre = ora(f), pulsanti(f); r = [(x - a["x"], y - a["y"], w, h) for x, y, w, h in tre]
    esito(f"mac: {dove}, i tre pulsanti stanno nella barra", all(w > 0 and x >= 0 and x + w <= 90 and y >= 0 and y + h <= alta for x, y, w, h in r), r)
    esito(f"mac: {dove}, i tre pulsanti sono in riga con le scritte", all(w > 0 and abs(y + h / 2 - RIGA) <= 3 for x, y, w, h in r), r)
    sopra = lambda q, b: q["x"] < b[0] + b[2] and b[0] < q["x"] + q["w"] and q["y"] < b[1] + b[3] and b[1] < q["y"] + q["h"]
    sotto = [q["nome"] or q["valore"] for q in qui.pezzi(f) if (q["nome"] or q["valore"]) and 0 < q["h"] <= alta and posto(q) not in tre and any(sopra(q, b) for b in tre)]
    esito(f"mac: {dove}, sotto i tre pulsanti non c'è niente dell'app", not sotto, sotto)


# --- quello che si fa a una finestra

def due_clic(cosa, f):
    """Sulla barra, dove è vuota: grande quanto lo schermo, e poi indietro."""
    prima = posto(ora(f))
    for come, va in (("ingrandiscono", lambda: ora(f)["w"] > schermo()[0] - 40), ("rimettono com'era", lambda: vicino(ora(f), prima))):
        qui.davanti(f); a = ora(f); x, y = a["x"] + vuoto(f), a["y"] + RIGA; qui.muovi(x, y); time.sleep(.3)
        for n in (1, 2): mani._mouse(mani.Q.kCGEventLeftMouseDown, x, y, 0, n); mani._mouse(mani.Q.kCGEventLeftMouseUp, x, y, 0, n)
        esito(f"mac: {cosa}, due clic sulla barra la {come}", aspetta(va, 5), (prima, posto(ora(f)))); time.sleep(1)


def trascina(x, y, dx, dy):
    """Dopo la prima mossa si aspetta: è l'app che, vedendola, chiede a macOS di spostare la finestra."""
    qui.muovi(x, y); time.sleep(.3); mani._mouse(mani.Q.kCGEventLeftMouseDown, x, y); time.sleep(.3)
    for i in range(1, 21): mani._mouse(mani.Q.kCGEventLeftMouseDragged, x + dx * i / 20, y + dy * i / 20); time.sleep(.5 if i == 1 else 0)
    time.sleep(.3); mani._mouse(mani.Q.kCGEventLeftMouseUp, x + dx, y + dy); time.sleep(1)


def stringi(cosa, f):
    a = ora(f)
    if a["y"] + a["h"] > schermo()[1] - 100: metti(f, a["x"], 40, a["w"], a["h"]); a = ora(f)  # se no l'angolo è sotto il Dock
    qui.davanti(f); trascina(a["x"] + a["w"] - 3, a["y"] + a["h"] - 3, -900, -700); b = ora(f)
    minima = a["x"], a["y"], 440, 554  # 520 più la barra strumenti vuota, che tiene in riga i tre pulsanti
    esito(f"mac: {cosa}, tirando l'angolo si ferma a 440 per 554", vicino(b, minima), posto(b))
    vicino(b, minima) or metti(f, *minima)  # il resto si guarda stretto comunque


def salvata(cosa):
    """La larghezza che l'app ricorda per quel tipo di finestra."""
    m = re.search(rf"^wm_{ {'principale': 'Main', 'file': 'FileTransfer'}[cosa] } = '(.*)'$", (CONF / "CondividOS_local.toml").read_text(encoding="utf-8"), re.M); return m and json.loads(m[1]).get("width")


def scorciatoia(t): qui.tasto(t); qui.tasto("Escape")  # senza un tasto semplice dopo, per il Mac ctrl e cmd restano premuti: il clic seguente sarebbe un altro


def intero(cosa, f, foto, alta=52):
    """A schermo intero col pulsante verde, e ritorno: in mezzo l'app toglie e rimette la barra strumenti che le tiene i pulsanti in riga. Rende il marchio, se c'è scritto."""
    prima = posto(ora(f)); preme(f, 2); va = aspetta(lambda: piena(f), 10); time.sleep(1.5); qui.ritrai(foto, f); t = qui.trova(f, "CondividOS")
    esito(f"mac: {cosa}, il pulsante verde porta a schermo intero", va, posto(ora(f)))
    m = salvata(cosa); esito(f"mac: {cosa}, a schermo intero la misura che ricorda resta quella di prima", m and abs(m - prima[2]) < 4, (m, prima))
    scorciatoia("ctrl+cmd+f"); va = aspetta(lambda: vicino(ora(f), prima), 8); esito(f"mac: {cosa}, ctrl cmd F riporta alla finestra di prima", va, (prima, posto(ora(f))))
    if not va: mani.AS.AXUIElementSetAttributeValue(mani._finestra(f), "AXFullScreen", False); aspetta(lambda: vicino(ora(f), prima), 8)
    time.sleep(1.5); controlla(f"{cosa} dopo lo schermo intero", f, alta); return t


# --- macOS

def scuro(si):
    """La versione scura o chiara di tutto il Mac, dalla stessa chiamata delle Impostazioni di Sistema. Rende se è cambiata."""
    fatto = lambda: (comando("defaults", "read", "-g", "AppleInterfaceStyle") == "Dark") == si
    try: ctypes.CDLL("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight").SLSSetAppearanceThemeLegacy(ctypes.c_bool(si))
    except (OSError, AttributeError) as e: di("  ", e)
    if not aspetta(fatto, 4): comando("osascript", "-e", f'tell application "System Events" to tell appearance preferences to set dark mode to {str(si).lower()}', secondi=15)
    return aspetta(fatto, 4)


def luce(f):
    """Quanto è chiara la barra, dove è vuota: da 0 a 765."""
    qui.foto("misura", f); p = FOTO / "misura.png"
    with Image.open(p) as i: k = i.width / ora(f)["w"]; punto = i.convert("RGB").getpixel((int(vuoto(f) * k), int(RIGA * k)))
    p.unlink(); return sum(punto)


def servizio(si):
    """L'avvio automatico, messo o tolto come fa l'app: ma lei chiede la password a chi sta davanti, qui si passa da sudo."""
    if si:
        comando("sudo", "/Applications/CondividOS.app/Contents/MacOS/service", "--write-plists"); comando("sudo", "launchctl", "bootstrap", "system", DEMONE); comando("launchctl", "load", "-w", AGENTE)
    else:
        comando("launchctl", "bootout", f"gui/{os.getuid()}", AGENTE); comando("sudo", "launchctl", "bootout", "system", DEMONE); comando("sudo", "rm", "-f", AGENTE, DEMONE)


def icona():
    """L'icona vicino all'orologio: è del processo che riceve i collegamenti, non della finestra."""
    n = comando("pgrep", "-f", "MacOS/CondividOS --server").split()
    return n and next(iter(figli(mani._ax(mani.AS.AXUIElementCreateApplication(int(n[0])), "AXExtrasMenuBar"))), None)


def ferma():
    """L'icona quando ha smesso di spostarsi: appena nata macOS la tiene nell'angolo dell'orologio, e un clic lì apre altro."""
    prima = None
    for _ in range(40):
        i = icona(); q = i and mani._posto(i)
        if q and q[2] > 0 and q == prima: return i
        prima = q; time.sleep(1.5)


def menu_aperto():
    """Se sullo schermo c'è un menu a tendina: la finestra di un menu sta al livello 101, di chiunque sia."""
    return [(w.get("kCGWindowOwnerName"), tuple(int(v) for v in w["kCGWindowBounds"].values())) for w in mani.Q.CGWindowListCopyWindowInfo(mani.Q.kCGWindowListOptionOnScreenOnly, 0) or [] if w.get("kCGWindowLayer") == 101]


def apre_menu(i, volte=5):
    """Clicca sull'icona finché il menu non si apre. Rende quanti clic ci sono voluti, o None."""
    for n in range(1, volte + 1):
        qui.clic(*mezzo(mani._posto(i)))
        if m := aspetta(menu_aperto, 3, .1): di("   menu aperto al clic", n, m); return n
        di("   clic", n, "a vuoto, l'icona è a", mani._posto(i)); qui.muovi(400, 400); time.sleep(1)


def voci_del_menu(i):
    """Le voci del menu aperto, quando macOS dice dove stanno: subito dopo averlo aperto le dà ancora fuori dallo schermo, e il clic andrebbe a vuoto."""
    voci = lambda: [v for m in figli(i) for v in figli(m)]
    return aspetta(lambda: (v := voci()) and all(mani._posto(x)[2] > 0 for x in v) and v, 6, .3) or voci()


def dal_disco(): return next(pathlib.Path("/Volumes").glob("*/CondividOS.app"), None)
def padroni(): return {f.get("kCGWindowOwnerName") for f in mani.Q.CGWindowListCopyWindowInfo(mani.Q.kCGWindowListOptionOnScreenOnly, 0) or []}


# --- quello che si controlla

def finestra():
    f = apri_app(**PRONTA); metti(f, 200, 120, 900, 700); controlla("principale", f); qui.ritrai("mac-01-principale", f); due_clic("principale", f)
    qui.premi(f, "Impostazioni"); esito("mac: si aprono le impostazioni", qui.aspetta_nome(f, "Quando mi collego", 10)); controlla("impostazioni", f); qui.ritrai("mac-02-impostazioni", f)
    qui.premi(f, "Impostazioni"); esito("mac: dalle impostazioni si torna indietro", qui.aspetta_nome(f, "Il tuo ID", 10))
    stringi("principale", f); controlla("principale stretta", f); qui.ritrai("mac-04-principale-stretta", f)
    preme(f, 1); t = time.time(); va = aspetta(lambda: not ora(f), 20); esito("mac: il pulsante giallo la riduce nel Dock", va, f"{time.time() - t:.1f} secondi"); time.sleep(1)
    comando("open", "-a", "CondividOS"); esito("mac: ridotta nel Dock, open -a la riporta", va and aspetta(lambda: ora(f), 10))


def menu():
    f = aperta(); qui.davanti(f); voci = figli(mani._ax(mani.AS.AXUIElementCreateApplication(f["pid"]), "AXMenuBar"))[1:]  # il primo è la mela
    t = {str(mani._ax(v, "AXTitle")): [str(mani._ax(x, "AXTitle") or "—") for m in figli(v) for x in figli(m)] for v in voci}
    (FOTO / "mac-05-menu.txt").write_text(json.dumps(t, indent=1, ensure_ascii=False), encoding="utf-8")
    suo = t.get("CondividOS", []); esito("mac: nella barra dei menu c'è il nome dell'app", "CondividOS" in t, list(t))
    esito("mac: nel menu dell'app il nome è giusto dappertutto", {"About CondividOS", "Quit CondividOS"} <= set(suo) and "APP_NAME" not in str(t) and "RustDesk" not in str(t), suo)
    if voci: qui.clic(*mezzo(mani._posto(voci[0]))); time.sleep(1); qui.foto("mac-05-menu"); qui.tasto("Escape")


def sessione():
    s = apri("--connect")
    if not esito("mac: si apre il collegamento", s): return
    metti(s, 100, 200, 1200, 700); qui.davanti(s)
    aspetta(lambda: parla(s) and not qui.trova(s, "Collegamento a ", parte=True), 40)  # finché non arriva l'immagine il suo pannello copre la barra, e i clic li prende lui
    if qui.trova(s, "Mostra i comandi"): qui.premi(s, "Mostra i comandi")
    qui.premi(s, "Guarda"); qui.premi(s, "Tieni aperta la barra"); controlla("collegamento", s, 44); qui.ritrai("mac-06-collegamento", s)
    preme(s, 0); esito("mac: il pulsante rosso chiude il collegamento", aspetta(lambda: not ora(s), 10))


def principale_intera():
    f = aperta(); metti(f, 200, 120, 900, 700); t = intero("principale", f, "mac-03-principale-intera")
    esito("mac: a schermo intero il marchio prende il posto dei tre pulsanti", t and t["w"] < 200 and t["x"] < 90, t and posto(t))


def file_interi(): s = dei_file(); metti(s, 100, 200, 1000, 640); intero("file", s, "mac-11-file-interi", 44); preme(s, 0)


def sessione_intera():
    s = apri("--connect"); metti(s, 100, 200, 1200, 700); qui.davanti(s); aspetta(lambda: parla(s) and not qui.trova(s, "Collegamento a ", parte=True), 40)
    if qui.trova(s, "Mostra i comandi"): qui.premi(s, "Mostra i comandi")
    qui.premi(s, "Guarda"); qui.premi(s, "Tieni aperta la barra"); prima = posto(ora(s)); qui.premi(s, "Schermo intero"); va = aspetta(lambda: piena(s)); time.sleep(2); qui.ritrai("mac-07-collegamento-intero", s)
    esito("mac: il collegamento va a schermo intero, senza le schede", va and not any(q["nome"].startswith("Scollega, ") for q in qui.pezzi(s)), posto(ora(s)))
    va = va and qui.premi(s, "Esci da schermo intero") and aspetta(lambda: vicino(ora(s), prima), 10); time.sleep(1.5); qui.ritrai("mac-08-collegamento-dopo", s)
    esito("mac: dallo schermo intero il collegamento torna una finestra", va or ora(s) and not piena(s), "nel posto di prima" if va else ("in un altro posto", prima, posto(ora(s))))
    if not ora(s): return chiudi_app()  # rimasta a metà fra la finestra e lo schermo intero: il passo dopo riparte da capo
    controlla("collegamento dopo lo schermo intero", s, 44); preme(s, 0)


def terminale():
    t = apri("--terminal")
    if not esito("mac: si apre il terminale", t): return
    controlla("terminale", t, 44); qui.ritrai("mac-09-terminale", t)
    preme(t, 0); esito("mac: il pulsante rosso chiude il terminale", aspetta(lambda: not ora(t), 10))


def voce():
    """Un lettore di schermo già acceso quando si apre una finestra, poi spento e riacceso: il 30/12 leggendo i nomi così l'app è caduta due volte."""
    nomi(aperta(), True); qui.muovi(5, 500); t = collega("--port-forward")
    if not esito("mac: si apre il tunnel", t): return
    esito("mac: col lettore di schermo già acceso, una finestra nuova gli dice i suoi nomi", aspetta(lambda: parla(t), 5))
    for si in (False, True) * 4: nomi(t, si); time.sleep(1); si and parla(t)
    if esito("mac: spento e riacceso il lettore di schermo, l'app è ancora aperta", ora(t) and not finito(t)): preme(t, 0); aspetta(lambda: not ora(t), 10)


def scambio():
    s = dei_file()
    if not esito("mac: si apre lo scambio dei file", s): return
    metti(s, 100, 200, 1000, 640); controlla("file", s, 44); qui.ritrai("mac-10-file", s); x, y, w, h = a = posto(ora(s))
    trascina(x + vuoto(s), y + RIGA, 90, 50); esito("mac: trascinando la barra delle schede la finestra si sposta", vicino(ora(s), (x + 90, y + 50, w, h), 30), (a, posto(ora(s))))
    due_clic("file", s); stringi("file", s); qui.ritrai("mac-12-file-stretti", s)


def colori():
    f, s = aperta(), dei_file(); metti(f, 60, 60, 900, 640); metti(s, 500, 260, 1000, 640); esito("mac: il Mac passa alla versione scura", scuro(True))
    esito("mac: col Mac scuro le finestre diventano scure", aspetta(lambda: max(luce(f), luce(s)) < 380, 10), (luce(f), luce(s))); qui.ritrai("mac-13-scura", f); qui.ritrai("mac-14-file-scuri", s)
    scuro(False); esito("mac: col Mac chiaro le finestre tornano chiare", aspetta(lambda: min(luce(f), luce(s)) > 380, 10), (luce(f), luce(s)))


def riapertura():
    f, s = aperta(), dei_file(); preme(f, 0); va = aspetta(lambda: not ora(f), 8)
    esito("mac: chiusa la principale, i file restano aperti", va and ora(s) and not finito(f)); time.sleep(1)
    comando("open", "-a", "CondividOS"); va = aspetta(principale, 5); esito("mac: con un collegamento aperto, open -a riporta la principale", va)
    if not va: qui.davanti(s); qui.premi(s, "Collegati a un altro computer"); esito("mac: il + dei file riporta la principale", aspetta(principale, 8))
    f = aperta(); metti(f, 260, 140, 900, 640); prima = posto(ora(f)); ora(s) and preme(s, 0); preme(f, 0)
    esito("mac: chiusa l'ultima finestra il programma finisce", aspetta(lambda: finito(f), 15)); time.sleep(2)
    comando("open", "-a", "CondividOS"); f = aspetta(principale, 25); va = f and aspetta(lambda: vicino(ora(f), prima), 6); qui.ritrai("mac-15-riaperta", f)
    esito("mac: open -a la riapre dov'era", va, (prima, f and posto(ora(f))))
    if f: qui.davanti(f); scorciatoia("cmd+q"); esito("mac: cmd Q chiude il programma", aspetta(lambda: finito(f), 10))


def orologio():
    chiudi_app(); locali(**PRONTA); servizio(True); i = ferma(); q = i and mani._posto(i)
    if not esito("mac: l'icona sta in alto a destra, vicino all'orologio", q and q[2] > 0 and q[1] < 40 and q[0] > schermo()[0] / 2, q): return qui.foto("mac-16-orologio")
    n = apre_menu(i); esito("mac: un clic sull'icona apre il suo menu", n == 1, n); voci = {mani._ax(v, "AXTitle"): mani._posto(v) for v in voci_del_menu(i)}; qui.foto("mac-16-orologio")
    esito("mac: il menu dell'icona ha le sue due voci", set(voci) == {"Apri CondividOS", "Arresta servizio"}, list(voci))
    if "Apri CondividOS" not in voci: return qui.tasto("Escape")
    qui.clic(*mezzo(voci["Apri CondividOS"])); f = aspetta(principale, 25)
    if not esito("mac: dall'icona si apre la principale", f): return
    time.sleep(3); preme(f, 0); aspetta(lambda: finito(f), 15); time.sleep(2)
    comando("open", "-a", "CondividOS"); esito("mac: chiusa, col servizio acceso open -a la riapre", aspetta(principale, 25))


def disco():
    chiudi_app(); f = next(pathlib.Path.cwd().glob("rustdesk-*.dmg"), None); f and comando("open", str(f)); app = f and aspetta(dal_disco, 40); time.sleep(3); qui.foto("mac-17-disco")
    if not esito("mac: il file .dmg si apre", app, app or f): return
    f = con_open(app); c = qui.aspetta_nome(f, "Il tuo ID", 15); time.sleep(4); qui.ritrai("mac-18-dal-disco", f); t = qui.testo(f)
    esito("mac: aperta dal disco con la stessa versione già installata, non propone di aggiornare", c and "più nuova di quella installata" not in t, t[:200])  # con una di prima: tappe_aggiornamac.py


def permessi():
    """Come su un Mac che non le ha ancora dato niente. Le finestre di macOS si fotografano e basta."""
    servizio(False); chiudi_app(); passi = lambda f: [q["nome"] for q in qui.pezzi(f) if q["nome"].startswith("Attiva, ")]
    for b in ("/Library", CASA / "Library"): comando("sudo", "sqlite3", f"{b}/Application Support/com.apple.TCC/TCC.db", f"DELETE FROM access WHERE client='{PACCHETTO}'")
    comando("tccutil", "reset", "All", PACCHETTO); comando("sudo", "killall", "tccd"); locali(theme="system"); app = dal_disco()
    if app:
        f = con_open(app); va = qui.aspetta_nome(f, "Prepara questo Mac", 15); qui.ritrai("mac-19-prima-volta-dal-disco", f); n = passi(f)
        esito("mac: dal disco, la prima volta chiede tre permessi", va and len(n) == 3, n)
        t = qui.testo(f); esito("mac: dal disco dice di metterla in Applicazioni", "CondividOS non è ancora installato." in t and "Trascinalo in Applicazioni." in t, t[:300]); preme(f, 0); aspetta(lambda: finito(f), 15); comando("hdiutil", "detach", str(app.parent))
    f = con_open("/Applications/CondividOS.app"); va = qui.aspetta_nome(f, "Prepara questo Mac", 15); qui.ritrai("mac-20-prima-volta", f); n = passi(f)
    esito("mac: installata, chiede anche l'avvio automatico", va and len(n) == 4 and "Attiva, Avvio automatico" in n, n); esito("mac: installata, non dice di metterla in Applicazioni", va and "Trascinalo" not in qui.testo(f))
    metti(f, 300, 150, 440, 554); qui.ritrai("mac-21-prima-volta-stretta", f); controlla("prima volta stretta", f)
    qui.premi(f, "Lo faccio dopo"); va = qui.aspetta_nome(f, "Manca il permesso Registrazione schermo.", 10, parte=True); qui.ritrai("mac-22-avviso", f)
    esito("mac: rimandando resta un avviso con quello che manca", va and qui.trova(f, "Attivalo"))
    prima = padroni(); qui.premi(f, "Attivalo"); nuovi = aspetta(lambda: padroni() - prima or "Settings" in comando("lsappinfo", "info", "-only", "name", comando("lsappinfo", "front")), 60); time.sleep(4); qui.foto("mac-23-richiesta")
    esito("mac: Attivalo fa comparire la richiesta di macOS", nuovi, padroni() - prima)


def prova():
    if not MAC: return di("   solo sul Mac")
    # lo schermo intero dopo gli altri: su queste macchine può restare a metà, anche a TextEdit, e allora il Mac non risponde più a niente
    for passo in (finestra, menu, sessione, terminale, voce, scambio, colori, riapertura, orologio, principale_intera, file_interi, sessione_intera, disco, permessi):
        try: passo()
        except Exception:
            traceback.print_exc(file=sys.stdout); esito(f"mac: {passo.__name__} arriva in fondo", False, "interrotto")
            qui.tasto("Escape"); qui.foto(f"mac-errore-{passo.__name__}")
