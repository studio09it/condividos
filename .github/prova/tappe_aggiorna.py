"""Solo Windows: chi ha la versione del sito apre il file nuovo, che la aggiorna. Parte dal programma nuovo messo da prova.py: lo toglie e mette quello del sito.
La seconda volta la versione vecchia è aperta: è il caso di tutti, perché l'avviso di versione nuova sta nella sua finestra."""
from base import *
from tappe_installazione import EXE, SETUP, avvia, chiedi, davanti, disinstalla, ferma_copia, installa, installatore, percorso, principale, registro


def vecchia(v="1.5.8"):
    """Una versione di prima, installata. Rende la data con cui è stato costruita. Fino alla 1.5.6 il programma installato aveva il nome sbagliato."""
    ferma_copia(); chiudi_app(); resta = disinstalla(); esito("aggiorna: si parte da zero", not resta, resta)
    f = pathlib.Path(f"vecchia-{v}.exe").resolve()
    if not f.exists(): subprocess.run(["gh", "release", "download", "nightly", "-R", os.environ["GITHUB_REPOSITORY"], "-p", f"rustdesk-{v}-x86_64.exe", "-O", str(f)], check=True, timeout=300)
    subprocess.Popen([str(f), "--silent-install"], stdout=log, stderr=log)
    aspetta(lambda: registro("BuildDate") and (v == "1.5.6" or os.path.exists(EXE)), 120); time.sleep(15); chiudi_app(); ferma_copia(); locali(); return registro("BuildDate")


def aggiorna(come, nuovo):
    """Il file nuovo, aperto: porta all'installazione, da solo o con «Aggiorna», e alla fine c'è il programma nuovo, aperto e in linea col suo servizio."""
    avvia(SETUP)
    if come == "aperta": time.sleep(.5); avvia(SETUP)  # due doppi clic di fila
    f = aspetta(lambda: next((f for f in qui.finestre() if "Install" in f["titolo"] or f["titolo"] == "CondividOS" and percorso(f).name == "rustdesk.exe" and f["w"] > 300), None), 40); time.sleep(3)
    if not esito(f"aggiorna: {come}, il file nuovo si vede", f): return qui.foto(f"aggiorna-{come}-niente")
    qui.ritrai(f"aggiorna-{come}-1", f)
    if "Install" not in f["titolo"]: esito(f"aggiorna: {come}, propone di farlo", qui.premi(f, "Installa" if "1.5.6" in come else "Aggiorna"))  # la 1.5.6 aveva il programma col nome sbagliato: per l'app non c'è
    f = installatore(20); qui.ritrai(f"aggiorna-{come}-2", f)
    if not esito(f"aggiorna: {come}, si apre l'installazione", f): return
    esito(f"aggiorna: {come}, il titolo dice cosa fa", qui.trova(f, ("Installa" if "1.5.6" in come else "Aggiorna") + " CondividOS"))
    if "1.5.6" not in come:  # quella per l'app non è installata: riaprendo il file si aprirebbe la finestra principale, che poi resta
        avvia(SETUP); time.sleep(10); c = [f["titolo"] for f in qui.finestre() if "Install" in f["titolo"]]; esito(f"aggiorna: {come}, riaprendo il file la finestra resta una", len(c) == 1, c); davanti(f)
    va = qui.trova(f, "Aggiorna") and qui.premi(f, "Aggiorna") or qui.premi(f, "Installa"); aspetta(lambda: any(qui.trova(f, x) for x in ("Sto installando CondividOS", "In corso", "Installa qui")), 8); chiede = qui.trova(f, "Installa qui")  # nella sua cartella non deve chiedere niente
    esito(f"aggiorna: {come}, non dubita della sua cartella", not chiede)
    if chiede: qui.ritrai(f"aggiorna-{come}-dubbio", f); qui.premi(f, "Installa qui")
    va = va and installa(f, f"aggiorna-{come}-3")
    esito(f"aggiorna: {come}, finisce e la versione è quella nuova", va and registro("BuildDate") == nuovo, (va, registro("BuildDate"), nuovo))
    p = principale(); esito(f"aggiorna: {come}, si riapre il programma installato", p and percorso(p) == pathlib.Path(EXE), p and percorso(p))
    esito(f"aggiorna: {come}, è in linea con il suo servizio", qui.aspetta_nome(p, "Copia la password, ", parte=True)); qui.ritrai(f"aggiorna-{come}-4", p)
    c = [f for f in qui.finestre() if f["w"] > 300]; esito(f"aggiorna: {come}, resta una finestra sola", len(c) == 1 and c[0]["titolo"] == "CondividOS", c)


def prova():
    if not WIN: return di("   solo su Windows")
    nuovo = registro("BuildDate"); vecchio = vecchia(); esito("aggiorna: c'è la versione del sito", vecchio and vecchio < nuovo, (vecchio, nuovo))
    aggiorna("chiusa", nuovo)
    vecchia("1.5.6"); esito("aggiorna: c'è la 1.5.6, col programma dal nome sbagliato", registro("DisplayVersion") == "1.5.6" and not os.path.exists(EXE), registro("DisplayVersion")); aggiorna("dalla 1.5.6", nuovo)
    vecchia(); lancia(); p = aspetta(lambda: qui.finestra("CondividOS"), 40); time.sleep(6); qui.foto("aggiorna-aperta-0", p); aggiorna("aperta", nuovo)
