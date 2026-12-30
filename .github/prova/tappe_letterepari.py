"""Solo Linux: la nuova e la 1.5.8 a turno sulla stessa macchina. Conta le lettere raddoppiate scrivendo in fretta nel terminale e quanto lavora ogni filo
dell'app per ciascuna lettera: se la nuova disegnasse più lentamente si vedrebbe lì, qualunque sia la macchina."""
import base, difflib
from base import *
from tappe_lettere import FRASE
from tappe_terminale import LAVORO, apri, comando, in_mezzo, letto, pronta

VECCHIA = "/tmp/vecchia/usr/share/rustdesk/rustdesk"


def fili(pid):
    """I millisecondi di processore usati finora, filo per filo."""
    r = {}
    for t in pathlib.Path(f"/proc/{pid}/task").iterdir():
        try: c = (t / "stat").read_text().rpartition(")")[2].split(); n = (t / "comm").read_text().strip()
        except OSError: continue
        r[n] = r.get(n, 0) + (int(c[11]) + int(c[12])) * 10
    return r


def misura(quale, giro):
    apri_app(); f = apri("--terminal"); in_mezzo(f)
    if not esito(f"letterepari: {quale} {giro}, il terminale risponde", pronta(f)): return
    for ms in (100, 60, 40, 40):
        nome = f"{quale}{giro}{ms}"; (LAVORO / f"{nome}.txt").unlink(missing_ok=True); comando(f"cat > {nome}.txt"); aspetta(lambda: (LAVORO / f"{nome}.txt").exists(), 10); time.sleep(2)
        prima, t = fili(f["pid"]), time.time(); qui.scrivi(FRASE, ms); dopo, t = fili(f["pid"]), time.time() - t
        qui.tasto("Return"); qui.tasto("ctrl+d"); aspetta(lambda: letto(nome), 10); time.sleep(1); r = letto(nome)
        o = difflib.SequenceMatcher(None, FRASE, r, autojunk=False).get_opcodes()
        lavoro = {n: round((dopo[n] - prima.get(n, 0)) / len(FRASE), 1) for n in dopo}; piu = sorted(((v, n) for n, v in lavoro.items() if v >= .2), reverse=True)
        di(f"   MISURA {quale} {giro}, {ms} ms: {len(r) - len(FRASE)} lettere in più su {len(FRASE)}; ms di processore per lettera {sum(lavoro.values()):.1f}:", ", ".join(f"{n} {v}" for v, n in piu[:7]), f"| {t:.0f} s, carico {os.getloadavg()[0]:.1f}")
    qui.foto(f"letterepari-{quale}-{giro}", f)


def prova():
    if not LINUX: return di("   solo su Linux")
    subprocess.run("gh release download nightly -R $GITHUB_REPOSITORY -p rustdesk-1.5.8-x86_64.deb -O /tmp/vecchia.deb && dpkg-deb -x /tmp/vecchia.deb /tmp/vecchia", shell=True, check=True, timeout=300)
    LAVORO.mkdir(exist_ok=True); LAVORO.chmod(0o777); nuova = base.EXE; di("   processori", os.cpu_count(), subprocess.run("grep -m1 'model name' /proc/cpuinfo", shell=True, capture_output=True, text=True).stdout.strip())
    for giro in (1, 2):
        for quale, exe in (("nuova", nuova), ("vecchia", VECCHIA)): base.EXE = exe; misura(quale, giro)
    base.EXE = nuova
