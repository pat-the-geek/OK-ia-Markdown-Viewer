"""Écrit le dernier passage du contrôle des barres et des menus (scripts/tests-interface.sh --plan)
dans le plan de test, dans le coffre de l'iMac, par son serveur MCP — comme les tests MCP (règle de
Patrick, 10/12/2026 : « si des tests sont passés, tu dois les indiquer dans le rapport de tests »).

Une section « Barres et menus : dernier passage », placée sous celle des tests automatiques et
remplacée à chaque passage : une ligne par plateforme passée, ses échecs en clair. Une plateforme
absente de ce passage garde sa ligne d'avant.

Appel : python3 plan_barres.py <dossier build/tests-interface> <profil>…
Chaque profil a laissé `<profil>.resultat` : « ok », « echec » ou « pas-lance », puis ses échecs.
"""
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "MCP"))
from plan import PLAN, FIN as FIN_MCP, client_imac, commit  # noqa: E402

TITRE = "## Barres et menus : dernier passage"
FIN = "<!-- fin du contrôle des barres et des menus -->"
NOMS = {"iphone": "iPhone (18 Pro Max, simulateur)", "iphone-etroit": "iPhone étroit (14 Pro, simulateur)", "ipad": "iPad (Pro 13 pouces, simulateur)",
        "duo": "Duo (simulateur)", "mac": "Mac (app Debug)"}


def lignes_du_passage(dossier, profils, quand):
    rangs = {}
    for p in profils:
        f = dossier / f"{p}.resultat"
        if not f.exists():
            continue
        etat, *echecs = f.read_text(encoding="utf-8").splitlines()
        echecs = [e.strip().lstrip("✘").strip().replace("|", "/") for e in echecs if e.strip()]
        res = {"ok": "☑", "echec": "✗", "pas-lance": "– pas lancé"}.get(etat, etat)
        rangs[p] = f"| {NOMS.get(p, p)} | {res} ({quand}) | {'<br>'.join(echecs[:8])} |"
    return rangs


def main():
    dossier = Path(sys.argv[1])
    profils = sys.argv[2:]
    quand = time.strftime("%d/%m/%Y %H:%M")
    rangs = lignes_du_passage(dossier, profils, quand)
    if not rangs:
        return
    c = client_imac()
    doc = c.ok("mdviewer_get_document", {"path": PLAN, "max_chars": 400000})["content"]
    # Les lignes des plateformes que ce passage n'a pas touchées restent.
    if TITRE in doc and FIN in doc:
        for l in doc[doc.index(TITRE):doc.index(FIN)].splitlines():
            for p, nom in NOMS.items():
                if p not in rangs and l.startswith(f"| {nom} |"):
                    rangs[p] = l
    ordre = [p for p in NOMS if p in rangs]
    section = "\n".join([
        TITRE, "",
        f"Le {quand}, commit {commit()} : `scripts/tests-interface.sh`. Sur l'accueil, le lecteur et "
        "l'éditeur, chaque commande attendue est dans la barre, se touche, reste dans la fenêtre et n'en "
        "chevauche aucune ; les menus « … » s'ouvrent avec leurs entrées ; sur Mac, la barre des menus. "
        "Captures de chaque écran : `build/tests-interface/<plateforme>/`.", "",
        "| Plateforme | Résultat | Ce qui manque |", "|---|---|---|",
        *[rangs[p] for p in ordre], "", FIN])
    raison = f"Contrôle des barres et des menus du {quand}"
    if TITRE in doc and FIN in doc:
        ancien = doc[doc.index(TITRE):doc.index(FIN) + len(FIN)]
        c.ok("mdviewer_update_document", {"path": PLAN, "old_text": ancien, "new_text": section, "reason": raison})
    elif FIN_MCP in doc:
        c.ok("mdviewer_update_document", {"path": PLAN, "old_text": FIN_MCP,
                                          "new_text": FIN_MCP + "\n\n" + section, "reason": raison})
    else:
        titre = next(l for l in doc.splitlines() if l.startswith("# ")) + "\n"
        c.ok("mdviewer_update_document", {"path": PLAN, "old_text": titre,
                                          "new_text": titre + "\n" + section + "\n", "reason": raison})
    print(f"  plan de test : {', '.join(ordre)} écrit(s) dans « {PLAN} »")


if __name__ == "__main__":
    main()
