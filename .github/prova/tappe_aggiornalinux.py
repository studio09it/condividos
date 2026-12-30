"""Solo Linux: chi ha la versione del sito, col servizio acceso e la finestra aperta, ci installa sopra il .deb nuovo; poi torna indietro, e infine toglie tutto."""
from base import *

NUOVO, VECCHIO = pathlib.Path("condividos_amd64.deb").resolve(), pathlib.Path("vecchia.deb").resolve()


def sh(c, secondi=400): r = subprocess.run(c, shell=True, capture_output=True, text=True, timeout=secondi); return (r.stdout + r.stderr).strip()
def versione(): return sh("dpkg-query -W -f='${Version}' condividos 2>/dev/null")
def del_file(f): return sh(f"dpkg-deb -f {f} Version")
def servizi(): return {p: sh(f"sudo readlink /proc/{p}/exe") for p in sh("pgrep -f 'rustdesk --service'").split() if sh(f"sudo readlink /proc/{p}/exe").startswith("/usr")}
def acceso(): return sh("systemctl is-active rustdesk") == "active" and sh("systemctl is-enabled rustdesk") == "enabled" and any("deleted" not in x for x in servizi().values())
def numero(): return re.sub(r"\D", "", sh("sudo -H /usr/bin/rustdesk --get-id").split("\n")[-1])


def finestra_aperta(): return [r for r in sh(f"pgrep -u {os.getuid()} -a rustdesk").split("\n") if r and not re.search(r"--(server|tray|cm|service)", r)]


def installa(f):
    r = subprocess.run(["sudo", "DEBIAN_FRONTEND=noninteractive", "apt-get", "install", "-y", "--allow-downgrades", "--reinstall", str(f)], capture_output=True, text=True, timeout=400); t = r.stdout + r.stderr
    di("\n      ".join(["   apt:", *t.strip().split("\n")[-12:]])); return r.returncode == 0 and versione() == del_file(f) and aspetta(acceso, 40)


def prova():
    if not LINUX: return di("   solo su Linux")
    # il finto loginctl risponde a chi chiede: al servizio, che è root, direbbe che davanti allo schermo c'è root
    sh("sudo sed -i 's/^U=.*/U=runner; I=1001/' /usr/bin/loginctl"); di("   loginctl:", sh("sudo grep -n '^U=' /usr/bin/loginctl"), "| cartella:", sh("ls -la ~/.config/condividos | head -5"))
    subprocess.run(["gh", "release", "download", "nightly", "-R", os.environ["GITHUB_REPOSITORY"], "-p", "rustdesk-1.5.8-x86_64.deb", "-O", str(VECCHIO)], check=True, timeout=300)
    esito("aggiornalinux: c'è la versione del sito, col servizio acceso", installa(VECCHIO), (versione(), servizi())); sh("sudo -H /usr/bin/rustdesk --password Prova-1234"); id, prima = numero(), servizi()
    f = apri_app(); time.sleep(3); qui.ritrai("aggiornalinux-1-vecchia", f)
    esito("aggiornalinux: quella nuova si installa sopra con la finestra aperta", installa(NUOVO), (versione(), servizi()))
    esito("aggiornalinux: il servizio è ripartito dal programma nuovo", acceso() and not set(prima) & set(servizi()), (prima, servizi())); esito("aggiornalinux: l'ID è lo stesso", id and numero() == id, id)
    esito("aggiornalinux: la password fissa c'è ancora", "password = '" in sh("sudo cat /root/.config/condividos/CondividOS.toml").replace("password = ''", ""))
    v = [p for p in sh("dpkg -L condividos").split("\n") if p.endswith(".desktop")]; esito("aggiornalinux: la voce del menu punta al programma", v and all(sh(f"command -v $(sed -n 's/^Exec=\\([^ ]*\\).*/\\1/p' {p} | head -1)") for p in v), v)
    prima = qui.finestre(); lancia(); time.sleep(6); qui.foto("aggiornalinux-2-riaperta-con-la-vecchia-aperta"); di("   finestre prima e dopo aver riaperto:", len(prima), len(qui.finestre()))
    for w in qui.finestre(): qui.chiudi(w)
    esito("aggiornalinux: chiuse le finestre, il programma di prima esce", aspetta(lambda: not finestra_aperta(), 20), finestra_aperta())
    f = apri_app(); esito("aggiornalinux: riaprendo c'è la grafica nuova", f and qui.aspetta_nome(f, "Il tuo ID", parte=True)); qui.ritrai("aggiornalinux-3-nuova", f); chiudi_app()
    esito("aggiornalinux: si può tornare alla versione di prima", installa(VECCHIO), versione()); f = apri_app(); time.sleep(3); esito("aggiornalinux: e quella si apre", f); qui.foto("aggiornalinux-4-tornata", f); chiudi_app()
    esito("aggiornalinux: e poi di nuovo alla nuova", installa(NUOVO), versione())
    t = sh("sudo DEBIAN_FRONTEND=noninteractive apt-get remove -y condividos"); esito("aggiornalinux: disinstallando non resta né il servizio né il programma", not versione().startswith("1.") or "deinstall" in sh("dpkg-query -W -f='${Status}' condividos"), t[-300:])
    esito("aggiornalinux: niente servizio e niente comando", sh("systemctl is-active rustdesk") != "active" and not pathlib.Path("/usr/bin/rustdesk").exists() and not servizi(), servizi())
