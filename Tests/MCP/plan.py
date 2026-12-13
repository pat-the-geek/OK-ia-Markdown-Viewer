"""Écrit le résultat d'un passage des tests dans le plan de test, dans le coffre de l'iMac, par son
serveur MCP (règle de Patrick, 10/12/2026 : « si des tests sont passés, tu dois les indiquer dans le
rapport de tests »).

Le serveur et son jeton sont ceux que Claude utilise déjà (la configuration de Claude pour le Mac,
serveur « md-viewer ») ; le jeton n'est jamais affiché. Deux écritures, chacune une révision signée
« tests-mcp » :
- la case d'état de chaque ligne couverte : « ☑ 🤖 » (passé, rien à faire à la main), « ☑ 🤖 + ☐ »
  (le fond passé, ce qui se voit reste à regarder ; « ☑ 🤖 + ☑ » quand c'est fait, et gardé),
  « ✗ 🤖 » (en échec) ;
- la sous-section « Dernier passage des tests automatiques » : la date, le commit, chaque essai et
  son résultat.
"""
import json
import os
import re
import subprocess
from pathlib import Path

from client import ClientMCP

CONFIG = Path("~/Library/Application Support/Claude/claude_desktop_config.json").expanduser()
PLAN = "coffre md viewer/2026/12/Plan de test de la 1.7.md"
# Les résultats du dernier passage, en tête du plan, juste sous son titre : c'est ce que Patrick
# voit en l'ouvrant (avant le 11/12 ils étaient à la ligne 179, sous le schéma, et passaient inaperçus).
TITRE = "## Tests automatiques : dernier passage"
FIN = "<!-- fin du dernier passage des tests automatiques -->"
ANCIEN = "### Dernier passage des tests automatiques"  # l'ancienne place, retirée au premier passage

# Le début unique d'une ligne du plan → (les essais qui la couvrent, partiel : il reste à regarder).
LIGNES = {
    "| **Créer** : « Mets le plan de test 1.7": (["doublon"], True),
    "| Créer deux fois le même titre": (["doublon"], False),
    "| **Modèle par MCP**": (["modele"], True),
    "| **Modifier** : « Dans le plan de test": (["modifier"], False),
    "| Un document annoté (stabilo) modifié par l'assistant": (["annotations"], False),
    "| Masquage des données actif": (["masquage"], False),
    "| « Coffre en lecture seule » allumé": (["lecture-seule"], True),
    "| **Insérer** (276)": (["inserer"], True),
    "| **Diagramme** (276)": (["inserer"], True),
    "| « Dans ce document, raccourcis le deuxième paragraphe": (["modifier"], True),
    "| Le journal n'apparaît nulle part": (["modifier"], True),
    "| **286** : « Ouvre ce document dans l'éditeur »": (["editeur"], True),
    "| **286** : Claude et Codex écrivent en même temps": (["concurrence"], False),
    "| **287** : « annule ta dernière modification »": (["editeur"], False),
    "| **287 — Diapositives**": (["diapositives"], True),
    "| **287** : « Renomme ce document en": (["deplacer", "editeur"], False),
    "| **287** : « Ajoute une illustration SVG": (["images"], True),
    "| **297 — Remplacer, retirer une image**": (["images"], True),
    "| **299 — Recharger le coffre du Mac**": (["rafraichir"], True),
    "| **287 — Diagramme calculé**": (["diagrammes"], True),
    "| **287 — Montrer, puis appliquer**": (["proposer-accepter", "proposer-refuser"], True),
    "| **Accès simultané avec un vrai agent Codex**": (["codex"], False),
    "| **301 — Statistiques par MCP**": (["statistiques"], False),
    "| **302 — Notes pour l'assistant par MCP**": (["notes"], False),
    # 13/12/2026 — les lignes que couvrent les tests de l'éditeur et du rendu (scripts/tests.sh) :
    # le fond est vérifié, ce qui se voit reste à regarder.
    "| **Prompt — Copier le prompt**": (["unitaires"], True),
    "| Listes : continuer au retour": (["unitaires"], True),
    "| « Annuler ce changement » → le passage d'avant revient": (["unitaires"], True),
    "| Une séance dans l'éditeur, plusieurs enregistrements": (["unitaires"], True),
    "| Le document modifié dans Obsidian ou TextEdit": (["unitaires", "revisions-gestes"], True),
    "| Claude insère un tableau ou un diagramme": (["unitaires", "revisions-gestes"], True),
    "| **281 — Nouvelle diapositive**": (["unitaires"], True),
    "| **274 — Plan des diapositives**": (["unitaires"], True),
    "| **281 — Modifier cette diapositive…**": (["unitaires"], True),
    "| **281 — Découper cette diapositive**": (["unitaires"], True),
    "| **279 — Coffre Obsidian**": (["unitaires"], True),
    "| **300** : les images rangées sous le dossier": (["unitaires"], True),
    "| **297** : une formule écrite": (["unitaires"], True),
    "| **301 — La coloration du code**": (["unitaires"], True),
    "| **301 — Pour s'amuser**": (["unitaires"], True),
    "| **304 — Le prompt coloré**": (["unitaires"], True),
    "| **305 — Une autre proposition, la légende**": (["unitaires"], True),
    "| **305 — Sans réseau ou sans réponse**": (["unitaires"], True),
    # Les traductions, l'aide en ligne, les exports, et les nouveaux essais MCP.
    "| **300** : l'app en allemand, espagnol, italien": (["noms-du-coffre"], True),
    "| **304 — L'aide dans une autre langue**": (["aide-langues"], True),
    "| **304 — L'aide connaît la 1.7**": (["aide-langues"], True),
    "| **301** : les exports Word et PowerPoint": (["exports-word", "exports-pptx"], False),
    "| **280** : export Word et PowerPoint": (["exports-word", "exports-pptx"], False),
    "| **287** : un diaporama dont une diapositive a deux colonnes": (["exports-pptx"], True),
    "| Interrupteurs coupés (par défaut)": (["sans-autorisation"], True),
    "| **287** : la carte laissée plus d'une minute": (["proposer-tard"], True),
    "| **Appareil relié** (le 282 des deux côtés)": (["appareil-relie"], True),
    "| **Lien internet par MCP**": (["liens"], True),
}


def client_imac():
    srv = json.loads(CONFIG.read_text())["mcpServers"]["md-viewer"]
    url = next(a for a in srv["args"] if a.startswith("http"))
    jeton = srv["env"]["MDVIEWER_AUTH"]
    jeton = jeton[7:] if jeton.startswith("Bearer ") else jeton
    return ClientMCP(url, jeton, nom="tests-mcp")


def commit():
    def git(*a):
        return subprocess.run(["git", *a], capture_output=True, text=True).stdout.strip()
    sale = " (avec des changements non commités)" if git("status", "--porcelain", "--untracked-files=no") else ""
    return git("rev-parse", "--short", "HEAD") + sale


def etat(ok_par_essai, essais, partiel):
    if not all(e in ok_par_essai for e in essais):
        return None  # un essai de la ligne n'a pas tourné (--seulement) : la ligne ne change pas
    if all(ok_par_essai[e] for e in essais):
        return "☑ 🤖 + ☐" if partiel else "☑ 🤖"
    return "✗ 🤖 + ☐" if partiel else "✗ 🤖"


def ecrire(resultats, simulateur, chemin=PLAN, quand=None, complet=True):
    """`resultats` : [(essai, ok, detail, notes, duree)] comme dans essais.py. Rend ce qui a été écrit.
    Un passage partiel (`--seulement`) ne remplace que les lignes de ses essais dans la liste."""
    import time
    quand = quand or time.strftime("%d/%m/%Y %H:%M")
    # Un essai sauté (Codex absent…) ne change pas sa ligne : comme s'il n'avait pas tourné.
    ok_par_essai = {e["nom"]: ok for e, ok, *_ in resultats if ok is not None}
    c = client_imac()
    doc = c.ok("mdviewer_get_document", {"path": chemin, "max_chars": 400000})["content"]
    raison = f"Résultats des tests automatiques du {quand}"
    faits = []
    for debut, (essais, partiel) in LIGNES.items():
        lignes = [l for l in doc.splitlines() if l.startswith(debut)]
        nouveau = etat(ok_par_essai, essais, partiel)
        if len(lignes) != 1 or nouveau is None:
            continue
        ancienne = lignes[0]
        # Ce qui se voit, déjà regardé à la main (« ☑ 🤖 + ☑ ») : un passage réussi le garde.
        if nouveau == "☑ 🤖 + ☐" and re.search(r"\|\s*☑ 🤖 \+ ☑\s*\|\s*$", ancienne):
            nouveau = "☑ 🤖 + ☑"
        neuve = re.sub(r"\|[^|]*\|\s*$", f"| {nouveau} |", ancienne.rstrip())
        if neuve != ancienne:
            c.ok("mdviewer_update_document", {"path": chemin, "old_text": ancienne, "new_text": neuve, "reason": raison})
            faits.append(neuve[:50])
    # La section des résultats, en tête du plan : remplacée à chaque passage.
    reussis = sum(1 for _, ok, *_ in resultats if ok)
    joues = sum(1 for _, ok, *_ in resultats if ok is not None)
    sautes = f", {len(resultats) - joues} sauté(s)" if joues < len(resultats) else ""
    bilan = "tout passe" if reussis == joues else f"{joues - reussis} en échec"
    entete = [TITRE, "",
              f"**{reussis} sur {joues} réussis** ({bilan}{sautes}) — le {quand}, commit {commit()}, "
              f"simulateur {simulateur}. Les cases 🤖 plus bas viennent de ce passage ; "
              "rapport complet : `build/tests-mcp/rapport.md`.", "",
              "| Essai | Résultat | Remarques |", "|---|---|---|"]
    rangs = []
    for e, ok, detail, notes, _ in resultats:
        res = ("– sauté : " + detail[:140] if ok is None else "☑" if ok else "✗ " + detail.splitlines()[0][:140]).replace("|", "/")
        rangs.append(f"| {e['titre']} | {res} | {'; '.join(notes).replace('|', '/')} |")
    section = "\n".join(entete + rangs + ["", FIN])
    doc = c.ok("mdviewer_get_document", {"path": chemin, "max_chars": 400000})["content"]
    if not complet and TITRE in doc and FIN in doc:
        # Passage partiel (--seulement) : seules les lignes de ses essais changent, datées.
        bloc = doc[doc.index(TITRE):doc.index(FIN)]
        for ligne in rangs:
            titre = ligne.split(" | ")[0] + " |"
            anciennes = [l for l in bloc.splitlines() if l.startswith(titre)]
            datee = (ligne.replace("| ☑ |", f"| ☑ ({quand}) |", 1) if "| ☑ |" in ligne
                     else ligne.replace("| ✗ ", f"| ✗ ({quand}) ", 1).replace("| – sauté", f"| – sauté ({quand})", 1))
            if len(anciennes) == 1 and anciennes[0] != ligne:
                c.ok("mdviewer_update_document", {"path": chemin, "old_text": anciennes[0], "new_text": datee, "reason": raison})
                faits.append(titre)
            elif not anciennes:  # un essai nouveau : sa ligne s'ajoute en bas du tableau
                c.ok("mdviewer_update_document", {"path": chemin, "old_text": "\n\n" + FIN, "new_text": "\n" + datee + "\n\n" + FIN, "reason": raison})
                faits.append(titre)
        return faits
    placer(c, chemin, doc, section, raison)
    faits.append("section des résultats")
    return faits


def placer(c, chemin, doc, section, raison):
    """Met `section` en tête du plan (sous le titre « # … »), à la place de la précédente ;
    retire l'ancienne section du milieu du plan si elle y est encore."""
    if ANCIEN in doc:
        debut = doc.index(ANCIEN)
        fin = doc.index("\n## ", debut) + 1
        c.ok("mdviewer_update_document", {"path": chemin, "old_text": doc[debut:fin], "new_text": "", "reason": raison})
        doc = c.ok("mdviewer_get_document", {"path": chemin, "max_chars": 400000})["content"]
    if TITRE in doc and FIN in doc:
        debut = doc.index(TITRE)
        c.ok("mdviewer_update_document", {"path": chemin, "old_text": doc[debut:doc.index(FIN) + len(FIN)],
                                          "new_text": section, "reason": raison})
        return
    titre = next(l for l in doc.splitlines() if l.startswith("# ")) + "\n"
    if doc.count(titre) != 1:
        raise RuntimeError("le titre du plan n'est pas unique : la section n'est pas placée")
    c.ok("mdviewer_update_document", {"path": chemin, "old_text": titre, "new_text": titre + "\n" + section + "\n", "reason": raison})
