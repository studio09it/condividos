"""La finestra principale: primo avvio, misure, pulsanti e barra, ID e password, collegamento scritto a mano, scheda di un computer."""
from base import *
import base

LOCALI = CONF / "CondividOS_local.toml"  # le scelte di chi usa l'app
SCHEDA = CONF / "peers" / f"{IP}.toml"  # quello che l'app ricorda dell'altro computer
TUTTO, NOME = "cmd+a" if MAC else "ctrl+a", "Ufficio prova"
RACCOLTE = "Recenti", "Preferiti", "Rete locale", "Rubrica", "I miei computer"
COMANDI = ("Copia il tuo ID", "Copia la password", "Nuova password", "Scegli una password tua", "Copia invito|Invita", "Accedi", "Recenti", "Vista", "Aggiungi",
           "Impostazioni", *(() if MAC else ("Riduci a icona", "Massimizza", "Chiudi")))
VOCI = ("Connetti", "Scambia file", "Guarda la telecamera", "Apri un terminale", "Crea un tunnel", "Aggiungi ai preferiti", "Cambia nome", "Altre opzioni", "Togli dai recenti")


def leggi(p): return p.read_text(encoding="utf-8") if p.exists() else ""
def xdo(*a): subprocess.run(["xdotool", *map(str, a)], capture_output=True, timeout=20)
def vicino(a, b, quanto=25): return all(abs(i - j) < quanto for i, j in zip(a, b))
def dove(f): return next((tuple(x[k] for k in "xywh") for x in qui.finestre() if x["id"] == f["id"]), None)


def schermo():
    if WIN: return mani.u.GetSystemMetrics(0), mani.u.GetSystemMetrics(1)
    if MAC: s = mani.Q.CGDisplayBounds(mani.Q.CGMainDisplayID()).size; return int(s.width), int(s.height)
    return 1600, 1000  # Xvfb, in prova.yml


def avanti(f):
    """Come davanti(), che però su Linux può aspettare per sempre e su Windows preme Alt: se la finestra è già davanti, le toglie la tastiera."""
    if LINUX: xdo("windowactivate", f["id"]); time.sleep(.6)
    elif MAC or mani.u.GetForegroundWindow() != f["id"]: qui.davanti(f)


def avvia(nuova=True):
    """L'app da capo: in italiano e senza le scelte di prima o, con [nuova] falso, com'era rimasta. Rende il processo e la finestra."""
    chiudi_app()
    if nuova: locali(**{"first-run-done": "Y"})
    prima = qui.finestre(); p = lancia(); f = qui.nuova(prima, 60)
    aspetta(lambda: not fuori(f, "Impostazioni|Settings|I'll do it later"), 30); time.sleep(1); avanti(f)
    return p, f


def appunti():
    c = ["powershell", "-NoProfile", "-Command", "Get-Clipboard -Raw"] if WIN else ["pbpaste"] if MAC else ["xclip", "-o", "-selection", "clipboard"]
    return subprocess.run(c, capture_output=True, timeout=30).stdout.decode("utf-8", "replace").strip()


def mouse(cosa, x, y, n=1):
    """Il tasto sinistro un pezzo alla volta: "giu", "sposta" tenendolo premuto, "su". [n] è 2 nel secondo clic di un doppio."""
    if LINUX: xdo("mousemove", x, y, *{"giu": ("mousedown", 1), "su": ("mouseup", 1)}.get(cosa, ()))
    elif MAC: mani._mouse(getattr(mani.Q, "kCGEventLeftMouse" + {"giu": "Down", "sposta": "Dragged", "su": "Up"}[cosa]), x, y, 0, n)
    else: qui.muovi(x, y); cosa == "sposta" or mani.u.mouse_event(2 if cosa == "giu" else 4, 0, 0, 0, 0)
    time.sleep(.05)


def trascina(x, y, dx, dy):
    """La pausa dopo il primo passo serve: è l'app a chiedere al sistema di far seguire il puntatore alla finestra, e ci mette un attimo."""
    mouse("giu", x, y); time.sleep(.3)
    for i in range(1, 13): mouse("sposta", x + dx * i // 12, y + dy * i // 12); time.sleep(.5 if i == 1 else .03)
    time.sleep(.3); mouse("su", x + dx, y + dy); time.sleep(1.5)


def doppio(x, y):
    qui.muovi(x, y); time.sleep(.3)
    for n in (1, 2): mouse("giu", x, y, n); mouse("su", x, y, n)


def righe(f):
    """[(riga di un nome, il suo pezzo)]"""
    return [(r, p) for p in qui.pezzi(f) if p["w"] > 0 and p["h"] > 0 for r in f"{p['nome']}\n{p['valore']}".split("\n") if r]


def dopo(f, inizio):
    """Il resto della prima riga che comincia così: l'ID dopo «Copia il tuo ID, », il nome del computer dopo «Altro su »."""
    return next((r[len(inizio):] for r, _ in righe(f) if r.startswith(inizio)), "")


def fuori(f, *nomi):
    """Quali di questi comandi non ci sono o escono dalla finestra. Con | si danno due modi di chiamarsi."""
    x, y, w, h = dove(f)
    ci_sono = [r for r, p in righe(f) if p["x"] > x - 8 and p["y"] > y - 8 and p["x"] + p["w"] < x + w + 8 and p["y"] + p["h"] < y + h + 8]
    return [n for n in nomi if not any(r.startswith(tuple(n.split("|"))) for r in ci_sono)]


def campo(f, accanto):
    """Un clic nel campo che sta a sinistra di questo pulsante: il suo nome cambia da un sistema all'altro."""
    p = qui.aspetta_nome(f, accanto, 10); qui.clic(p["x"] - 60, p["y"] + p["h"] // 2)


def con_un_computer():
    """L'app da capo con un computer nei recenti (dalla riga di comando, se a mano non è riuscito). Rende la finestra e il nome del computer."""
    _, f = avvia()
    if not SCHEDA.exists(): aspetta(lambda: porta(21118), 60); s = collega(); s and qui.chiudi(s); avanti(f)
    return f, aspetta(lambda: dopo(f, "Altro su "), 15) or ""


def primo_avvio():
    """Come appena installata: nessuna scelta, nessun computer già visto."""
    chiudi_app(); LOCALI.unlink(missing_ok=True); shutil.rmtree(SCHEDA.parent, ignore_errors=True)
    _, f = avvia(False); L, H = schermo(); x, y, w, h = dove(f)
    esito("principale: la prima volta si apre 1000 per 680, in mezzo", vicino((w, h), (1000, 680), 6) and vicino((x, y), (L // 2 - 500, H // 2 - 340), 60), (x, y, w, h))
    if qui.trova(f, "I'll do it later"):  # solo sul Mac, e solo se manca un permesso
        qui.ritrai("principale-01-benvenuto", f); qui.premi(f, "I'll do it later")
    esito("principale: senza scelte parla la lingua del sistema", qui.aspetta_nome(f, "Settings", 10))
    esito("principale: ID e password usa e getta compaiono da soli", aspetta(lambda: not fuori(f, "Copy your ID", "Copy the password"), 40))
    qui.ritrai("principale-02-primo-avvio", f)


def misure():
    """Dalla più larga alla più stretta: i comandi ci devono essere sempre, anche raccolti in un menu."""
    _, f = avvia(); aspetta(lambda: not fuori(f, "Copia la password"), 40)  # finché non è pronta mancano i suoi pulsanti
    stretta, alta = (456, 528) if WIN else (440, 554 if MAC else 520)  # su Windows si contano i bordi invisibili; sul Mac la barra che tiene in riga i tre pulsanti aggiunge 34 punti
    for n, larga in enumerate((1300, 1000, 760, stretta), 3):
        qui.misura(f, 40, 50, larga, 700)
        esito(f"principale: si porta a {larga} di larghezza", vicino(dove(f)[2:], (larga, 700), 12), dove(f))
        no = fuori(f, *COMANDI); esito(f"principale: larga {larga} ha tutti i comandi", not no, no); qui.ritrai(f"principale-0{n}-larga-{larga}", f)
        menu = fuori(f, "Preferiti") and qui.premi(f, "Recenti"); time.sleep(.5)
        no = fuori(f, *RACCOLTE); esito(f"principale: larga {larga} dà tutte le raccolte", not no, no)
        if menu:
            if larga == stretta: qui.ritrai("principale-07-raccolte", f)
            qui.tasto("Escape")
    minima = lambda: vicino(dove(f)[2:], (stretta, alta), 6)
    qui.misura(f, 40, 50, 1000, 700); x, y, w, h = dove(f); trascina(x + w - 3, y + h - 3, -800, -600)
    esito(f"principale: tirando l'angolo si stringe fino a {stretta} per {alta}", minima(), dove(f))
    qui.misura(f, 40, 50, 300, 300); esito(f"principale: sotto {stretta} per {alta} non si va", minima(), dove(f))
    qui.misura(f, 40, 50, stretta, alta); no = fuori(f, *COMANDI); qui.ritrai("principale-08-minima", f)
    if no: qui.rotella(260, 500, -6); no = fuori(f, *no)  # con un avviso in cima, le raccolte cominciano più giù
    esito("principale: alla misura minima si arriva a tutti i comandi", not no, no)


def finestra():
    """Ingrandisci, riduci, sposta, chiudi e riapri."""
    p, f = avvia(); L, H = schermo(); qui.misura(f, 140, 90, 1000, 640); posto = dove(f)
    piena = lambda: dove(f)[2] > L - 40 and dove(f)[3] > .75 * H
    com_era = lambda: vicino(dove(f), posto)
    barra = lambda: (dove(f)[0] + dove(f)[2] // 2, dove(f)[1] + 26)  # il vuoto fra il marchio e l'ingranaggio
    if not MAC:  # lì il semaforo verde va a schermo intero
        qui.premi(f, "Massimizza"); esito("principale: Massimizza riempie lo schermo", aspetta(piena, 8), dove(f)); qui.ritrai("principale-09-ingrandita", f)
        qui.premi(f, "Ripristina"); esito("principale: Ripristina la rimette com'era", aspetta(com_era, 8), dove(f)); time.sleep(1)
    doppio(*barra()); esito("principale: due clic sulla barra la ingrandiscono", aspetta(piena, 8), dove(f)); time.sleep(1.5)
    doppio(*barra()); esito("principale: altri due clic la rimettono com'era", aspetta(com_era, 8), dove(f)); time.sleep(1)

    ridotta = lambda: mani.u.IsIconic(f["id"]) if WIN else not dove(f)
    if MAC: e = mani._finestra(f); mani.AS.AXUIElementPerformAction(mani._ax(e, "AXMinimizeButton"), "AXPress")
    else: qui.premi(f, "Riduci a icona")
    esito("principale: si riduce a icona", aspetta(ridotta, 8))
    if WIN: mani.u.ShowWindow(f["id"], 9)
    elif MAC: mani.AS.AXUIElementSetAttributeValue(e, "AXMinimized", False)
    avanti(f); esito("principale: dall'icona torna com'era", aspetta(lambda: not ridotta() and com_era() and not fuori(f, *COMANDI), 10), dove(f)); qui.ritrai("principale-10-da-icona", f)

    x, y, w, h = dove(f); trascina(*barra(), 130, 80)
    esito("principale: si sposta trascinando la barra", vicino(dove(f), (x + 130, y + 80, w, h), 40), ((x, y, w, h), dove(f)))
    posto = dove(f); qui.chiudi(f) if MAC else qui.premi(f, "Chiudi")
    esito("principale: chiusa, il programma finisce", aspetta(lambda: p.poll() is not None and not dove(f), 20), p.poll())
    if WIN: esito("principale: chiusa, questo computer si raggiunge ancora", porta(21118))
    _, g = avvia(False); esito("principale: si riapre dov'era", vicino(dove(g), posto), (posto, dove(g)))


def identita():
    """ID, password usa e getta e invito: quello che si copia è quello che si legge."""
    _, f = avvia(); password = lambda: dopo(f, "Copia la password, ").replace(" ", "")
    vecchia, mio = aspetta(password, 40), dopo(f, "Copia il tuo ID, ")
    qui.premi(f, "Copia il tuo ID, ", parte=True); c = appunti(); esito("principale: copia l'ID", mio and c == mio, (c, mio))
    qui.premi(f, "Copia la password, ", parte=True); c = appunti(); esito("principale: copia la password usa e getta", vecchia and c == vecchia, (c, vecchia))
    qui.premi(f, "Nuova password"); nuova = aspetta(lambda: password() != vecchia and password(), 10)
    esito("principale: la password usa e getta cambia", nuova, (vecchia, nuova)); qui.ritrai("principale-11-password-nuova", f)
    qui.premi(f, "Copia invito", 2) or qui.premi(f, "Invita"); c = appunti()
    esito("principale: l'invito ha l'ID e la password nuova", nuova and f"#id={mio.replace(' ', '')}&pw={nuova}" in c, c)


def a_mano():
    """L'indirizzo scritto nel campo, una password sbagliata, poi quella giusta."""
    _, f = avvia(); aspetta(lambda: porta(21118), 60)  # sul Mac chi riceve è l'app appena riaperta
    campo(f, "Crealo"); qui.scrivi(IP)
    esito("principale: con un indirizzo nel campo compare Connetti", qui.aspetta_nome(f, "Connetti", 8)); qui.ritrai("principale-12-scritto", f)
    noti = {x["id"] for x in qui.finestre()}; qui.premi(f, "Connetti")
    s = aspetta(lambda: next((x for x in qui.finestre() if x["id"] not in noti and collegamento(x)), None), 30)
    esito("principale: Connetti apre la finestra del collegamento", s, s and s["titolo"])
    esito("principale: chiede la password", qui.aspetta_nome(s, "Entra", 30))
    # chi riceve è questo stesso computer: la sua finestra arriva qualche secondo dopo, e si prende la tastiera
    if not DUE: aspetta(lambda: any(x["pid"] != f["pid"] for x in qui.finestre()), 6); time.sleep(1)
    avanti(s); qui.ritrai("principale-13-password", s)
    campo(s, "Mostra"); qui.scrivi("sbagliata")
    if MAC: v = [p["valore"] for p in qui.pezzi(s) if p["ruolo"] == "AXTextField"]; esito("principale: della password per collegarsi il lettore di schermo vede solo i pallini", v == ["•" * 9], v)
    qui.tasto("Return")
    no = qui.aspetta_nome(s, "Non è la password giusta. Controlla e riprova.", 20)
    esito("principale: la password sbagliata è rifiutata e si può riprovare", no and qui.trova(s, "Entra")); qui.ritrai("principale-14-sbagliata", s)
    campo(s, "Mostra"); qui.scrivi(PW)
    if not DUE: x, y, w, h = dove(s); qui.muovi(x + w // 2, y + 20)  # sulle schede: sopra l'immagine il puntatore verrebbe rimandato qui
    qui.tasto("Return")
    esito("principale: la password giusta apre il collegamento", aspetta(lambda: qui.trova(s, "Scollega") or qui.trova(s, "Mostra i comandi"), 40))
    if DUE: base.la.foto("principale-15-di-la")  # subito: dopo tre secondi la finestra di chi riceve si riduce a icona
    time.sleep(3); qui.ritrai("principale-16-collegato", s)
    qui.chiudi(s); esito("principale: chiuso il collegamento, la finestra principale resta", aspetta(lambda: not dove(s), 15) and dove(f)); avanti(f)
    esito("principale: collegandosi il campo si è svuotato", qui.aspetta_nome(f, "Crealo", 5))
    pc = aspetta(lambda: dopo(f, "Altro su "), 10); esito("principale: il computer compare nei recenti", pc, pc); qui.ritrai("principale-17-recenti", f)
    esito("principale: di quel computer si ricorda il nome", re.search(r"hostname = ['\"]\w", leggi(SCHEDA)))


def scheda():
    """Il menu di un computer, il nome che gli si dà e la ricerca per nome."""
    f, pc = con_un_computer()
    if not esito("principale: riaperta, il computer è ancora nei recenti", pc, pc): return qui.foto("principale-18-senza-computer")
    c_e = lambda: dopo(f, "Altro su ") == pc
    qui.premi(f, f"Altro su {pc}"); time.sleep(.5); no = fuori(f, *VOCI)
    esito("principale: i tre puntini aprono il menu con tutte le voci", not no, no); qui.ritrai("principale-18-menu", f); qui.tasto("Escape")
    qui.premi(f, f"Collegati a {pc}", parte=True, destro=True); time.sleep(.5); no = fuori(f, *VOCI)
    esito("principale: il tasto destro apre lo stesso menu", not no, no)
    qui.premi(f, "Cambia nome"); qui.aspetta_nome(f, "Salva", 5); qui.ritrai("principale-19-nome", f)
    qui.tasto(TUTTO); qui.scrivi(NOME); qui.premi(f, "Salva")
    esito("principale: il nome nuovo si vede e si ricorda", aspetta(lambda: dopo(f, "Altro su ") == NOME and NOME in leggi(SCHEDA), 10), dopo(f, "Altro su "))
    pc = dopo(f, "Altro su ") or pc
    campo(f, "Crealo"); qui.scrivi(pc[:5].lower())
    esito("principale: cercando un pezzo del nome lo trova", aspetta(lambda: qui.trova(f, "Connetti") and c_e(), 8)); qui.ritrai("principale-20-cerca", f)
    qui.tasto(TUTTO); qui.scrivi("zzz")
    esito("principale: un nome che non c'è non lo trova", aspetta(lambda: qui.trova(f, "Nessun computer trovato") and not c_e(), 8)); qui.ritrai("principale-21-niente", f)
    qui.tasto("Escape"); esito("principale: Esc svuota la ricerca", aspetta(lambda: qui.trova(f, "Crealo") and c_e(), 8))


def raccolte():
    """Preferiti, elenco e riquadri, togliere un computer e ripensarci."""
    f, pc = con_un_computer()
    if not pc: raise LookupError("nei recenti non c'è nessun computer")
    c_e = lambda: dopo(f, "Altro su ") == pc
    preferito = lambda: re.search(r"fav = \[[^\]]*127\.0\.0\.1", leggi(LOCALI))
    def voce(nome): return qui.premi(f, f"Altro su {pc}") and qui.premi(f, nome)
    def vista(nome): qui.premi(f, "Vista"); qui.premi(f, nome); time.sleep(1); p = qui.trova(f, f"Collegati a {pc}", parte=True); return p and (p["h"], IP in p["nome"])
    voce("Aggiungi ai preferiti"); qui.premi(f, "Preferiti")
    esito("principale: aggiunto ai preferiti si ritrova lì", aspetta(lambda: preferito() and c_e(), 8)); qui.ritrai("principale-22-preferiti", f)
    voce("Togli dai preferiti"); esito("principale: tolto dai preferiti non c'è più", aspetta(lambda: not preferito() and not c_e(), 8)); qui.premi(f, "Recenti")
    r = vista("Elenco"); esito("principale: a elenco è una riga con l'indirizzo", r and r[0] < 70 and r[1], r); qui.ritrai("principale-23-elenco", f)
    r = vista("Riquadri"); esito("principale: a riquadri torna grande", r and r[0] > 100 and not r[1], r)
    # sparisce subito, ma si cancella davvero dopo 6 secondi: intanto c'è «Annulla»
    va = voce("Togli dai recenti") and qui.premi(f, "Annulla"); time.sleep(7); esito("principale: tolto e ripreso con Annulla, resta", va and c_e() and SCHEDA.exists())
    voce("Togli dai recenti"); qui.ritrai("principale-24-tolto", f)
    esito("principale: tolto dai recenti si dimentica davvero", aspetta(lambda: not c_e() and not SCHEDA.exists(), 15))


def prova():
    for passo in (primo_avvio, misure, finestra, identita, a_mano, scheda, raccolte):
        try: passo()
        except Exception:
            traceback.print_exc(file=sys.stdout); esito(f"principale: {passo.__name__} arriva in fondo", False); qui.foto(f"principale-errore-{passo.__name__}")
