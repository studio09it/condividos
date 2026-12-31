"""macOS 15: il primo clic sulla striscia di chi riceve, con un'altra app davanti, si perde (in fondo alla finestra grande no; su macOS 26 nemmeno sulla striscia). Uguale nella 1.6.0.
Con lldb, nel programma che gira: chi c'è sotto al mouse, e quale correzione basta."""
from base import *
import tappe_ricevo as tr
from tappe_primoclic import finder

APP = '(id)[NSClassFromString(@"NSApplication") sharedApplication]'
FIN = f"(id)[(id)[{APP} windows] firstObject]"
BARRA = f"(id)[(id)[(id)[{FIN} standardWindowButton:0] superview] superview]"  # NSTitlebarContainerView, la stessa di window_manager


def lldb(pid, codice):
    t = subprocess.run(["sudo", "lldb", "-p", str(pid), "--batch", "-o", "expr -l objc -O -- " + codice, "-o", "detach"], capture_output=True, text=True, timeout=400)
    di("   lldb:", *[r for r in (t.stdout + t.stderr).splitlines() if r.strip() and not r.startswith(("(lldb)", "Process", "Executable", "Architecture", "*", "->", "    ", "warning"))])


def sotto(r, quando):
    """Chi prende il mouse sopra «Apri i dettagli» e, risalendo, tutti i suoi genitori: =si se accettano il primo clic."""
    p = tr.quale(qui, r, "Apri i dettagli"); x, y = p["x"] + p["w"] // 2 - r["x"], r["h"] - (p["y"] + p["h"] // 2 - r["y"])
    di("  ", quando, (x, y)); lldb(r["pid"], 'typedef struct { double x; double y; } Punto; SEL h = (SEL)sel_registerName("hitTest:"); '
        f"id t = (id)[(id)[{FIN} contentView] superview]; id v = ((id (*)(id, SEL, Punto))(void *)class_getMethodImplementation((id)[t class], h))(t, h, (Punto){{ {x}, {y} }}); id s = @\"\"; "
        'while (v) { s = (id)[s stringByAppendingString:(id)NSStringFromClass((id)[v class])]; s = (id)[s stringByAppendingString:((char)[v acceptsFirstMouse:(id)0] ? @"=si < " : @"=NO < ")]; v = (id)[v superview]; } '
        f'(id)[s stringByAppendingString:((char)[{APP} isActive] ? @"app attiva" : @"app dietro")]')


def striscia():
    r = tr.riceve(4, True)
    if not r: tr.premi(qui, tr.riceve(), "Riduci a una striscia"); r = tr.riceve(8, True); time.sleep(1.5)
    return r


def clic(quale):
    r = striscia(); finder(); sotto(r, quale); p = tr.quale(qui, r, "Apri i dettagli"); qui.clic(p["x"] + p["w"] // 2, p["y"] + p["h"] // 2)
    va = aspetta(lambda: tr.riceve(striscia=False), 4); qui.foto(f"quindici-{quale}"); esito(f"primo clic sulla striscia, {quale}", va, tr.riceve())
    if not va: sotto(r, "dopo il primo clic"); tr.premi(qui, tr.riceve(), "Apri i dettagli"); tr.riceve(6, False)
    time.sleep(1)


def prova():
    tr.principale = apri_app()["pid"]; tr.s = tr.entra(); aspetta(lambda: tr.riceve(striscia=False), 15); time.sleep(9)
    clic("com'è")
    r = striscia(); lldb(r["pid"], f"(void)[{BARRA} setHidden:(char)1]; {BARRA}"); clic("senza la barra del titolo")
    r = striscia(); lldb(r["pid"], f"(void)[{FIN} setToolbar:(id)0]; {FIN}"); clic("senza la barra strumenti")
