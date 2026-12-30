"""L'app su Wayland vero: sway senza schermo e senza X11. L'altro computer resta quello di sempre, su X11.
Mouse e tastiera finti si attaccano una volta sola e restano: wlrctl toglie il suo a ogni comando, prima che l'app se ne accorga, e wtype
s'inventa una tastiera coi tasti in posti a caso, mentre un collegamento manda di là proprio il posto dei tasti."""
from base import *
import base, struct
from PIL import Image

RT, LARGO, ALTO = pathlib.Path("/tmp/wl"), 1100, 800
TASTIERA = b'xkb_keymap { xkb_keycodes { include "evdev+aliases(qwerty)" }; xkb_types { include "complete" }; xkb_compat { include "complete" }; xkb_symbols { include "pc+us+inet(evdev)" }; };\0'
TASTI = {"Escape": 1, "Return": 28, " ": 57, **{c: da + i for da, riga in ((16, "qwertyuiop"), (30, "asdfghjkl"), (44, "zxcvbnm")) for i, c in enumerate(riga)}}
COMANDI = "Impostazioni", "Vista", "Aggiungi", "Riduci a icona", "Chiudi"
BARRA = "Usa", "Guarda", "Azioni", "Schermo", "Tastiera", "Chat", "Registra", "Schermo intero", "Nascondi la barra", "Scollega"
AVVISI = "Con Wayland il collegamento può essere instabile.", "Fatti aiutare anche dalla schermata di accesso."  # il secondo se quel pacchetto sa leggere lo schermo da sé
amb = {}  # quello che serve per parlare a sway e per aprirci l'app


# --- sway, il mouse, la tastiera

def ordina(*a): return subprocess.run(["swaymsg", *a], env=amb, stdout=subprocess.PIPE, stderr=log, text=True, timeout=15).stdout


def accendi():
    """sway con uno schermo finto."""
    RT.mkdir(mode=0o700, exist_ok=True); conf = RT / "conf"
    conf.write_text(f"output HEADLESS-1 resolution {LARGO}x{ALTO}\ndefault_border none\nxwayland disable\n")
    amb.update({k: v for k, v in os.environ.items() if k != "DISPLAY"}, XDG_RUNTIME_DIR=str(RT), WLR_BACKENDS="headless", WLR_LIBINPUT_NO_DEVICES="1", WLR_RENDERER="pixman")
    s = subprocess.Popen(["sway", "-c", str(conf)], env=amb, stdout=log, stderr=log)
    presa = lambda nome: aspetta(lambda: next(p for p in RT.glob(nome) if p.is_socket()), 20)
    # l'ultima perché il loginctl finto di prova.py dice x11 a tutti
    amb.update(WAYLAND_DISPLAY=presa("wayland-?").name, SWAYSOCK=str(presa("sway-ipc.*")), XDG_SESSION_TYPE="wayland", GDK_BACKEND="wayland", RUSTDESK_FORCED_DISPLAY_SERVER="wayland")
    time.sleep(1); return s


def attacca():
    """Il mouse e la tastiera finti, parlando a sway nella sua lingua. Rende chi gli manda i messaggi: a 6 il mouse, a 8 la tastiera."""
    s = socket.socket(socket.AF_UNIX); s.settimeout(10); s.connect(str(RT / amb["WAYLAND_DISPLAY"])); nomi, resto = {}, b""
    def manda(chi, cosa, *a, fd=None):
        corpo = b"".join(x if isinstance(x, bytes) else struct.pack("<I", x) for x in a); m = struct.pack("<IHH", chi, cosa, 8 + len(corpo)) + corpo
        s.sendall(m) if fd is None else socket.send_fds(s, [m], [fd])
    def cenno(n):
        """Aspetta che sway abbia letto tutto. Intanto segna quello che offre, col suo numero; se qualcosa non gli va, dice perché."""
        nonlocal resto
        manda(1, 0, n)
        while True:
            while len(resto) >= 8 and len(resto) >= (lungo := struct.unpack_from("<H", resto, 6)[0]):
                (chi, cosa), m, resto = struct.unpack_from("<IH", resto), resto[8:lungo], resto[lungo:]
                if chi == n: return
                if (chi, cosa) == (1, 0): raise RuntimeError(f"sway: {m[12:]!r}")
                if (chi, cosa) == (2, 0): nomi[m[8:7 + struct.unpack_from("<I", m, 4)[0]].decode()] = m[:4]
            nuovi = s.recv(65536)
            if not nuovi: raise RuntimeError("sway ha chiuso")
            resto += nuovi
    def lega(nome, n):
        t = nome.encode() + b"\0"; manda(2, 0, nomi[nome], len(t), t + b"\0" * (-len(t) % 4), 1, n)
    # i numeri nuovi devono essere in fila: 2 registro, 3 cenno, 4 postazione, 5 e 6 mouse, 7 e 8 tastiera, 9 cenno
    manda(1, 1, 2); cenno(3); lega("wl_seat", 4); lega("zwlr_virtual_pointer_manager_v1", 5); manda(5, 0, 0, 6)
    lega("zwp_virtual_keyboard_manager_v1", 7); manda(7, 0, 4, 8)
    fd = os.memfd_create("tastiera"); os.write(fd, TASTIERA); manda(8, 0, 1, len(TASTIERA), fd=fd); cenno(9)
    return manda


def finestre():
    def giu(n): return [n, *(y for x in n["nodes"] + n["floating_nodes"] for y in giu(x))]
    return [{"id": n["id"], "titolo": n["name"] or "", "classe": n.get("app_id") or "", "pid": n["pid"], **dict(zip("xywh", (n["rect"][k] for k in ("x", "y", "width", "height"))))}
            for n in giu(json.loads(ordina("-t", "get_tree", "-r"))) if n.get("pid")]
def ora(f): return next((x for x in finestre() if x["id"] == f["id"]), None)


def computer(manda):
    """Le mani e gli occhi di mani.py rifatti per sway; i nomi arrivano come su X11."""
    w, ms = Computer(), lambda: time.monotonic_ns() // 10**6 & 0xFFFFFFFF
    def muovi(x, y): manda(6, 1, ms(), int(x), int(y), LARGO, ALTO); manda(6, 4)
    def clic(x, y, destro=False):
        muovi(x, y); time.sleep(.25)
        for giu in (1, 0): manda(6, 2, ms(), 0x110 + destro, giu); manda(6, 4); time.sleep(.07)
        time.sleep(.4)
    def scrivi(tasti):
        for t in tasti:
            for giu in (1, 0): manda(8, 1, ms(), TASTI[t], giu); time.sleep(.03)
        time.sleep(.3)
    def misura(f, x, y, larga, alta):
        ordina(f"[con_id={f['id']}] floating enable"); time.sleep(1.5)  # appena staccata dalle altre riprende la sua misura
        for _ in range(2):
            ordina(f"[con_id={f['id']}] resize set {larga} {alta}, move position {x} {y}"); time.sleep(1.5)
            if grande(w, f) in ((larga, alta), (440, 520)): break  # chiederla ancora a chi l'ha già presa lascia sway con una misura che non è la sua
    def foto(nome, f=None):
        f = f and ora(f) or dict(x=0, y=0, w=LARGO, h=ALTO)
        subprocess.run(["grim", "-g", f"{f['x']},{f['y']} {f['w']}x{f['h']}", str(FOTO / f"{nome}.png")], env=amb, timeout=20, check=True); di("  foto", nome, (f["w"], f["h"]))
    w.finestre, w.muovi, w.clic, w.scrivi, w.misura, w.foto = finestre, muovi, clic, scrivi, misura, foto
    w.tasto, w.albero = lambda t: scrivi([t]), lambda f: mani.albero(ora(f) or f)
    return w


# --- quello che si controlla

def apri(w, *a):
    """L'app con questi argomenti: rende il processo e la finestra comparsa, che resta sola in una scrivania sua."""
    prima = finestre(); ordina("workspace", str(len(prima) + 1))
    p = subprocess.Popen([EXE, *a], env={**amb, **STALLO}, stdout=log, stderr=log); f = w.nuova(prima, 60)
    time.sleep(6); return p, f and ora(f)


def grande(w, f):
    """Quanto si crede grande l'app: se rifiuta una misura, sway non se ne accorge."""
    q = w.pezzi(f)[0]; return q["w"], q["h"]


def sporge(w, f):
    """I pezzi che escono dai lati della finestra. Sotto no: quello che scorre arriva davvero oltre il bordo."""
    d = ora(f); return [q["nome"] for q in w.pezzi(f)[1:] if q["nome"] and "showing" in q["stato"] and q["w"] > 0 and (q["x"] < d["x"] - 3 or q["x"] + q["w"] > d["x"] + d["w"] + 3)]


def mancano(w, f, *nomi):
    """Quelli che nella finestra non ci sono, o non ci stanno tutti."""
    d = ora(f); ci = {r for q in w.pezzi(f) if q["w"] > 0 and all(d[a] - 3 <= q[a] and q[a] + q[b] <= d[a] + d[b] + 3 for a, b in ("xw", "yh")) for r in q["nome"].split("\n")}
    return [n for n in nomi if n not in ci]


def blu(w, s):
    """Quanta finestra copre lo sfondo #1F5A7A dell'altro schermo."""
    w.foto("misura", s); f = FOTO / "misura.png"
    with Image.open(f) as i: punti = list(i.convert("RGB").resize((110, 80)).getdata())
    f.unlink(); return sum(all(abs(a - b) < 17 for a, b in zip(q, (0x1F, 0x5A, 0x7A))) for q in punti) / len(punti)


def principale(w, f):
    w.ritrai("wayland-01-principale", f); q, m, o, t = grande(w, f), mancano(w, f, *COMANDI), sporge(w, f), w.testo(f)
    esito("wayland: la finestra principale riempie lo schermo", q == (LARGO, ALTO), q)
    esito("wayland: la principale ha tutti i comandi", not m, m); esito("wayland: nella principale niente esce di lato", not o, o)
    esito("wayland: l'app sa di essere su Wayland", any(a in t for a in AVVISI))
    if w.trova(f, "Più tardi"): w.premi(f, "Più tardi"); esito("wayland: l'avviso si toglie con Più tardi", aspetta(lambda: AVVISI[0] not in w.testo(f), 5))
    w.premi(f, "Vista"); time.sleep(1); w.ritrai("wayland-02-vista", f); m = mancano(w, f, "Riquadri", "Elenco"); esito("wayland: il menu Vista si apre dentro la finestra", not m, m)
    w.tasto("Escape"); esito("wayland: Esc chiude il menu", w.aspetta_nome(f, "Aggiungi", 5))  # con un menu aperto quello che sta sotto non si legge
    for n, chiesta, avuta in ((3, (620, 700), (620, 700)), (4, (300, 300), (440, 520))):
        w.misura(f, 0, 0, *chiesta); w.ritrai(f"wayland-0{n}-larga-{avuta[0]}", f); q, m, o = grande(w, f), mancano(w, f, *COMANDI), sporge(w, f)
        esito(f"wayland: chiesta {chiesta[0]} per {chiesta[1]}, la principale è {avuta[0]} per {avuta[1]}", q == avuta, q)
        esito(f"wayland: larga {avuta[0]} ha tutti i comandi e niente esce di lato", not m and not o, (m, o))
    ordina(f"[con_id={f['id']}] floating disable")


def sessione(w, _):
    s = apri(w, "--connect", IP, "--password", PW)[1]
    if not esito("wayland: si apre il collegamento", s): return w.foto("wayland-errore-collegamento")
    va = aspetta(lambda: blu(w, s) > .1, 30)
    if w.trova(s, "Mostra i comandi"): w.premi(s, "Mostra i comandi")
    w.premi(s, "Tieni aperta la barra"); time.sleep(1); w.ritrai("wayland-05-collegamento", s); m, o = mancano(w, s, *BARRA), sporge(w, s)
    esito("wayland: si vede lo schermo dell'altro computer", va); esito("wayland: la barra del collegamento sta tutta nella finestra", not m and not o, (m, o))
    for foto, menu, voci in (("06-azioni", "Azioni", ("Scambia file", "Terminale", "Foto dello schermo")), ("07-schermo", "Schermo", ("Adatta", "Nitida", "Mostra il suo puntatore"))):
        w.premi(s, menu); time.sleep(1); w.ritrai("wayland-" + foto, s); m, o = mancano(w, s, *voci), sporge(w, s)
        esito(f"wayland: il menu {menu} si apre dentro la finestra", not m and not o, (m, o)); w.tasto("Escape"); w.aspetta_nome(s, "Scollega", 5)
    # a sinistra del centro c'è il terminale di là; il primo Invio manda via quello che ci fosse già scritto
    w.clic(s["x"] + s["w"] * .35, s["y"] + s["h"] * .5); w.tasto("Return"); w.scrivi("touch wayland"); w.tasto("Return")
    va = aspetta(pathlib.Path("/tmp/ospite/wayland").exists, 10); base.la.foto("wayland-08-di-la"); esito("wayland: quello che si scrive arriva nel terminale di là", va)
    w.premi(s, "Scollega"); esito("wayland: «Scollega» chiude la finestra", aspetta(lambda: not ora(s), 10))


def scambio(w, _):
    s = apri(w, "--file-transfer", IP, "--password", PW)[1]
    if not esito("wayland: si apre lo scambio dei file", s and "Scambia file" in s["titolo"], s and s["titolo"]): return w.foto("wayland-errore-file")
    cartelle = f"Cambia cartella, {CASA.name}", "Cambia cartella, ospite"
    va = aspetta(lambda: not mancano(w, s, *cartelle), 20); w.ritrai("wayland-09-file", s); o = sporge(w, s)
    esito("wayland: si leggono le cartelle dei due computer", va); esito("wayland: nei file niente esce di lato", not o, o)
    w.misura(s, 0, 0, 300, 300); w.ritrai("wayland-10-file-stretti", s); q, o = grande(w, s), sporge(w, s)
    esito("wayland: chiesta 300 per 300, la finestra dei file è 440 per 520", q == (440, 520), q); esito("wayland: nei file stretti niente esce di lato", not o, o)
    w.premi(s, "Chiudi"); esito("wayland: «Chiudi» chiude i file", aspetta(lambda: not ora(s), 10))


def prova():
    if not LINUX: return di("   solo su Linux")
    subprocess.run(["sudo", "apt-get", "install", "-y", "-qq", "--no-install-recommends", "sway", "grim"], stdout=log, stderr=log, timeout=240)
    if not esito("wayland: sway e grim si installano", shutil.which("sway") and shutil.which("grim")): return
    chiudi_app(); locali(); inizio = (FOTO / "app.log").stat().st_size; s = None  # l'app su X11 ha lo stesso utente e lo stesso canale: prima si chiude quella
    try:
        s = accendi(); w = computer(attacca()); p, f = apri(w)
        if not esito("wayland: si apre la finestra principale", f): return w.foto("wayland-errore-apertura")
        for passo in (principale, sessione, scambio):
            try: passo(w, f)
            except Exception:
                traceback.print_exc(file=sys.stdout); esito(f"wayland: {passo.__name__} arriva in fondo", False, "interrotto")
                try: w.foto(f"wayland-errore-{passo.__name__}")
                except Exception as e: di(repr(e))
        esito("wayland: alla fine l'app è ancora in piedi", p.poll() is None and ora(f), p.poll())
        righe = (FOTO / "app.log").read_bytes()[inizio:].decode(errors="replace").split("\n")
        # quella di ScreenSaver esce anche su X11: qui nessuno risponde a chi chiede di non spegnere lo schermo
        male = [r[:200] for r in righe if any(x in r for x in ("EXCEPTION", "Another exception", "Unhandled Exception", "overflowed")) and "ScreenSaver" not in r]
        esito("wayland: nel registro nessun errore dell'interfaccia", not male, male[:3])
    finally: chiudi_app(); s and s.terminate()
