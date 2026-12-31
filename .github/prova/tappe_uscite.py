"""Solo Mac: le due volte che l'app si chiude da sola con la finestra accesa, «Aggiorna» dal disco e «Riapri» del primo avvio, tante di fila.
Il 31/12/2026, su un Mac Intel, una volta su dieci cadeva in quel momento: exit smontava gli oggetti del C++ col motore di Flutter ancora in moto."""
from base import *
from tappe_mac import PACCHETTO, comando, con_open, dal_disco, finito, servizio
from tappe_aggiornamac import APP, due

VOLTE = 25; PERMESSI = "/Library/Application Support/com.apple.TCC/TCC.db"


def rapporti(): return set(comando("sudo", "find", str(CASA / "Library/Logs/DiagnosticReports"), "/Library/Logs/DiagnosticReports", "-iname", "CondividOS*.ips").split("\n")) - {""}
def aperte(): return {f["pid"] for f in qui.finestre() if f["titolo"] == "CondividOS"}


def accesso(si):
    """Il permesso Accessibilità dell'app, dato o tolto dalle Impostazioni di Sistema."""
    comando("sudo", "sqlite3", PERMESSI, "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) "
            f"VALUES ('kTCCServiceAccessibility','{PACCHETTO}',0,{2 if si else 0},4,1,NULL,NULL,NULL,'UNUSED',NULL,0,strftime('%s','now'));"); comando("sudo", "killall", "tccd")


def aggiorna():
    """Quella installata, col servizio acceso, si finge la 1.6.0: la copia del disco la sostituisce."""
    aspetta(due, 40); comando("sudo", "plutil", "-replace", "CFBundleShortVersionString", "-string", "1.6.0", str(APP / "Contents/Info.plist"))
    f = con_open(dal_disco())
    if not (f and qui.premi(f, "Aggiorna", 20)): return di("   non trovo «Aggiorna»", f and qui.testo(f)[:200])
    return aspetta(lambda: finito(f), 60, .2) and aspetta(lambda: aperte() - {f["pid"]}, 40)


def riavvia():
    """Dato l'ultimo permesso, il primo avvio finisce con un pulsante che chiude l'app e la riapre."""
    accesso(False); locali(theme="system"); f = con_open(APP)
    if not (f and qui.aspetta_nome(f, "Prepara questo Mac", 15)): accesso(True); return di("   non è il primo avvio", f and qui.testo(f)[:200])
    accesso(True)
    if not qui.premi(f, "Riapri CondividOS e finisci", 20): return di("   non trovo il pulsante per riaprire", qui.testo(f)[:300])
    return aspetta(lambda: finito(f), 20, .2) and aspetta(lambda: aperte() - {f["pid"]}, 30)


def prova():
    if not MAC: return di("   solo sul Mac")
    comando("defaults", "write", "com.apple.CrashReporter", "DialogType", "none")  # il suo avviso coprirebbe la finestra dopo
    servizio(True); aspetta(due, 60); comando("open", str(next(pathlib.Path.cwd().glob("rustdesk-*.dmg")))); aspetta(dal_disco, 40)
    comando("sudo", "security", "authorizationdb", "write", "system.privilege.admin", "allow")
    for passo in aggiorna, riavvia:
        prima, bene = rapporti(), 0
        for n in range(VOLTE):
            chiudi_app(); va = passo(); bene += bool(va)
            if not va or n == 0: qui.foto(f"uscite-{passo.__name__}-{n}")
        chiudi_app(); time.sleep(8); nuovi = rapporti() - prima
        esito(f"uscite: {passo.__name__}, si chiude e si riapre ogni volta", bene == VOLTE, f"{bene} su {VOLTE}")
        esito(f"uscite: {passo.__name__}, non cade mai", not nuovi, f"{len(nuovi)} cadute su {VOLTE}")
