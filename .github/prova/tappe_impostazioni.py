"""Le impostazioni: le cinque pagine, le opzioni nei loro file, il tema, lo sblocco e la password fissa, le scorciatoie, le lingue, la finestra stretta."""
from base import *
import base, itertools
from PIL import Image, ImageStat

SEGRETI, DEL_COMPUTER, LOCALI, DI_PARTENZA = (CONF / f"CondividOS{x}.toml" for x in ("", "2", "_local", "_default"))
PIN = "2468"
BLOCCATE = "Queste impostazioni sono bloccate. " + ("Per cambiarle serve la password di amministratore." if WIN else "Per cambiarle serve il tuo PIN.")
SCATTI = 7 if WIN else 4 if MAC else 14  # della rotella, per scendere di circa 750 punti
# ogni pagina con il suo ultimo comando
PAGINE = {"Generali": "Lingua: Italiano", "Chi si collega a me": "Chi può collegarsi",
          "Quando mi collego": "Stampa senza chiedere" if WIN else "Cambia, Cartella delle registrazioni",
          "Avanzate": "Cattura con DirectX" if WIN else "Rendering texture" if MAC else "Disegna senza scheda video", "Informazioni": "Sito web"}
# cosa si cerca, come si chiama l'interruttore, in che file finisce, quanto vale dopo il primo clic e dopo il secondo
OPZIONI = (("anche in basso", "Permetti la barra anche in basso", LOCALI, "allow-multi-edge-toolbar-dock", "YN"),
           ("barra nascosta", "Parti con la barra nascosta", DI_PARTENZA, "collapse_toolbar", "YN"),
           ("qualita alla linea", "Adatta la qualità alla linea", DEL_COMPUTER, "enable-abr", "NY"))
# da src/lang/*.rs: Settings, General, Who connects to me, When I connect, Advanced, About, Appearance, Light, Dark, Follow System, Login, «Language: …»
TESTI = {
    "it": ["Impostazioni", "Generali", "Chi si collega a me", "Quando mi collego", "Avanzate", "Informazioni", "Aspetto", "Chiaro", "Scuro", "Come il sistema", "Accedi", "Lingua: Italiano (it)"],
    "en": ["Settings", "General", "Who connects to me", "When I connect", "Advanced", "About", "Appearance", "Light", "Dark", "Follow system", "Login", "Language: English (en)"],
    "de": ["Einstellungen", "Allgemein", "Wer sich mit mir verbindet", "Wenn ich mich verbinde", "Erweitert", "Über", "Darstellung", "Hell", "Dunkel", "Systemstandard", "Anmelden", "Sprache: Deutsch (de)"],
    "fr": ["Paramètres", "Général", "Qui se connecte à moi", "Quand je me connecte", "Avancé", "À propos", "Apparence", "Clair", "Sombre", "Comme le système", "Connexion", "Langue: Français (fr)"],
    "es": ["Ajustes", "General", "Quién se conecta a mí", "Cuando me conecto", "Avanzado", "Acerca de", "Apariencia", "Claro", "Oscuro", "Como el sistema", "Iniciar sesión", "Idioma: Español (es)"],
    "ja": ["設定", "一般", "接続を受けるとき", "接続するとき", "詳細設定", "このアプリについて", "外観", "ライト", "ダーク", "システム設定に従う", "ログイン", "言語: 日本語 (ja)"],
    "ar": ["الإعدادات", "عام", "من يتصل بي", "عندما أتصل", "متقدم", "عن", "المظهر", "فاتح", "غامق", "نفس نظام التشغيل", "تسجيل الدخول", "اللغة: العربية (ar)"],
    "zh-cn": ["设置", "常规", "别人连接我", "我连接别人", "高级", "关于", "外观", "浅色", "深色", "跟随系统", "登录", "语言: 简体中文 (zh-cn)"]}
numero = itertools.count(1)


def scatta(nome, f):
    """La foto numerata, col puntatore fuori dalla finestra: sotto, i pulsanti cambiano colore."""
    nome = f"impostazioni-{next(numero):02}-{nome}"; qui.muovi(5, 500); time.sleep(.3); qui.ritrai(nome, f); return FOTO / f"{nome}.png"
def ora(f): return next(x for x in qui.finestre() if x["id"] == f["id"])
def righe(p):
    """Quello che dice un pezzo, riga per riga e senza i segni di direzione."""
    return {r.strip() for r in re.sub("[\u200e\u200f\u202a-\u202e\u2066-\u2069]", "", f"{p['nome']}\n{p['valore']}").split("\n")}
def detti(f): return set().union(*map(righe, qui.pezzi(f)))


def opzione(file, chiave):
    m = re.search(rf"^{re.escape(chiave)} = ['\"](.*)['\"]\s*$", file.read_text(encoding="utf-8"), re.M) if file.exists() else None
    return m and m[1]


def tocca(f, nome, secondi=8, destra=False):
    """Fra gli omonimi preme quello più in alto a sinistra (la voce dell'indice, non il titolo della pagina); con [destra] il più a destra (l'interruttore, non la sua scritta)."""
    p = aspetta(lambda: min((p for p in qui.pezzi(f) if nome in righe(p) and p["w"] > 0), key=lambda p: -p["x"] if destra else p["x"] + p["y"]), secondi)
    if p: qui.clic(p["x"] + p["w"] // 2, p["y"] + p["h"] // 2)
    else: di("   non trovo", nome)
    return bool(p)


def cerca(f, parole):
    """Sul Mac Flutter non dà un nome ai campi di testo: in «Generali» questo è l'unico."""
    tocca(f, "Generali"); qui.premi(f, "" if MAC else "Cerca un'impostazione", parte=True, ruolo="AXTextField" if MAC else None); qui.scrivi(parole); time.sleep(.5)
def invia(t): qui.scrivi(t); qui.tasto("Return"); time.sleep(.5)
def cancella(n): [qui.tasto("BackSpace") for _ in range(n)]


def entra(f, l="it"):
    if MAC: qui.davanti(f)  # il primo clic su un'app che non è davanti può servire solo a portarcela
    return tocca(f, TESTI[l][0], 15)


def apri(l="it"):
    """L'app da capo, chiara e nella lingua [l], con le impostazioni aperte. Senza «first-run-done» sul Mac può cominciare dal primo avvio."""
    f = apri_app(theme="light", lang=l, **{"first-run-done": "Y"})
    return f if f and entra(f, l) else None


def windows_chiede():
    """Se sbloccando uscirebbe la finestra di conferma di Windows."""
    import winreg
    with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System") as k:
        return all(winreg.QueryValueEx(k, v)[0] for v in ("EnableLUA", "ConsentPromptBehaviorAdmin"))


def metti_pin(n):
    """Ad app chiusa. Linux e Mac per sbloccare chiederebbero la password del sistema: con un PIN si resta dentro l'app."""
    t = DEL_COMPUTER.read_text(encoding="utf-8") if DEL_COMPUTER.exists() else ""
    DEL_COMPUTER.write_text(f"unlock_pin = '{n}'\n" + re.sub(r"(?m)^unlock_pin = .*\n?", "", t), encoding="utf-8")


def combina(lettera):
    """Ctrl (⌘) + Alt + Maiusc + lettera come da una tastiera vera: Flutter su Windows vuole anche i codici di scansione, sul Mac i segni dei modificatori di sinistra."""
    if WIN:
        k = [(v, mani.u.MapVirtualKeyW(v, 0)) for v in (mani.VK["ctrl"], mani.VK["alt"], mani.VK["shift"], ord(lettera.upper()))]
        for v, s in k: mani._tasto(v, s, 0); time.sleep(.06)
        for v, s in reversed(k): mani._tasto(v, s, 2); time.sleep(.06)
    elif MAC:
        Q = mani.Q; modi = Q.kCGEventFlagMaskCommand | Q.kCGEventFlagMaskAlternate | Q.kCGEventFlagMaskShift | 0x8 | 0x20 | 0x2
        for giu in (True, False):
            e = Q.CGEventCreateKeyboardEvent(None, mani.TASTI[lettera], giu); Q.CGEventSetFlags(e, modi); Q.CGEventPost(Q.kCGHIDEventTap, e); time.sleep(.05)
    else: qui.tasto("ctrl+alt+shift+" + lettera)
    time.sleep(.4)


def parla(f, l):
    """A video ci sono tutti i testi di quella lingua e nessuno di quelli inglesi, che sono anche le chiavi."""
    aspetta(lambda: set(TESTI[l]) <= detti(f), 12); d = detti(f)
    mancano = [t for t in TESTI[l] if t not in d]
    inglesi = [t for t in (*TESTI["en"], "Follow System") if l != "en" and t in d and t not in TESTI[l]]
    esito(f"impostazioni: lingua {l}, i testi sono i suoi", not mancano and not inglesi, f"mancano {mancano}, in inglese {inglesi}")


def pagine(f):
    parla(f, "it"); qui.misura(f, 40, 40, 1180, 900); g = ora(f)
    posti = lambda: [(p["nome"], p["y"]) for p in qui.pezzi(f)]
    for nome, ultimo in PAGINE.items():
        aperta = tocca(f, nome)
        for i in range(4):
            scatta(nome.lower().replace(" ", "-") + (f"-{i + 1}" if i else ""), f); prima = posti(); qui.rotella(g["x"] + g["w"] - 24, g["y"] + g["h"] // 2, -SCATTI)
            if posti() == prima: break  # non scende più
        u = qui.trova(f, ultimo, parte=True)
        esito(f"impostazioni: «{nome}» si vede fino in fondo", aperta and u and u["y"] + u["h"] <= g["y"] + g["h"], u and (u["y"], u["h"]))


def opzioni(f):
    for parole, nome, file, chiave, giro in OPZIONI:
        cerca(f, parole)
        for v in giro:
            tocca(f, nome, destra=True)
            esito(f"impostazioni: «{nome}» {'acceso' if v == 'Y' else 'spento'} in {file.name}", aspetta(lambda: opzione(file, chiave) == v, 6), opzione(file, chiave))


def tema(f):
    def scegli(f, voce, v): tocca(f, voce); esito(f"impostazioni: tema «{voce}» salvato", aspetta(lambda: opzione(LOCALI, "theme") == v, 6), opzione(LOCALI, "theme"))
    tocca(f, "Generali"); scegli(f, "Come il sistema", "system"); scegli(f, "Scuro", "dark")
    chiudi_app(); prima = qui.finestre(); lancia(); f = qui.nuova(prima, 60); time.sleep(6); entra(f); qui.aspetta_nome(f, "Aspetto", 10)  # non apri_app, che riscrive le scelte
    with Image.open(scatta("tema-scuro-dopo-il-riavvio", f)) as i: luce = ImageStat.Stat(i.convert("L")).mean[0]
    esito("impostazioni: il tema scuro resta dopo il riavvio", luce < 100 and opzione(LOCALI, "theme") == "dark", f"luce {luce:.0f} su 255")
    scegli(f, "Chiaro", "light"); return f


def protette(f):
    if WIN and not esito("impostazioni: Windows non chiede conferme", not windows_chiede()): return
    tocca(f, "Chi si collega a me")
    if not esito("impostazioni: le voci protette partono bloccate", aspetta(lambda: {BLOCCATE, "Accesso", "Sblocca"} <= detti(f), 8)): return  # senza il PIN uscirebbe la richiesta del sistema
    tocca(f, "Sblocca")
    if not WIN:
        qui.aspetta_nome(f, "Scrivi il PIN", 8); invia("1357")
        esito("impostazioni: un PIN sbagliato non sblocca", qui.aspetta_nome(f, "Non è il PIN giusto. Riprova.", 5)); cancella(4); invia(PIN)
    esito("impostazioni: le voci protette si sbloccano", aspetta(lambda: "Accesso" in detti(f) and BLOCCATE not in detti(f), 20))
    vecchia = opzione(SEGRETI, "password")
    qui.premi(f, ", Password fissa", 8, parte=True); qui.aspetta_nome(f, "Salva", 8)  # «Imposta, …» o «Cambia, …»; la tastiera è già nel primo campo
    invia("corta"); esito("impostazioni: la password si scrive due volte", qui.aspetta_nome(f, "Ripeti la password", 5))
    invia("corta"); esito("impostazioni: una password debole è rifiutata", qui.aspetta_nome(f, "Serve ancora: almeno 8 caratteri, un numero, una maiuscola", 5)); scatta("password-debole", f)
    cancella(5); invia(PW); esito("impostazioni: due password diverse sono rifiutate", qui.aspetta_nome(f, "Non sono uguali: riscrivile", 5)); cancella(5); invia(PW)
    nuova = aspetta(lambda: opzione(SEGRETI, "password") != vecchia and opzione(SEGRETI, "password"), 10)  # si cifra ogni volta in modo diverso: cambia anche se è la stessa
    esito("impostazioni: la password fissa è salvata, e non in chiaro", nuova and PW not in nuova)
    esito("impostazioni: dopo, la riga dice «Cambia»", aspetta(lambda: "Cambia, Password fissa" in detti(f) and "Salva" not in detti(f), 8))


def scorciatoie(f):
    tasti = lambda: {b["key"]: b for b in json.loads(opzione(LOCALI, "keyboard-shortcuts"))["bindings"]}
    cerca(f, "scorciatoie"); tocca(f, "Scorciatoie dell'app", destra=True)  # di fabbrica sono spente
    tocca(f, "Scegli le scorciatoie"); qui.aspetta_nome(f, "Rimetti le originali", 8); qui.scrivi("registra")
    tocca(f, "Scegli i tasti per Registra"); qui.aspetta_nome(f, "Premi i nuovi tasti", 8); combina("f")
    esito("impostazioni: la scorciatoia nuova è salvata", aspetta(lambda: tasti()["f"] == {"action": "toggle_recording", "mods": ["primary", "alt", "shift"], "key": "f"}, 6), str(opzione(LOCALI, "keyboard-shortcuts"))[-120:])
    esito("impostazioni: la scorciatoia nuova si legge nell'elenco", qui.aspetta_nome(f, "⇧ ⌥ ⌘ F" if MAC else "Ctrl + Alt + Maiusc + F", 5)); scatta("scorciatoia-nuova", f)
    tocca(f, "Rimetti le originali"); esito("impostazioni: tornano le scorciatoie originali", aspetta(lambda: "enter" in tasti() and "f" not in tasti(), 6))


def lingua(f):
    tocca(f, "Generali")
    for tendina, voce, l in (("Lingua: Italiano (it)", "Français (fr)", "fr"), ("Langue: Français (fr)", "Italiano (it)", "it")):
        tocca(f, tendina); tocca(f, voce); va = aspetta(lambda: opzione(LOCALI, "lang") == l and set(TESTI[l]) <= detti(f), 12)
        esito(f"impostazioni: dall'app la lingua diventa {voce}", va, (opzione(LOCALI, "lang"), sorted(set(TESTI[l]) - detti(f))))


def stretta(f):
    for larga, altra in ((700, "Quando mi collego"), (440, "Chi si collega a me")):
        qui.misura(f, 40, 40, larga, 800); w = ora(f)["w"]; esito(f"impostazioni: la finestra si stringe a {larga}", abs(w - larga) <= 20, w)
        tocca(f, "Generali"); tocca(f, altra)  # il pulsante in cima si chiama come la pagina aperta e apre il menu delle altre
        esito(f"impostazioni: a {larga} si passa a «{altra}»", aspetta(lambda: set(PAGINE) & detti(f) == {altra}, 8)); scatta(f"stretta-{larga}", f)
        tocca(f, "Impostazioni"); esito(f"impostazioni: a {larga} si torna alla finestra principale", aspetta(lambda: "Impostazioni" in detti(f) and not set(PAGINE) & detti(f), 8))
        tocca(f, "Impostazioni")


def in_lingua(l):
    if LINUX and l == "ar": os.environ.update(LC_ALL="ar_EG.UTF-8", LANGUAGE="ar")  # da destra si va solo se è il sistema a essere in arabo
    f = apri(l)
    if not f: return esito(f"impostazioni: lingua {l}, i testi sono i suoi", False, "non si aprono")
    parla(f, l); scatta(f"lingua-{l}", f)
    if LINUX and l == "ar": del os.environ["LC_ALL"], os.environ["LANGUAGE"]; p, g = qui.trova(f, TESTI[l][2]), ora(f); esito("impostazioni: in arabo l'indice sta a destra", p and p["x"] > g["x"] + g["w"] / 2, p and (p["x"], g["x"], g["w"]))


def caduto(cosa, e): traceback.print_exc(file=sys.stdout); esito(f"impostazioni: {cosa} arriva in fondo", False, repr(e))


def prova():
    if not WIN: chiudi_app(); locali(); metti_pin(PIN)
    f = apri()
    if not esito("impostazioni: si aprono dall'ingranaggio", f and aspetta(lambda: "Aspetto" in detti(f), 10)): return qui.foto("impostazioni-01-non-si-aprono")
    for passo in (pagine, opzioni, tema, protette, scorciatoie, lingua, stretta):
        try: qui.tasto("Escape"); qui.tasto("Escape"); f = passo(f) or f  # Escape chiude quello che il passo prima può aver lasciato aperto
        except Exception as e: caduto(passo.__name__, e); f = apri()
        if not f: break
    for l in list(TESTI)[1:]:
        try: in_lingua(l)
        except Exception as e: caduto(f"lingua {l}", e)
    chiudi_app(); locali()
    if not WIN: metti_pin("")
