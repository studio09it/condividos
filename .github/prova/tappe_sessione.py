"""Il collegamento allo schermo usato come una persona: barra, menu, mouse e tastiera, appunti, chat, misure, caduta e chiusura.
Su Windows e Mac l'altro computer è questo stesso: si passa subito a «Guarda» e il puntatore resta su barra, menu e bordi."""
from base import *
import base
from PIL import Image, ImageChops, ImageFilter, ImageStat

NOME = socket.gethostname().split(".")[0].lower()
POSTO = 20, 160, 1280, 720  # a sinistra: in alto a destra la finestra di chi riceve sta sopra a tutte
COMANDI = "Usa", "Guarda", "Azioni", "Schermo", "Tastiera", "Chat", "Registra", "Schermo intero", "Nascondi la barra", "Scollega"
SEGNI = "Perché NO? Così è: 100% (à ù ò ì é ç) £$&/=^*+-_;<>|"  # sulla tastiera italiana si fanno tutti senza AltGr
# questi «xdotool type» li fa con un AltGr finto (il tasto 92), che nessuna tastiera ha e che di là non arriva: «>» diventava «X». Si premono i tasti veri di quella italiana
VERI = {"<": "94", ">": "shift+94", "@": "108+47", "#": "108+48", "[": "108+34", "]": "108+35", "€": "108+26"}


def ora(f): return next((x for x in qui.finestre() if x["id"] == f["id"]), None)
def nomi(f): return set(qui.testo(f).split("\n"))


def collegata(n):
    """Dai nomi [n]: la barra si legge, aperta o chiusa, e sull'immagine non c'è il pannello di chi aspetta o è caduto."""
    return bool(n & {"Scollega", "Mostra i comandi"}) and not n & {"Annulla", "Riprova", "Riprova ora", "Collegato, aspetto l'immagine"}


def salvato(chiave, valore):
    """La scelta è finita davvero nel file di quel computer, non è solo disegnata."""
    f = CONF / "peers" / f"{IP}.toml"
    return bool(aspetta(lambda: re.search(rf"^{chiave} = ['\"]?{valore}\b", f.read_text(encoding="utf-8"), re.M), 6))


def immagine(s):
    """La finestra com'è adesso, da misurare e non da guardare."""
    qui.foto("misura", s); f = FOTO / "misura.png"
    with Image.open(f) as i: i = i.convert("RGB")
    f.unlink(); return i


def di_la(s):
    """Dove si vede lo schermo dell'altro computer, dal suo sfondo #1F5A7A: x, y, larghezza e altezza sullo schermo di qui, e quanta finestra copre."""
    m = [c.point(lambda v, b=b: 255 * (abs(v - b) < 17)) for c, b in zip(immagine(s).split(), (0x1F, 0x5A, 0x7A))]
    m = ImageChops.darker(ImageChops.darker(m[0], m[1]), m[2]).filter(ImageFilter.MinFilter(3))  # i puntini sparsi non contano
    x, y, a, b = m.getbbox() or (0, 0, 1, 1); s = ora(s)
    return s["x"] + x, s["y"] + y, a - x, b - y, ImageStat.Stat(m).mean[0] / 255


def vede(s):
    """È arrivata l'immagine vera: su Linux c'è lo sfondo blu dell'altro schermo, altrove almeno non è tutta nera."""
    if DUE: return di_la(s)[4] > .1
    i = immagine(s).convert("L"); w, h = i.size
    return ImageStat.Stat(i.crop((w // 10, h // 4, w * 9 // 10, h * 9 // 10))).stddev[0] > 4


def scelto(s, voce):
    """La voce scelta ha i colori al contrario di «Scelgo io», che qui non si sceglie mai. Si guarda la foto perché sul Mac Flutter non dice al sistema che cosa è scelto."""
    i, f = immagine(s).convert("L"), ora(s); k = i.width / f["w"]
    def fondo(q):
        x, y = q["x"] - f["x"], q["y"] - f["y"]
        return ImageStat.Stat(i.crop(tuple(int(v * k) for v in (x, y, x + q["w"], y + q["h"])))).median[0]
    return abs(fondo(qui.trova(s, voce)) - fondo(qui.trova(s, "Scelgo io"))) > 80


def punto(r, x, y):
    """Il punto x, y dell'altro schermo (1440x900) come si vede qui, nel rettangolo [r] di di_la. Si conta dal basso: in alto c'è la barra."""
    k = r[2] / 1440; return r[0] + x * k, r[1] + r[3] - (900 - y) * k


def puntatore():
    r = subprocess.run(["xdotool", "getmouselocation"], env={**os.environ, "DISPLAY": ":98"}, capture_output=True, text=True, timeout=5).stdout
    return [int(n) for n in re.findall(r"[xy]:(\d+)", r)]


def vicino(x, y): return max(abs(a - b) for a, b in zip(puntatore(), (x, y))) <= 8


def scrive(r, riga, nome):
    """Scrive [riga] nel terminale dell'altro computer facendola finire in /tmp/[nome]: rende quello che ci è arrivato davvero."""
    f = pathlib.Path("/tmp", nome)
    qui.clic(*punto(r, 500, 500)); qui.tasto("ctrl+c")  # via quello che può essere rimasto a metà da prima
    for t in filter(None, re.split(f"([{re.escape(''.join(VERI))}])", f"echo '{riga}' > {f}")): qui.tasto(VERI[t]) if t in VERI else qui.scrivi(t)
    qui.tasto("Return")
    return aspetta(lambda: f.read_text(encoding="utf-8").strip(), 6)


def appunti(schermo, testo=None):
    """Legge gli appunti di uno schermo, o ci mette [testo]: allora xclip resta in vita per darli, e non deve tenere aperta nessuna uscita."""
    r = subprocess.run(["xclip", "-selection", "clipboard", "-o" if testo is None else "-i"], input=testo, env={**os.environ, "DISPLAY": schermo},
                       stdout=subprocess.PIPE if testo is None else subprocess.DEVNULL, stderr=subprocess.DEVNULL, encoding="utf-8", timeout=5)
    return r.stdout


def chi_riceve(p):
    """La finestra di chi riceve: è di un altro processo."""
    return next((f for f in base.la.finestre() if f["pid"] != p["pid"] and f["w"] > 100 and f["x"] > -30000), None)


def servizio(su):
    """Spegne o riaccende quello che sull'altro computer riceve i collegamenti."""
    if WIN:
        c = "Start-Service CondividOS" if su else "Stop-Service CondividOS -Force; Get-CimInstance Win32_Process | ? { $_.Name -eq 'CondividOS.exe' -and $_.CommandLine -match '--server' } | % { Stop-Process -Id $_.ProcessId -Force }"
        return subprocess.run(["powershell", "-NoProfile", "-Command", c], capture_output=True, timeout=90)
    # con l'inizio e la fine: se no prende anche dbus-run-session, che ha tutto il comando di avvio nel suo nome
    if not su: return subprocess.run(["sudo", "pkill", "-u", "ospite", "-f", "^/usr/bin/rustdesk --server$"], timeout=10)
    n = subprocess.run(["pgrep", "-u", "ospite", "-f", "^/usr/bin/python3 /tmp/ospite/servo.py"], capture_output=True, text=True, timeout=10).stdout.split()[0]
    amb = subprocess.run(["sudo", "cat", f"/proc/{n}/environ"], capture_output=True, text=True, timeout=10).stdout.split("\0")[:-1]  # schermo, casa e D-Bus di prova.py
    subprocess.Popen(["sudo", "-u", "ospite", "env", "-i", *amb, *(f"{a}={b}" for a, b in STALLO.items()), EXE, "--server"], cwd="/tmp", stdin=subprocess.DEVNULL, stdout=log, stderr=log)


def via(s):
    """Niente menu aperti e barra in vista. Con un menu aperto quello che sta sotto non si legge: se c'è «Scollega» non ce ne sono."""
    for _ in range(5):
        n = nomi(s)
        if not collegata(n): qui.tasto("Escape")
        elif "Scollega" in n: return True
        else: qui.premi(s, "Mostra i comandi")


def menu(s, foto, *voci):
    """Dalla barra preme una voce dopo l'altra (menu, sottomenu, scelte), fotografa e rende quello che si legge. Il menu resta aperto."""
    via(s)
    for v in voci: qui.premi(s, v)
    time.sleep(.5)
    if foto: qui.ritrai("sessione-" + foto, s)
    return nomi(s)


def apri():
    """Un collegamento nuovo, pronto: al suo posto, barra fissata, «Usa» solo dove i computer sono due."""
    qui.muovi(2, 300)  # sopra l'immagine la barra si chiude da sola in 5 secondi, e su Windows e Mac il puntatore tornerebbe addosso alla prova
    s = collega()
    if not s or not aspetta(lambda: collegata(nomi(s)), 30): return s
    qui.davanti(s); qui.misura(s, *POSTO); MAC and qui.misura(s, *POSTO)  # coi nomi accesi il Mac, se cambia la grandezza, la lascia dov'era: ci va la seconda volta
    via(s)
    qui.premi(s, "Usa" if DUE else "Guarda")
    if "Tieni aperta la barra" in nomi(s): qui.premi(s, "Tieni aperta la barra")  # la volta dopo è già fissata
    qui.muovi(2, 300); time.sleep(1)
    return ora(s)


def pronta(s):
    """La finestra del collegamento davanti e senza menu; se il passo prima l'ha chiusa o lasciata male, una nuova."""
    if s and ora(s):
        qui.davanti(s)
        if via(s): return ora(s)
        if ora(s): qui.chiudi(s)
    return apri()


def aperta(p, s):
    va = s and aspetta(lambda: vede(s), 15); qui.ritrai("sessione-01-aperta", s)
    if not esito("sessione: si apre la finestra del collegamento", s, s and (s["titolo"], s["w"], s["h"])): return
    n = nomi(s); schede = [r for r in n if r.startswith("Scollega, ")]
    esito("sessione: la barra ha tutti i comandi", set(COMANDI) <= n, sorted(set(COMANDI) - n))
    esito("sessione: la scheda porta il nome dell'altro computer", any(r.lower().startswith(f"scollega, {NOME}") for r in schede), schede)
    esito("sessione: si vede lo schermo dell'altro computer", va and collegata(n))
    if not DUE: return esito("sessione: «Guarda» si salva per quel computer", salvato("view_only", "true"))
    _, _, w, h, _ = di_la(s); esito("sessione: lo schermo di là si vede tutto intero", abs(w / h - 1440 / 900) < .05, (w, h))


def menu_in_barra(p, s):
    for foto, strada, voce in (("02-azioni", ("Azioni",), "Scambia file"), ("03-schermo", ("Schermo",), "Avanzate"),
                               ("04-schermo-avanzate", ("Schermo", "Avanzate"), "Indietro: Avanzate"), ("05-tastiera", ("Tastiera",), "Mostra il mio puntatore"),
                               ("06-tastiera-tasti", ("Tastiera", "Se i tasti non arrivano bene"), "Indietro: Se i tasti non arrivano bene")):
        esito(f"sessione: si apre il menu {', '.join(strada)}", voce in menu(s, foto, *strada))
    menu(s, None, "Schermo", "Avanzate", "Mostra i dati del collegamento"); via(s)
    def codec():
        for q in qui.pezzi(s):
            r = [t for t in f"{q['nome']}\n{q['valore']}".split("\n") if t]  # sul Mac i testi stanno nel valore
            if r[:1] == ["Codec"] and r[-1] not in ("Codec", "-"): return r[-1]
    va = aspetta(codec, 10); qui.ritrai("sessione-07-dati", s); esito("sessione: i dati del collegamento hanno valori veri", va, va)
    qui.premi(s, "Togli i dati del collegamento"); esito("sessione: i dati del collegamento si tolgono", aspetta(lambda: "Togli i dati del collegamento" not in nomi(s), 5))


def scelte(p, s):
    prima = DUE and di_la(s)[2]
    menu(s, None, "Schermo", "Nitida", "Reale"); via(s); menu(s, "08-scelte", "Schermo")  # «Reale» per ultima: aggiunge una riga e sposta quelle sotto
    for voce, chiave, valore in (("Reale", "view_style", "original"), ("Nitida", "image_quality", "best")):
        esito(f"sessione: «{voce}» resta scelta riaprendo il menu", scelto(s, voce))
        esito(f"sessione: «{voce}» si salva per quel computer", salvato(chiave, valore))
    via(s); qui.ritrai("sessione-09-reale", s)
    if DUE: dopo = di_la(s)[2]; esito("sessione: con «Reale» lo schermo di là si ingrandisce", dopo > prima + 100, (prima, dopo))
    menu(s, None, "Schermo", "Adatta"); via(s)


def tastiera(p, s):
    if not DUE: return
    r = di_la(s)
    qui.muovi(*punto(r, 700, 300)); esito("sessione: il puntatore di là segue quello di qui", aspetta(lambda: vicino(700, 300), 5), puntatore())
    for riga, nome, cosa in (("ciao", "dalla-tastiera", "quello che si scrive arriva nel terminale di là"), (SEGNI, "con-accenti", "arrivano giusti maiuscole, simboli e accenti"),
                             ("@ # [] €", "con-altgr", "arrivano i segni fatti con AltGr")):
        t = scrive(r, riga, nome); esito(f"sessione: {cosa}", t == riga, repr(t))
    base.la.foto("sessione-10-scritto-di-la")
    qui.premi(s, "Guarda"); time.sleep(1)
    t = scrive(r, "non deve arrivare", "solo-guarda"); esito("sessione: con «Guarda» i tasti non arrivano", not t, repr(t))
    qui.muovi(*punto(r, 900, 300)); time.sleep(1); esito("sessione: con «Guarda» il puntatore di là sta fermo", not vicino(900, 300), puntatore())
    qui.premi(s, "Usa"); time.sleep(1)
    t = scrive(r, "di nuovo", "di-nuovo"); esito("sessione: tornando a «Usa» i tasti arrivano di nuovo", t == "di nuovo", repr(t))


def copia_incolla(p, s):
    if not DUE: return
    qua = os.environ["DISPLAY"]
    for verso, da, a in (("da qui a là", qua, ":98"), ("da là a qui", ":98", qua)):
        testo, letti = f"Appunti {verso}: così è\nseconda riga, 100% £", []
        time.sleep(2); appunti(da, testo)  # non appena ha finito l'altro verso: lì l'app ha appena scritto, e il 30/12 una copia fatta in quel momento si è persa
        va = aspetta(lambda: letti.append(appunti(a)) or letti[-1] == testo, 12)
        esito(f"sessione: gli appunti vanno {verso}", va, (letti[-1:], "in partenza", aspetta(lambda: [appunti(da)], 2)))


def chat(p, s):
    # il campo si preme accanto a «Invia»: sul Mac i campi di testo non dicono il loro nome. Due volte la stessa frase: lì il 30/12 una lettera si è persa per strada
    qui.premi(s, "Chat"); qui.premi(s, "Invia", dx=-60); qui.scrivi("ciao da qui, ciao da qui"); qui.tasto("Return")
    c = aspetta(lambda: chi_riceve(p), 15); va = c and base.la.aspetta_nome(c, "ciao da qui", 15, parte=True)
    base.la.ritrai("sessione-11-chat-di-la", c); esito("sessione: il messaggio della chat arriva a chi riceve", va, c and (c["w"], c["h"]))
    base.la.premi(c, "Invia", dx=-60); base.la.scrivi("ciao da là, ciao da là"); base.la.premi(c, "Invia"); qui.davanti(s)
    va = qui.aspetta_nome(s, "ciao da là", 15, parte=True); qui.ritrai("sessione-12-chat", s); esito("sessione: la risposta arriva qui", va, va and repr(va["nome"] or va["valore"]))
    qui.premi(s, "Chiudi la chat"); esito("sessione: la chat si chiude", aspetta(lambda: "Invia" not in nomi(s), 5))


def schermo_intero(p, s):
    f = ora(s)  # sul Mac il passaggio può durare tanto, e intanto la finestra manca dall'elenco
    qui.premi(s, "Schermo intero"); va = aspetta(lambda: ora(s)["w"] >= 1600 and ora(s)["h"] > f["h"] + 100); time.sleep(1)
    qui.ritrai("sessione-13-schermo-intero", s); esito("sessione: lo schermo intero riempie lo schermo", va, ora(s))
    torna = ora(s) and qui.premi(s, "Esci da schermo intero") and aspetta(lambda: all(abs(ora(s)[k] - f[k]) < 20 for k in "xywh")); time.sleep(1)
    esito("sessione: dallo schermo intero si torna alla finestra di prima", va and torna, ora(s))


def misure(p, s):
    qui.premi(s, "Nascondi la barra"); time.sleep(1); n = nomi(s)
    qui.ritrai("sessione-14-barra-nascosta", s); esito("sessione: la barra si nasconde", "Mostra i comandi" in n and "Scollega" not in n)
    qui.premi(s, "Mostra i comandi"); esito("sessione: la barra torna", qui.aspetta_nome(s, "Scollega", 5))
    for i, larga in enumerate((1000, 700, 440)):
        qui.misura(s, 20, 160, larga, 720); f = ora(s); qui.ritrai(f"sessione-{15 + 2 * i}-larga-{larga}", s)
        barra = [q for q in qui.pezzi(s) if q["w"] > 0 and {*COMANDI, "Altro"} & set(q["nome"].split("\n"))]
        fuori = [q["nome"] for q in barra if q["x"] < f["x"] or q["x"] + q["w"] > f["x"] + f["w"]]
        ci = {r for q in barra for r in q["nome"].split("\n")}
        if "Altro" in ci: ci |= menu(s, f"{16 + 2 * i}-altro-{larga}", "Altro"); via(s)
        manca = [c for c in COMANDI if c not in ci]
        esito(f"sessione: larga {larga}, i comandi si raggiungono tutti", abs(f["w"] - larga) < 20 and not manca and not fuori, f"larga {f['w']}, mancano {manca}, fuori {fuori}")
    esito("sessione: si apre il menu Altro, Tastiera", "Indietro: Tastiera" in menu(s, "21-altro-tastiera", "Altro", "Tastiera")); via(s)
    qui.misura(s, *POSTO)


def caduta(p, s):
    if MAC: return  # lì chi riceve è la stessa app che si collega
    servizio(False); esito("sessione: l'altro computer si è fermato", aspetta(lambda: not porta(21118), 20))
    va = qui.aspetta_nome(s, "Collegamento interrotto", 20); qui.ritrai("sessione-22-caduto", s); esito("sessione: si dice che il collegamento è caduto", va)
    esito("sessione: e dice fra quanto riprova da solo", aspetta(lambda: "Riprovo tra" in qui.testo(s), 8, .2), qui.testo(s)[:300].replace("\n", " | "))
    # riprova da sé, e «Riprova ora» serve a non aspettare
    bottone = lambda: next(iter({"Riprova ora", "Riprova"} & nomi(s)), None)
    time.sleep(6); va = aspetta(lambda: "Chiudi" in nomi(s) and bottone(), 40); qui.ritrai("sessione-23-da-riprovare", s)
    esito("sessione: poi si può riprovare o chiudere", va, " | ".join(sorted(nomi(s)))[:300])
    letti = set()
    def adesso(): n = nomi(s); letti.update(n); return n
    servizio(True); esito("sessione: l'altro computer è tornato", aspetta(lambda: adesso() and porta(21118), 60, .2))
    aspetta(lambda: collegata(adesso()), 3, .2); b = not collegata(adesso()) and bottone()  # può averlo già fatto da sé
    if b: qui.premi(s, b)
    esito("sessione: «Riprova» ricollega", aspetta(lambda: collegata(adesso()), 30, .2))
    esito("sessione: ricollegandosi lo dice", aspetta(lambda: adesso() and "Di nuovo collegato" in letti, 3, .2))  # si legge per poco più di 2 secondi
    va = aspetta(lambda: vede(s), 15); qui.ritrai("sessione-24-ricollegato", s); esito("sessione: si rivede lo schermo dell'altro computer", va)
    if DUE: t = scrive(di_la(s), "sono tornato", "dopo-la-caduta"); esito("sessione: dopo la caduta si scrive ancora di là", t == "sono tornato", repr(t))


def chiusura(p, s):
    qui.premi(s, "Scollega"); esito("sessione: «Scollega» chiude la finestra", aspetta(lambda: not ora(s), 10))
    if DUE: esito("sessione: «Scollega» chiude davvero il collegamento", aspetta(lambda: not subprocess.run(["ss", "-Htn", "state", "established", "sport = :21118"], capture_output=True, text=True, timeout=5).stdout.strip(), 10))
    s = apri(); lancia("--connect", IP, "--password", PW); time.sleep(5); qui.ritrai("sessione-25-riaperta", s)
    sue = [f for f in qui.finestre() if f["pid"] == p["pid"] and f["id"] != p["id"]]; schede = [q["nome"] for q in qui.pezzi(s) if q["nome"].startswith("Scollega, ")]
    esito("sessione: richiamare lo stesso computer non apre un'altra scheda", len(sue) == len(schede) == 1, (len(sue), schede))
    qui.premi(s, "Scollega, ", parte=True); esito("sessione: la × della scheda chiude la finestra", aspetta(lambda: not ora(s), 10))


def prova():
    if DUE:  # la stessa tastiera italiana di qua e di là
        for d in (os.environ["DISPLAY"], ":98"): subprocess.run(["setxkbmap", "-display", d, "it"], timeout=10)
    p = s = None
    for passo in (aperta, menu_in_barra, scelte, tastiera, copia_incolla, chat, schermo_intero, misure, caduta, chiusura):
        try:
            if not (p and ora(p)) or s and not ora(s):  # una delle due è sparita: da capo, senza ricordarsi che era a schermo intero
                p, s = apri_app(), None; (CONF / "peers" / f"{IP}.toml").unlink(missing_ok=True)
            s = pronta(s); passo(p, s)
        except Exception:
            traceback.print_exc(file=sys.stdout); esito(f"sessione: {passo.__name__} arriva in fondo", False, "interrotto")
            qui.foto(f"sessione-errore-{passo.__name__}")
