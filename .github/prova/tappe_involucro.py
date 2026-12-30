"""Solo Windows: il file scaricato aperto senza installare, quando c'è già aperta un'altra copia o RustDesk, che usa lo stesso involucro."""
from base import *
import ctypes
import hashlib
from tappe_installazione import SETUP, avvia, disinstalla, ferma_copia, ora, percorso, principale

LOCALE = pathlib.Path(os.environ.get("LOCALAPPDATA", ""))
NUOVA, VECCHIA = LOCALE / "condividos", LOCALE / "rustdesk"


def scarica(repo, versione, quale, nome):
    if not os.path.exists(nome): subprocess.run(["gh", "release", "download", *versione, "-R", repo, "-p", quale, "-O", nome], check=True, timeout=300)
    return pathlib.Path(nome).resolve()


def copie(): return [(f["titolo"], str(percorso(f))) for f in qui.finestre() if f["titolo"] in ("CondividOS", "RustDesk") and f["w"] > 300]
def stato(d): return {str(p.relative_to(d)): (p.stat().st_size, p.stat().st_mtime) for p in d.rglob("*") if p.is_file()}
def nucleo(d): return hashlib.md5((d / "librustdesk.dll").read_bytes()).hexdigest()  # cambia a ogni versione
def avviso(secondi=0): return aspetta(lambda: mani.u.FindWindowW("#32770", "CondividOS"), secondi)
def scritto(h): t = ctypes.create_unicode_buffer(300); mani.u.GetDlgItemTextW(h, 0xFFFF, t, 300); return t.value
def rispondi(h, id): mani.u.PostMessageW(h, 0x111, id, 0); return aspetta(lambda: not mani.u.IsWindow(h), 10)  # 2 Annulla, 4 Riprova


def dalla(versione, sua, altra):
    """La copia di [versione], che sta nella cartella [sua], aperta quando arriva quella nuova. Falso se non si apre."""
    v = f"involucro dalla {versione}"
    for d in (NUOVA, VECCHIA): shutil.rmtree(d, ignore_errors=True)
    vecchia = scarica(os.environ["GITHUB_REPOSITORY"], ["nightly"], f"rustdesk-{versione}-x86_64.exe", f"vecchia-{versione}.exe")
    avvia(vecchia); f = principale(90); sola = [("CondividOS", str(sua / "rustdesk.exe"))]
    if not esito(f"{v}: la copia del sito si apre dalla sua cartella", f and percorso(f) == sua / "rustdesk.exe", copie()): return False
    time.sleep(8); prima = stato(sua); di_prima = nucleo(sua)
    avvia(SETUP); h = avviso(60); time.sleep(1); qui.foto(f"involucro-1-avviso-{versione}")
    esito(f"{v}: con un'altra versione aperta lo dice", h and "still open" in scritto(h), h and scritto(h))
    esito(f"{v}: alla copia aperta non tocca niente", stato(sua) == prima and ora(f), len(prima))
    esito(f"{v}: Annulla la lascia com'è", h and rispondi(h, 2) and (time.sleep(8) or copie() == sola), copie())
    avvia(SETUP); h = avviso(60); esito(f"{v}: Riprova senza chiuderla lo ridice", h and rispondi(h, 4) and avviso(10)); h = avviso()
    qui.chiudi(f); esito(f"{v}: la copia vecchia si chiude", aspetta(lambda: not ora(f), 20)); h and rispondi(h, 4); p = principale(90); qui.foto(f"involucro-2-nuova-{versione}")
    esito(f"{v}: chiusa quella, Riprova apre la nuova, nella stessa cartella", p and percorso(p) == sua / "rustdesk.exe" and nucleo(sua) != di_prima and not altra.exists(), (copie(), di_prima, nucleo(sua)))
    avvia(SETUP); time.sleep(12); esito(f"{v}: la stessa aperta due volte torna davanti senza chiedere niente", not avviso() and copie() == sola, copie())
    nuovo = nucleo(sua); ferma_copia(); avvia(sua / "rustdesk.exe"); p = principale(60); time.sleep(4); qui.foto(f"involucro-2-icona-{versione}")
    esito(f"{v}: un'icona fatta con la versione vecchia apre la nuova", p and percorso(p) == sua / "rustdesk.exe" and nucleo(sua) == nuovo, copie())
    ferma_copia(); return nuovo


def prova():
    if not WIN: return di("   solo su Windows")
    ferma_copia(); chiudi_app(); resta = disinstalla(); esito("involucro: si parte senza niente di installato", not resta, resta)
    # fino alla 1.5.8 la cartella era quella di RustDesk
    if not dalla("1.6.0", NUOVA, VECCHIA): return
    nuovo = dalla("1.5.8", VECCHIA, NUOVA)
    if not nuovo: return
    ferma_copia(); shutil.rmtree(VECCHIA, ignore_errors=True); avvia(SETUP); p = principale(90)
    esito("involucro: chi non l'ha mai avuta la apre dalla cartella sua", p and percorso(p) == NUOVA / "rustdesk.exe" and not VECCHIA.exists() and nucleo(NUOVA) == nuovo, copie())
    ferma_copia(); avvia(scarica("rustdesk/rustdesk", [], "rustdesk-*-x86_64.exe", "di-rustdesk.exe")); r = aspetta(lambda: next((f for f in qui.finestre() if f["titolo"] == "RustDesk" and f["w"] > 300), None), 90); time.sleep(8)
    if not esito("involucro: RustDesk si apre dal suo file", r and percorso(r) == VECCHIA / "rustdesk.exe", copie()): return
    prima = stato(VECCHIA)
    for volta in ("la prima volta", "riaprendolo"):
        avvia(SETUP); p = principale(60); time.sleep(8); qui.foto(f"involucro-3-rustdesk-{volta.split()[-1]}")
        esito(f"involucro: con RustDesk aperto, {volta}, si vede CondividOS e nessuna domanda", not avviso() and sorted(copie()) == [("CondividOS", str(NUOVA / "rustdesk.exe")), ("RustDesk", str(VECCHIA / "rustdesk.exe"))], copie())
    esito("involucro: ai file di RustDesk non tocca niente", {k: v for k, v in stato(VECCHIA).items() if not k.endswith(".log")} == {k: v for k, v in prima.items() if not k.endswith(".log")})
