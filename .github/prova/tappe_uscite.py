"""Solo Mac: le volte che l'app si chiude da sola con la finestra aperta, tante di fila: «Aggiorna» dal disco, «Riapri» del primo avvio,
l'avvio automatico messo e tolto. Il 31/12/2026, sui Mac Intel, lì ogni tanto cadeva: exit smontava gli oggetti del C++ col motore di Flutter ancora in moto."""
from base import *
import datetime
from tappe_impostazioni import entra, tocca
from tappe_mac import PACCHETTO, PRONTA, comando, con_open, dal_disco, finito, servizio
from tappe_aggiornamac import APP, due

PERMESSI = "/Library/Application Support/com.apple.TCC/TCC.db"


def quando(t): return datetime.datetime.strptime(t[:19] + t[-5:], "%Y-%m-%d %H:%M:%S%z").timestamp()
def altra(*via): return aspetta(lambda: next((x for x in qui.finestre() if x["titolo"] == "CondividOS" and x["pid"] not in {f["pid"] for f in via}), None), 40)
def dopo(f): return aspetta(lambda: finito(f), 60, .2) and altra(f)


def cadute():
    """[(quando, chi, dove)] Senza quelli che ferma launchd: update.scpt accende l'agente e subito lo fa ripartire (kickstart -k), e ogni tanto lo prende appena nato."""
    r = []
    for p in comando("sudo", "find", str(CASA / "Library/Logs/DiagnosticReports"), "/Library/Logs/DiagnosticReports", "-iname", "CondividOS*.ips").split("\n"):
        d = json.loads(comando("sudo", "cat", p).partition("\n")[2] or "{}") if p else {}
        if d and d.get("termination", {}).get("byProc") != "launchd": r.append((quando(d["captureTime"]), d["pid"], d["procPath"], d["threads"][d.get("faultingThread", 0)].get("name")))
    return r


def aggiorna(n):
    """Quella installata, col servizio acceso, si finge la 1.6.0: la copia del disco la sostituisce."""
    aspetta(due, 40); comando("sudo", "plutil", "-replace", "CFBundleShortVersionString", "-string", "1.6.0", str(APP / "Contents/Info.plist"))
    f = con_open(dal_disco())
    return dopo(f) if f and qui.premi(f, "Aggiorna", 20) else di("   non trovo «Aggiorna»", f and qui.testo(f)[:200])


def riavvia(n):
    """L'ultimo permesso vale solo dopo aver riaperto l'app: il primo avvio finisce con un pulsante che lo fa. Qui manca il Monitoraggio input."""
    comando("sudo", "sqlite3", PERMESSI, f"UPDATE access SET auth_value=0 WHERE client='{PACCHETTO}' AND service='kTCCServiceListenEvent'"); comando("sudo", "killall", "tccd")
    locali(theme="system"); f = con_open(APP); va = qui.premi(f, "Attiva, Monitoraggio input", 20)
    time.sleep(3); qui.davanti(f)  # il pannello di macOS si apre davanti
    if n == 0: qui.ritrai("uscite-riavvia", f)
    va = va and qui.premi(f, "Riapri CondividOS e finisci", 10); t = "" if va else qui.testo(f)[:300]; r = va and dopo(f)
    comando("sudo", "sqlite3", PERMESSI, f"UPDATE access SET auth_value=2 WHERE client='{PACCHETTO}' AND service='kTCCServiceListenEvent'"); comando("sudo", "killall", "tccd"); comando("pkill", "-x", "System Settings")
    return r or di("   non si riapre", va, t)


def avvio(n):
    """Tolto nelle impostazioni e rimesso dall'avviso in cima, come farebbe una persona: tutte e due le volte la finestra si chiude e si riapre."""
    aspetta(due, 20) or (servizio(True), aspetta(due, 60))
    locali(**PRONTA); f = con_open(APP)
    if not (f and entra(f) and tocca(f, "Chi si collega a me") and tocca(f, "Gli altri possono collegarsi", destra=True)): return di("   non trovo come spegnerlo", f and qui.testo(f)[:300])
    g = dopo(f)
    if not g: return di("   spento, non si riapre", finito(f))
    time.sleep(3); g = next(x for x in qui.finestre() if x["id"] == g["id"]); qui.davanti(g)
    if n == 0: qui.ritrai("uscite-avvio-tolto", g)
    if not (qui.premi(g, "Riaccendi", 15) and qui.premi(g, "Attiva", 15)): return di("   non trovo come riaccenderlo", qui.testo(g)[:300])
    h = dopo(g)
    va = h and aspetta(due, 40); time.sleep(5)  # se quella riaperta arriva prima del servizio, uno dei due si toglie: 1 volta su 12, coi file di prima, restava solo il servizio
    if h and finito(h): h = altra(g, h); di("   riacceso, quella riaperta si è chiusa da sola", "e se n'è aperta un'altra" if h else "e non è tornata")
    if n == 0 and h: qui.ritrai("uscite-avvio-messo", h)
    return va and h or di("   riacceso, non si riapre", finito(g), due())


def prova():
    if not MAC: return di("   solo sul Mac")
    comando("defaults", "write", "com.apple.CrashReporter", "DialogType", "none")  # il suo avviso coprirebbe la finestra dopo
    chiudi_app(); servizio(True); aspetta(due, 60); comando("open", str(next(pathlib.Path.cwd().glob("rustdesk-*.dmg")))); aspetta(dal_disco, 40)
    comando("sudo", "security", "authorizationdb", "write", "system.privilege.admin", "allow"); giri = []
    for passo, volte in (avvio, 12), (riavvia, 6), (aggiorna, 25):
        t, bene = time.time(), 0
        for n in range(volte):
            chiudi_app(); va = passo(n); bene += bool(va)
            if not va or n == 0: qui.foto(f"uscite-{passo.__name__}-{n}")
        esito(f"uscite: {passo.__name__}, si chiude e si riapre ogni volta", bene == volte, f"{bene} su {volte}"); giri.append((passo.__name__, volte, t, time.time())); time.sleep(3)
    chiudi_app(); time.sleep(60); tutte = cadute()  # macOS scrive il rapporto anche 45 secondi dopo
    servizio(False); comando("hdiutil", "detach", str(dal_disco().parent))  # com'era prima, per le tappe dopo
    for nome, volte, da, a in giri:
        sue = [c[1:] for c in tutte if da <= c[0] <= a + 3]; esito(f"uscite: {nome}, non cade mai", not sue, f"{len(sue)} cadute su {volte}: {sue}")
