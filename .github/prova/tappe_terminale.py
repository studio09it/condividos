"""Terminale e tunnel usati sul serio. Quello che c'è scritto nel terminale un lettore di schermo non lo dice: ogni comando lascia un file
sull'altro computer e si guarda quello. Il tunnel porta a un piccolo sito acceso di là, che si apre da una porta di qui."""
from base import *
import base, tempfile, urllib.request
from tappe_ricevo import acceso

LAVORO = (pathlib.Path(tempfile.gettempdir()).resolve() if WIN else pathlib.Path("/tmp")) / "prova-terminale"
PAGINA, GROSSO = "Ciao dall'altro computer: perché così va.\n".encode(), os.urandom(3_000_000)
TIENI = "Tieni aperto quando ti scolleghi"
CAMPI = "Porta locale", "Indirizzo remoto", "Porta remota"


def ora(f): return next((x for x in qui.finestre() if x["id"] == f["id"]), None)
def sparita(f): return bool(aspetta(lambda: not ora(f), 15))
def principale(): return next((f for f in qui.finestre() if f["titolo"] == "CondividOS"), None)
def comando(c): qui.scrivi(c, 100 if LINUX else 30); qui.tasto("Return")  # più in fretta di così, sulle macchine lente, xterm raddoppia qualche lettera: vedi tappe_lettere.py


def apri(tipo):
    """La finestra del collegamento, a una misura nota e davanti alle altre."""
    if not principale(): apri_app()
    f = collega(tipo)
    if not f: raise RuntimeError(f"con {tipo} non si apre nessuna finestra")
    qui.misura(f, 30, 40, 900, 680)
    # su Windows davanti() preme Alt: a una finestra che è già davanti toglierebbe la tastiera
    if not WIN or mani.u.GetForegroundWindow() != f["id"]: qui.davanti(f)
    if MAC:  # lì una finestra nuova dice i nomi solo quando questo cambia, e un momento dopo: albero() lo cambia ma non aspetta
        app = mani.AS.AXUIElementCreateApplication(f["pid"])
        for va in (False, True): mani.AS.AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface", va); time.sleep(1.5)
    return f


def chiudi(f):
    """Dal suo pulsante, che sul Mac è quello di sistema. Vero se la finestra se ne va."""
    qui.chiudi(f) if MAC else qui.premi(f, "Chiudi")
    return sparita(f)


def in_mezzo(f, destro=False): g = ora(f); qui.clic(g["x"] + g["w"] // 2, g["y"] + g["h"] // 2, destro)


def appunti(t=None):
    """Legge gli appunti di questo computer, o ci mette [t]."""
    c = (["powershell", "-NoProfile", "-Command", "Get-Clipboard" if t is None else f"Set-Clipboard '{t}'"] if WIN
         else ["pbpaste" if t is None else "pbcopy"] if MAC else ["xclip", "-selection", "clipboard", "-o" if t is None else "-i"])
    # xclip resta acceso a tenere il testo, e chi leggesse la sua uscita non finirebbe mai; pbcopy senza lingua sbaglia gli accenti
    r = subprocess.run(c, input=(t or "").encode(), stdout=subprocess.PIPE if t is None else subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                       env={**os.environ, "LC_ALL": "en_US.UTF-8"}, timeout=30)
    return (r.stdout or b"").decode("utf-8", "replace").strip()


def letto(nome):
    """Quello che un comando ha lasciato in un file, vuoto se non c'è. La PowerShell di Windows scrive in UTF-16."""
    f = LAVORO / f"{nome}.txt"; b = f.read_bytes() if f.exists() else b""
    return b.decode("utf-16" if b[:2] == b"\xff\xfe" else "utf-8", "replace").strip()


def numero(c, nome):
    """L'ultimo numero scritto da quel comando, o 0."""
    comando(f"{c} > {nome}.txt"); return aspetta(lambda: int(letto(nome).split()[-1]), 10) or 0


def shell(nome): return numero("echo $PID" if WIN else "echo $$", nome)  # dice quale scheda riceve davvero i tasti
def colonne(nome): return numero("echo $Host.UI.RawUI.WindowSize.Width" if WIN else "stty size", nome)


def finita(p):
    """Se quel programma non gira più, anche se era di un altro utente."""
    r = subprocess.run(["tasklist", "/nh", "/fi", f"PID eq {p}"] if WIN else ["ps", "-p", str(p), "-o", "stat="], capture_output=True, text=True, errors="replace", timeout=30).stdout
    return f" {p} " not in r if WIN else r.strip()[:1] in ("", "Z")


def pronta(f=None):
    """La shell esegue quello che si scrive: va nella cartella della prova e ci lascia un segno. Appena aperta può metterci un po'.
    Con [f], se non arriva niente, clicca nel terminale: sul Mac può non avere ancora la tastiera, e non deve cadere anche tutto il resto."""
    (LAVORO / "pronta.txt").unlink(missing_ok=True)
    for _ in range(3):
        comando(f'cd "{LAVORO}"'); comando("echo pronta > pronta.txt")
        if aspetta(lambda: letto("pronta") == "pronta", 8): return True
        if f: in_mezzo(f)


def schede(f):
    """I nomi delle schede in vista, da sinistra: li dicono i loro pulsanti per scollegarsi. Il numero non riparte da 1 quando una finestra si riapre."""
    return re.findall(r"^Scollega, (#\d+ .+)$", qui.testo(f), re.M)


def comandi():
    f = apri("--terminal"); c = qui.aspetta_nome(f, "Diretto", 40, parte=True); qui.ritrai("terminale-01-aperto", f)
    esito("terminale: si apre e si collega", c, f["titolo"])
    va = pronta(); esito("terminale: si scrive subito, senza cliccarci dentro", va)
    if not va: in_mezzo(f); va = pronta()
    if not esito("terminale: un comando lascia il suo file sull'altro computer", va and (not DUE or (LAVORO / "pronta.txt").owner() == "ospite"), LAVORO):
        return qui.ritrai("terminale-02-comandi", f)
    for _ in range(3):  # la tastiera finta di Linux ogni tanto raddoppia una lettera: anche nel nome del file
        comando("echo perché-così-più > accenti.txt")
        if va := aspetta(lambda: letto("accenti") == "perché-così-più", 6): break
    esito("terminale: le lettere accentate arrivano intere", va, letto("accenti"))
    appunti("echo àèìòù > incolla.txt"); in_mezzo(f, destro=True); time.sleep(1); qui.tasto("Return")
    esito("terminale: il tasto destro incolla", aspetta(lambda: letto("incolla") == "àèìòù", 10), letto("incolla"))
    comando("echo riga >> ripeti.txt"); time.sleep(1); qui.tasto("Up"); qui.tasto("Return")
    esito("terminale: freccia su ripete l'ultimo comando", aspetta(lambda: letto("ripeti").split() == ["riga", "riga"], 10), letto("ripeti").split())
    comando("sleep 40"); time.sleep(2); qui.tasto("ctrl+c"); time.sleep(1)
    qui.tasto("Return"); comando("echo dopo > dopo.txt")  # sul Mac quello che si scrive può portarsi dietro il Ctrl di prima: un tasto senza glielo toglie
    if not esito("terminale: Ctrl+C ferma il comando in corso", aspetta(lambda: letto("dopo") == "dopo", 15)): time.sleep(25)
    qui.ritrai("terminale-02-comandi", f)
    if DUE: base.la.foto("terminale-03-di-la")
    s = shell("chiusa"); via = chiudi(f)
    esito("terminale: chiusa la finestra finisce anche la sua shell", via and s and aspetta(lambda: finita(s), 15), (via, s))
    esito("terminale: chiusa la finestra del terminale resta quella principale", principale())


def piu_schede():
    f = apri("--terminal"); pronta(f); prima = shell("prima"); qui.premi(f, "Nuova scheda"); time.sleep(3)
    pronta(f); seconda = shell("seconda"); nomi = schede(f); qui.ritrai("terminale-04-due-schede", f)
    if not esito("terminale: il + apre un'altra scheda con un'altra shell", len(nomi) == 2 and prima and seconda not in (0, prima), (nomi, prima, seconda)): return
    qui.premi(f, nomi[0]); time.sleep(1); s = shell("tornata"); t = ora(f)["titolo"]
    esito("terminale: un clic su una scheda riporta alla sua shell", s == prima, (prima, s))
    esito("terminale: cambiata scheda, nel titolo resta il nome del computer", not re.search(r"_\d+ - ", t), t)

    larghe = colonne("larghe"); qui.misura(f, 30, 40, 460, 640); g = ora(f); strette = colonne("strette"); qui.ritrai("terminale-05-stretta", f)
    esito("terminale: la finestra si stringe a 460 per 640", (g["w"], g["h"]) == (460, 640), (g["w"], g["h"]))
    # 46: i margini del testo, 22 per parte, e il bordo della finestra
    esito("terminale: quando si stringe la shell sa le colonne nuove", larghe and abs(strette / larghe - (460 - 46) / (900 - 46)) < .1, (larghe, strette))
    qui.premi(f, "Altri collegamenti aperti"); qui.ritrai("terminale-06-altre-schede", f); qui.premi(f, nomi[1]); time.sleep(1); s = shell("dal_menu")
    if not esito("terminale: da stretta il menu porta all'altra scheda", s == seconda, (seconda, s)): qui.tasto("Escape")

    qui.misura(f, 30, 40, 900, 680); qui.premi(f, "Scollega, " + nomi[1])
    esito("terminale: chiusa una scheda finisce la sua shell e non l'altra", aspetta(lambda: finita(seconda), 15) and not finita(prima) and schede(f) == nomi[:1], schede(f))
    qui.premi(f, "Scollega, " + nomi[0]); esito("terminale: chiusa l'ultima scheda si chiude la finestra", sparita(f))


def perche(f):
    """Un clic su «Tieni aperto» che non si vede: perso, o l'app lo esegue in ritardo? E intanto che cosa la tiene ferma."""
    qui.foto(f"terminale-07b-schermo-{len(esiti)}")
    if not MAC: return
    subprocess.run(["sample", str(f["pid"]), "1", "-file", str(FOTO / f"clic-perso-{len(esiti)}.txt")], capture_output=True, timeout=60); t = time.time()
    di("   clic perso: acceso da solo", bool(aspetta(lambda: acceso(qui.trova(f, TIENI)), 25, .5)), "dopo altri", round(time.time() - t), "secondi")


def resta_aperto():
    f = apri("--terminal"); pronta(f); prima = shell("lasciata"); qui.premi(f, TIENI); time.sleep(1)
    if not esito("terminale: un clic accende «Tieni aperto»", acceso(qui.trova(f, TIENI))): perche(f)
    qui.ritrai("terminale-07-tieni-aperto", f); via = chiudi(f); time.sleep(3)
    esito("terminale: con «Tieni aperto» la finestra si chiude e la shell no", via and prima and not finita(prima), (via, prima))
    f = apri("--terminal"); pronta(f); s = shell("ritrovata"); qui.ritrai("terminale-08-ritrovato", f)
    esito("terminale: ricollegandosi si ritrova la stessa shell", prima and s == prima, (prima, s))
    qui.premi(f, TIENI); time.sleep(1); chiudi(f)
    esito("terminale: spento «Tieni aperto» la shell finisce", s and aspetta(lambda: finita(s), 15), s)


def libere(n):
    """[n] porte che adesso non usa nessuno."""
    prese = [socket.create_server((IP, 0)) for _ in range(n)]; porte = [s.getsockname()[1] for s in prese]
    for s in prese: s.close()
    return porte


def accendi(p):
    """Un piccolo sito sull'altro computer, a quella porta. Rende come spegnerlo."""
    s = subprocess.Popen([*(["sudo", "-u", "ospite"] if DUE else []), sys.executable, "-m", "http.server", str(p), "--bind", IP], cwd=LAVORO, stdout=log, stderr=log)
    aspetta(lambda: porta(p), 15)
    return lambda: subprocess.run(["sudo", "pkill", "-f", f"[h]ttp.server {p}"], timeout=10) if DUE else s.kill()


def scarica(p, nome="ciao.txt"): return urllib.request.urlopen(f"http://{IP}:{p}/{nome}", timeout=20).read()
def arriva(p): return aspetta(lambda: scarica(p) == PAGINA, 30)


def aggiungi(f, locale=None, remota=None, indirizzo=None):
    """Riscrive i campi dati e preme Aggiungi. Sul Mac i campi di testo non dicono il loro nome: lì vale l'ordine."""
    for i, t in enumerate((locale, indirizzo, remota)):
        if t is None: continue
        qui.premi(f, "", n=i, parte=True, ruolo="AXTextField") if MAC else qui.premi(f, CAMPI[i])
        for k in ["BackSpace"] * 5 if MAC else ["ctrl+a", "BackSpace"]: qui.tasto(k)  # sul Mac, dopo Cmd+A, quello che si scrive non arriva
        qui.scrivi(str(t))
    if indirizzo: qui.ritrai("terminale-14b-campi-scritti", f); di("   finestre:", [(x["titolo"][-28:], x["x"], x["y"], x["w"], x["h"]) for x in qui.finestre()])
    qui.premi(f, "Aggiungi"); time.sleep(1)


def tunnel():
    di_la, di_qui, occupata = libere(3); spegni = accendi(di_la); altro = socket.create_server((IP, occupata))
    f = apri("--port-forward"); c = qui.aspetta_nome(f, "Aggiungi"); qui.ritrai("terminale-09-tunnel-vuoto", f)
    esito("terminale: si apre la finestra del tunnel", c, f["titolo"])
    aggiungi(f, "porta"); esito("terminale: una porta non prende lettere, e se manca lo dice", qui.aspetta_nome(f, "Scrivi le due porte", 5))
    aggiungi(f, 99999, di_la); no = qui.aspetta_nome(f, "La porta arriva fino a 65535", 5); qui.ritrai("terminale-10-porta-sbagliata", f)
    esito("terminale: una porta troppo grande è rifiutata", no)
    aggiungi(f, occupata); no = qui.aspetta_nome(f, f"La porta {occupata} non è libera su questo computer: scegline un'altra", 5); qui.ritrai("terminale-11-porta-occupata", f)
    esito("terminale: una porta già usata da un altro programma è rifiutata", no, occupata); altro.close()

    riga, copia = f"porta {di_la} dell'altro computer", f"Copia localhost:{di_qui}"
    aggiungi(f, di_qui); esito("terminale: il tunnel giusto entra nell'elenco", qui.aspetta_nome(f, riga, 8), riga)
    esito("terminale: dalla porta di qui si apre il sito dell'altro computer", arriva(di_qui), di_qui)
    esito("terminale: un file da 3 MB passa dal tunnel senza cambiare", aspetta(lambda: scarica(di_qui, "grosso.bin") == GROSSO, 30)); qui.ritrai("terminale-12-tunnel-aperto", f)
    di("   finestre:", [(x["titolo"][-28:], x["x"], x["y"], x["w"], x["h"]) for x in qui.finestre()])
    if MAC: time.sleep(8)  # chi riceve, sullo stesso Mac, si apre adesso, passa davanti e si prende clic e tastiera (visto con una spia il 2/1/2027)
    appunti("vuoto"); qui.premi(f, copia); qui.foto("terminale-12b-copiato"); time.sleep(1); t = appunti(); esito("terminale: Copia mette negli appunti l'indirizzo da aprire", t == f"localhost:{di_qui}", t)
    aggiungi(f, di_qui, di_la); esito("terminale: la stessa porta due volte è rifiutata", qui.aspetta_nome(f, f"La porta {di_qui} è già nell'elenco", 5))
    qui.misura(f, 30, 40, 460, 640); qui.ritrai("terminale-13-tunnel-stretto", f); g = ora(f); pp = [qui.trova(f, n) for n in ("Aggiungi", copia, "Togli questo tunnel")]
    no, b = qui.trova(f, f"La porta {di_qui} è già nell'elenco"), pp[0]; esito("terminale: nel tunnel stretto l'errore sta fra le porte e l'indirizzo", no and b and no["y"] + no["h"] <= b["y"], (no, b))
    esito("terminale: nel tunnel stretto i pulsanti restano dentro la finestra", all(p and g["x"] <= p["x"] and p["x"] + p["w"] <= g["x"] + g["w"] for p in pp), g["w"])

    aperta, via = porta(di_qui), chiudi(f)
    esito("terminale: chiusa la finestra del tunnel si chiude la porta", aperta and via and aspetta(lambda: not porta(di_qui), 10), (aperta, via))
    f = apri("--port-forward"); esito("terminale: riaperta la finestra il tunnel c'è ancora e funziona", arriva(di_qui)); qui.ritrai("terminale-14-tunnel-ripreso", f)
    aperta = porta(di_qui); time.sleep(8 if MAC else 0); qui.premi(f, "Togli questo tunnel")  # si è riaperto anche chi riceve
    esito("terminale: tolto il tunnel si chiude la porta", aperta and aspetta(lambda: not porta(di_qui), 10) and not qui.trova(f, riga), aperta)
    chiudi(f); spegni()


def sito_spento():
    di_la, di_qui = libere(2); spegni = accendi(di_la); f = apri("--port-forward"); riga = f"arriva a {IP}, porta {di_la}"
    aggiungi(f, di_qui, di_la, IP); esito("terminale: il tunnel verso un indirizzo dice dove arriva", qui.aspetta_nome(f, riga, 8), riga)
    esito("terminale: il tunnel verso un indirizzo funziona", arriva(di_qui))
    spegni(); aspetta(lambda: not porta(di_la), 10)
    aspetta(lambda: scarica(di_qui), .1)  # una richiesta sola, che non può riuscire
    suo = lambda: next((p for p in qui.pezzi(f) if p["nome"] == "Chiudi" and p["y"] > ora(f)["y"] + 44), None)  # il pulsante dell'avviso: nei primi 44 c'è quello della finestra
    b = aspetta(suo, 15); qui.ritrai("terminale-15-servizio-spento", f)
    esito("terminale: se di là il sito è spento la finestra lo dice", b)
    avviso = next((r for r in qui.testo(f).split("\n") if str(di_la) in r and " " in r and not r.startswith(("porta ", "arriva a "))), "")  # nomina la porta che non risponde
    if esito("terminale: quell'avviso lo legge anche un lettore di schermo", avviso, avviso): esito("terminale: quell'avviso dice che manca il programma, non il computer", f"Sulla porta {di_la} dell'altro computer non risponde nessun programma" in avviso, avviso)
    if b: qui.clic(b["x"] + b["w"] // 2, b["y"] + b["h"] // 2); time.sleep(1)
    esito("terminale: chiuso l'avviso il tunnel resta nell'elenco", b and qui.trova(f, riga) and not suo())
    qui.premi(f, "Togli questo tunnel"); chiudi(f)  # l'elenco è ricordato: chi viene dopo lo ritroverebbe


def ascoltano(p):
    """Quanti ascoltano su quella porta di questo computer."""
    r = subprocess.run(["netstat", "-ano", "-p", "TCP"] if WIN else ["ss", "-Htln", f"sport = :{p}"], capture_output=True, text=True, errors="replace", timeout=30).stdout
    return sum(f":{p} " in x and "LISTENING" in x for x in r.split("\n")) if WIN else len(r.split("\n")) - 1


def computer_spento():
    """L'altro computer sparisce: il tunnel lo dice e aspetta; «Riprova» non deve lasciare la porta aperta dopo averlo tolto."""
    if MAC: return  # lì chi riceve è la stessa app che si collega
    from tappe_sessione import servizio
    di_la, di_qui = libere(2); spegni = accendi(di_la); f = apri("--port-forward"); riga = f"porta {di_la} dell'altro computer"
    aggiungi(f, di_qui, di_la); esito("terminale: finché l'altro computer c'è il tunnel funziona", arriva(di_qui) and ascoltano(di_qui) == 1, ascoltano(di_qui))
    servizio(False); aspetta(lambda: not porta(21118), 20); aspetta(lambda: scarica(di_qui), .1)  # una richiesta sola
    va = qui.aspetta_nome(f, "Collegamento interrotto", 20); time.sleep(12); qui.ritrai("terminale-16-computer-spento", f); resta = qui.trova(f, "Collegamento interrotto"); t = qui.testo(f)
    esito("terminale: se l'altro computer sparisce il tunnel lo dice e aspetta", va and resta and "Riprovo tra" not in t, t[:300].replace("\n", " | "))
    esito("terminale: e dice perché", f"{IP}:21118 non risponde" in t)
    servizio(True); aspetta(lambda: porta(21118), 60); time.sleep(3); qui.premi(f, "Riprova"); time.sleep(2)
    esito("terminale: tornato l'altro computer, dopo «Riprova» il tunnel funziona", arriva(di_qui) and qui.trova(f, riga))
    esito("terminale: dopo «Riprova» ad ascoltare è sempre uno solo", ascoltano(di_qui) == 1, ascoltano(di_qui)); qui.ritrai("terminale-17-dopo-riprova", f)
    qui.premi(f, "Togli questo tunnel"); esito("terminale: tolto dopo «Riprova», la porta si chiude davvero", aspetta(lambda: not porta(di_qui), 10), ascoltano(di_qui))
    chiudi(f); spegni()


def prova():
    LAVORO.mkdir(exist_ok=True); LAVORO.chmod(0o777)  # ci scrive l'altro utente
    (LAVORO / "ciao.txt").write_bytes(PAGINA); (LAVORO / "grosso.bin").write_bytes(GROSSO); apri_app()
    for parte in (comandi, piu_schede, resta_aperto, tunnel, sito_spento, computer_spento):
        try: parte()
        except Exception:
            traceback.print_exc(file=sys.stdout); nome = parte.__name__.replace("_", " ")
            esito(f"terminale: {nome} arriva in fondo", False, "interrotta"); qui.foto(f"terminale-errore-{nome}")
        if not principale() or any(map(collegamento, qui.finestre())): apri_app()  # la parte dopo comincia con la sola finestra principale
