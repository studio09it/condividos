"""Solo Mac, per capire: gli avvisi che l'app manda a chi legge lo schermo e le frasi di VoiceOver, in ordine di tempo, entrando nei campi e aprendo una finestra.
VARIANTI="0 1 2" nell'ambiente: una volta per ogni variante delle correzioni innestate (innesto/esperimento.swift)."""
from base import *
from tappe_lettore import *
import CoreFoundation as CF, objc

AVVISI = "AXFocusedUIElementChanged AXFocusedWindowChanged AXMainWindowChanged AXWindowCreated AXValueChanged AXSelectedTextChanged AXLayoutChanged".split()
fatti = []


@objc.callbackFor(AS.AXObserverCreate)
def avviso(o, e, nome, _):
    try: fatti.append((time.time(), "avviso", str(nome), str(mani._ax(e, "AXRole", "-")), str(mani._ax(e, "AXSubrole", "-")), repr(str(mani._ax(e, "AXValue", "")))[:40], mani._posto(e)))
    except Exception as x: fatti.append((time.time(), "avviso", str(nome), repr(x)))


def orecchie(f):
    r, o = AS.AXObserverCreate(f["pid"], avviso, None)
    for a in AVVISI: AS.AXObserverAddNotification(o, app(f), a, None)
    CF.CFRunLoopAddSource(CF.CFRunLoopGetCurrent(), AS.AXObserverGetRunLoopSource(o), CF.kCFRunLoopDefaultMode); return o


def racconta(cosa, fai, secondi=3.5):
    """Fa [fai] e dice, in ordine, gli avvisi e le frasi dei secondi dopo."""
    fatti.clear(); finito, inizio, prima = [], time.time(), detto()
    def frasi():
        u = prima
        while not finito:
            if (d := detto()) != u: fatti.append((time.time(), "VOICEOVER", d)); u = d
    t = threading.Thread(target=frasi); t.start(); r = fai(); fine = time.time() + secondi
    while time.time() < fine: CF.CFRunLoopRunInMode(CF.kCFRunLoopDefaultMode, .1, False)
    finito.append(1); t.join(); di(f"  > {cosa}")
    for q, *x in sorted(fatti, key=lambda x: x[0])[:40]: di(f"     +{q - inizio:.2f}", *x)
    return r


def prova():
    chiudi_app(); metti_pin(PIN); f, passi, posti = strada(); accendi()
    for v in os.environ.get("VARIANTI", "0").split():
        os.environ["VARIANTE"] = v; di(f"--- variante {v}"); f = apri_app(**PRONTA); avanti(f); o = orecchie(f); cammina(passi)
        racconta("clic sul nome", lambda: qui.clic(*posti[1])); racconta("lettera r", lambda: qui.tasto("r"), 2); racconta("Tab, nella password", lambda: qui.tasto("Tab"))
        racconta("lettera g", lambda: qui.tasto("g"), 2); racconta("shift+Tab, indietro", lambda: qui.tasto("shift+Tab")); qui.tasto("Escape"); time.sleep(1)
        t = racconta("finestra nuova", lambda: collega("--port-forward"), 2); esito(f"ascolto {v}: la finestra nuova dice i suoi nomi", t and aspetta(lambda: parla(t), 4))
        racconta("entra", lambda: qui.tasto("ctrl+alt+shift+Down"), 2)
        for i in range(4): racconta(f"avanti {i}", lambda: qui.tasto("ctrl+alt+Right"), 1.5)
