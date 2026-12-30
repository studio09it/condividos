"""Le mani e gli occhi della prova: finestre, clic, tasti, foto e quello che l'app dice a un lettore di schermo.
Windows: MSAA (oleacc). Linux: AT-SPI, xdotool e import. Mac: AX, eventi di Quartz e screencapture."""
import os, pathlib, re, subprocess, sys, time
WIN, MAC = sys.platform == "win32", sys.platform == "darwin"
FOTO = pathlib.Path(os.environ.get("FOTO", "foto")).absolute(); FOTO.mkdir(exist_ok=True)

if WIN:
    import ctypes, ctypes.wintypes as w
    from PIL import ImageGrab
    import comtypes, comtypes.client, comtypes.automation
    comtypes.client.GetModule("oleacc.dll")
    from comtypes.gen.Accessibility import IAccessible
    u = ctypes.windll.user32
    ctypes.windll.shcore.SetProcessDpiAwareness(2)

    def finestre():
        out = []
        @ctypes.WINFUNCTYPE(ctypes.c_bool, w.HWND, w.LPARAM)
        def f(h, _):
            if u.IsWindowVisible(h):
                n = u.GetWindowTextLengthW(h); t = ctypes.create_unicode_buffer(n + 1); u.GetWindowTextW(h, t, n + 1)
                c = ctypes.create_unicode_buffer(256); u.GetClassNameW(h, c, 256)
                r = w.RECT(); u.GetWindowRect(h, ctypes.byref(r)); p = w.DWORD(); u.GetWindowThreadProcessId(h, ctypes.byref(p))
                if ("FLUTTER" in c.value or c.value == "RustdeskMultiWindow") and r.right > r.left:
                    out.append({"id": h, "titolo": t.value, "classe": c.value, "pid": p.value, "x": r.left, "y": r.top, "w": r.right - r.left, "h": r.bottom - r.top})
            return True
        u.EnumWindows(f, 0)
        return out

    def _vista(h):
        trovate = []
        @ctypes.WINFUNCTYPE(ctypes.c_bool, w.HWND, w.LPARAM)
        def f(k, _):
            c = ctypes.create_unicode_buffer(256); u.GetClassNameW(k, c, 256)
            if c.value == "FLUTTERVIEW": trovate.append(k)
            return True
        u.EnumChildWindows(h, f, 0)
        return (trovate or [h])[0]

    def albero(fin, giri=2):
        """[(livello, ruolo, nome, valore, stato, x, y, w, h)]; la prima domanda accende i nomi, la seconda li legge."""
        h, out = _vista(fin["id"]), []
        def un(a, k, liv):
            def g(f, d=""):
                try: return f()
                except Exception: return d
            nome, ruolo, val, st = g(lambda: a.accName(k)) or "", g(lambda: a.accRole(k), 0), g(lambda: a.accValue(k)) or "", g(lambda: a.accState(k), 0)
            r = g(lambda: a.accLocation(k), (0, 0, 0, 0))
            out.append((liv, ruolo, nome, val, st, *r))
        def giu(a, liv):
            if liv > 60 or len(out) > 3000: return
            un(a, 0, liv)
            n = a.accChildCount
            if not n: return
            arr, ott = (comtypes.automation.VARIANT * n)(), ctypes.c_long()
            ctypes.oledll.oleacc.AccessibleChildren(a, 0, n, arr, ctypes.byref(ott))
            for i in range(ott.value):
                v = arr[i].value
                if isinstance(v, int): un(a, v, liv + 1)
                elif v is not None: giu(v.QueryInterface(IAccessible), liv + 1)
        for i in range(giri):
            out.clear(); p = ctypes.POINTER(IAccessible)()
            ctypes.oledll.oleacc.AccessibleObjectFromWindow(h, 0xFFFFFFFC, ctypes.byref(IAccessible._iid_), ctypes.byref(p))
            try: giu(p, 0)
            except Exception as e: out.append((0, "errore", repr(e), "", 0, 0, 0, 0, 0))
            if len(out) > 6: break
            time.sleep(1.5)
        return out

    def muovi(x, y): u.SetCursorPos(int(x), int(y))
    def clic(x, y, destro=False):
        muovi(x, y); time.sleep(.25); a, b = (8, 16) if destro else (2, 4)
        u.mouse_event(a, 0, 0, 0, 0); time.sleep(.07); u.mouse_event(b, 0, 0, 0, 0); time.sleep(.4)
    def rotella(x, y, giri):
        muovi(x, y); time.sleep(.2)
        for _ in range(abs(giri)): u.mouse_event(0x0800, 0, 0, 120 if giri > 0 else -120, 0); time.sleep(.08)
        time.sleep(.5)
    class _KI(ctypes.Structure): _fields_ = [("vk", w.WORD), ("scan", w.WORD), ("fl", w.DWORD), ("t", w.DWORD), ("ex", ctypes.c_void_p), ("riempi", ctypes.c_ulong * 2)]
    class _IN(ctypes.Structure): _fields_ = [("tipo", w.DWORD), ("ki", _KI)]
    def _tasto(vk, scan, fl): i = _IN(1, _KI(vk, scan, fl, 0, None)); u.SendInput(1, ctypes.byref(i), ctypes.sizeof(_IN))
    def scrivi(t, ms=30):
        for c in t: _tasto(0, ord(c), 4); _tasto(0, ord(c), 6); time.sleep(ms / 1000)
        time.sleep(.3)
    VK = dict(Return=13, Escape=27, Tab=9, BackSpace=8, Delete=46, Down=40, Up=38, Left=37, Right=39, ctrl=17, shift=16, alt=18, F2=113)
    def tasto(nome):
        k = [VK.get(p) or ord(p.upper()) for p in nome.split("+")]  # Flutter riconosce il tasto dal codice di scansione, e le frecce solo se «estese»
        for v in k: _tasto(v, u.MapVirtualKeyW(v, 0), int(v in range(33, 47))); time.sleep(.06)  # tutti insieme no: quando Flutter guarda, Ctrl sarebbe già su
        for v in reversed(k): _tasto(v, u.MapVirtualKeyW(v, 0), 2 + int(v in range(33, 47))); time.sleep(.06)
        time.sleep(.3)
    def misura(fin, x, y, larga, alta): u.SetWindowPos(fin["id"], 0, x, y, larga, alta, 0x14); time.sleep(1.2)
    def davanti(fin):
        if u.GetForegroundWindow() == fin["id"]: return  # Alt, che serve a poterla portare avanti, a una che c'è già toglie la tastiera
        u.keybd_event(0x12, 0, 0, 0); u.keybd_event(0x12, 0, 2, 0); u.SetForegroundWindow(fin["id"]); time.sleep(.6)
    def chiudi(fin): u.PostMessageW(fin["id"], 0x10, 0, 0); time.sleep(1.5)
    def foto(nome, fin=None):
        f = FOTO / f"{nome}.png"; r = None
        if fin: d = next((x for x in finestre() if x["id"] == fin["id"]), fin); r = (d["x"], d["y"], d["x"] + d["w"], d["y"] + d["h"])
        ImageGrab.grab(r, all_screens=True).save(f); print("  foto", nome, r or "", flush=True)
elif MAC:
    import Quartz as Q
    import ApplicationServices as AS

    def finestre():
        out = []
        for f in Q.CGWindowListCopyWindowInfo(Q.kCGWindowListOptionOnScreenOnly | Q.kCGWindowListExcludeDesktopElements, 0) or []:
            b = f["kCGWindowBounds"]
            # livello 3: chi riceve sta sopra a tutte
            if f.get("kCGWindowOwnerName") != "CondividOS" or f.get("kCGWindowLayer", 0) not in (0, 3) or b["Height"] < 60: continue
            out.append({"id": int(f["kCGWindowNumber"]), "titolo": f.get("kCGWindowName") or "", "classe": "", "sopra": f.get("kCGWindowLayer") == 3, "pid": int(f["kCGWindowOwnerPID"]), "x": int(b["X"]), "y": int(b["Y"]), "w": int(b["Width"]), "h": int(b["Height"])})
        return out

    def _ax(e, nome, base=None):
        r, v = AS.AXUIElementCopyAttributeValue(e, nome, None)
        return v if r == 0 and v is not None else base

    def _posto(e):
        a, b = _ax(e, "AXPosition"), _ax(e, "AXSize")
        if a is None or b is None: return (0, 0, 0, 0)
        p, s = AS.AXValueGetValue(a, AS.kAXValueCGPointType, None)[1], AS.AXValueGetValue(b, AS.kAXValueCGSizeType, None)[1]
        return (int(p.x), int(p.y), int(s.width), int(s.height))

    def _finestra(fin):
        """La finestra AX col titolo di [fin] e, fra quelle, nel suo posto: se è sparita dallo schermo non se ne prende un'altra."""
        app = AS.AXUIElementCreateApplication(fin["pid"])
        AS.AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface", True)
        d = next((x for x in finestre() if x["id"] == fin["id"]), fin)
        ff = _ax(app, "AXWindows", []) or []
        return min(ff, key=lambda e: (_ax(e, "AXTitle") != d["titolo"], sum(abs(a - b) for a, b in zip(_posto(e), (d["x"], d["y"], d["w"], d["h"])))), default=None)

    def _nomi(pid, va): AS.AXUIElementSetAttributeValue(AS.AXUIElementCreateApplication(pid), "AXEnhancedUserInterface", va); time.sleep(1.5)
    def persi():
        """Gli aggiornamenti per il lettore di schermo che il motore ha buttato via: da lì i nomi mancano o sono vecchi. Con la 1.6.0 succede appena si apre un fumetto dentro un altro pulsante."""
        return (FOTO / "app.log").read_bytes().count(b"Failed to update ui::AXTree")
    _gia = [0]
    def albero(fin, giri=3):
        if persi() > _gia[0]:  # il mouse via dal fumetto, a metà del bordo sinistro, e i nomi da capo
            print("   il lettore di schermo ha perso dei pezzi: da capo", flush=True); muovi(2, Q.CGDisplayPixelsHigh(Q.CGMainDisplayID()) // 2); time.sleep(.4)
            for va in (False, True): _nomi(fin["pid"], va)
            _gia[0] = persi()
        out = []
        def giu(e, liv):
            if liv > 60 or len(out) > 3000: return
            nome = next((str(v) for v in (_ax(e, k) for k in ("AXDescription", "AXTitle")) if v), "")
            st = ",".join(k for k, q in (("spento", _ax(e, "AXEnabled", True) in (False, 0)), ("fuoco", bool(_ax(e, "AXFocused", False))), ("scelto", bool(_ax(e, "AXSelected", False)))) if q)
            out.append((liv, str(_ax(e, "AXRole", "")), nome, str(_ax(e, "AXValue", ""))[:200], st, *_posto(e)))
            for c in _ax(e, "AXChildren", []) or []: giu(c, liv + 1)
        for _ in range(giri):
            out.clear(); e = _finestra(fin)
            if e is not None: giu(e, 0)
            # le finestre piccole hanno pochi pezzi: basta che qualcuno, oltre alla finestra, abbia un nome suo
            if len(out) > 12 or sum(bool(r[2]) and r[2] != fin["titolo"] for r in out) > 1: break
            # ogni finestra ha un motore suo, che comincia a dire i nomi solo quando l'attributo CAMBIA
            for va in (False, True): _nomi(fin["pid"], va)
        return out

    def _mouse(tipo, x, y, tasto=0, clic=1):
        if tipo in (Q.kCGEventLeftMouseDown, Q.kCGEventRightMouseDown): libera(x, y)  # ogni clic, anche quello doppio e il trascinamento
        e = Q.CGEventCreateMouseEvent(None, tipo, (x, y), tasto)
        Q.CGEventSetFlags(e, 0)  # se no dopo ctrl o cmd un clic li avrebbe ancora premuti
        Q.CGEventSetIntegerValueField(e, Q.kCGMouseEventClickState, clic); Q.CGEventPost(Q.kCGHIDEventTap, e); time.sleep(.05)
    def muovi(x, y): _mouse(Q.kCGEventMouseMoved, x, y)
    guardate, domande = set(), []
    def libera(x, y):
        """Una domanda di macOS davanti a quel punto compare quando vuole e si prende i clic. A quella sulla rete locale si risponde di no; a quella sullo schermo, che non ha il no ed è già concesso, «Allow» come farebbe una persona: se no torna a ogni collegamento."""
        def schermo(): return Q.CGWindowListCopyWindowInfo(Q.kCGWindowListOptionOnScreenOnly | Q.kCGWindowListExcludeDesktopElements, 0) or []
        for f in schermo():  # da davanti a dietro
            n, chi, b = f["kCGWindowNumber"], f.get("kCGWindowOwnerName"), f["kCGWindowBounds"]
            if not (b["X"] <= x < b["X"] + b["Width"] and b["Y"] <= y < b["Y"] + b["Height"]): continue
            if chi == "CondividOS": return
            if n in guardate or b["Width"] > 700: continue  # il Dock e altri hanno finestre trasparenti grandi quanto lo schermo
            pezzi = []
            def giu(e, liv=0):
                pezzi.append((e, str(_ax(e, "AXRole", "")), next((str(v) for v in (_ax(e, k) for k in ("AXTitle", "AXDescription", "AXValue")) if v), "")))
                for c in (_ax(e, "AXChildren", []) or []) if liv < 12 else []: giu(c, liv + 1)
            for e in _ax(AS.AXUIElementCreateApplication(f["kCGWindowOwnerPID"]), "AXWindows", []) or []: giu(e)
            if pezzi: guardate.add(n)
            print("   davanti a", (x, y), "c'è una finestra di", chi, tuple(int(b[k]) for k in ("X", "Y", "Width", "Height")), "|".join(t for _, _, t in pezzi if t)[:300], flush=True)
            tasti = {t.replace("\u2019", "'"): e for e, r, t in pezzi if r == "AXButton"}
            risposta = next((t for t in ("Don't Allow", "Allow") if t in tasti), None)
            if not risposta and chi != "UserNotificationCenter": continue
            domande.append("|".join(t for _, _, t in pezzi if t)); foto(f"macos-{len(domande)}")
            if risposta: print(f"   premo «{risposta}»:", AS.AXUIElementPerformAction(tasti[risposta], "AXPress"), flush=True); time.sleep(1.5)
            if any(g["kCGWindowNumber"] == n for g in schermo()): subprocess.run(["killall", chi]); time.sleep(1.5)
            ancora = any(g["kCGWindowNumber"] == n for g in schermo()); print("   è ancora lì:", ancora, flush=True)
            if not ancora: return libera(x, y)  # dietro può essercene un'altra
    def clic(x, y, destro=False):
        muovi(x, y); time.sleep(.25); a, b, t = (Q.kCGEventRightMouseDown, Q.kCGEventRightMouseUp, 1) if destro else (Q.kCGEventLeftMouseDown, Q.kCGEventLeftMouseUp, 0)
        _mouse(a, x, y, t); _mouse(b, x, y, t); time.sleep(.4)
    def rotella(x, y, giri):
        muovi(x, y)
        for _ in range(abs(giri)): Q.CGEventPost(Q.kCGHIDEventTap, Q.CGEventCreateScrollWheelEvent(None, Q.kCGScrollEventUnitLine, 1, 5 if giri > 0 else -5)); time.sleep(.08)
        time.sleep(.5)
    def scrivi(t, ms=30):
        for c in t:
            for giu in (True, False):
                e = Q.CGEventCreateKeyboardEvent(None, 0, giu); Q.CGEventSetFlags(e, 0); Q.CGEventKeyboardSetUnicodeString(e, len(c), c); Q.CGEventPost(Q.kCGHIDEventTap, e); time.sleep(ms / 2000)
        time.sleep(.3)
    TASTI = dict(Return=36, Escape=53, Tab=48, BackSpace=51, Delete=117, Down=125, Up=126, Left=123, Right=124, F2=120, **dict(zip("asdfhgzxcvbqweryt1234650978ouipljknm,.", (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 29, 25, 26, 28, 31, 32, 34, 35, 37, 38, 40, 45, 46, 43, 47))))
    def tasto(nome):
        *mod, k = nome.split("+")
        # col segno del tasto di sinistra: è quello che guarda Flutter
        fl = sum(dict(ctrl=Q.kCGEventFlagMaskControl | 1, cmd=Q.kCGEventFlagMaskCommand | 8, shift=Q.kCGEventFlagMaskShift | 2, alt=Q.kCGEventFlagMaskAlternate | 32)[m] for m in mod)
        for giu in (True, False):
            e = Q.CGEventCreateKeyboardEvent(None, TASTI[k], giu); Q.CGEventSetFlags(e, fl); Q.CGEventPost(Q.kCGHIDEventTap, e); time.sleep(.05)
        time.sleep(.4)
    def schermo_grande():
        """I Mac Apple Silicon di GitHub partono con uno schermo di 1024x768: le finestre larghe ne escono e chi riceve, che sta sopra a tutte, copre i pulsanti."""
        s = Q.CGMainDisplayID(); modi = sorted({(Q.CGDisplayModeGetWidth(m), Q.CGDisplayModeGetHeight(m)): m for m in Q.CGDisplayCopyAllDisplayModes(s, None) or []}.items(), key=lambda x: x[0])
        ora = lambda: (Q.CGDisplayPixelsWide(s), Q.CGDisplayPixelsHigh(s)); prima = ora()
        if modi and prima[0] < 1600:
            r, c = Q.CGBeginDisplayConfiguration(None)
            Q.CGConfigureDisplayWithDisplayMode(c, s, next((m for g, m in modi if g[0] >= 1600), modi[-1][1]), None); Q.CGCompleteDisplayConfiguration(c, Q.kCGConfigureForSession); time.sleep(3)
        return prima, "->", ora(), "si poteva", [g for g, _ in modi]
    def misura(fin, x, y, larga, alta):
        e = _finestra(fin)
        for _ in range(2):  # coi nomi accesi, cambiando insieme posto e grandezza il posto si perde
            for nome, v in (("AXPosition", AS.AXValueCreate(AS.kAXValueCGPointType, Q.CGPointMake(x, y))), ("AXSize", AS.AXValueCreate(AS.kAXValueCGSizeType, Q.CGSizeMake(larga, alta)))): AS.AXUIElementSetAttributeValue(e, nome, v)
            time.sleep(.7)
    def davanti(fin):
        AS.AXUIElementSetAttributeValue(AS.AXUIElementCreateApplication(fin["pid"]), "AXFrontmost", True); AS.AXUIElementPerformAction(_finestra(fin), "AXRaise"); time.sleep(.6)
    def chiudi(fin):
        b = _ax(_finestra(fin), "AXCloseButton")
        if b is not None: AS.AXUIElementPerformAction(b, "AXPress")
        time.sleep(1.5)
    def foto(nome, fin=None):
        subprocess.run(["screencapture", "-x", *(["-o", "-l", str(fin["id"])] if fin else []), str(FOTO / f"{nome}.png")], timeout=30); print("  foto", nome, (fin["w"], fin["h"]) if fin else "", flush=True)
else:
    import gi
    gi.require_version("Atspi", "2.0")
    from gi.repository import Atspi
    Atspi.init(); Atspi.set_timeout(6000, 20000)
    def _sh(*a):
        try: return subprocess.run(a, capture_output=True, text=True, timeout=20).stdout
        except subprocess.TimeoutExpired: return ""
    def finestre():
        out = []
        for i in _sh("xdotool", "search", "--onlyvisible", "--name", ".*").split():
            g = dict(x.split("=") for x in _sh("xdotool", "getwindowgeometry", "--shell", i).split() if "=" in x)
            cl = _sh("xprop", "-id", i, "WM_CLASS", "_NET_WM_PID", "WM_NAME", "WM_STATE")
            if not re.search(r"condividos|rustdesk", cl.split("\n")[0], re.I) or "WM_STATE:  not found" in cl or int(g.get("WIDTH", 0)) < 30: continue
            p = re.search(r"_NET_WM_PID.*= (\d+)", cl)
            out.append({"id": int(i), "titolo": _sh("xdotool", "getwindowname", i).strip(), "classe": cl.split("\n")[0], "pid": int(p[1]) if p else 0, "x": int(g["X"]), "y": int(g["Y"]), "w": int(g["WIDTH"]), "h": int(g["HEIGHT"])})
        return out
    def albero(fin, giri=2):
        """I posti sotto la presa di Flutter partono dall'angolo della finestra. Serve niente_stallo.c, o ogni posto costa 25 secondi."""
        def giu(n, liv, out):
            if n is None or liv > 60 or len(out) > 3000: return
            try:
                ruolo, c = n.get_role_name(), n.get_component_iface()
                e = c.get_extents(Atspi.CoordType.WINDOW) if c else None
                st = [s.value_nick for s in n.get_state_set().get_states()]
                t = n.get_text_iface(); val = Atspi.Text.get_text(t, 0, min(200, Atspi.Text.get_character_count(t))) if t else ""  # t.get_text è un'altra cosa
                out.append((liv, ruolo, n.get_name() or "", val, ",".join(st), *((e.x, e.y, e.width, e.height) if e else (0, 0, 0, 0))))
                for i in range(n.get_child_count()): giu(n.get_child_at_index(i), liv + 1, out)
            except Exception as x: out.append((liv, "errore", repr(x), "", "", 0, 0, 0, 0))
        d = next((x for x in finestre() if x["id"] == fin["id"]), fin)
        for _ in range(giri):
            tutte, casa = [], Atspi.get_desktop(0)
            for i in range(casa.get_child_count()):
                a = casa.get_child_at_index(i)
                if a is None or a.get_process_id() != fin["pid"]: continue
                for j in range(a.get_child_count()):
                    f = a.get_child_at_index(j)
                    if f and f.get_name() == d["titolo"]: o = []; giu(f, 0, o); tutte.append(o)
            o = max(tutte, key=len, default=[])
            if len(o) > 8: break
            time.sleep(1)
        return [(*r[:5], r[5] + d["x"], r[6] + d["y"], r[7], r[8]) if r[7] > 0 else r for r in o]
    def muovi(x, y): _sh("xdotool", "mousemove", str(int(x)), str(int(y)))
    def clic(x, y, destro=False): _sh("xdotool", "mousemove", str(int(x)), str(int(y)), "sleep", "0.25", "click", "3" if destro else "1"); time.sleep(.4)
    def rotella(x, y, giri): muovi(x, y); time.sleep(.2); _sh("xdotool", "click", "--repeat", str(abs(giri)), "--delay", "80", "4" if giri > 0 else "5"); time.sleep(.5)
    def scrivi(t, ms=40):
        for i in range(0, len(t), 100): _sh("xdotool", "type", "--delay", str(ms), "--", t[i:i + 100])  # a pezzi: _sh si ferma dopo 20 secondi
        time.sleep(.3)
    def tasto(nome): _sh("xdotool", "key", nome); time.sleep(.4)
    def misura(fin, x, y, larga, alta): _sh("xdotool", "windowmove", str(fin["id"]), str(x), str(y), "windowsize", str(fin["id"]), str(larga), str(alta)); time.sleep(1.5)
    def davanti(fin): _sh("xdotool", "windowactivate", "--sync", str(fin["id"])); time.sleep(.6)
    def chiudi(fin): _sh("wmctrl", "-i", "-c", str(fin["id"])); time.sleep(1.5)
    def foto(nome, fin=None):
        f = str(FOTO / f"{nome}.png")
        subprocess.run(["import", "-window", "root", f], check=True)
        if fin:
            d = next((x for x in finestre() if x["id"] == fin["id"]), fin)
            subprocess.run(["convert", f, "-crop", f"{d['w']}x{d['h']}+{d['x']}+{d['y']}", "+repage", f], check=True)
        print("  foto", nome, (fin["w"], fin["h"]) if fin else "", flush=True)

def scrivi_albero(nome, fin):
    a = albero(fin)
    (FOTO / f"{nome}.txt").write_text("\n".join("  " * r[0] + f"{r[1]} | {r[2]!r} | {r[3]!r} | {r[4]} | {r[5:]}" for r in a), encoding="utf-8")
    nomi = [r[2] for r in a if r[2]]
    print(f"  albero {nome}: {len(a)} pezzi, {len(nomi)} con un nome", flush=True)
    return a
