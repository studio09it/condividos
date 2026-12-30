"""Lo scambio dei file, dalla finestra vera. Quello che conta si guarda sui dischi dei due computer, non sullo schermo."""
from base import *
import base

DOVE = {"qui": CASA / "prova-qui", "la": (pathlib.Path("/home/ospite") if DUE else CASA) / "prova-la"}
FUORI = {l: d.with_name("prova-fuori-" + l) for l, d in DOVE.items()}  # dove portano i collegamenti: il file lì dentro non si deve perdere
DETTO = {"qui": "qui", "la": "di là"}
MISURA = (10, 40, 1300, 900)  # su Windows e Mac lascia libero l'angolo in alto a destra, dove sta la finestra di chi riceve
TUTTO = "cmd+a" if MAC else "ctrl+a"
NASCOSTO = ".segreto.txt"

# nome: (testo oppure quanti byte, da quanti giorni). enorme.bin: ne passano al massimo 128 MB al secondo, meno finirebbe prima di fermarlo
ANCHE = {"con-collegamento/normale.txt": ("si butta", 0), NASCOSTO: ("nascosto", 0)}
FILE = {"qui": {"alfa.txt": ("prima versione", 0), "vuoto.txt": ("", 1), "nota con spazi.txt": ("spazi", 2), "perché è così.txt": ("lettere con accenti", 3),
                "festa \U0001F389.txt": ("una faccina", 4), "grande.bin": (40 << 20, 5), "enorme.bin": (3 << 30, 6), "carte/uno.txt": ("uno", 0), "carte/dentro/due.txt": ("due", 0),
                **{f"carte/dentro/piccolo {n}.txt": (str(n), 7) for n in range(12)}},  # tanti: se la data si perde, si perde solo ogni tanto
        "la": {"raccolta/primo.txt": ("primo", 0), "raccolta/sotto cartella/secondo à.txt": (5000, 0), "raccolta/sotto cartella/niente.txt": ("", 0), "raccolta/vuota/": ("", 0),
               "cambiami.txt": ("cambiami", 0), "via.txt": ("via", 0)}}
SOLI = [n for n in FILE["qui"] if "/" not in n]  # dal più recente
INVIATI = ["alfa.txt", "vuoto.txt", "perché è così.txt", "festa \U0001F389.txt", "grande.bin", "carte"]

PREPARA = r'''
import json, os, pathlib, shutil, subprocess, sys, time
radice, fuori, win = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.platform == "win32"
for p in (radice, fuori): shutil.rmtree(p, True); p.mkdir()
(fuori / "DA-NON-PERDERE.txt").write_text("sono ancora qui")
for nome, (cosa, giorni) in json.loads(sys.argv[3]).items():
    f = radice / nome; f.parent.mkdir(parents=True, exist_ok=True)
    if nome.endswith("/"): f.mkdir(); continue
    if isinstance(cosa, str): f.write_bytes(cosa.encode())
    elif cosa < 1 << 30: f.write_bytes(os.urandom(cosa))
    elif win: subprocess.run(["fsutil", "file", "createnew", str(f), str(cosa)], check=True, capture_output=True)
    else: f.touch(); os.truncate(f, cosa)
    os.utime(f, (time.time() - giorni * 86400,) * 2)
for nome in ("con-collegamento/ponte", "scorciatoia"):
    if win: subprocess.run(["cmd", "/c", "mklink", "/J", str(radice / nome), str(fuori)], check=True, capture_output=True)
    else: (radice / nome).symlink_to(fuori, True)
if win: subprocess.run(["attrib", "+H", str(radice / ".segreto.txt")], check=True)
'''
GUARDA = r'''
import hashlib, json, os, sys, unicodedata
radice, c = sys.argv[1], {}
for dove, cartelle, file in os.walk(radice):
    for n in cartelle + file:
        p = os.path.join(dove, n); s = os.lstat(p); r = unicodedata.normalize("NFC", os.path.relpath(p, radice).replace(os.sep, "/"))
        if os.path.islink(p) or getattr(s, "st_file_attributes", 0) & 1024:  # le giunzioni di Windows per Python non sono collegamenti
            c[r] = "collegamento"
            if n in cartelle: cartelle.remove(n)
        elif os.path.isdir(p): c[r] = "cartella"
        else: c[r] = str(s.st_size) + ("" if s.st_size > 1 << 26 else " " + hashlib.sha256(open(p, "rb").read()).hexdigest())
print(json.dumps(c))
'''
DATE = "import json, os, sys; print(json.dumps([os.path.exists(n) and int(os.stat(n).st_mtime) for n in sys.argv[1:]]))"
METTI = "import os, sys; open(sys.argv[1], 'w').write(sys.argv[2]); os.utime(sys.argv[1], (1700000000,) * 2)"


# --- i dischi

def su(lato, codice, *arg):
    """Su Linux di là c'è un altro utente: la sua cartella la legge e la scrive solo lui."""
    chi = ["sudo", "-u", "ospite", "/usr/bin/python3"] if DUE and lato == "la" else [sys.executable]
    r = subprocess.run([*chi, "-c", codice, *map(str, arg)], capture_output=True, text=True, timeout=60, cwd="/")
    if r.returncode: raise RuntimeError(r.stderr[-300:])
    return r.stdout
def disco(lato, cartella=None):
    """{nome: "byte impronta", "cartella" o "collegamento"} di tutto quello che c'è, senza entrare nei collegamenti."""
    return json.loads(su(lato, GUARDA, cartella or DOVE[lato]))
def metti(lato, nome, testo): su(lato, METTI, DOVE[lato] / nome, testo)
def diversi(da, a, *nomi):
    """Cosa non torna fra i due dischi per questi nomi, con quello che hanno dentro, e i pezzi rimasti a metà. Chi riceve finisce un attimo dopo: si aspetta."""
    no = ["non si è potuto guardare"]
    def uguali():
        x, y = ({(n, v) for n, v in disco(l).items() if n.split("/")[0] in nomi or n.endswith((".download", ".digest"))} for l in (da, a))
        no[:] = sorted(x ^ y); return not no
    aspetta(uguali, 8); return no
def senza_data(da, a, *nomi):
    """Quali di questi file, arrivati, non hanno più la data che avevano."""
    file = [n for n in FILE[da] if n.split("/")[0] in nomi and n[-1] != "/"]
    prima, dopo = (json.loads(su(l, DATE, *(DOVE[l] / n for n in file))) for l in (da, a))
    return [n for n, p, d in zip(file, prima, dopo) if p != d]
def passati(): return int(disco("la").get("enorme.bin.download", "0").split()[0])


# --- la finestra

def voci(p): return [r for r in f"{p['nome']}\n{p['valore']}".split("\n") if r]  # sul Mac le scritte ferme stanno nel valore
def pezzi(fin, lato=None):
    """Quello che si vede: con [lato] solo quel pannello (nella finestra stretta ce n'è uno per volta). Il primo è la finestra."""
    r = [p for p in qui.pezzi(fin) if p["w"] > 0 and p["h"] > 0]
    if not lato or not r or r[0]["w"] < 760: return r
    mezzo = r[0]["x"] + r[0]["w"] / 2
    return [p for p in r if p["w"] < r[0]["w"] * .6 and (p["x"] + p["w"] / 2 < mezzo) == (lato == "qui")]
def scritte(fin): return {v for p in pezzi(fin) for v in voci(p)}
def velocita(fin): return [float(n.replace(".", "").replace(",", ".")) * 1024 ** "BKMG".index(u[0].upper()) for v in scritte(fin) for n, u in re.findall(r"^\d+%, ([\d.,]+)\s*(\w+)/s", v)]
def frase(fin, *testi, secondi=8):
    """Aspetta che si leggano tutti (di ognuno basta un pezzo) e rende tutto quello che si legge."""
    def ora(): s = scritte(fin); return all(any(t in v for v in s) for t in testi) and s
    return aspetta(ora, secondi)
def trova(fin, nome, lato=None, alto=0, parte=False):
    """Il più piccolo con quel nome. Dietro una finestrella si legge anche il resto: i suoi pulsanti sono gli unici alti 44."""
    q = [p for p in pezzi(fin, lato) if p["h"] >= alto and any(nome in v if parte else nome == v for v in voci(p))]
    return min(q, key=lambda p: p["w"] * p["h"], default=None)
def premi(fin, nome, lato=None, **k):
    p = aspetta(lambda: trova(fin, nome, lato, **k), 10)
    if not p: raise LookupError(f"non trovo {nome!r} ({DETTO.get(lato, 'in tutta la finestra')})")
    x, y = p["x"] + p["w"] // 2, p["y"] + p["h"] // 2; qui.scansa(fin, x, y); qui.clic(x, y)
def scrivi(fin, pulsante, testo, tutto=True):
    """Nella finestrella con quel pulsante, dove il campo ha già la tastiera; poi Invio."""
    if not aspetta(lambda: trova(fin, pulsante, alto=40), 8): raise LookupError(f"non si apre la finestrella con {pulsante!r}")
    time.sleep(.3)
    if tutto: qui.tasto(TUTTO)
    qui.scrivi(testo); qui.tasto("Return")
def vai_a(fin, lato, percorso):
    premi(fin, "Cambia cartella, ", lato, parte=True); premi(fin, "Scrivi il percorso"); scrivi(fin, "Vai", str(percorso))
def cartella(fin, lato): return next((v[17:] for p in pezzi(fin, lato) for v in voci(p) if v.startswith("Cambia cartella, ")), None)
def dentro(fin, lato, nome): return aspetta(lambda: cartella(fin, lato) == nome, 8)
def elenco(fin, lato):
    """{nome: quadratino da spuntare}, dall'alto."""
    return {v[7:]: p for p in sorted(pezzi(fin, lato), key=lambda p: p["y"]) for v in voci(p) if v.startswith("Scegli ") and p["w"] < 40}
def righe(fin, lato, *nomi):
    """Dove cliccare su quelle righe: sull'icona, lontano dal quadratino e dalla freccia."""
    def ci_sono():
        e = elenco(fin, lato); return all(n in e for n in nomi) and [(e[n]["x"] + 46, e[n]["y"] + e[n]["h"] // 2) for n in nomi]
    r = aspetta(ci_sono, 10)
    if not r: raise LookupError(f"non trovo {nomi} ({DETTO[lato]})")
    return r
def scegli(fin, lato, *nomi):
    """Un clic sulla riga del primo, che lascia tutto il resto, poi i quadratini degli altri."""
    for i, (x, y) in enumerate(righe(fin, lato, *nomi)): qui.clic(x - (29 if i else 0), y)
def doppio(x, y):
    """Due clic di mani.py distano più di mezzo secondo: non sarebbero un doppio clic."""
    qui.muovi(x, y); time.sleep(.3)
    if LINUX: mani._sh("xdotool", "click", "--repeat", "2", "--delay", "100", "1")
    for n in () if LINUX else (1, 2):
        if WIN: mani.u.mouse_event(2, 0, 0, 0, 0); time.sleep(.05); mani.u.mouse_event(4, 0, 0, 0, 0)
        else: mani._mouse(mani.Q.kCGEventLeftMouseDown, x, y, 0, n); mani._mouse(mani.Q.kCGEventLeftMouseUp, x, y, 0, n)
        time.sleep(.08)
    time.sleep(.4)
def manda(fin, lato, n=1): premi(fin, f"{'Invia' if lato == 'qui' else 'Ricevi'}, {n}", lato)
def finita(fin, n): return aspetta(lambda: {"Finito", f"{n} di {n}"} <= scritte(fin), 60)
def elimina(fin, lato, *frasi, foto=None):
    """Conferma solo se la domanda dice [frasi]: con una riga sbagliata si eliminerebbe la cosa sbagliata."""
    premi(fin, "Elimina", lato); s = frase(fin, *frasi)
    if foto: qui.ritrai(foto, fin)
    if not esito(f"file: la domanda è giusta, «{frasi[0]}» ({DETTO[lato]})", s): raise LookupError(f"la domanda non dice {frasi}")
    premi(fin, "Elimina", alto=40)
def comincia_enorme(fin):
    scegli(fin, "qui", "enorme.bin"); manda(fin, "qui")
    if not aspetta(lambda: passati() > 5 << 20, 20, .2): raise LookupError("l'invio di enorme.bin non comincia")
def passa_a(fin, lato):
    """Nella finestra stretta: due segmenti, o una tendina se il nome dell'altro computer non ci sta (sul Mac è lunghissimo)."""
    p = trova(fin, "Quale computer")
    if p: return qui.clic(p["x"] + (20 if lato == "qui" else p["w"] - 20), p["y"] + p["h"] // 2)
    premi(fin, "Quale computer: ", parte=True)  # aperto il menu, quello che ci sta sotto non si legge più
    p = aspetta(lambda: not trova(fin, "Quale computer: ", parte=True) and trova(fin, "Questo computer", parte=True), 8)
    qui.clic(p["x"] + p["w"] // 2, p["y"] + p["h"] // 2 + (0 if lato == "qui" else p["h"]))
def non_si_vedono(fin, *nomi):
    """Quali di questi comandi mancano, o escono dalla finestra."""
    r = pezzi(fin); f = r[0]
    sta = lambda p: f["x"] - 2 <= p["x"] and f["y"] - 2 <= p["y"] and p["x"] + p["w"] <= f["x"] + f["w"] + 2 and p["y"] + p["h"] <= f["y"] + f["h"] + 2
    return [n for n in nomi if not any(n in voci(p) and sta(p) for p in r)]


def avanti(fin):
    """Su Windows davanti() preme Alt: a una finestra che è già davanti toglierebbe la tastiera."""
    if not WIN or mani.u.GetForegroundWindow() != fin["id"]: qui.davanti(fin)
def chiudi(fin): qui.chiudi(fin) if MAC else premi(fin, "Chiudi")  # sul Mac il pulsante è del sistema
def chiusa(): return aspetta(lambda: not qui.finestra("Scambia file"), 8)
def pronta():
    """Si riparte sempre da qui: finestra davanti e larga, niente nella coda, aperte le due cartelle della prova."""
    fin = qui.finestra("Scambia file")
    if not (fin and aspetta(lambda: cartella(fin, "la"), 8)): apri_app(); fin = collega("--file-transfer")  # sparita, o rimasta senza collegamento: l'app da capo
    if not fin: raise LookupError("la finestra dei file non si apre")
    avanti(fin)
    if (fin["w"], fin["h"]) != MISURA[2:]:
        for _ in range(1 + MAC): qui.misura(fin, *MISURA)  # coi nomi accesi il Mac, se cambia la grandezza, la lascia dov'era: ci va la seconda volta
    s = scritte(fin); resto = next((n for n in ("Togli dall'elenco", "Togli", "Annulla") if n in s), None)
    if resto: premi(fin, resto)
    for lato, d in DOVE.items():
        if f"Cambia cartella, {d.name}" in s: continue
        vai_a(fin, lato, d)
        if not dentro(fin, lato, d.name): raise LookupError(f"{d} non si apre")
    return fin
def passo(f):
    """Un passo che cade si segna, si chiude quel che ha lasciato aperto, e si va avanti."""
    nome, inizio = f.__name__.replace("_", " "), time.time()
    try: f(pronta())
    except Exception as e:
        traceback.print_exc(file=sys.stdout); esito(f"file: {nome}, arriva in fondo", False, repr(e))
        qui.foto(f"file-errore-{f.__name__}"); qui.tasto("Escape"); qui.tasto("Escape")
    di(f"   {nome}: {time.time() - inizio:.0f} secondi")


# --- i passi

def navigazione(fin):
    esito("file: il percorso scritto a mano apre la cartella nei due pannelli", [cartella(fin, l) for l in DOVE] == ["prova-qui", "prova-la"])
    for lato, nome in (("qui", "carte"), ("la", "raccolta")):
        doppio(*righe(fin, lato, nome)[0]); esito(f"file: il doppio clic entra in una cartella ({DETTO[lato]})", dentro(fin, lato, nome))
    premi(fin, "Indietro", "la"); esito("file: Indietro torna alla cartella di prima (di là)", dentro(fin, "la", "prova-la"))
    premi(fin, "Apri dentro", "qui"); esito("file: la freccia accanto al nome entra", dentro(fin, "qui", "dentro"))
    premi(fin, "Cartella superiore", "qui"); esito("file: Cartella superiore sale di uno", dentro(fin, "qui", "carte"))
    premi(fin, "Cambia cartella, carte", "qui"); qui.ritrai("file-02-cambia-cartella", fin)
    premi(fin, "prova-qui"); esito("file: dal nome della cartella si sale a una di quelle sopra", dentro(fin, "qui", "prova-qui"))
    premi(fin, "Altro", "qui"); premi(fin, "Vai alla cartella personale"); esito("file: va alla cartella personale", dentro(fin, "qui", CASA.name))
    premi(fin, "Indietro", "qui"); esito("file: Indietro torna alla cartella di prima (qui)", dentro(fin, "qui", "prova-qui"))
    vai_a(fin, "la", DOVE["la"] / "non-esiste"); esito("file: un percorso sbagliato lo dice", frase(fin, "Non si apre: controlla com'è scritto"))
    qui.ritrai("file-03-percorso-sbagliato", fin); qui.tasto("Escape"); esito("file: e si resta dove si era", dentro(fin, "la", "prova-la"))


def elenco_e_ricerca(fin):
    ci = {l: {n for n in disco(l) if "/" not in n} - {NASCOSTO} for l in DOVE}
    for l in DOVE: visti = set(elenco(fin, l)); esito(f"file: si vede quello che c'è sul disco, senza i nascosti ({DETTO[l]})", visti == ci[l], visti ^ ci[l])
    scegli(fin, "qui", "carte")  # sul Mac, chiusa una finestrella dove si scriveva, la tastiera torna alla finestra solo con un clic: Esc non arriverebbe
    qui.clic(*righe(fin, "qui", "carte")[0], True); esito("file: il tasto destro dice cosa si può fare", frase(fin, "Apri carte", "Invia", "Rinomina", "Elimina")); qui.tasto("Escape")

    for detto, attesi in (("mostra i file nascosti", ci["la"] | {NASCOSTO}), ("li nasconde di nuovo", ci["la"])):
        premi(fin, "Altro", "la"); premi(fin, "Mostra i file nascosti"); esito("file: " + detto, aspetta(lambda: set(elenco(fin, "la")) == attesi, 8))
        if NASCOSTO in attesi: qui.ritrai("file-04-nascosti", fin)

    peso = lambda n: FILE["qui"][n][0] if isinstance(FILE["qui"][n][0], int) else len(FILE["qui"][n][0])
    pesanti = sorted(SOLI, key=peso, reverse=True)
    for colonna, detto, giusto in (("Dimensione", "dal più grande", pesanti), ("Dimensione", "dal più piccolo", pesanti[::-1]), ("Modificato", "dal più recente", SOLI), ("Nome", "dalla a", sorted(SOLI))):
        premi(fin, colonna, "qui"); va = aspetta(lambda: list(elenco(fin, "qui"))[-len(SOLI):] == giusto, 5)
        esito(f"file: ordina per {colonna.lower()} {detto}, con le cartelle in cima", va, "" if va else list(elenco(fin, "qui")))
        if giusto is pesanti: qui.ritrai("file-05-per-dimensione", fin)

    premi(fin, "Cerca in questa cartella", "qui"); qui.scrivi("con spazi")
    esito("file: cerca nella cartella", aspetta(lambda: list(elenco(fin, "qui")) == ["nota con spazi.txt"], 5)); qui.ritrai("file-06-cerca", fin)
    qui.tasto("Escape"); qui.scrivi("zzz"); esito("file: se non trova niente lo dice", frase(fin, "Nessun file si chiama così"))
    qui.tasto("Escape"); qui.tasto("Escape"); esito("file: chiusa la ricerca torna tutto", aspetta(lambda: set(elenco(fin, "qui")) == ci["qui"], 5))  # il primo svuota, il secondo chiude
    qui.tasto(TUTTO); esito("file: chiusa la ricerca la tastiera è dell'elenco, e sceglie tutto", frase(fin, f"Invia, {len(ci['qui'])}"))
    qui.tasto("Escape")  # sul Mac cmd resta premuto fino al prossimo tasto semplice: il clic dopo aggiungerebbe invece di scegliere


def manda_e_ricevi(fin):
    scegli(fin, "qui", "nota con spazi.txt"); manda(fin, "qui"); esito("file: manda un file", finita(fin, 1) and not diversi("qui", "la", "nota con spazi.txt"))
    scegli(fin, "qui", *INVIATI); qui.ritrai("file-07-sei-scelti", fin); manda(fin, "qui", 6); esito("file: la coda conta sei invii e arriva in fondo", finita(fin, 6))
    d = diversi("qui", "la", *INVIATI); esito("file: arrivano uguali 40 MB, file vuoto, accenti, emoji e sottocartelle", not d, d)
    no = senza_data("qui", "la", *INVIATI); esito("file: quelli mandati hanno la data che avevano", not no, no)
    premi(fin, "Tutti i trasferimenti"); qui.ritrai("file-08-coda", fin)
    premi(fin, "Togli alfa.txt dall'elenco"); esito("file: dalla coda se ne toglie uno", aspetta(lambda: "5 di 5" in scritte(fin), 5))
    premi(fin, "Tutti i trasferimenti"); premi(fin, "Togli dall'elenco"); esito("file: la coda si svuota", aspetta(lambda: "Finito" not in scritte(fin), 5))
    scegli(fin, "la", "raccolta"); manda(fin, "la"); fine = finita(fin, 1); d = diversi("la", "qui", "raccolta")
    esito("file: riceve una cartella intera, anche quella vuota che ha dentro", fine and not d, d); qui.ritrai("file-09-ricevuta", fin)
    no = senza_data("la", "qui", "raccolta"); esito("file: quelli ricevuti hanno la data che avevano", not no, no)


def gia_presente(fin):
    due = ("alfa.txt", "nota con spazi.txt")
    for n in due: metti("la", n, "vecchio"); metti("qui", n, "nuovo e di un'altra misura")
    prima = disco("la"); scegli(fin, "qui", due[0]); manda(fin, "qui")
    esito("file: se di là c'è già lo chiede", frase(fin, "C'è già alfa.txt", "Se lo sostituisci, quello di prima si perde.")); qui.ritrai("file-10-c-e-gia", fin)
    premi(fin, "Salta", alto=40); esito("file: Salta lo dice e non cambia niente", aspetta(lambda: "Saltato" in scritte(fin), 8) and disco("la") == prima)
    scegli(fin, "qui", *due); manda(fin, "qui", 2); premi(fin, "Fai così per tutti"); qui.ritrai("file-11-per-tutti", fin); premi(fin, "Sostituisci", alto=40)
    esito("file: Sostituisci per tutti li cambia senza altre domande", finita(fin, 2) and not diversi("qui", "la", *due))


def fermato_a_meta(fin):
    comincia_enorme(fin); avanza = aspetta(lambda: [v for v in scritte(fin) if re.match(r"[1-9]\d*%, [1-9]", v)], 8)
    esito("file: la coda dice a che punto è e quanto va veloce", avanza, avanza); qui.ritrai("file-12-in-corso", fin)
    def quanto():
        v = next(v for v in scritte(fin) if re.match(r"\d+%, \d", v)); n, u = re.search(r"%, ([\d.,]+)\s*(\w+)/s", v).groups()
        return time.time(), int(v.split("%")[0]) / 100 * (3 << 30), float(n.replace(",", ".")) * 1024 ** "BKMG".index(u[0].upper()), v
    a = aspetta(quanto, 5); time.sleep(5); b = aspetta(quanto, 5); vera = a and b and (b[1] - a[1]) / (b[0] - a[0])
    esito("file: la velocità torna con la percentuale", vera and .4 < (a[2] + b[2]) / 2 / vera < 2.5, (a and a[3], b and b[3], vera and f"{vera / (1 << 20):.0f} MB/s"))
    premi(fin, "Annulla"); esito("file: annullato a metà, lo dice", frase(fin, "Annullato", secondi=3))
    esito("file: annullato a metà, di là non ne resta niente", aspetta(lambda: not [n for n in disco("la") if n.startswith("enorme")], 10))


def cartelle_e_nomi(fin):
    for l in DOVE:
        premi(fin, "Altro", l); premi(fin, "Nuova cartella")
        if l == "qui": qui.ritrai("file-13-nuova-cartella", fin)
        scrivi(fin, "Crea", "nuova", False); esito(f"file: crea una cartella ({DETTO[l]})", aspetta(lambda: disco(l).get("nuova") == "cartella", 8))
    scegli(fin, "qui", "nuova"); premi(fin, "Rinomina", "qui"); scrivi(fin, "Salva", "rinominata")
    esito("file: rinomina una cartella (qui)", aspetta(lambda: {"nuova", "rinominata"} & set(disco("qui")) == {"rinominata"}, 8))
    scegli(fin, "qui", "rinominata"); elimina(fin, "qui", "Eliminare rinominata", "Dentro non c'è niente.")
    esito("file: elimina una cartella (qui)", aspetta(lambda: "rinominata" not in disco("qui"), 8))
    scegli(fin, "la", "cambiami.txt"); premi(fin, "Rinomina", "la"); scrivi(fin, "Salva", "cambiato", False)
    esito("file: rinominando un file si cambia solo il nome, non l'estensione (di là)", aspetta(lambda: {"cambiami.txt", "cambiato.txt"} & set(disco("la")) == {"cambiato.txt"}, 8))
    tre = {"nuova", "cambiato.txt", "via.txt"}; scegli(fin, "la", *tre)
    premi(fin, "Elimina", "la"); premi(fin, "Annulla", alto=40); esito("file: Annulla non elimina niente", tre <= set(disco("la")))
    elimina(fin, "la", "Eliminare da ", "Non passano dal cestino", foto="file-14-elimina-tre")
    esito("file: elimina tre cose insieme (di là)", aspetta(lambda: not tre & set(disco("la")), 8))


def collegamenti(fin):
    """Eliminando un collegamento a una cartella, da solo o dentro un'altra, quello che c'è nella cartella vera deve restare."""
    for l in DOVE:
        prima = disco(l, FUORI[l])
        for nome, frasi in (("con-collegamento", ["Dentro c'è un file: si elimina anche quello."]), ("scorciatoia", ["Non passa dal cestino"])):
            scegli(fin, l, nome); elimina(fin, l, f"Eliminare {nome}", *frasi, foto="file-15-elimina-collegamento" if (l, nome) == ("la", "con-collegamento") else None)
            esito(f"file: elimina {nome} ({DETTO[l]})", aspetta(lambda: nome not in {*disco(l), *elenco(fin, l)}, 10)); resta = disco(l, FUORI[l])
            esito(f"file: eliminato {nome}, il file DA NON PERDERE c'è ancora ({DETTO[l]})", resta == prima != {}, resta)


def chi_riceve(fin):
    if LINUX: base.la._sh("wmctrl", "-a", "CondividOS")  # qualche secondo dopo il collegamento si riduce a icona da sola; altrove a una striscia
    cm = aspetta(lambda: next((f for f in base.la.finestre() if f["pid"] != fin["pid"]), None), 8)  # è di un altro processo
    if cm and cm["h"] < 160:
        if MAC: base.la.misura(cm, 100, 300, cm["w"], cm["h"])  # scansa può averla lasciata sotto il Dock
        base.la.premi(cm, "Apri i dettagli"); time.sleep(1)
    base.la.ritrai("file-16-chi-riceve", cm); t = base.la.testo(cm) if cm else "la finestra non c'è"
    esito("file: chi riceve legge cosa gli hanno eliminato", "scorciatoia" in t and "Eliminato da " in t, t[:300])


def finestra_stretta(fin):
    for i, larga in enumerate((700, 440)):
        qui.misura(fin, *MISURA[:2], larga, MISURA[3]); vera = qui.finestra("Scambia file")["w"]; esito(f"file: la finestra si stringe a {larga}", abs(vera - larga) < 3, vera)
        passa_a(fin, "la"); scegli(fin, "la", "raccolta"); s = scritte(fin); qui.ritrai(f"file-{17 + i}-larga-{larga}", fin)
        esito(f"file: a {larga} si passa all'altro computer, e si vede solo quello", {v for v in s if v.startswith("Cambia cartella, ")} == {"Cambia cartella, prova-la"})
        esito(f"file: a {larga} accanto al nome c'è quanti sono scelti", any(v.endswith(" (1)") for v in s))
        no = non_si_vedono(fin, "Ricevi, 1", "Rinomina", "Elimina", "Altro", "Cerca in questa cartella", "Indietro", "Cartella superiore"); esito(f"file: a {larga} i comandi si vedono tutti", not no, no)
        passa_a(fin, "qui")
    for l in DOVE: metti(l, "alfa.txt", "uguale")
    scegli(fin, "qui", "alfa.txt"); manda(fin, "qui"); esito("file: se i due file sono uguali lo dice", frase(fin, "C'è già alfa.txt", "I due file sono uguali."))
    no = non_si_vedono(fin, "Ferma tutto", "Salta", "Sostituisci"); esito("file: a 440 la domanda ci sta tutta", not no, no); qui.ritrai("file-19-domanda-stretta", fin)
    premi(fin, "Ferma tutto"); esito("file: Ferma tutto ferma, e lo dice", aspetta(lambda: "Fermato" in scritte(fin), 8))


def chiusa_a_meta(fin):
    comincia_enorme(fin); aspetta(lambda: passati() > 400 << 20, 30, .3); chiudi(fin); qui.foto("file-20-chiusa-a-meta")
    esito("file: chiusa con un invio in corso, la finestra se ne va", chiusa())  # con una scheda sola il codice non chiede niente
    time.sleep(1); a = passati(); time.sleep(2); b = passati(); esito("file: chiusa la finestra l'invio si ferma, e quello che è passato resta", a == b > 0, (a, b))
    fin = collega("--file-transfer"); esito("file: riaprendo si legge che era rimasto a metà", frase(fin, "Interrotto l'altra volta", "Riprendi", secondi=20)); qui.ritrai("file-21-interrotto", fin)
    premi(fin, "Riprendi"); visti, lette, inizio = [], [], time.time()
    while time.time() - inizio < (5 if max(visti, default=0) > b else 20): lette += velocita(fin); visti.append(passati())
    esito("file: Riprendi va avanti da dov'era", max(visti) > b <= min(visti), (b, visti[-5:]))
    esito("file: ripreso, quello già passato non finisce nella velocità", lette and max(lette) < 200 << 20, (b >> 20, [round(x / (1 << 20)) for x in lette]))  # più di 128 MB al secondo non ne passano
    premi(fin, "Annulla"); esito("file: ripreso e annullato, di là non ne resta niente", aspetta(lambda: not [n for n in disco("la") if n.startswith("enorme")], 10))


def due_schede(fin):
    """L'unica domanda sul chiudere c'è con più computer nella stessa finestra: lo stesso computer, chiamato con la porta, vale per un altro."""
    schede = lambda: sum(v.startswith("Scollega, ") for p in pezzi(fin) for v in voci(p))
    comincia_enorme(fin); lancia("--file-transfer", f"{IP}:21118", "--password", PW)
    va = aspetta(lambda: schede() == 2 and trova(fin, f"Cambia cartella, {DOVE['la'].parent.name}", "la"), 20); esito("file: un altro computer si apre in una seconda scheda", va, schede())
    chiudi(fin); esito("file: con due schede e un invio in corso, prima di chiudere chiede", frase(fin, "Scollegare tutti?", "C'è un trasferimento in corso: si interrompe, potrai riprenderlo.", "Scollega tutti")); qui.ritrai("file-22-due-schede", fin)
    premi(fin, "Annulla", alto=40); a = passati(); esito("file: Annulla lascia le due schede, e l'invio va avanti", schede() == 2 and aspetta(lambda: passati() > a, 5), a)
    chiudi(fin); premi(fin, "Scollega tutti", alto=40); esito("file: Scollega tutti chiude la finestra", chiusa())


def prova():
    for l in DOVE: su(l, PREPARA, DOVE[l], FUORI[l], json.dumps({**FILE[l], **ANCHE}))
    apri_app(); fin = collega("--file-transfer")
    if not esito("file: si apre lo scambio dei file", fin, fin and fin["titolo"]): return qui.foto("file-errore-aperta")
    esito("file: si parte dalle due cartelle personali", aspetta(lambda: [cartella(fin, l) for l in DOVE] == [d.parent.name for d in DOVE.values()], 20)); qui.ritrai("file-01-aperta", fin)
    for f in (navigazione, elenco_e_ricerca, manda_e_ricevi, gia_presente, fermato_a_meta, cartelle_e_nomi, collegamenti, chi_riceve, finestra_stretta, chiusa_a_meta, due_schede): passo(f)
