"""La finestra di chi riceve un collegamento: la richiesta, la riduzione, i permessi, la chat, due collegamenti insieme, chi se ne va.
Su Linux sta sull'altro computer; su Windows e Mac in alto a destra su questo, e la finestra del collegamento le resta a sinistra."""
from base import *
import base, getpass

NOME = getpass.getuser().capitalize()  # così si presenta chi si collega senza account
PERMESSI = "Mouse e tastiera", "Copia e incolla", "Audio", "Copia e incolla di file", "Riavvio", "Registrazione"
principale = s = None  # il processo dell'app aperta, e la finestra del collegamento allo schermo


def ora(f): return next((x for x in qui.finestre() if x["id"] == f["id"]), None)


def riceve(secondi=0, striscia=None):
    """La finestra di chi riceve: è di un altro processo. Con [striscia] solo se è ridotta così (vero) o grande (falso)."""
    def f():
        if not MAC: ff = base.la.finestre()
        else:  # lì sta sopra a tutte, e quelle finestre() non le dà
            ff = [{"id": int(x["kCGWindowNumber"]), "titolo": x.get("kCGWindowName") or "", "classe": "", "pid": int(x["kCGWindowOwnerPID"]),
                   **{a: int(x["kCGWindowBounds"][b]) for a, b in zip("xywh", ("X", "Y", "Width", "Height"))}}
                  for x in mani.Q.CGWindowListCopyWindowInfo(mani.Q.kCGWindowListOptionOnScreenOnly, 0) or [] if x.get("kCGWindowOwnerName") == "CondividOS"]
        return next((x for x in ff if x["pid"] != principale and x["w"] > 300 and x["h"] > 60 and x["x"] > -30000 and striscia in (None, x["h"] < 160)), None)
    return aspetta(f, secondi, .3) if secondi else f()


def angolo():
    """L'angolo in alto a destra dello spazio libero di chi riceve: senza la barra dei menu e quella delle applicazioni."""
    if LINUX: return int(base.la._sh("xdotool", "getdisplaygeometry").split()[0]), 0
    if WIN: q = mani.w.RECT(); mani.u.SystemParametersInfoW(0x30, 0, mani.ctypes.byref(q), 0); return q.right, q.top
    from AppKit import NSScreen
    q = NSScreen.screens()[0]; v = q.visibleFrame()
    return int(v.origin.x + v.size.width), int(q.frame().size.height - v.origin.y - v.size.height)


def al_posto(cosa, larga, alta, sopra=0, secondi=8):
    """La finestra di chi riceve ha questa misura e sta contro l'angolo, [sopra] punti più giù. Appena aperta può non esserci ancora arrivata."""
    x, y = angolo(); voglio = [x - larga, y + sopra, larga, alta]
    va = aspetta(lambda: (r := riceve()) and all(abs(r[k] - v) < 4 for k, v in zip("xywh", voglio)), secondi)
    esito(cosa, va, f"attesa in {voglio}, è {riceve()}")


def scritto(c, fin): return re.sub(r"[\s\u2066\u2069]+", " ", c.testo(fin))  # i titoli vanno a capo dove ci stanno meglio


def vede(c, fin, *parole, secondi=12): return aspetta(lambda: (t := scritto(c, fin)) and all(p in t for p in parole), secondi)


def quale(c, fin, nome, destra=False):
    """Il pezzo che si chiama [nome]; fra più uguali il più in basso o il più a destra: la × in alto si chiama come il pulsante in fondo, una scritta come il suo interruttore."""
    return max((p for p in c.pezzi(fin) if p["w"] > 0 and nome in f'{p["nome"]}\n{p["valore"]}'.split("\n")), key=lambda p: p["x"] if destra else p["y"], default=None)


def premi(c, fin, nome, destra=False, secondi=5):
    p = aspetta(lambda: quale(c, fin, nome, destra), secondi)
    if p: c.clic(p["x"] + p["w"] // 2, p["y"] + p["h"] // 2); time.sleep(.6)  # due clic di fila vicini valgono uno solo
    else: di("   non trovo", repr(nome))


def manda(c, fin, testo):
    """Un messaggio nella chat aperta. Il campo si preme accanto a «Invia»: sul Mac i campi non dicono come si chiamano."""
    c.premi(fin, "Invia", dx=-60); c.scrivi(testo); premi(c, fin, "Invia")


def acceso(p): return p["stato"] & 0x10 if WIN else p["valore"] == "1" if MAC else "checked" in p["stato"].split(",")


def collegato():
    """Di qua c'è la barra dei comandi, e il pannello che aspetta l'immagine se n'è andato."""
    t = qui.testo(s); return ("Azioni" in t or "Mostra i comandi" in t) and "Collegamento a " not in t


def comandi(ci_sono):
    """La barra ha, o non ha, i comandi per usare mouse e tastiera."""
    return aspetta(lambda: "Azioni" in (t := qui.testo(s).split("\n")) and ("Guarda" in t) == ci_sono, 8)


def sistema():
    """La barra dei comandi ferma. Su Windows e Mac si guarda e basta: il mouse mandato di là tornerebbe addosso alla prova."""
    if qui.trova(s, "Mostra i comandi"): premi(qui, s, "Mostra i comandi")
    premi(qui, s, "Tieni aperta la barra", secondi=1)
    if not DUE: premi(qui, s, "Guarda", secondi=1)
    qui.muovi(4, 500)


def da_capo():
    """L'app da capo, e di là nessuna finestra rimasta da prima."""
    global principale, s
    s = None; principale = apri_app()["pid"]; aspetta(lambda: porta(21118), 60)  # sul Mac chi riceve è l'app appena riaperta
    if not aspetta(lambda: not riceve(), 12): premi(base.la, riceve(), "Chiudi")


def entra(tipo="--connect", password=PW):
    """Come collega(), senza la sua attesa: dopo quattro secondi chi riceve si riduce, e prima la si vuole vedere. Su Linux la tiene aperta il puntatore, messo già dove comparirà."""
    noti = {f["id"] for f in qui.finestre()}
    qui.muovi(4, 500)  # fuori dall'immagine che sta per comparire: se no sposta il puntatore di là
    if LINUX: base.la.muovi(angolo()[0] - 200, 22)
    lancia(tipo, IP, *(["--password", password] if password else []))
    f = aspetta(lambda: next((f for f in qui.finestre() if f["id"] not in noti and f["pid"] == principale and f["w"] > 300 and f["x"] > -30000), None), 40)
    if f: time.sleep(1); qui.misura(f, 20, 120, 1280, 760)
    return f and ora(f)


def grande():
    """La finestra di chi riceve grande, e che ci resta: dopo un collegamento nuovo si riduce da sola, e solo se la si riapre a mano resta aperta."""
    la, r = base.la, riceve(30); la.muovi(4, 500)
    if LINUX: aspetta(lambda: not riceve(), 12); la.davanti(r)
    else: premi(la, riceve(12, True), "Apri i dettagli")
    return riceve(12, False)


def collegati():
    """Collegati allo schermo e con la finestra di chi riceve grande. Se il passo prima ha lasciato altro si ricomincia, con la password."""
    global s
    r = riceve(striscia=False)
    if not (s and r and aspetta(collegato, 3) and vede(base.la, r, "sta usando il tuo computer", secondi=3)):
        da_capo(); s = entra(); r = grande(); sistema()
    qui.davanti(s); return r


def scrive():
    """Vero se un comando battuto da qui arriva davvero nel terminale di là."""
    f = f"/tmp/ricevo-{time.time_ns()}"
    base.la.clic(500, 300)  # di là la tastiera va al terminale anche quando da qui il mouse non passa
    qui.clic(s["x"] + s["w"] // 2, s["y"] + s["h"] // 2); qui.scrivi(f"touch {f}"); qui.tasto("Return")
    va = aspetta(lambda: os.path.exists(f), 5); qui.muovi(4, 500); return va


def copia():
    """Vero se quello che si copia qui arriva negli appunti di là."""
    t = f"copiato {time.time_ns()}"
    subprocess.run(["xclip", "-selection", "clipboard"], input=t, text=True, timeout=5, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return aspetta(lambda: t in base.la._sh("timeout", "3", "xclip", "-selection", "clipboard", "-o"), 8)


def richiesta():
    global s
    la = base.la
    s = entra(password=None); r = riceve(30)
    va = vede(qui, s, "Ricordala, se è quella fissa", "Chiedi il permesso", "Entra"); qui.ritrai("ricevo-01-senza-password", s)
    esito("ricevo: senza password la si può scrivere o chiedere il permesso", va)
    al_posto("ricevo: la finestra si apre in alto a destra", 380, 640)
    va = vede(la, r, "Richiesta di collegamento", f"{NOME} vuole vedere e usare il tuo computer", "Accetta", "Hai un dubbio? Rifiuta"); la.ritrai("ricevo-02-richiesta", r); la.foto("ricevo-03-richiesta-schermo")
    esito("ricevo: la richiesta dice chi è e lascia scegliere", va)
    premi(qui, s, "Chiedi il permesso")
    va = vede(qui, s, "chi è lì deve premere Accetta", "Ho la password"); qui.ritrai("ricevo-04-in-attesa", s)
    esito("ricevo: chiesto il permesso si aspetta chi è lì", va)

    premi(la, r, "Rifiuta")
    va = vede(la, r, "Richiesta rifiutata", f"{NOME} non ha avuto accesso al tuo computer", secondi=5); la.ritrai("ricevo-05-rifiutata", r)
    esito("ricevo: chi rifiuta legge che nessuno è entrato", va)
    va = vede(qui, s, "Chi è lì non ha accettato.", "Chiedi di nuovo"); qui.ritrai("ricevo-06-non-accettata", s)
    esito("ricevo: chi si collega legge che non hanno accettato", va)
    esito("ricevo: dopo un rifiuto la finestra si chiude da sola", aspetta(lambda: not riceve(), 20))

    premi(qui, s, "Chiedi di nuovo"); qui.muovi(4, 500); r = riceve(30)
    al_posto("ricevo: la seconda volta si apre nello stesso posto", 380, 640)
    la.premi(r, "Cosa potrà fare", parte=True); time.sleep(1); premi(la, r, "Mouse e tastiera", True)
    va = vede(la, r, "Tutto tranne: mouse e tastiera"); la.ritrai("ricevo-07-cosa-potra-fare", r)
    esito("ricevo: prima di accettare si sceglie cosa potrà fare", va)
    premi(la, r, "Accetta")
    va = vede(la, r, "Collegamento attivo", f"{NOME} sta usando il tuo computer", "da meno di un minuto"); la.ritrai("ricevo-08-accettata", r)
    esito("ricevo: accettando si legge chi è collegato e da quanto", va)
    va = aspetta(collegato, 25); time.sleep(1); qui.ritrai("ricevo-09-collegato", s)
    esito("ricevo: accettando il collegamento parte", va)
    sistema(); esito("ricevo: il permesso tolto prima di accettare resta tolto", comandi(False))


def riduce():
    global s
    la = base.la
    if not (s and aspetta(collegato, 3)): da_capo(); s = entra()
    r = riceve(30); la.muovi(4, 500)
    if LINUX:
        va = aspetta(lambda: not riceve(), 12); la.foto("ricevo-10-ridotta")
        esito("ricevo: se nessuno la usa si riduce a icona da sola", va and "Iconic" in la._sh("xprop", "-id", str(r["id"]), "WM_STATE"))
        la.davanti(r)
    else:
        al_posto("ricevo: se nessuno la usa si riduce a una striscia da sola", 440, 72, 44, 12)
        va = vede(la, r, f"{NOME} è in collegamento", "Da ", "minut"); la.ritrai("ricevo-10-ridotta", r)
        esito("ricevo: la striscia dice chi è collegato e da quanto", va)
        premi(la, r, "Apri i dettagli")
    al_posto("ricevo: riaperta torna grande", 380, 640, 0 if LINUX else 44); la.ritrai("ricevo-11-riaperta", r)
    la.muovi(4, 500); time.sleep(7); esito("ricevo: riaperta a mano resta aperta", riceve(striscia=False), riceve())


def permessi():
    la, r = base.la, collegati()
    def permesso(nome, si):
        """Mette l'interruttore così, premendolo se serve, e aspetta che lo dica."""
        com_e = lambda: bool(acceso(quale(la, r, nome, True))) == si
        if not aspetta(com_e, 1): premi(la, r, nome, True)
        return aspetta(com_e, 5)
    esito("ricevo: si leggono tutti i permessi", vede(la, r, *PERMESSI))
    va = permesso("Mouse e tastiera", True) and comandi(True); sistema()
    esito("ricevo: dando mouse e tastiera compaiono i loro comandi", va)
    if DUE: esito("ricevo: con mouse e tastiera un comando arriva nel terminale di là", scrive())
    va = permesso("Mouse e tastiera", False) and comandi(False); la.ritrai("ricevo-12-senza-tastiera", r); qui.ritrai("ricevo-13-senza-tastiera-di-qua", s)
    esito("ricevo: togliendo mouse e tastiera i loro comandi spariscono", va)
    if DUE: esito("ricevo: senza mouse e tastiera il comando non arriva", not scrive())
    esito("ricevo: ridando mouse e tastiera i loro comandi tornano", permesso("Mouse e tastiera", True) and comandi(True))
    if not DUE: return  # su un computer solo gli appunti sono gli stessi
    esito("ricevo: con copia e incolla gli appunti arrivano di là", copia())
    permesso("Copia e incolla", False); esito("ricevo: senza copia e incolla gli appunti non arrivano", not copia())
    permesso("Copia e incolla", True); esito("ricevo: ridando copia e incolla gli appunti arrivano di nuovo", copia())


def chat():
    la, r = base.la, collegati()
    premi(qui, s, "Chat"); manda(qui, s, "Ciao da chi si collega"); va = vede(la, r, "Ciao da chi si collega"); la.ritrai("ricevo-14-chat-di-la", r)
    esito("ricevo: arriva un messaggio e la chat si apre da sola", va)
    manda(la, r, "Ciao da chi riceve"); va = vede(qui, s, "Ciao da chi riceve"); qui.ritrai("ricevo-15-chat-di-qua", s)
    esito("ricevo: la risposta arriva a chi si collega", va)
    for c, f in (qui, s), (la, r): premi(c, f, "Chiudi la chat")
    esito("ricevo: chiusa la chat tornano i permessi", vede(la, r, *PERMESSI))
    va = aspetta(lambda: re.search(r"da (1 minuto|\d+ minuti)", scritto(la, r)), 75)
    esito("ricevo: si legge da quanti minuti dura", va, va and va[0])


def due():
    la = base.la; collegati()
    f = entra("--file-transfer"); r = grande()
    va = vede(la, r, "Collegamenti attivi", f"{NOME}, schermo", f"{NOME}, file", f"{NOME} sta usando i tuoi file", "Nessun trasferimento in corso"); la.ritrai("ricevo-16-due", r)
    esito("ricevo: si vedono due collegamenti, davanti l'ultimo arrivato", va)
    la.premi(r, ", schermo", parte=True); va = vede(la, r, f"{NOME} sta usando il tuo computer", "Mouse e tastiera"); la.ritrai("ricevo-17-due-schermo", r)
    esito("ricevo: si passa all'altro collegamento", va)
    premi(la, r, "Riduci a una striscia"); al_posto("ricevo: ridotta a mano è una striscia", 440, 72, 44)
    va = vede(la, r, "Collegamenti attivi: 2", "Scollega tutti"); la.ritrai("ricevo-18-striscia-a-mano", r)
    esito("ricevo: la striscia conta i due collegamenti", va)
    premi(la, r, "Apri i dettagli"); al_posto("ricevo: dalla striscia torna grande", 380, 640, 44)

    la.premi(r, ", file", parte=True); time.sleep(1); premi(la, r, "Scollega")
    va = vede(qui, f, "Chi è lì ha chiuso il collegamento"); qui.ritrai("ricevo-19-file-scollegati", f)
    esito("ricevo: scollegati i file, chi si collega lo legge", va)
    va = aspetta(lambda: "Collegamenti attivi" not in (t := scritto(la, r)) and f"{NOME} sta usando il tuo computer" in t and collegato(), 10)
    esito("ricevo: scollegati i file, lo schermo resta collegato", va)
    premi(qui, f, "Chiudi"); aspetta(lambda: not ora(f), 10)

    premi(la, r, "Scollega")
    va = vede(la, r, "Collegamento chiuso", f"Il collegamento con {NOME} è finito", "Ora qui non è collegato nessuno.", secondi=5); la.ritrai("ricevo-20-finito", r)
    esito("ricevo: scollegato anche lo schermo, si legge che è finito", va)
    va = vede(qui, s, "Chi è lì ha chiuso il collegamento", "Ricollegati"); qui.ritrai("ricevo-21-finito-di-qua", s)
    esito("ricevo: scollegato lo schermo, chi si collega lo legge", va)
    esito("ricevo: senza più nessuno la finestra si chiude da sola", aspetta(lambda: not riceve(), 20))


def resta():
    """Chi si collega scrive e se ne va senza risposta: la finestra non si chiude, finché non lo decide chi è lì."""
    global s
    la = base.la
    if s and ora(s): premi(qui, s, "Chiudi")
    if not aspetta(lambda: not (s and ora(s)) and not riceve(), 20): da_capo()
    s = entra(); r = riceve(30)
    al_posto("ricevo: anche entrando con la password si apre lì", 380, 640); la.foto("ricevo-22-con-la-password")
    esito("ricevo: con la password giusta si entra senza chiedere", aspetta(collegato, 25) and "Accetta" not in scritto(la, r))
    sistema(); la.muovi(4, 500); aspetta(lambda: not riceve(striscia=False), 12)  # ridotta da sola: il messaggio la deve riaprire
    premi(qui, s, "Chat"); manda(qui, s, "Ti lascio un messaggio")
    esito("ricevo: un messaggio riapre la finestra ridotta", vede(la, r, "Ti lascio un messaggio") and riceve(5, False), riceve())
    premi(qui, s, "Scollega"); time.sleep(9)
    va = riceve() and vede(la, r, f"Il collegamento con {NOME} è finito", "Ti lascio un messaggio", secondi=5); la.ritrai("ricevo-23-messaggio-resta", r)
    esito("ricevo: i messaggi senza risposta restano da leggere, e non si può più scrivere", va and "Invia" not in scritto(la, r))
    premi(la, r, "Chiudi"); esito("ricevo: «Chiudi» chiude la finestra", aspetta(lambda: not riceve(), 10))


def prova():
    da_capo()
    for passo in richiesta, riduce, permessi, chat, due, resta:
        try: passo()
        except Exception:
            traceback.print_exc(file=sys.stdout); esito(f"ricevo: {passo.__name__} arriva in fondo", False, "interrotto")
            qui.foto(f"ricevo-errore-{passo.__name__}")
            if DUE: base.la.foto(f"ricevo-errore-{passo.__name__}-di-la")
