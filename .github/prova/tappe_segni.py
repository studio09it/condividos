"""Chi sbaglia < e >: la prova, xdotool o l'app? Gli stessi segni scritti dritti di là, poi di qua con xdotool e con i tasti fisici."""
from base import *
import base

LETTI = "<>@#[]{}€|\\"
# tastiera italiana, codici di X11: 94 è il tasto fra Maiusc e Z, 108 AltGr, 50 Maiusc
FISICI = [("94",), ("50", "94"), ("108", "47"), ("108", "48"), ("108", "34"), ("108", "35"), ("108", "50", "34"), ("108", "50", "35"), ("108", "26"), ("50", "49"), ("49",)]


def tieni(c, *tasti):
    for t in tasti[:-1]: c._sh("xdotool", "keydown", t)
    c._sh("xdotool", "key", tasti[-1])
    for t in reversed(tasti[:-1]): c._sh("xdotool", "keyup", t)
    time.sleep(.08)


def letto(c, nome, scrivi):
    f = pathlib.Path("/tmp", nome); c.scrivi(f"tee {f}"); c.tasto("Return"); time.sleep(.5); scrivi(); c.tasto("Return"); c.tasto("ctrl+d"); time.sleep(1.5)
    try: t = f.read_text(encoding="utf-8", errors="replace").strip("\n")
    except OSError as e: t = repr(e)
    di("  ", nome, repr(t), "giusto" if t == LETTI else f"doveva essere {LETTI!r}"); return t


def prova():
    la = base.la
    for d in (os.environ["DISPLAY"], ":98"): subprocess.run(["setxkbmap", "-display", d, "it"], timeout=10)
    la.clic(400, 400); esito("segni: dritti di là, xdotool", letto(la, "dritti", lambda: la.scrivi(LETTI)) == LETTI)
    esito("segni: dritti di là, tasti fisici", letto(la, "dritti-fisici", lambda: [tieni(la, *t) for t in FISICI]) == LETTI)
    apri_app(); s = collega(); time.sleep(6); s = next(x for x in qui.finestre() if x["id"] == s["id"])
    qui.clic(s["x"] + s["w"] // 2 - 100, s["y"] + s["h"] // 2); time.sleep(.5); qui.foto("segni-prima")
    esito("segni: dall'app, xdotool", letto(qui, "app", lambda: qui.scrivi(LETTI)) == LETTI)
    esito("segni: dall'app, tasti fisici", letto(qui, "app-fisici", lambda: [tieni(qui, *t) for t in FISICI]) == LETTI)
    qui.foto("segni-dopo"); la.foto("segni-di-la")
