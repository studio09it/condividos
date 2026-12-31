"""Usa l'app vera, installata, come una persona. Il server vero non viene mai contattato (nel file hosts punta qui).
uso: python prova.py <tappa>…   ogni tappa è il file tappe_<nome>.py con dentro prova(); foto ed elenchi dei nomi vanno in FOTO"""
import base, importlib
from base import *

LOGINCTL = r"""#!/bin/bash
# sulle macchine di GitHub nessuno è seduto allo schermo: qui chi chiede risulta collegato allo schermo principale
U=$(id -un); I=$(id -u)
case "$*" in
  *"-p Type"*) echo Type=x11;; *"-p State"*) echo State=active;; *LockedHint*) echo LockedHint=no;; *"-p Display"*) echo "Display=$DISPLAY";;
  *show-session*) printf 'Id=2\nName=%s\nType=x11\nState=active\nActive=yes\nSeat=seat0\nLockedHint=no\nDisplay=%s\n' "$U" "$DISPLAY";;
  *) printf 'SESSION UID USER SEAT TTY\n2 %s %s seat0 tty2\n\n1 sessions listed.\n' "$I" "$U";;
esac
"""


def configura(cartella):
    """Il computer a cui ci si collega: password fissa e accesso diretto con l'indirizzo IP."""
    cartella.mkdir(parents=True, exist_ok=True)
    (cartella / "CondividOS.toml").write_text(f"password = '{PW}'\nsalt = 'abcdef'\n")
    (cartella / "CondividOS2.toml").write_text("[options]\ndirect-server = 'Y'\n")
    (cartella / "CondividOS_local.toml").write_text("[options]\nlang = 'it'\n")
    os.chmod(cartella / "CondividOS.toml", 0o600)


def prepara_windows():
    subprocess.Popen([str(pathlib.Path("CondividOS-setup.exe").resolve()), "--silent-install"], stdout=log, stderr=log)
    esito("installazione silenziosa", aspetta(lambda: os.path.exists(EXE), 90)); time.sleep(12)
    esito("servizio attivo", aspetta(lambda: "RUNNING" in subprocess.run(["sc", "query", "CondividOS"], capture_output=True, text=True).stdout, 40))
    for a in (["--password", PW], ["--option", "direct-server", "Y"]): subprocess.run([EXE, *a], timeout=40, stdout=log, stderr=log)


def prepara_mac():
    """Come se l'utente avesse già dato i permessi: si può solo perché la macchina è usa e getta e senza protezione di sistema."""
    di("schermo:", qui.schermo_grande())
    # appena accesa la macchina è sovraccarica: il 30/12/2026 il Dock, che anima lo schermo intero, è rimasto due minuti ad aspettare le icone
    prima = os.getloadavg()[0]; t = time.time(); aspetta(lambda: os.getloadavg()[0] < 2 * os.cpu_count(), 240, 3); di("carico:", round(prima, 1), "->", round(os.getloadavg()[0], 1), "in", round(time.time() - t), "secondi, processori", os.cpu_count())
    # quando è fermo nemmeno TextEdit si riduce a icona o va a schermo intero (giro 52835404535): riparte senza icone da caricare, e si comincia solo quando TextEdit ci riesce
    if not {"tienidue", "ruba", "dueterminali"} & set(sys.argv):  # quelle la vogliono com'è
        for k in ("persistent-apps", "persistent-others"): subprocess.run(["defaults", "write", "com.apple.dock", k, "-array"])
        subprocess.run(["killall", "Dock"]); time.sleep(6)
        esito("la macchina è sana: TextEdit va nel Dock, a schermo intero e torna", importlib.import_module("tappe_confronto").sana())
    b = subprocess.run(["defaults", "read", "/Applications/CondividOS.app/Contents/Info", "CFBundleIdentifier"], capture_output=True, text=True).stdout.strip()
    for s in ("ScreenCapture", "Accessibility", "ListenEvent", "PostEvent", "Microphone"):
        for db in ("/Library/Application Support/com.apple.TCC/TCC.db", str(CASA / "Library/Application Support/com.apple.TCC/TCC.db")):
            r = subprocess.run(["sudo", "sqlite3", db, "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) "
                                f"VALUES ('kTCCService{s}','{b}',0,2,4,1,NULL,NULL,NULL,'UNUSED',NULL,0,strftime('%s','now'));"], capture_output=True, text=True)
            if r.returncode: di("   permesso", s, r.stderr.strip()[:160])
    configura(CONF); lancia()  # sul Mac è l'app aperta che riceve i collegamenti


def prepara_linux():
    """Due computer: `runner` sullo schermo :99 si collega a `ospite` sullo schermo :98."""
    q = pathlib.Path(__file__).parent
    script = f"""set -e
gcc -shared -fPIC -o /tmp/niente_stallo.so {q}/niente_stallo.c -ldl; chmod 755 /tmp/niente_stallo.so
[ -z "$SPIA" ] || {{ gcc -shared -fPIC -o /tmp/spia.so {q}/spia.c -ldl; chmod 755 /tmp/spia.so; }}
systemctl disable --now condividos rustdesk 2>/dev/null || true; pkill -x rustdesk || true
cat > /usr/bin/loginctl <<'F'
{LOGINCTL}F
chmod 755 /usr/bin/loginctl
useradd -m -s /bin/bash ospite; mkdir -p /tmp/ospite /tmp/xdg-ospite; cp {q}/*.py /tmp/ospite; chown -R ospite /tmp/ospite /tmp/xdg-ospite; chmod 700 /tmp/xdg-ospite; chmod 777 {FOTO}"""
    r = subprocess.run(["sudo", "SPIA=" + os.environ.get("SPIA", ""), "bash", "-c", script], capture_output=True, text=True); di(r.stderr[-400:])
    t = pathlib.Path("/tmp/conf-ospite"); configura(t)
    subprocess.run(["sudo", "bash", "-c", "mkdir -p /home/ospite/.config && rm -rf /home/ospite/.config/condividos && cp -r /tmp/conf-ospite /home/ospite/.config/condividos && chown -R ospite /home/ospite/.config"], check=True)
    subprocess.Popen(["Xvfb", ":98", "-screen", "0", "1440x900x24", "-ac"], stdout=log, stderr=log); time.sleep(2)
    amb = dict(HOME="/home/ospite", USER="ospite", LOGNAME="ospite", SHELL="/bin/bash", PATH=os.environ["PATH"], DISPLAY=":98", LANG="C.UTF-8", LIBGL_ALWAYS_SOFTWARE="1", GTK_MODULES="gail:atk-bridge", XDG_RUNTIME_DIR="/tmp/xdg-ospite", XDG_SESSION_TYPE="x11", FOTO=str(FOTO))
    dentro = (f"{os.environ.get('GESTORE', 'openbox')} > /dev/null 2>&1 & sleep 1; /usr/libexec/at-spi-bus-launcher --launch-immediately > /dev/null 2>&1 & sleep 1; xsetroot -solid '#1F5A7A'; "
              "xterm -geometry 100x30+60+80 -fa Monospace -fs 12 -title Appunti > /dev/null 2>&1 & "
              f"LD_PRELOAD='/tmp/niente_stallo.so{' /tmp/spia.so' if os.environ.get('SPIA') else ''}' /usr/bin/rustdesk --server > {FOTO}/server.log 2>&1 & exec /usr/bin/python3 /tmp/ospite/servo.py")
    s = subprocess.Popen(["sudo", "-u", "ospite", "env", "-i", *(f"{a}={b}" for a, b in amb.items()), "dbus-run-session", "--", "bash", "-c", dentro], cwd="/tmp/ospite", stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=log, text=True)
    base.la = Computer(s)
    esito("l'altro computer risponde", isinstance(base.la.finestre(), list))


def racconta(r):
    """Un rapporto di macOS: chi è caduto, dove, e cosa facevano gli altri fili."""
    try:
        d = json.loads(r.read_text(errors="replace").partition("\n")[2]); im = d["usedImages"]
        di("  CADUTA", r.name, "pid", d["pid"], "nato", d.get("procLaunch"), "caduto", d.get("captureTime"), d.get("exception"), d.get("termination"), d.get("asi"))
        for i, t in enumerate(d["threads"]):
            suo = t.get("triggered"); di("   filo", i, t.get("name") or t.get("queue") or "", "<-- QUESTO" if suo else "")
            for q in t["frames"][:45 if suo else 7]: di("       ", im[q["imageIndex"]].get("name", "?"), q.get("symbol") or hex(q["imageOffset"]), q.get("symbolLocation", ""))
    except Exception as e: di("  rapporto illeggibile", r, repr(e))


def cadute():
    """Le cadute non si vedono: RustDesk le fa finire con un'uscita normale e scrive la traccia nel suo registro. Sul Mac ci sono anche i rapporti di sistema."""
    time.sleep(3); trovate = []; dove = [pathlib.Path(os.environ["APPDATA"]) / "CondividOS/log" if WIN else CASA / "Library/Logs" if MAC else CASA / ".local/share/logs"]
    if WIN: dove.append(pathlib.Path(r"C:\Windows\ServiceProfiles\LocalService\AppData\Roaming\CondividOS\log"))  # il servizio
    if LINUX: subprocess.run("sudo cp -r /home/ospite/.local/share/logs /tmp/log-ospite; sudo chown -R $USER /tmp/log-ospite", shell=True, capture_output=True); dove.append(pathlib.Path("/tmp/log-ospite"))
    for d in dove:
        for r in [r for r in d.rglob("*.log") if WIN or "condividos" in str(r).lower()]:
            righe = r.read_text(errors="replace").split("\n")
            for i, riga in enumerate(righe):
                if "Got signal" in riga: trovate.append(r.name); di("  CADUTA", r, "\n      ".join(["", *righe[i:i + 70]]))
    if MAC:
        cerca = subprocess.run(["sudo", "find", CASA / "Library/Logs/DiagnosticReports", "/Library/Logs/DiagnosticReports", "-iname", "*condividos*"], capture_output=True, text=True).stdout.split()
        for r in cerca:
            subprocess.run(["sudo", "install", "-m", "644", r, FOTO]); f = FOTO / os.path.basename(r)
            # update.scpt di RustDesk accende l'agente (bootstrap) e subito lo fa ripartire (kickstart -k): ogni tanto launchd lo ferma prima che cominci, e macOS ne fa un rapporto. L'app non c'entra
            if 'byProc":"launchd' in f.read_text(errors="replace"): di("  fermata da launchd, non caduta", r)
            elif r.endswith(".ips"): trovate.append(r); racconta(f)
            else: di("  non è una caduta ma un rapporto sull'uso della macchina:", r, "\n     ", "\n      ".join(f.read_text(errors="replace").split("\n")[:14]))
    esito("il programma non è mai caduto", not trovate, trovate)


if __name__ == "__main__":
    (prepara_windows if WIN else prepara_mac if MAC else prepara_linux)()
    esito("accesso diretto in ascolto", aspetta(lambda: porta(21118), 90))
    for tappa in sys.argv[1:]:
        di("==", tappa); inizio = time.time()
        try: importlib.import_module("tappe_" + tappa).prova()
        except Exception:
            traceback.print_exc(file=sys.stdout); esito(f"{tappa}: arriva in fondo", False, "interrotta")
            try: qui.foto(f"errore-{tappa}")
            except Exception as e: di(repr(e))
        di(f"   {tappa}: {time.time() - inizio:.0f} secondi")
    cadute()
    if MAC: log.flush(); n = base.mani.persi(); esito("il lettore di schermo non perde niente", not n, f"{n} aggiornamenti buttati via")
    if MAC: [di("macOS ha chiesto a nome dell'app:", t[:300]) for t in base.mani.domande if "CondividOS" in t]  # su macOS 27 quella sullo schermo c'è anche con la 1.6.0
    if MAC: [shutil.copy(r, FOTO / f"registro-{r.parent.name}-{r.name}") for r in (CASA / "Library/Logs").rglob("*.log") if "condividos" in str(r).lower()]  # quelli di Rust, coi tempi
    log.flush(); t = (FOTO / "app.log").read_text(errors="replace")
    # senza org.freedesktop.ScreenSaver, che un desktop vero ha, Linux non sa tenere acceso lo schermo: lo dice e va avanti
    male = [r for r in t.split("\n") if any(x in r for x in ("EXCEPTION", "Another exception", "Unhandled Exception", "overflowed")) and "ScreenSaver" not in r]
    di("registro:", len(t), "caratteri; righe con un errore dell'interfaccia:", len(male)); [di("   |", r[:300]) for r in male[:12]]
    no = [e for e in esiti if not e[1]]
    di("ESITO:", len(esiti) - len(no), "sì,", len(no), "no"); [di("   NO:", e[0], e[2]) for e in no]
    sys.exit(bool(no))
