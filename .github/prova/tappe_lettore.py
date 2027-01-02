"""Solo Mac: che cosa si sa da fuori di una password coperta dai pallini, e se il lettore di schermo segue il campo dove si scrive.
Nella finestrella del proxy, che ha due campi normali e uno coperto: con un lettore acceso; senza, come la può leggere un programma col permesso
Accessibilità; e con VoiceOver davvero, chiedendogli che cosa ha detto. Fino alla 1.6.1 la password passava in chiaro (2/1/2027)."""
from base import *
from tappe_impostazioni import PIN, metti_pin
from tappe_mac import PRONTA, comando, parla

SEGRETA = "girasole"  # solo lettere: a VoiceOver si scrivono una alla volta, coi tasti veri
PALLINI = "•" * len(SEGRETA)
AS = mani.AS


def app(f): return AS.AXUIElementCreateApplication(f["pid"])
def avanti(f): AS.AXUIElementSetAttributeValue(app(f), "AXFrontmost", True); time.sleep(.6)  # qui.davanti accenderebbe i nomi
def mezzo(p): return p["x"] + p["w"] // 2, p["y"] + p["h"] // 2
def campi(f): return [p for p in qui.pezzi(f) if p["ruolo"] == "AXTextField"][-3:]


def fuoco(f):
    """(protetto, quello che c'è scritto, a che altezza sta) per l'elemento col fuoco: lo legge VoiceOver, e lo può chiedere ogni altro programma."""
    e = mani._ax(app(f), "AXFocusedUIElement")
    return e is not None and (str(mani._ax(e, "AXSubrole", "")) == "AXSecureTextField", str(mani._ax(e, "AXValue", "")), mani._posto(e)[1])


def elemento(f, va):
    """L'elemento vero della finestra davanti, per fargli quello che gli fa VoiceOver: dargli il fuoco, premerlo."""
    def giu(e, liv=0):
        if va(e): return e
        return next((r for c in (mani._ax(e, "AXChildren", []) or []) if liv < 60 for r in [giu(c, liv + 1)] if r is not None), None)
    e = mani._finestra(f); return e is not None and giu(e)


def col_cursore(e):
    """Il cursore di VoiceOver su [e]: lui lo fa dandogli il fuoco."""
    r = AS.AXUIElementSetAttributeValue(e, "AXFocused", True); time.sleep(1); return r


def dal_menu(f, menu, voce):
    """Una voce della barra dei menu, che i tasti rapidi non toccano."""
    def figli(e): return mani._ax(e, "AXChildren", []) or []
    for m in figli(mani._ax(app(f), "AXMenuBar")):
        if mani._ax(m, "AXTitle") == menu:
            for v in (v for s in figli(m) for v in figli(s)):
                if mani._ax(v, "AXTitle") == voce: r = (mani._ax(v, "AXEnabled"), AS.AXUIElementPerformAction(v, "AXPress")); time.sleep(1); return r
    return "non c'è"


def strada():
    """Dove si clicca per arrivare alla finestrella, e dove stanno i suoi campi e l'occhio: la finestra si riapre sempre uguale."""
    f = apri_app(**PRONTA); passi = []
    for nome in ("Impostazioni", "Avanzate", "Sblocca", None, "Proxy"): passi.append(mezzo(qui.aspetta_nome(f, nome, 15)) if nome else PIN); cammina(passi[-1:])
    qui.aspetta_nome(f, "Salva", 10); posti = [mezzo(p) for p in [*campi(f), qui.trova(f, "Mostra")]]; qui.ritrai("lettore-01-vuota", f); nomi = [p["nome"] for p in campi(f)]
    esito("lettore: ogni campo dice il suo nome, anche prima di entrarci", all(nomi) and len(set(nomi)) == 3, nomi); return f, passi, posti, nomi


def cammina(passi):
    """Uno dopo l'altro: su un posto si clicca, un testo si scrive e si manda."""
    for p in passi:
        if isinstance(p, str): qui.scrivi(p); qui.tasto("Return")
        else: qui.clic(*p)
        time.sleep(1.2)


def scrive(f, posti, col):
    """Server, nome e password passando da un campo all'altro col Tab, poi l'occhio, poi indietro."""
    server, nome, password, occhio = posti; come = "col lettore acceso" if col else "senza lettore"
    def legge(cosa, protetto, testo, dove):
        va = lambda: (q := fuoco(f)) and q[:2] == (protetto, testo) and (not col or abs(q[2] + 12 - dove[1]) < 20) and q
        r = aspetta(va, 4, .2); esito(f"lettore: {come}, {cosa}", r, r or (fuoco(f), "doveva essere", (protetto, testo, dove[1])))
    qui.clic(*server); qui.scrivi("proxy.prova"); legge("il primo campo si legge", False, "proxy.prova", server)
    qui.tasto("Tab"); legge("col Tab il lettore va subito nel campo nuovo", False, "", nome); qui.scrivi("maria"); legge("il secondo campo si legge", False, "maria", nome)
    qui.tasto("Tab"); qui.scrivi(SEGRETA); legge("della password si leggono solo i pallini", True, PALLINI, password)
    if col:
        c = [p["valore"] for p in campi(f)]; esito(f"lettore: {come}, ogni campo ha il suo testo e la password non c'è", c == ["proxy.prova", "maria", PALLINI], c)
        qui.ritrai("lettore-02-scritta", f)
    qui.clic(*occhio); legge("con l'occhio aperto la password si legge", False, SEGRETA, password); qui.foto(f"lettore-03-occhio-{'col' if col else 'senza'}")
    qui.clic(*occhio); legge("richiuso l'occhio tornano i pallini", True, PALLINI, password)
    qui.tasto("shift+Tab"); legge("indietro, il lettore torna nel secondo campo", False, "maria", nome)
    # «Incolla» preso dal menu col mouse: nel campo non arriva, ma fino alla 1.6.1 chi legge lo schermo vedeva lì il testo in chiaro
    comando("sh", "-c", "printf segreto | pbcopy"); qui.clic(*password); r = dal_menu(f, "Edit", "Paste"); di("   dal menu:", r)
    legge("«Incolla» dal menu non lascia niente in chiaro", True, PALLINI, password)
    qui.tasto("cmd+v"); legge("incollata coi tasti, della password si leggono solo i pallini", True, PALLINI + "•" * 7, password)
    qui.clic(*occhio); legge("incollata coi tasti, nel campo c'è davvero", False, SEGRETA + "segreto", password)
    if not col: return qui.clic(*occhio)
    # l'occhio richiuso da fuori del campo, come fa VoiceOver: il suo cursore sull'occhio, poi lo preme
    e = elemento(f, lambda e: "Nascondi" in (mani._ax(e, "AXDescription"), mani._ax(e, "AXTitle"))); r = e and (col_cursore(e), AS.AXUIElementPerformAction(e, "AXPress")); time.sleep(1.5)
    c = [p["valore"] for p in campi(f)]; esito(f"lettore: {come}, richiuso l'occhio da fuori tornano i pallini", r and c[2] == PALLINI + "•" * 7, (r, c)); qui.ritrai("lettore-03-occhio-da-fuori", f)
    # il cursore di VoiceOver nel primo campo, poi il Tab: si resta nel secondo
    e = elemento(f, lambda e: mani._ax(e, "AXRole") == "AXTextField" and mani._ax(e, "AXValue") == "proxy.prova"); r = e and col_cursore(e); qui.tasto("Tab"); qui.scrivi("x"); time.sleep(1); q = fuoco(f)
    esito(f"lettore: {come}, col cursore di VoiceOver nel primo campo e poi il Tab si resta nel secondo", r == 0 and q and "x" in q[1] and "proxy" not in q[1] and abs(q[2] + 12 - nome[1]) < 20, (r, q, nome[1]))


# --- VoiceOver

def chiedi(cosa):
    """A VoiceOver, da uno script: ogni tanto macOS gli nega il permesso che ha, e la volta dopo glielo dà."""
    for _ in range(4):
        try: r = subprocess.run(["osascript", "-e", 'tell application "VoiceOver"', "-e", cosa, "-e", "end tell"], capture_output=True, text=True, timeout=15)
        except subprocess.TimeoutExpired: return "non risponde"
        if "-1743" not in r.stderr: break
    return r.stdout.strip() or r.stderr.strip()


def detto(): return chiedi("get content of last phrase")  # l'ultima cosa che ha detto
def sotto(): return chiedi("get text under cursor of vo cursor")  # quello su cui sta il suo cursore
def muovi(dove): return chiedi(f"tell vo cursor to move {dove}")  # "right", "into item": i tasti finti non gli arrivano


def sente(fai, secondi=2):
    """Quello che dice mentre si fa [fai] e nei secondi dopo, in ordine: l'ultima frase non basta, dopo un po' spiega sempre come si entra in un gruppo."""
    r, finito, prima = [], [], detto()
    def ascolto():
        u = prima
        while not finito:
            if (d := detto()) != u: r.append((time.time(), d)); u = d
    t = threading.Thread(target=ascolto); t.start(); fai(); time.sleep(secondi); finito.append(1); t.join(); return r


def accendi():
    """VoiceOver, col permesso di chiedergli che cosa dice: si può solo su una macchina usa e getta, senza protezione di sistema."""
    for d in ("com.apple.VoiceOver4/default", CASA / "Library/Group Containers/group.com.apple.VoiceOver/Library/Preferences/com.apple.VoiceOver4/default"):
        comando("defaults", "write", str(d), "SCREnableAppleScript", "-bool", "true")
    comando("defaults", "write", "com.apple.VoiceOverTraining", "doNotShowSplashScreen", "-bool", "true")
    comando("sudo", "sh", "-c", "mkdir -p /private/var/db/Accessibility; printf a > /private/var/db/Accessibility/.VoiceOverAppleScriptEnabled")
    chi = comando("sh", "-c", """printf 'identifier "com.apple.VoiceOver" and anchor apple' | csreq -r- -b /tmp/vo.req; xxd -p /tmp/vo.req | tr -d '\\n'""")
    for db in ("/Library/Application Support/com.apple.TCC/TCC.db", CASA / "Library/Application Support/com.apple.TCC/TCC.db"):  # chi può già comandare System Events
        uguali = "service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type"
        r = subprocess.run(["sudo", "sqlite3", str(db), f"INSERT OR REPLACE INTO access ({uguali},indirect_object_identifier,indirect_object_code_identity,flags,last_modified) "
                            f"SELECT {uguali},'com.apple.VoiceOver',X'{chi}',flags,last_modified FROM access WHERE service='kTCCServiceAppleEvents' AND indirect_object_identifier='com.apple.systemevents'; SELECT changes();"], capture_output=True, text=True)
        di("   permessi dati:", r.stdout.strip(), r.stderr.strip()[:200])
    via = pathlib.Path("/System/Library/CoreServices/VoiceOver.app/Contents/MacOS/VoiceOverStarter")  # da macOS 27 non c'è più: lo fa partire launchd
    subprocess.Popen([str(via)] if via.exists() else ["launchctl", "kickstart", f"gui/{os.getuid()}/com.apple.VoiceOver"], stdout=log, stderr=log)
    va = aspetta(lambda: comando("pgrep", "-x", "VoiceOver"), 30); time.sleep(8); qui.foto("lettore-04-voiceover"); di("   VoiceOver:", va, repr(detto())); return va


def ascolta(parola):
    """Le lettere una alla volta, e che cosa dice VoiceOver dopo ognuna."""
    r = []
    for c in parola: qui.tasto(c); time.sleep(1.2); r.append(detto())
    return r


def a_voce(parola, r):
    """Le lettere dopo le quali ha detto quello che si sta scrivendo, o la lettera appena premuta."""
    return [c for i, (c, x) in enumerate(zip(parola, r)) if {parola[:i + 1], c} & set(re.findall(r"\w+", x.lower()))]


def voiceover(passi, posti, nomi):
    if not esito("voiceover: si accende", accendi()): return
    f = apri_app(**PRONTA); avanti(f); di("   appena aperta:", repr(detto()))
    # nessuno ha ancora letto la finestra: il motore crea i campi solo quando glielo si chiede
    qui_sta = lambda protetto, dove: (q := fuoco(f)) and q[0] == protetto and abs(q[2] + 12 - dove[1]) < 20
    cammina(passi); r = [x for _, x in sente(lambda: qui.clic(*posti[1]))]; qui.foto("lettore-05-nome"); esito("voiceover: entrando in un campo vuoto il fuoco è lì", qui_sta(False, posti[1]), (r, fuoco(f), posti[1]))
    esito("voiceover: entrando dice come si chiama il campo", nomi[1] in " ".join(r), (nomi[1], r))
    r = ascolta("rosa"); esito("voiceover: nel campo normale dice le lettere", len(a_voce("rosa", r)) > 2, r)
    r = [x for _, x in sente(lambda: qui.tasto("Tab"))]; qui.foto("lettore-06-password"); esito("voiceover: col Tab il fuoco va nella password vuota", qui_sta(True, posti[2]), (fuoco(f), posti[2]))
    esito("voiceover: col Tab dice che è un campo protetto", "secure" in " ".join(r).lower(), r)
    r = ascolta("gufo"); qui.foto("lettore-07-password-scritta"); esito("voiceover: la password non la dice", not a_voce("gufo", r), r)
    qui.tasto("Escape"); t = collega("--port-forward"); avanti(f); time.sleep(3); qui.foto("lettore-08-finestra-nuova")
    esito("voiceover: una finestra aperta dopo dice i suoi nomi", t and aspetta(lambda: parla(t), 5), repr(detto()))
    muovi("into item"); time.sleep(1.5); r = [(detto(), sotto())]  # entra nella finestra, poi un pezzo dopo l'altro
    for _ in range(8): muovi("right"); time.sleep(1); r.append((detto(), sotto()))
    qui.foto("lettore-09-girandoci"); esito("voiceover: girandoci dentro li legge a voce", "Porta locale" in str(r), r)


def prova():
    if not MAC: return di("   solo sul Mac")
    chiudi_app(); metti_pin(PIN); f, passi, posti, nomi = strada(); di("   strada", passi, "campi", posti, nomi); scrive(f, posti, True)
    # da capo, senza che nessuno abbia mai acceso i nomi: come su un Mac che non usa VoiceOver
    f = apri_app(**PRONTA); avanti(f); cammina(passi); scrive(f, posti, False); voiceover(passi, posti, nomi)
