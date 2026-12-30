"""L'avviso di versione nuova, con un finto condividos.com sulla macchina stessa: il sito vero non viene mai contattato (nel file hosts punta qui).
Su Windows anche «Aggiornamento automatico» acceso: il servizio non deve andare a cercare i programmi di RustDesk."""
from base import *
import http.server, ssl
from tappe_impostazioni import tocca

FILE = "/download/" + ("CondividOS-setup.exe" if WIN else "condividos_amd64.deb" if LINUX else f"CondividOS-{'AppleSilicon' if os.uname().machine == 'arm64' else 'Intel'}.dmg") + ".txt"
APERTI = pathlib.Path("/tmp/aperti.txt")
risposta, chieste, nomi = None, [], set()  # cosa dice il sito finto, le pagine che gli chiedono, i siti che qualcuno prova ad aprire


class Pagine(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        chieste.append(self.path); va = self.path == FILE and risposta is not None; pagina = self.path in ("/", "/de/")
        corpo = (risposta if va else "<title>Sito finto</title><h1>Sito finto</h1>" if pagina else "non trovato").encode()
        self.send_response(200 if va or pagina else 404); self.send_header("Content-Type", "text/plain" if va else "text/html"); self.send_header("Content-Length", str(len(corpo))); self.end_headers(); self.wfile.write(corpo)
    do_POST = do_PUT = do_GET
    def log_message(self, *a): pass


def sito():
    """Il sito finto, con un certificato di cui questa macchina usa e getta si fida."""
    d = pathlib.Path("sito-finto").resolve(); d.mkdir(exist_ok=True); o = lambda *a: subprocess.run(["openssl", *a], cwd=d, check=True, capture_output=True)
    o("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "3", "-keyout", "ca.key", "-out", "ca.crt", "-subj", "/CN=Prova CondividOS", "-addext", "basicConstraints=critical,CA:TRUE", "-addext", "keyUsage=critical,keyCertSign,cRLSign")
    o("req", "-newkey", "rsa:2048", "-nodes", "-keyout", "sito.key", "-out", "sito.csr", "-subj", "/CN=condividos.com")
    (d / "est.txt").write_text("subjectAltName=DNS:condividos.com,DNS:www.condividos.com,DNS:server.condividos.com,DNS:api.rustdesk.com\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nauthorityKeyIdentifier=keyid\n")
    o("x509", "-req", "-in", "sito.csr", "-CA", "ca.crt", "-CAkey", "ca.key", "-CAcreateserial", "-days", "3", "-extfile", "est.txt", "-out", "sito.crt")
    ca = str(d / "ca.crt")
    for c in ([["certutil", "-addstore", "-f", "Root", ca]] if WIN else
              [["sudo", "security", "authorizationdb", "write", "com.apple.trust-settings.admin", "allow"], ["sudo", "security", "add-trusted-cert", "-d", "-r", "trustRoot", "-k", "/Library/Keychains/System.keychain", ca]] if MAC else
              [["sudo", "cp", ca, "/usr/local/share/ca-certificates/prova-condividos.crt"], ["sudo", "update-ca-certificates"], ["sudo", "sysctl", "-w", "net.ipv4.ip_unprivileged_port_start=0"]]):
        r = subprocess.run(c, capture_output=True, text=True, errors="replace", timeout=90); r.returncode and di("   ", c, r.stdout[-300:], r.stderr[-300:])
    x = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); x.load_cert_chain(d / "sito.crt", d / "sito.key"); x.sni_callback = lambda presa, nome, c: nomi.add(nome)
    s = http.server.ThreadingHTTPServer(("" if MAC else "127.0.0.1", 443), Pagine)  # sul Mac una porta bassa si apre senza essere amministratore solo su tutti gli indirizzi
    s.socket = x.wrap_socket(s.socket, server_side=True, do_handshake_on_connect=False); threading.Thread(target=s.serve_forever, daemon=True).start(); return s


def browser_finto():
    """Su Linux non c'è un browser: uno finto scrive gli indirizzi che gli danno."""
    p = pathlib.Path("/tmp/browser-finto"); p.write_text(f'#!/bin/sh\necho "$1" >> {APERTI}\n'); p.chmod(0o755)
    a, m = CASA / ".local/share/applications/browser-finto.desktop", CASA / ".config/mimeapps.list"; a.parent.mkdir(parents=True, exist_ok=True); m.parent.mkdir(exist_ok=True)
    a.write_text("[Desktop Entry]\nType=Application\nName=Browser finto\nExec=/tmp/browser-finto %u\nMimeType=x-scheme-handler/https;x-scheme-handler/http;\n")
    m.write_text("[Default Applications]\nx-scheme-handler/https=browser-finto.desktop\nx-scheme-handler/http=browser-finto.desktop\n")


def aperto(pagina, ancora):
    """Se il pulsante ha aperto quella pagina del sito: su Linux si vede l'indirizzo intero, su Windows nel comando del browser, sul Mac dalla pagina chiesta al sito finto."""
    if LINUX: return APERTI.exists() and f"https://condividos.com{pagina}{ancora}" in APERTI.read_text().split()
    if WIN and f"https://condividos.com{pagina}{ancora}" in subprocess.run(["powershell", "-NoProfile", "-Command", "(Get-CimInstance Win32_Process).CommandLine"], capture_output=True, text=True, errors="replace").stdout: return True
    return MAC and pagina in chieste


def chiudi_browser():
    if WIN: subprocess.run(["powershell", "-NoProfile", "-Command", "Get-Process | ? { $_.Name -match 'msedge|chrome|firefox' } | Stop-Process -Force"], capture_output=True)
    if MAC: subprocess.run(["pkill", "-x", "Safari"])
    APERTI.unlink(missing_ok=True) if LINUX else None; time.sleep(1)


def apri(testo, l="it"):
    """L'app da capo col sito che risponde [testo]; rende la finestra quando ha chiesto la versione."""
    global risposta
    risposta = testo; chieste.clear(); f = apri_app(theme="light", lang=l, **{"first-run-done": "Y"}); chiesto = aspetta(lambda: FILE in chieste, 45); time.sleep(4); return f, chiesto


def prova():
    s = sito(); LINUX and browser_finto()
    v = subprocess.run([EXE, "--version"], capture_output=True, text=True, timeout=60).stdout.strip(); a, b, c = map(int, v.split(".")); nuova = f"{a}.{b}.{c + 1}"; di("   versione provata:", v)
    for nome, testo in (("il sito non ha il numero", None), ("sul sito c'è la stessa", v), ("sul sito c'è una più vecchia", f"{a}.{b - 1}.99"), ("il sito risponde una pagina", "<html>99.9.9</html>")):
        f, chiesto = apri(testo); t = qui.testo(f); esito(f"avviso: {nome}, l'app lo chiede e non dice niente", chiesto and "Il tuo ID" in t and "È uscita la versione" not in t, chieste[:3])
    qui.ritrai("avviso-0-niente", f)
    f, _ = apri(f"{a}.{b + 4}.0"); esito("avviso: i numeri si confrontano come numeri", qui.aspetta_nome(f, f"È uscita la versione {a}.{b + 4}.0."))
    f, _ = apri(nuova + "\n"); esito("avviso: c'è una versione nuova e lo dice", qui.aspetta_nome(f, f"È uscita la versione {nuova}.") and "Si scarica dal sito." in qui.testo(f)); qui.ritrai("avviso-1-nuova", f)
    qui.misura(f, 120, 80, 440, 554); time.sleep(1); esito("avviso: si legge anche nella finestra più stretta", qui.trova(f, f"È uscita la versione {nuova}.") and qui.trova(f, "Scarica")); qui.ritrai("avviso-2-stretta", f); qui.misura(f, 120, 80, 1000, 680); time.sleep(1)
    chiudi_browser(); qui.davanti(f); esito("avviso: Scarica apre il sito al punto giusto", qui.premi(f, "Scarica") and aspetta(lambda: aperto("/", "#scarica"), 40), chieste[-4:]); qui.foto("avviso-3-sito"); chiudi_browser()
    qui.davanti(f); tocca(f, "Impostazioni"); tocca(f, "Informazioni"); esito("avviso: lo dice anche in Informazioni, con la versione che si ha", qui.aspetta_nome(f, f"È uscita la versione {nuova}.") and f"Versione {v}" in qui.testo(f)); qui.ritrai("avviso-4-informazioni", f)
    f, _ = apri(nuova); p = qui.trova(f, f"È uscita la versione {nuova}."); x = p and next((q for q in qui.pezzi(f) if "Chiudi" in q["nome"].split("\n") and abs(q["y"] + q["h"] / 2 - p["y"] - p["h"] / 2) < 40), None)
    if x: qui.clic(x["x"] + x["w"] // 2, x["y"] + x["h"] // 2); time.sleep(1)
    esito("avviso: la sua × lo toglie e l'app resta aperta", x and qui.trova(f, "Il tuo ID", parte=True) and not qui.trova(f, f"È uscita la versione {nuova}."), x); qui.ritrai("avviso-5-tolto", f)
    chiudi_browser(); f, _ = apri(nuova, "de"); esito("avviso: in tedesco apre il sito in tedesco", qui.premi(f, "Herunterladen", 15) and aspetta(lambda: aperto("/de/", "#download"), 40), chieste[-4:]); qui.ritrai("avviso-6-tedesco", f); chiudi_browser()
    if WIN:
        chiudi_app(); subprocess.run([EXE, "--option", "allow-auto-update", "Y"], timeout=40, stdout=log, stderr=log); nomi.clear()
        subprocess.run(["powershell", "-NoProfile", "-Command", "Restart-Service CondividOS -Force"], capture_output=True, timeout=90); time.sleep(80)  # il primo controllo sarebbe 30 secondi dopo l'avvio
        esito("avviso: con «Aggiornamento automatico» acceso nessuno va a cercare RustDesk", "Y" in subprocess.run([EXE, "--option", "allow-auto-update"], capture_output=True, text=True, timeout=40).stdout and not any(n and "rustdesk" in n for n in nomi), sorted(map(str, nomi)))
    s.shutdown(); s.server_close()
