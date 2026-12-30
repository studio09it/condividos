"""Un tunnel tolto e rimesso, chiudendo e riaprendo la finestra ogni volta: deve restare in elenco e portare dove deve.
Il 30/12/2026, su un Mac Intel di GitHub, dopo averlo tolto e rimesso alla riapertura non c'era più."""
from base import *
import tappe_terminale as t

TOGLI, SCHEDA = "Togli questo tunnel", CONF / "peers" / f"{IP}.toml"


def disco():
    """L'elenco come sta scritto su disco."""
    m = re.search(r"^port_forwards = (\[.*?\])\s*$", SCHEDA.read_text(encoding="utf-8", errors="replace"), re.M | re.S) if SCHEDA.exists() else None
    return m and re.sub(r"\s+", "", m[1])


def prova(volte=10):
    t.LAVORO.mkdir(exist_ok=True); t.LAVORO.chmod(0o777); (t.LAVORO / "ciao.txt").write_bytes(t.PAGINA)
    di_la, di_qui = t.libere(2); spegni = t.accendi(di_la); riga = f"porta {di_la} dell'altro computer"; apri_app(); persi, non_messi, spariti, fermi = [], [], [], []
    f = t.apri("--port-forward"); t.aggiungi(f, di_qui, di_la); esito("rimetti: il tunnel entra nell'elenco", qui.aspetta_nome(f, riga, 8), disco())
    for n in range(volte):
        if not t.arriva(di_qui): fermi.append(n)
        a = disco(); porta(di_qui); qui.premi(f, TOGLI); via = aspetta(lambda: not qui.trova(f, riga), 5); b = disco()
        if not via: persi.append(n); qui.ritrai(f"rimetti-{n}-1-non-tolto", f); qui.premi(f, TOGLI); aspetta(lambda: not qui.trova(f, riga), 5)
        time.sleep((0, .3, 1, 3)[n % 4]); t.aggiungi(f, di_qui, di_la); messo = qui.aspetta_nome(f, riga, 5); c = disco()
        if not messo:
            non_messi.append(n); qui.ritrai(f"rimetti-{n}-2-non-messo", f); di("   non messo:", [r for r in qui.testo(f).split("\n") if "port" in r.lower()][:9]); t.aggiungi(f, di_qui, di_la)
        t.chiudi(f); d = disco(); f = t.apri("--port-forward"); c_e = qui.aspetta_nome(f, riga, 8); di("   giro", n, "| con:", a, "| tolto:", b, "| rimesso:", c, "| chiusa:", d, "| riaperta:", disco(), bool(c_e))
        if not c_e: spariti.append(n); qui.ritrai(f"rimetti-{n}-3-sparito", f); t.aggiungi(f, di_qui, di_la)
    esito("rimetti: il clic sulla × arriva sempre", not persi, (persi, "su", volte)); esito("rimetti: rimesso, torna subito nell'elenco", not non_messi, (non_messi, "su", volte))
    esito("rimetti: riaperta la finestra, il tunnel rimesso c'è ancora", not spariti, (spariti, "su", volte)); esito("rimetti: ogni volta porta dove deve", not fermi, (fermi, "su", volte)); qui.premi(f, TOGLI); t.chiudi(f); spegni()
