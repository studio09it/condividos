"""Collaudo su Linux: perché la lettura dei nomi si blocca? Una domanda alla volta, col tempo che ci mette e dove sta fermo il programma."""
from base import *


def prova():
    if not LINUX: return
    subprocess.run("sudo apt-get install -y -qq gdb > /dev/null 2>&1", shell=True, timeout=120)
    Atspi = mani.Atspi; Atspi.set_timeout(3000, 5000)
    f = apri_app(); di(f)
    d = Atspi.get_desktop(0); di("programmi:", [(a.get_name(), a.get_process_id()) for a in (d.get_child_at_index(i) for i in range(d.get_child_count())) if a])
    def fermo():
        time.sleep(1.2)
        r = subprocess.run(["sudo", "gdb", "-p", str(f["pid"]), "-batch", "-ex", "bt 30"], capture_output=True, text=True, timeout=60).stdout
        di("   -- dov'è fermo:\n" + "\n".join(x[:200] for x in r.split("\n") if x.startswith("#")))
    visto = [False]
    def chiedi(nome, g):
        t = time.time()
        th = threading.Thread(target=fermo) if nome == "sonda" else None
        try: r = g()
        except Exception as e: r = repr(e)[:120]
        q = time.time() - t
        if q > .5: di(f"   {nome}: {q:.1f}s {r}")
        return r, q > 2
    def giu(n, liv, posto):
        for nome, g in (("ruolo", n.get_role_name), ("nome", n.get_name), ("figli", n.get_child_count), ("stati", lambda: len(n.get_state_set().get_states())), ("interfacce", n.get_interfaces),
                        ("riquadro", lambda: (lambda e: (e.x, e.y, e.width, e.height))(n.get_component_iface().get_extents(Atspi.CoordType.SCREEN)) if n.get_component_iface() else None),
                        ("riquadro-finestra", lambda: (lambda e: (e.x, e.y, e.width, e.height))(n.get_component_iface().get_extents(Atspi.CoordType.WINDOW)) if n.get_component_iface() else None)):
            r, lento = chiedi(nome, g); di("  " * liv, posto, nome, r)
            if lento and not visto[0]:
                visto[0] = True; th = threading.Thread(target=fermo); th.start(); chiedi(nome + " di nuovo", g); th.join()
        if liv > 5: return
        c = n.get_child_count()
        for i in range(min(c, 3)):
            t = time.time(); k = n.get_child_at_index(i); di("  " * liv, posto, "figlio", i, "in", round(time.time() - t, 2), k is not None)
            if k: giu(k, liv + 1, f"{posto}.{i}")
    for i in range(d.get_child_count()):
        a = d.get_child_at_index(i)
        if a and a.get_process_id() == f["pid"]: giu(a, 0, "app")
