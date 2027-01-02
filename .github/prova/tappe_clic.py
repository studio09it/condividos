"""Solo Mac: la finestra del tunnel usata tante volte, per contare i clic e le scritte che vanno persi. Serve a confrontare due versioni
(2/1/2027: con le prime correzioni per VoiceOver ogni tanto se ne perdevano, con la 1.6.1 mai). Con una spia innestata, l'ora è la stessa delle righe SPIA."""
from base import *
from tappe_terminale import *
import AppKit

ora_spia = lambda: f"{time.time() - 1798000000:.2f}"
MALE = []


def davanti(): a = AppKit.NSWorkspace.sharedWorkspace().frontmostApplication(); return a.localizedName(), a.processIdentifier()


def conta(che, f, azione, fatto, secondi=6):
    t, prima = ora_spia(), davanti(); azione(); r = bool(aspetta(fatto, secondi))
    if r: return True
    MALE.append(che); n = f"clic-perso-{len(MALE):02}-{che}"; qui.ritrai(n, f); qui.foto(n + "-schermo")
    di(f"   PERSO {che}: dalle {t} alle {ora_spia()}, davanti prima {prima}, dopo {davanti()}, app {f['pid']}", [(x["titolo"][-28:], x["sopra"], x["x"], x["y"]) for x in qui.finestre()]); return False


def prova():
    LAVORO.mkdir(exist_ok=True); LAVORO.chmod(0o777); (LAVORO / "ciao.txt").write_bytes(PAGINA); (LAVORO / "grosso.bin").write_bytes(GROSSO); apri_app(); voti = {}
    di_la, di_qui = libere(2); spegni = accendi(di_la); riga, copia = f"porta {di_la} dell'altro computer", f"Copia localhost:{di_qui}"; f = apri("--port-forward")
    def segna(che, *a): voti.setdefault(che, []).append(conta(che, f, *a)); return voti[che][-1]
    for i in range(int(os.environ.get("VOLTE", "20"))):
        c_e = lambda: qui.trova(f, riga)
        if not c_e(): segna("aggiungi", lambda: aggiungi(f, di_qui, di_la), c_e, 8)
        if c_e(): appunti("vuoto"); segna("copia", lambda: qui.premi(f, copia), lambda: appunti() == f"localhost:{di_qui}")
        chiudi(f); t = ora_spia(); nuova = None
        for _ in range(2):  # si riapre la stessa finestra, che l'app aveva solo nascosto
            try: nuova = apri("--port-forward"); break
            except RuntimeError as e: MALE.append("apri"); voti.setdefault("apri", []).append(False); di("   PERSO apri:", e, "dalle", t, "alle", ora_spia()); qui.foto(f"clic-perso-{len(MALE):02}-apri")
        if not nuova: break
        f = nuova; voti.setdefault("apri", []).append(True)
        if c_e(): arriva(di_qui); segna("togli", lambda: qui.premi(f, "Togli questo tunnel"), lambda: not c_e())
    for che, v in voti.items(): esito(f"clic: {che} non si perde mai", all(v), f"{sum(v)} su {len(v)}")
    chiudi(f); spegni()
