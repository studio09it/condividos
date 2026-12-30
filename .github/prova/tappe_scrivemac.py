"""Sul Mac: dopo che cosa i campi non prendono più quello che si scrive. Prima con gli aiuti per chi non vede accesi (servono per leggere i nomi), poi spenti."""
from base import *
import mani, tappe_principale as P


def prova():
    f, pc = P.con_un_computer(); di("  computer", pc)
    def valori(): return [(p["valore"], p["stato"]) for p in qui.pezzi(f) if p["ruolo"] == "AXTextField"]
    def chi(): r = subprocess.run(["osascript", "-e", 'tell application "System Events" to get name of first process whose frontmost is true'], capture_output=True, text=True); return r.stdout.strip() or r.stderr.strip()[:80]
    def scrive(dopo, testo):
        P.campo(f, "Crealo"); time.sleep(.5); qui.scrivi(testo); time.sleep(.8); v = valori()
        esito(f"scrive: dopo {dopo}", any(testo in x[0] for x in v), (v, chi())); qui.foto(f"scrive-{dopo.replace(' ', '-')}", f); qui.tasto("Escape"); time.sleep(.5)
    posti = {}
    p = qui.aspetta_nome(f, "Crealo", 10); posti["campo"] = (p["x"] - 60, p["y"] + p["h"] // 2)
    scrive("niente", "uno")
    P.campo(f, "Crealo"); qui.scrivi("abc"); qui.tasto("cmd+a"); qui.scrivi("due"); v = valori(); esito("scrive: seleziona tutto", any(x[0] == "due" for x in v), (v, chi())); qui.tasto("Escape")
    scrive("seleziona tutto", "tre")
    p = qui.trova(f, f"Altro su {pc}"); posti["altro"] = (p["x"] + p["w"] // 2, p["y"] + p["h"] // 2)
    qui.premi(f, f"Altro su {pc}"); time.sleep(.6); p = qui.trova(f, "Cambia nome"); posti["voce"] = p and (p["x"] + p["w"] // 2, p["y"] + p["h"] // 2); qui.tasto("Escape"); time.sleep(.5)
    scrive("menu chiuso con Esc", "qua")
    qui.premi(f, f"Collegati a {pc}", parte=True, destro=True); time.sleep(.6); qui.tasto("Escape"); time.sleep(.5)
    scrive("menu col tasto destro", "cin")
    qui.premi(f, f"Altro su {pc}"); qui.premi(f, "Cambia nome"); qui.aspetta_nome(f, "Salva", 5); time.sleep(.8)
    di("   appena aperta", valori(), chi()); qui.scrivi("sei"); time.sleep(.5); v = valori(); esito("scrive: nella finestrella, senza cliccare", any("sei" in x[0] for x in v), (v, chi())); qui.foto("scrive-finestrella", f)
    p = qui.trova(f, "Annulla"); s = qui.trova(f, "Salva"); posti["nome"] = (p["x"], p["y"] - 60)
    qui.clic(*posti["nome"]); qui.scrivi("set"); time.sleep(.5); v = valori(); esito("scrive: nella finestrella, dopo un clic", any("set" in x[0] for x in v), (v, chi())); qui.foto("scrive-finestrella-clic", f)
    qui.premi(f, "Annulla"); time.sleep(.6); scrive("la finestrella", "ott")
    # da capo senza accendere gli aiuti: si guarda solo con le foto
    di("   posti", posti); chiudi_app(); prima = qui.finestre(); lancia(); f2 = qui.nuova(prima, 60); time.sleep(8)
    x, y = f2["x"] - f["x"], f2["y"] - f["y"]; q = lambda k: (posti[k][0] + x, posti[k][1] + y)
    app = mani.AS.AXUIElementCreateApplication(f2["pid"]); di("   aiuti accesi?", mani._ax(app, "AXEnhancedUserInterface"))
    mani.AS.AXUIElementSetAttributeValue(app, "AXFrontmost", True); time.sleep(1)
    qui.clic(*q("campo")); qui.scrivi("uno"); time.sleep(.6); qui.foto("senza-aiuti-1-campo", f2); qui.tasto("Escape")
    qui.clic(*q("altro")); time.sleep(.6); qui.foto("senza-aiuti-2-menu", f2); qui.clic(*q("voce")); time.sleep(1); qui.foto("senza-aiuti-3-finestrella", f2)
    qui.scrivi("sei"); time.sleep(.6); qui.foto("senza-aiuti-4-scritto", f2); qui.tasto("cmd+a"); qui.scrivi("Studio"); time.sleep(.6); qui.foto("senza-aiuti-5-riscritto", f2); qui.tasto("Return"); time.sleep(1.5); qui.foto("senza-aiuti-6-salvato", f2)
    qui.clic(*q("campo")); qui.scrivi("stu"); time.sleep(1); qui.foto("senza-aiuti-7-cerca", f2)
    di("   aiuti accesi alla fine?", mani._ax(app, "AXEnhancedUserInterface"))
