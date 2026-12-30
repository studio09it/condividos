"""Il primo clic sulla finestra di chi riceve quando davanti c'è un'altra app: com'è adesso, e con la correzione messa da lldb nel programma che gira.
Sopra la vista di Flutter, che il primo clic lo accetterebbe, desktop_drop ne mette una che non lo accetta."""
from base import *
import tappe_ricevo as tr


def finder(): subprocess.run(["open", "-a", "Finder"]); time.sleep(2)


def primo_clic(quando):
    r = tr.riceve(15, True); finder()
    if not r: return esito(f"primo clic, {quando}: c'è la striscia", False, tr.riceve())
    tr.premi(qui, r, "Apri i dettagli"); va = aspetta(lambda: tr.riceve(striscia=False), 4); qui.foto(f"primoclic-{quando}-striscia")
    esito(f"primo clic, {quando}: la striscia si apre subito", va, tr.riceve())
    if not va: tr.premi(qui, tr.riceve(), "Apri i dettagli"); esito(f"primo clic, {quando}: al secondo clic si apre", tr.riceve(6, False))
    r = tr.riceve(6, False); finder(); tr.premi(qui, r, "Chat"); va = tr.vede(qui, r, "Scrivi un messaggio", secondi=4) or qui.trova(r, "Invia"); qui.foto(f"primoclic-{quando}-grande")
    esito(f"primo clic, {quando}: anche in fondo alla finestra grande risponde subito", va)
    if qui.trova(r, "Chiudi la chat"): tr.premi(qui, r, "Chiudi la chat")


def correggi(pid):
    drop, suo = '(id)NSClassFromString(@"desktop_drop.DropTarget")', '(SEL)sel_registerName("acceptsFirstMouse:")'
    c = f'(char)class_addMethod({drop}, {suo}, (void*)class_getMethodImplementation((id)NSClassFromString(@"FlutterView"), {suo}), "c@:@")'
    t = subprocess.run(["sudo", "lldb", "-p", str(pid), "--batch", "-o", f"expr -l objc -- {drop}", "-o", f"expr -l objc -- {c}", "-o", "detach"], capture_output=True, text=True, timeout=400)
    di("   lldb:", t.stdout[-1800:], t.stderr[-900:]); esito("primo clic: la correzione è entrata nel programma", "= '\\x01'" in t.stdout, t.stdout[-200:])


def prova():
    tr.principale = apri_app()["pid"]; tr.s = tr.entra(); primo_clic("adesso")
    r = tr.riceve(); correggi(r["pid"]); time.sleep(2)
    tr.premi(qui, tr.riceve(), "Riduci a una striscia"); time.sleep(2)
    if not tr.riceve(3, True): di("   non si è ridotta:", [p["nome"] for p in qui.pezzi(tr.riceve()) if p["nome"]][:30])
    primo_clic("corretto")
