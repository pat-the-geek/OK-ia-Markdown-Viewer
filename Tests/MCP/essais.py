#!/usr/bin/env python3
"""Tests de bout en bout de md Viewer par son serveur MCP, au simulateur.

Des données connues en entrée → un document créé par MCP → l'app l'écrit, l'analyse, le découpe,
le dessine → on vérifie qu'on retrouve les données (idée de Patrick, 10/12/2026). L'app tourne
sur un coffre neuf, avec un jeton fabriqué pour l'occasion, sur le port 5297 (jamais 5287, celui du
md Viewer de Patrick). Les réglages changent d'une phase à l'autre ; l'app est relancée entre deux.

    python3 Tests/MCP/essais.py --app "build/sim/Build/Products/Debug-iphonesimulator/md Viewer.app"
    python3 Tests/MCP/essais.py --seulement diagrammes   # un essai (ou une phase) par son nom
    python3 Tests/MCP/essais.py --plan                    # et les résultats dans le plan de test de l'iMac

Le plus simple : scripts/tests-mcp.sh (compile, puis lance ce fichier).
Sortie : une ligne par essai, puis un rapport Markdown (build/tests-mcp/rapport.md). Code 1 si
un essai échoue.
"""
import argparse
import base64
import hashlib
import json
import os
import re
import secrets
import socket
import subprocess
import sys
import tempfile
import threading
import time
import traceback
import unicodedata
import urllib.parse
from pathlib import Path

ICI = Path(__file__).resolve().parent
sys.path.insert(0, str(ICI))
from client import ClientMCP, EchecOutil  # noqa: E402
import donnees as D  # noqa: E402

BUNDLE = "ch.ok-ia.markdownviewer"
DUO = "5B08B2DC-6F35-4D82-AE58-5D1D5051A896"
# Le second simulateur, client du premier, pour l'Atelier d'un Mac client (1.7).
CLIENT = "B9D26BD0-3231-478D-8086-15F8BCCBCC42"  # iPad Pro 13 pouces

# Les réglages de chaque phase (UserDefaults de l'app) ; ce qui n'est pas dit vaut faux.
REGLAGES = {
    "okia.mcp.ajoutDocuments": True,
    "okia.mcp.modificationDocuments": True,
    "okia.analyseCoffre.assistant": True,
    "okia.mcp.montrerAvant": False,
    "okia.coffre.lectureSeule": False,
    "okia.assistants.masquerCourriels": False,
}
# Des réglages texte, pour toutes les phases : le consentement Wikidata (sans lui, aucun lieu
# n'est situé : rien ne part tant que l'utilisateur n'a pas dit oui).
REGLAGES_TEXTE = {"okia.analytic.wikidata": "oui"}
# Des réglages liste, pour toutes les phases (une phase peut les changer) : les dossiers exclus.
REGLAGES_LISTE = {"okia.assistants.dossiersExclus": []}
PHASES = {
    # Sans l'app : les tests Swift et du rendu, les traductions, l'aide en ligne.
    "local": {},
    "normal": {},
    "editeur": {},
    # 1.7 (Patrick, 15/12/2026) : les accès simultanés — l'éditeur ouvert, frais, pendant qu'un
    # assistant écrit le même document par le disque.
    "editeur-course": {},
    # 1.7, build 313 : le même document écrit à deux endroits — fusion par paragraphes.
    "fusion": {},
    "diaporama": {},
    "lecture-seule": {"okia.coffre.lectureSeule": True},
    "masquage": {"okia.assistants.masquerCourriels": True, "okia.assistants.dossiersExclus": ["Privé"]},
    "proposer-accepter": {"okia.mcp.montrerAvant": True},
    "proposer-refuser": {"okia.mcp.montrerAvant": True},
    "atelier-client": {},
    "sans-modification": {"okia.mcp.modificationDocuments": False},
    # Les réglages d'une installation neuve : aucun assistant n'écrit.
    "interdit": {"okia.mcp.ajoutDocuments": False, "okia.mcp.modificationDocuments": False},
    "proposer-tard": {"okia.mcp.montrerAvant": True},
    # L'app relancée sur un document, qui s'exporte seul (harnais OKIA_EXPORT_*).
    "exports": {},
}
# Les phases qui ne lancent pas l'app.
SANS_APP = {"local"}
# Les variables d'environnement propres à une phase.
ENV_PHASE = {"proposer-accepter": {"OKIA_ESSAI_PROPOSITION": "accepter"},
             "proposer-refuser": {"OKIA_ESSAI_PROPOSITION": "refuser"},
             "proposer-tard": {"OKIA_ESSAI_PROPOSITION": "plus-tard"}}

ESSAIS = []


def essai(nom, titre, phase="normal", plan=()):
    """Déclare un essai. `plan` : les lignes du plan de test qu'il couvre (pour le rapport)."""
    def deco(f):
        ESSAIS.append({"nom": nom, "titre": titre, "phase": phase, "plan": list(plan), "f": f})
        return f
    return deco


class Echec(AssertionError):
    pass


class Saute(Exception):
    """L'essai ne peut pas tourner sur ce Mac (un outil manque) : ni réussi, ni en échec."""


def verifier(condition, message):
    if not condition:
        raise Echec(message)


def plier(t):
    t = unicodedata.normalize("NFD", t or "")
    return "".join(c for c in t if unicodedata.category(c) != "Mn").lower()


# ---------------------------------------------------------------------------------------------
# Le contexte d'un passage : l'app lancée, le coffre, les clients.

class Contexte:
    def __init__(self, args, coffre, jeton):
        self.args, self.coffre, self.jeton = args, Path(coffre), jeton
        self.url = f"http://127.0.0.1:{args.port}/mcp"
        self.notes = []          # remarques d'un essai (affichées même s'il passe)
        self.partage = {}        # ce qu'un essai laisse à un autre (chemins de documents)

    # Le jeton d'un appareil relié d'essai (« Essai »), connu du Mac du coffre à chaque phase.
    appareil = "mdva_essai_" + secrets.token_hex(16)

    def client(self, nom="essais-mcp"):
        return ClientMCP(self.url, self.jeton, nom=nom)

    def fichier(self, chemin):
        return (self.coffre / chemin).read_text(encoding="utf-8")

    def corps(self, chemin):
        """Le texte du fichier sans les blocs cachés de md Viewer (annotations, révisions)."""
        t = self.fichier(chemin)
        return re.split(r"\n?<!-- md-viewer-(?:annotations|revisions)", t)[0]

    def revisions(self, chemin):
        t = self.fichier(chemin)
        m = re.search(r"<!-- md-viewer-revisions\n(.*?)\n-->", t, re.S)
        if not m:
            return []
        return json.loads(m.group(1).replace("-\\u002d", "--"))["revisions"]

    def attendre(self, condition, delai=20, pas=0.5):
        fin = time.time() + delai
        while time.time() < fin:
            r = condition()
            if r:
                return r
            time.sleep(pas)
        return condition()


# ---------------------------------------------------------------------------------------------
# Phase « normal »

@essai("aller-retour", "Des données en entrée, un document créé par MCP, analysé : on retrouve tout",
       plan=["Créer", "Analyse : entités, lieux, dates"])
def aller_retour(C):
    c = C.client()
    r = c.ok("mdviewer_create_document", {"title": D.VOYAGE_TITRE, "content": D.VOYAGE})
    p = r["path"]; C.partage["voyage"] = p
    verifier(r.get("created") is True, f"création : {r}")
    # 1. Le texte : celui envoyé, à l'octet près, sur le disque et par mdviewer_get_document.
    verifier(C.corps(p).strip() == D.VOYAGE.strip(), "le fichier écrit diffère du texte envoyé")
    lu = c.ok("mdviewer_get_document", {"path": p})["content"]
    verifier(D.VOYAGE.strip() in lu or lu.strip() == D.VOYAGE.strip(), "mdviewer_get_document ne rend pas le texte envoyé")
    # 2. Le plan.
    titres = [s["title"] for s in c.ok("mdviewer_get_outline", {"path": p})["sections"]]
    verifier(titres == D.VOYAGE_ATTENDU["sections"], f"plan : {titres}")
    # 3. La recherche : le mot témoin, unique, trouve ce document.
    res = C.attendre(lambda: [x for x in c.ok("mdviewer_search", {"query": D.VOYAGE_ATTENDU["mot_temoin"]})["results"]
                              if x["path"] == p])
    verifier(res, "la recherche ne trouve pas le mot témoin")
    # 4. Le tableau, par sa section.
    budget = c.ok("mdviewer_get_document", {"path": p, "section": "Budget"})["content"]
    for ville, montant in [("Genève", "1200"), ("Zurich", "800"), ("Lugano", "450")]:
        verifier(re.search(rf"{ville}\s*\|\s*{montant}", budget), f"tableau : {ville} {montant} absent")
    # 5. L'analyse du document.
    a = c.ok("mdviewer_run_analysis", {"scope": "path", "path": p, "wait_seconds": 180}, delai=240)
    verifier(a.get("job", {}).get("state") in ("terminée", "finished", "done") or a.get("state") == "à_jour", f"analyse : {a}")
    # Les fiches Wikidata (coordonnées des lieux, genre des organisations) arrivent après l'analyse,
    # en arrière-plan : on les attend jusqu'à 90 s.
    A = D.VOYAGE_ATTENDU

    def releve():
        noms = [plier(e["name"]) for e in c.ok("mdviewer_list_entities", {"limit": 200})["entities"]]
        def trouve(nom):
            n = plier(nom)
            return any(n == x or n in x or (len(x) > 3 and x in n) for x in noms)
        lieux = c.ok("mdviewer_list_places", {"limit": 200})["places"]
        # Bien situé : la bonne fiche Wikidata (la ville), et la position à 0,3° près.
        bons = [nom for nom, lat, lon in A["lieux"]
                if any(plier(l["name"]) == plier(nom) and p in l.get("paths", [])
                       and l.get("qid") == A["qid_lieux"][nom]
                       and abs(l["lat"] - lat) < 0.3 and abs(l["lon"] - lon) < 0.3 for l in lieux)]
        faux = {l["name"]: l.get("qid") for l in lieux if l["name"] in A["qid_lieux"]
                and l.get("qid") != A["qid_lieux"][l["name"]]}
        if faux:
            C.partage["fiches_fausses"] = faux
        return ([n for n in A["personnes"] if trouve(n)], [n for n in A["organisations"] if trouve(n)], bons)

    def assez():
        r = releve()
        S_ = A["seuils"]
        return r if (len(r[0]) >= S_["personnes"] and len(r[1]) >= S_["organisations"] and len(r[2]) >= S_["lieux"]) else None
    t0 = time.time()
    personnes, orgs, bons = C.attendre(assez, delai=90, pas=3) or releve()
    C.notes.append(f"personnes {len(personnes)}/{len(A['personnes'])}, organisations {len(orgs)}/{len(A['organisations'])}, "
                   f"lieux situés {len(bons)}/{len(A['lieux'])} à 0,3° près, fiches en {time.time() - t0:.0f} s")
    if len(personnes) < A["seuils"]["personnes"]:
        # Ce que l'analyse a vu des personnes manquantes : nom, genre, fiche (pour comprendre).
        ents = c.ok("mdviewer_list_entities", {"limit": 200})["entities"]
        manquent = [n for n in A["personnes"] if n not in personnes]
        cles = [plier(n).split()[-1].split("-")[-1] for n in manquent]
        vus = [(e["name"], e.get("type"), e.get("qid")) for e in ents if any(k in plier(e["name"]) for k in cles)]
        lx = [(l["name"], l.get("qid")) for l in c.ok("mdviewer_list_places", {"limit": 200})["places"]
              if any(k in plier(l["name"]) for k in cles)]
        C.notes.append(f"manquent {manquent} ; vu : {vus or 'rien'} ; en lieux : {lx or 'rien'} ; "
                       f"{len(ents)} entités : {sorted(e['name'] for e in ents)}")
    verifier(len(personnes) >= A["seuils"]["personnes"], f"personnes retrouvées : {personnes}")
    verifier(len(orgs) >= A["seuils"]["organisations"], f"organisations retrouvées : {orgs}")
    verifier(len(bons) >= A["seuils"]["lieux"], f"lieux retrouvés : {bons}")
    # Le seuil tolère un lieu que l'analyse ne trouve pas, pas un lieu trouvé avec la mauvaise fiche.
    verifier(not C.partage.get("fiches_fausses"), f"mauvaise fiche Wikidata : {C.partage.get('fiches_fausses')}")
    # Les homonymes qui guettent une personne ou une organisation (arrêt de bus, bâtiment).
    fiches = {plier(e["name"]): e.get("qid") for e in c.ok("mdviewer_list_entities", {"limit": 200})["entities"]}
    fausses = {n: fiches.get(plier(n)) for n, q in A["qid_autres"].items() if fiches.get(plier(n)) != q}
    verifier(not fausses, f"mauvaise fiche Wikidata (ou entité perdue) : {fausses}")
    # 6. Les dates : toutes, exactes.
    dates = {e["date"] for e in c.ok("mdviewer_timeline", {"limit": 200})["events"] if e["path"] == p}
    manque = [d for d in A["dates"] if d not in dates]
    verifier(not manque, f"dates absentes de la frise : {manque} (vu : {sorted(dates)})")


@essai("doublon", "Créer deux fois le même titre : « titre 2 », le premier intact", plan=["Créer deux fois"])
def doublon(C):
    c = C.client()
    a = c.ok("mdviewer_create_document", {"title": "Titre en double", "content": "# Titre en double\n\nPremier.\n"})
    b = c.ok("mdviewer_create_document", {"title": "Titre en double", "content": "# Titre en double\n\nSecond.\n"})
    verifier(a["path"] != b["path"], "le second a écrasé le premier")
    verifier(b["path"].endswith("Titre en double 2.md"), f"nom du second : {b['path']}")
    verifier("Premier." in C.corps(a["path"]), "le premier a changé")


@essai("modele", "Un modèle élaboré par l'assistant : rangé dans « Modèles », ses variables intactes, un doublon numéroté",
       plan=["Modèle par MCP"])
def modele(C):
    c = C.client()
    texte = "---\ntitre: {{title}}\ndate: {{date}}\n---\n\n# {{title}}\n\n## Points\n\n- \n"
    a = c.ok("mdviewer_create_document", {"title": "Compte rendu client", "content": texte, "template": True})
    verifier(a.get("template") is True, f"réponse sans « template » : {a}")
    # Le chemin vient du disque : « è » peut y être décomposé (NFD).
    dossier = unicodedata.normalize("NFC", a["path"]).rsplit("/", 1)[0]
    verifier(dossier.split("/")[-1] in ("Modèles", "Templates"), f"pas dans le dossier des modèles : {a['path']}")
    verifier(a["path"].startswith("coffre md viewer/"), f"hors du dossier de md Viewer : {a['path']}")
    verifier("{{title}}" in C.corps(a["path"]), "les variables du modèle ont été remplacées à l'enregistrement")
    b = c.ok("mdviewer_create_document", {"title": "Compte rendu client", "content": texte, "template": True})
    verifier(b["path"].endswith("Compte rendu client 2.md"), f"nom du second modèle : {b['path']}")
    # Sans `template`, rien ne change : le mois en cours.
    d = c.ok("mdviewer_create_document", {"title": "Pas un modèle", "content": "# Pas un modèle\n"})
    verifier("Modèles" not in unicodedata.normalize("NFC", d["path"]) and "Templates" not in d["path"], f"un document ordinaire rangé en modèle : {d['path']}")


@essai("modifier", "Modifier un passage : seul ce passage change, la révision est signée, le journal reste caché",
       plan=["Modifier", "Révisions signées", "Journal invisible"])
def modifier(C):
    c = C.client("essais-modifier")
    texte = "# Modifier\n\nPremier paragraphe.\n\nDeuxième paragraphe à raccourcir, beaucoup trop long.\n\nTroisième.\n"
    p = c.ok("mdviewer_create_document", {"title": "Essai modifier", "content": texte})["path"]
    r = c.ok("mdviewer_update_document", {"path": p, "old_text": "Deuxième paragraphe à raccourcir, beaucoup trop long.",
                                           "new_text": "Deuxième, court.", "reason": "Raccourcir le deuxième"})
    verifier(r.get("changed") is True, f"{r}")
    verifier(C.corps(p) == texte.replace("Deuxième paragraphe à raccourcir, beaucoup trop long.", "Deuxième, court."),
             "autre chose que le passage a changé")
    rev = C.revisions(p)
    verifier(rev and rev[-1].get("nom", "").startswith("essais-modifier"), f"révision non signée : {rev[-1:] }")
    verifier(rev[-1].get("raison") == "Raccourcir le deuxième", f"raison : {rev[-1].get('raison')}")
    lu = c.ok("mdviewer_get_document", {"path": p})["content"]
    verifier("md-viewer-revisions" not in lu, "le journal des révisions apparaît dans mdviewer_get_document")
    # Un etag périmé est refusé, rien n'est écrit.
    avant = C.fichier(p)
    c.refus("mdviewer_update_document", {"path": p, "content": "# Écrasé\n", "etag": "0" * 64})
    verifier(C.fichier(p) == avant, "un etag périmé a écrit quand même")
    # Un passage introuvable est refusé.
    c.refus("mdviewer_update_document", {"path": p, "old_text": "n'existe pas", "new_text": "x"})


@essai("liste-suit", "Après une écriture par MCP, la liste et la recherche du coffre suivent (ce que lit un appareil relié)",
       plan=["Liste à jour après une écriture"])
def liste_suit(C):
    c = C.client()
    p = c.ok("mdviewer_create_document", {"title": "Essai liste à jour", "content": "# Liste à jour\n\nAvant.\n"})["path"]
    mot = "zorglub" + secrets.token_hex(3)
    c.ok("mdviewer_update_document", {"path": p, "old_text": "Avant.", "new_text": f"Après : {mot}."})
    def trouve():
        r = c.ok("mdviewer_search", {"query": mot, "limit": 5})
        return any(d.get("path") == p for d in r.get("results", r.get("documents", [])))
    verifier(C.attendre(trouve, delai=30), f"la recherche ne trouve pas « {mot} » 30 s après l'écriture : la liste du coffre n'a pas suivi")


@essai("annotations", "Un document annoté modifié par l'assistant : les annotations restent", plan=["Annotations gardées"])
def annotations(C):
    c = C.client()
    p = c.ok("mdviewer_create_document", {"title": "Essai annoté", "content": "# Essai annoté\n\nFribourg est surligné.\n\nUne phrase à changer.\n"})["path"]
    bloc = ('<!-- md-viewer-annotations\n{"version":1,"annotations":[{"couleur":"jaune","type":"surligne",'
            '"date":818378686.2,"id":"0A0A0A0A-0000-4000-8000-000000000001","ancre":{"prefix":"","exact":"Fribourg","suffix":""}}],'
            '"ecrit":818378686.3}\n-->\n')
    with open(C.coffre / p, "a", encoding="utf-8") as f:
        f.write("\n" + bloc)
    vue = C.attendre(lambda: c.ok("mdviewer_list_annotations", {"path": p}).get("annotations"), delai=15)
    c.ok("mdviewer_update_document", {"path": p, "old_text": "Une phrase à changer.", "new_text": "Une phrase changée."})
    t = C.fichier(p)
    verifier("Une phrase changée." in t, "la modification n'est pas écrite")
    verifier('"exact":"Fribourg"' in t, "le bloc des annotations a disparu")
    if vue:
        apres = c.ok("mdviewer_list_annotations", {"path": p}).get("annotations")
        verifier(apres, "mdviewer_list_annotations ne voit plus l'annotation")
    else:
        C.notes.append("annotation ajoutée sur le disque pas encore vue par mdviewer_list_annotations (seul le fichier est vérifié)")


@essai("notes", "Une note pour l'assistant : lue par MCP, la retouche faite, la note traitée avec sa réponse",
       plan=["Notes pour l'assistant"])
def notes(C):
    c = C.client()
    p = c.ok("mdviewer_create_document", {"title": "Essai notes",
                                          "content": "# Essai notes\n\nCette phrase est beaucoup trop longue et elle se répète, elle se répète vraiment.\n\nUne autre phrase.\n"})["path"]
    # La note telle que l'app l'inscrit : un surlignage qui porte `note`.
    bloc = ('<!-- md-viewer-annotations\n{"version":1,"annotations":[{"couleur":"bleu","type":"surligne",'
            '"date":818378686.2,"id":"0B0B0B0B-0000-4000-8000-000000000002","note":"Raccourcis cette phrase",'
            '"ancre":{"prefix":"","exact":"Cette phrase est beaucoup trop longue","suffix":""}}],'
            '"ecrit":818378686.3}\n-->\n')
    with open(C.coffre / p, "a", encoding="utf-8") as f:
        f.write("\n" + bloc)
    def ouvertes():
        return c.ok("mdviewer_list_notes", {"path": p}).get("notes")
    vues = C.attendre(ouvertes, delai=15)
    verifier(vues and vues[0]["note"] == "Raccourcis cette phrase" and vues[0]["status"] == "open",
             f"mdviewer_list_notes : {vues}")
    verifier("trop longue" in vues[0].get("passage", ""), f"le passage manque : {vues[0]}")
    tout = c.ok("mdviewer_list_notes", {}).get("notes", [])
    verifier(any(n["id"] == vues[0]["id"] for n in tout), "la note n'est pas dans la liste de tout le coffre")
    # L'assistant fait la retouche, puis marque la note traitée.
    c.ok("mdviewer_update_document", {"path": p, "old_text": "Cette phrase est beaucoup trop longue et elle se répète, elle se répète vraiment.",
                                      "new_text": "Cette phrase est courte.", "reason": "note de l'utilisateur"})
    apres = C.attendre(ouvertes, delai=10)
    verifier(apres and apres[0]["id"] == vues[0]["id"], f"la note disparaît après la retouche : {apres}")
    c.ok("mdviewer_resolve_note", {"path": p, "id": vues[0]["id"], "reply": "Phrase raccourcie à quatre mots."})
    t = C.fichier(p)
    verifier('"reponse":"Phrase raccourcie à quatre mots."' in t and '"traitee"' in t and '"traiteePar":"essais-mcp' in t,
             "la note n'est pas marquée traitée dans le fichier")
    verifier("Cette phrase est courte." in C.corps(p), "la retouche a disparu")
    verifier(not c.ok("mdviewer_list_notes", {"path": p}).get("notes"), "la note est encore à traiter")
    faites = c.ok("mdviewer_list_notes", {"path": p, "status": "done"}).get("notes", [])
    verifier(faites and faites[0].get("reply") == "Phrase raccourcie à quatre mots." and faites[0].get("resolved_by"),
             f"status done : {faites}")
    # L'avant et l'après, tirés des révisions ; la note rattachée au passage réécrit.
    verifier("trop longue" in faites[0].get("before", "") and faites[0].get("after", "").strip() == "Cette phrase est courte.",
             f"avant/après : {faites[0]}")
    verifier(faites[0].get("passage") == "Cette phrase est courte.", f"la note n'est pas rattachée au nouveau passage : {faites[0]}")
    a = c.ok("mdviewer_list_annotations", {"path": p}).get("annotations") or []
    if a:
        verifier(a[0].get("note_status") == "done", f"mdviewer_list_annotations : {a[0]}")
    # Une note inconnue : refus clair. Rouvrir : de nouveau à traiter.
    c.refus("mdviewer_resolve_note", {"path": p, "id": "inconnue", "reply": "x"})
    c.ok("mdviewer_resolve_note", {"path": p, "id": vues[0]["id"], "reply": "", "status": "open"})
    verifier(c.ok("mdviewer_list_notes", {"path": p}).get("notes"), "la note rouverte n'est pas à traiter")
    C.notes.append("note lue, retouche faite, note traitée avec son avant/après, puis rouverte")


@essai("inserer", "Insérer du texte et un diagramme : à la bonne place, un Mermaid faux refusé",
       plan=["Insérer", "Diagramme Mermaid"])
def inserer(C):
    c = C.client()
    texte = "# Insérer\n\n## Mac\n\nLigne Mac.\n\n## iPad\n\nLigne iPad.\n"
    p = c.ok("mdviewer_create_document", {"title": "Essai insérer", "content": texte})["path"]
    c.ok("mdviewer_insert_markdown", {"path": p, "markdown": "Ligne ajoutée au Mac.", "after_section": "Mac"})
    t = C.corps(p)
    verifier(t.index("Ligne ajoutée au Mac.") < t.index("## iPad") and t.index("Ligne Mac.") < t.index("Ligne ajoutée au Mac."),
             "le texte n'est pas à la fin de la section Mac")
    c.ok("mdviewer_insert_mermaid", {"path": p, "code": "flowchart LR\n  A[Début] --> B[Fin]", "position": "end"})
    verifier("```mermaid\nflowchart LR" in C.corps(p), "le diagramme n'est pas écrit")
    avant = C.fichier(p)
    c.refus("mdviewer_insert_mermaid", {"path": p, "code": "flowchart LR\n  A[Début --> ((B", "position": "end"})
    verifier(C.fichier(p) == avant, "un Mermaid faux a écrit quelque chose")


@essai("liens", "Liens internet : lire un album, l'insérer en carte (vignette rangée), le retrouver dans les liens, le retirer",
       plan=["Lien internet par MCP"])
def liens(C):
    c = C.client()
    album = "https://www.deezer.com/fr/album/302127"   # Daft Punk, Discovery (API publique de Deezer)
    lu = c.ok("mdviewer_read_link", {"url": album})
    verifier(lu.get("kind") == "music" and lu.get("service") == "Deezer", f"album mal reconnu : {lu}")
    verifier(lu.get("year") == 2001 and (lu.get("tracks") or 0) > 10 and lu.get("plays_in_md_viewer") is True,
             f"année, titres ou lecteur : {lu}")
    verifier(lu.get("markdown", "").startswith("> [![") and "> **[" in lu["markdown"], "la carte lue n'est pas une carte")
    texte = "# Liens\n\n## Musique\n\nÀ écouter.\n\n## Fin\n\nLa fin.\n"
    p = c.ok("mdviewer_create_document", {"title": "Essai liens", "content": texte})["path"]
    r = c.ok("mdviewer_insert_link", {"path": p, "url": album, "after_section": "Musique"})
    verifier(r.get("kind") == "music" and r.get("inserted") == "link", f"insertion : {r}")
    t = C.corps(p)
    verifier(t.index("> **[Discovery](https://www.deezer.com/fr/album/302127)**") < t.index("## Fin"),
             "la carte n'est pas à la fin de la section Musique")
    vignette = re.search(r"> \[!\[[^\]]*\]\((images/[^)]+)\)\]", t)
    verifier(vignette, "la vignette n'est pas rangée à côté du document")
    verifier((C.coffre / Path(p).parent / vignette.group(1).replace("%20", " ")).exists(), "le fichier de la vignette manque")
    # Une adresse illisible : refusée sans titre, insérée avec.
    avant = C.fichier(p)
    c.refus("mdviewer_insert_link", {"path": p, "url": "https://essai-md-viewer.invalid/page"})
    verifier(C.fichier(p) == avant, "une adresse illisible a écrit quelque chose")
    r = c.ok("mdviewer_insert_link", {"path": p, "url": "https://essai-md-viewer.invalid/page", "title": "Page d'essai", "plain": True})
    verifier("[Page d'essai](https://essai-md-viewer.invalid/page)" in C.corps(p) and r.get("kind") == "plain", f"lien simple : {r}")
    c.refus("mdviewer_insert_link", {"path": p, "url": "javascript:alert(1)", "title": "x"})
    web = c.ok("mdviewer_get_links", {"path": p}).get("web_links", [])
    cartes = [l for l in web if l.get("card")]
    verifier(len(web) == 2 and len(cartes) == 1 and cartes[0]["url"] == album, f"web_links : {web}")
    # Retirer : la carte part entière ; un lien simple garde son texte. Un autre document du même
    # dossier montre la vignette : elle reste ; l'icône, plus citée, part.
    fichier_vignette = C.coffre / Path(p).parent / vignette.group(1).replace("%20", " ")
    autre = c.ok("mdviewer_create_document", {"title": "Essai liens bis",
                                              "content": f"# Bis\n\n![Pochette]({vignette.group(1)})\n"})["path"]
    verifier(Path(autre).parent == Path(p).parent, f"pas le même dossier : {autre}")
    r = c.ok("mdviewer_remove_link", {"path": p, "url": album, "reason": "essai : retirer l'album"})
    t = C.corps(p)
    verifier(r.get("removed_cards") == 1 and "deezer.com" not in t and "## Fin" in t and "À écouter." in t,
             f"la carte n'est pas retirée proprement : {r}")
    verifier(r.get("kept_images") == [vignette.group(1)], f"la vignette citée par l'autre document : {r}")
    # Le serveur d'essai tourne au simulateur, sans Corbeille : la vignette, plus citée, y reste et
    # la réponse le dit (au Mac, elle va à la Corbeille, comme un document supprimé).
    verifier(any("favicon" in i for i in r.get("untrashed_images", [])) and r.get("images_note") and fichier_vignette.exists(),
             f"l'icône, plus citée, sans Corbeille : {r}")
    verifier("\n\n\n" not in t, "trois lignes vides là où était la carte")
    r = c.ok("mdviewer_remove_link", {"path": p, "url": "https://essai-md-viewer.invalid/page"})
    verifier(r.get("unlinked") == 1 and "Page d'essai" in C.corps(p) and "essai-md-viewer.invalid" not in C.corps(p),
             f"le lien simple n'a pas gardé son texte : {r}")
    avant = C.fichier(p)
    c.refus("mdviewer_remove_link", {"path": p, "url": album})
    verifier(C.fichier(p) == avant, "retirer un lien absent a écrit quelque chose")
    C.notes.append(f"{lu.get('title')} · {lu.get('site')} ; carte retirée")


@essai("carte-coffre", "Carte d'un document du coffre : lue sans écrire, insérée par son uri ou son chemin, citée, retirée",
       plan=["Lien internet par MCP"])
def carte_coffre(C):
    # Patrick, 15/12/2026 (un assistant, par MCP) : « il faudrait que le MCP expose une fonction de
    # carte interne qui accepte le chemin ou l'URI d'un document du coffre ».
    c = C.client()
    cible = c.ok("mdviewer_create_document", {"title": "Essai carte cible",
                                              "content": "# Essai carte cible\n\nLe compte rendu de la réunion de mardi.\n\nLa suite.\n"})
    pc = cible["path"]
    uri = cible.get("uri") or "mdviewer://coffre/" + urllib.parse.quote(pc)
    lu = c.ok("mdviewer_read_link", {"url": uri})
    verifier(lu.get("kind") == "document" and lu.get("title") == "Essai carte cible", f"lecture : {lu}")
    verifier("> **[Essai carte cible](mdviewer://coffre/" in lu.get("markdown", ""), f"carte lue : {lu.get('markdown')!r}")
    texte = "# Sommaire\n\n## Réunions\n\nÀ relire.\n\n## Fin\n\nLa fin.\n"
    p = c.ok("mdviewer_create_document", {"title": "Essai carte sommaire", "content": texte})["path"]
    r = c.ok("mdviewer_insert_link", {"path": p, "url": uri, "after_section": "Réunions"})
    verifier(r.get("kind") == "document" and r.get("inserted") == "link", f"insertion par l'uri : {r}")
    t = C.corps(p)
    verifier("> **[Essai carte cible](mdviewer://coffre/" in t and t.index("Essai carte cible") < t.index("## Fin"),
             "la carte n'est pas à la fin de la section Réunions")
    verifier("compte rendu de la réunion de mardi" in t, "les premières lignes du document cité manquent")
    verifier("md Viewer" in t, "la ligne « md Viewer · dossier » manque")
    # Par le chemin, à la fin.
    r = c.ok("mdviewer_insert_link", {"path": p, "url": pc, "plain": True})
    verifier(r.get("kind") == "plain" and "[Essai carte cible](mdviewer://coffre/" in C.corps(p), f"par le chemin : {r}")
    # Le document cité le voit : « Cité par ».
    liens = c.ok("mdviewer_get_links", {"path": pc})
    verifier(p in json.dumps(liens, ensure_ascii=False), f"le document cité ne voit pas la carte : {liens}")
    # Un document qui n'existe pas : refusé, rien d'écrit.
    avant = C.fichier(p)
    c.refus("mdviewer_insert_link", {"path": p, "url": "mdviewer://coffre/N%27existe/pas.md"})
    verifier(C.fichier(p) == avant, "une carte vers un document absent a écrit quelque chose")
    # Retirer la carte (et le lien simple) par l'uri.
    adresse = re.search(r"\*\*\[Essai carte cible\]\((mdviewer://coffre/[^)]+)\)\*\*", C.corps(p)).group(1)
    r = c.ok("mdviewer_remove_link", {"path": p, "url": adresse})
    t = C.corps(p)
    verifier(r.get("removed_cards") == 1 and "compte rendu de la réunion" not in t and "À relire." in t and "## Fin" in t,
             f"la carte n'est pas retirée proprement : {r}")
    C.notes.append(f"carte : {lu.get('site')}")


@essai("concurrence", "Trois assistants à la fois : rien ne se perd, chacun signe ses révisions",
       plan=["Plusieurs assistants"])
def concurrence(C):
    clients = [C.client(f"essais-agent-{i}") for i in range(3)]
    lignes = "\n\n".join(f"Ancre {i}." for i in range(15))
    p = clients[0].ok("mdviewer_create_document", {"title": "Essai concurrence", "content": "# Concurrence\n\n" + lignes + "\n"})["path"]
    erreurs = []

    def agent(i, cl):
        for k in range(5):
            n = i * 5 + k
            try:
                cl.ok("mdviewer_update_document", {"path": p, "old_text": f"Ancre {n}.", "new_text": f"Ancre {n} — écrit par {i}."})
            except Exception as e:  # noqa: BLE001
                erreurs.append(str(e))
    fils = [threading.Thread(target=agent, args=(i, cl)) for i, cl in enumerate(clients)]
    [f.start() for f in fils]; [f.join() for f in fils]
    verifier(not erreurs, f"écritures refusées : {erreurs[:2]}")
    t = C.corps(p)
    manque = [n for n in range(15) if f"Ancre {n} — écrit par {n // 5}." not in t]
    verifier(not manque, f"écritures perdues : {manque}")
    # Le même passage par deux : un seul passe.
    res = []
    def meme(cl):
        e, _ = cl.appel("mdviewer_update_document", {"path": p, "old_text": "Ancre 0 — écrit par 0.", "new_text": f"Pris par {cl.nom}."})
        res.append(e)
    fils = [threading.Thread(target=meme, args=(cl,)) for cl in clients[:2]]
    [f.start() for f in fils]; [f.join() for f in fils]
    verifier(sorted(res) == [False, True], f"même passage : {res}")
    signes = {r.get("nom", "").split(" ")[0] for r in C.revisions(p)}
    verifier({f"essais-agent-{i}" for i in range(3)} <= signes, f"signatures : {signes}")


CODEX_TEST = "mdtest"  # le nom du serveur de test chez Codex (sa configuration à lui reste intacte)


def codex_pret():
    """Rend le chemin de `codex`, ou lève Saute s'il manque ou n'est pas connecté."""
    import shutil
    codex = os.environ.get("TESTS_MCP_CODEX") or shutil.which("codex")
    if not codex:
        raise Saute("Codex en ligne de commande absent de ce Mac")
    r = subprocess.run([codex, "login", "status"], capture_output=True, text=True, env=_env_codex())
    if r.returncode != 0 or "Not logged in" in (r.stdout + r.stderr):
        raise Saute("Codex n'est pas connecté : lancer `codex login` une fois dans un Terminal")
    return codex


def _env_codex(jeton=None):
    env = dict(os.environ)
    env["SSL_CERT_FILE"] = "/etc/ssl/cert.pem"  # le SSL_CERT_FILE hérité peut viser un fichier disparu
    if jeton:
        env["MDVIEWER_ESSAI_JETON"] = jeton
    return env


def lancer_codex(C, consigne, delai=600):
    """`codex exec` branché sur le serveur MCP de l'app au simulateur, sans la configuration de
    l'utilisateur (--ignore-user-config), sans écrire sa session (--ephemeral), bac à sable en
    lecture seule : il n'a que les outils MCP. Le jeton passe par une variable d'environnement,
    jamais par la ligne de commande. Rend (Popen, chemin de son dernier message)."""
    codex = codex_pret()
    dernier = Path(tempfile.mkdtemp(prefix="okia-codex-")) / "dernier.txt"
    cfg = [f'mcp_servers.{CODEX_TEST}.url="{C.url}"',
           f'mcp_servers.{CODEX_TEST}.bearer_token_env_var="MDVIEWER_ESSAI_JETON"',
           f'mcp_servers.{CODEX_TEST}.default_tools_approval_mode="approve"',
           f'mcp_servers.{CODEX_TEST}.tool_timeout_sec=120',
           'approval_policy="never"']
    cmd = [codex, "exec", "--ignore-user-config", "--ephemeral", "--skip-git-repo-check",
           "-s", "read-only", "-C", tempfile.gettempdir(), "-o", str(dernier)]
    for c in cfg:
        cmd += ["-c", c]
    cmd.append(consigne)
    proc = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True, env=_env_codex(C.jeton))
    proc.delai = delai
    return proc, dernier


@essai("codex", "Un vrai agent Codex écrit pendant qu'un autre assistant écrit : rien ne se perd, chacun signe",
       plan=["Accès simultané avec un vrai agent Codex"])
def codex(C):
    codex_pret()
    nous = C.client("essais-pendant-codex")
    ancres = "\n\n".join([f"Codex {k}." for k in range(5)] + [f"Ancre {n}." for n in range(10)])
    p = nous.ok("mdviewer_create_document", {"title": "Essai Codex simultané", "content": "# Codex en même temps\n\n" + ancres + "\n"})["path"]
    consigne = (
        f"Tu as un serveur MCP « {CODEX_TEST} » (md Viewer). N'utilise QUE ses outils, aucune commande shell. "
        f"Dans le document `{p}`, remplace une à une, avec un appel `mdviewer_update_document` par phrase "
        "et dans cet ordre, les phrases « Codex 0. », « Codex 1. », « Codex 2. », « Codex 3. », « Codex 4. » "
        "par « Codex 0 — écrit par Codex. » (et de même pour 1 à 4), en donnant `reason` = « essai Codex ». "
        "Un autre assistant modifie d'autres phrases du même document en même temps : ne touche à rien "
        "d'autre, et si un appel est refusé parce que le document a changé, relis-le et recommence. "
        "Termine par la liste des remplacements faits.")
    proc, dernier = lancer_codex(C, consigne)
    # Nos écritures commencent quand celle de Codex arrive, et s'étalent pendant qu'il continue.
    premiere = C.attendre(lambda: "Codex 0 — écrit par Codex." in C.fichier(p) or proc.poll() is not None, delai=300)
    erreurs = []
    if premiere and proc.poll() is None:
        for n in range(10):
            try:
                nous.ok("mdviewer_update_document", {"path": p, "old_text": f"Ancre {n}.", "new_text": f"Ancre {n} — écrit pendant Codex."})
            except Exception as e:  # noqa: BLE001
                erreurs.append(str(e))
            time.sleep(1)
    try:
        sortie, _ = proc.communicate(timeout=proc.delai)
    except subprocess.TimeoutExpired:
        proc.kill()
        raise Echec(f"Codex n'a pas fini en {proc.delai} s")
    message = dernier.read_text(encoding="utf-8").strip() if dernier.exists() else ""
    verifier(proc.returncode == 0, f"codex exec a échoué ({proc.returncode}) : {sortie.strip().splitlines()[-3:]}")
    t = C.corps(p)
    perdus_codex = [k for k in range(5) if f"Codex {k} — écrit par Codex." not in t]
    verifier(not perdus_codex, f"écritures de Codex absentes : {perdus_codex} — il dit : {message[:200]}")
    verifier(not erreurs, f"nos écritures refusées : {erreurs[:2]}")
    perdus_nous = [n for n in range(10) if f"Ancre {n} — écrit pendant Codex." not in t]
    verifier(not perdus_nous, f"nos écritures perdues : {perdus_nous}")
    verifier(t.count("— écrit") == 15, f"{t.count('— écrit')} remplacements au lieu de 15 (doublés ?)")
    signes = {r.get("nom", "").split(" ")[0] for r in C.revisions(p)}
    autres = signes - {"essais-pendant-codex"}
    verifier("essais-pendant-codex" in signes and autres, f"signatures : {signes}")
    meles = sum(1 for _ in re.finditer(r"écrit pendant Codex", t))
    C.notes.append(f"Codex signe « {', '.join(sorted(autres))} » ; 5 + {meles} écritures mêlées")


@essai("deplacer", "Renommer et déplacer : le fichier suit, `..` et une cible existante sont refusés",
       plan=["Renommer, déplacer"])
def deplacer(C):
    c = C.client()
    p = c.ok("mdviewer_create_document", {"title": "Essai à déplacer", "content": "# À déplacer\n\nTexte.\n"})["path"]
    r = c.ok("mdviewer_move_document", {"path": p, "new_name": "Essai déplacé", "folder": "Essais/Rangés"})
    q = r["path"]
    verifier(q == "Essais/Rangés/Essai déplacé.md", f"nouveau chemin : {q}")
    verifier(not (C.coffre / p).exists() and (C.coffre / q).exists(), "le fichier n'a pas bougé")
    c.ok("mdviewer_get_document", {"path": q})
    c.refus("mdviewer_move_document", {"path": q, "folder": "../../etc"})
    autre = c.ok("mdviewer_create_document", {"title": "Occupé", "content": "# Occupé\n"})["path"]
    c.refus("mdviewer_move_document", {"path": q, "new_name": "Occupé", "folder": str(Path(autre).parent)})
    verifier((C.coffre / q).exists(), "un déplacement refusé a bougé le fichier")


@essai("images", "Images : SVG et PNG insérés avec leur texte, SVG piégés et faux PNG refusés", plan=["Illustration SVG"])
def images(C):
    c = C.client()
    p = c.ok("mdviewer_create_document", {"title": "Essai images", "content": "# Images\n\n## Fin\n\nFin.\n"})["path"]
    c.ok("mdviewer_insert_image", {"path": p, "alt": "Un rond blanc", "svg": D.SVG_SAIN, "caption": "Légende", "after_section": "Fin"})
    t = C.fichier(p)
    verifier(re.search(r"!\[Un rond blanc\]\[illustration-1\]", t), "l'image n'est pas posée")
    verifier("[illustration-1]: data:image/svg+xml;base64," in t, "la définition SVG manque")
    for nom, svg in D.SVG_PIEGES.items():
        avant = C.fichier(p)
        c.refus("mdviewer_insert_image", {"path": p, "alt": "piège", "svg": svg})
        verifier(C.fichier(p) == avant, f"SVG piégé ({nom}) : le fichier a changé")
    c.ok("mdviewer_insert_image", {"path": p, "alt": "Un pixel", "image_base64": base64.b64encode(D.png_un_pixel()).decode()})
    verifier("[illustration-2]: data:image/png;base64," in C.fichier(p), "le PNG n'est pas écrit")
    # Un SVG d'assistant sans xmlns, avec « & » et « < » nus : réparé, sinon <img> ne l'affiche pas.
    c.ok("mdviewer_insert_image", {"path": p, "alt": "Réparé", "svg": D.SVG_A_REPARER})
    m = re.search(r"\[illustration-3\]: data:image/svg\+xml;base64,(\S+)", C.fichier(p))
    svg = base64.b64decode(m.group(1)).decode() if m else ""
    verifier(svg.startswith('<svg xmlns="http://www.w3.org/2000/svg"') and "IA &amp; travail&#160;: &lt; 5 %" in svg,
             f"SVG non réparé : {svg[:160]}")
    avant = C.fichier(p)
    r = c.refus("mdviewer_insert_image", {"path": p, "alt": "cassé", "svg": D.SVG_MAL_FORME})
    verifier(C.fichier(p) == avant, "un SVG mal formé a été inséré")
    verifier("ligne" in str(r), f"le refus ne dit pas où : {str(r)[:160]}")
    # 1.7 — mdviewer_get_image : get_document nomme les images, get_image les relit.
    corps = c.ok("mdviewer_get_document", {"path": p})["content"]
    verifier("[image illustration-1 : Un rond blanc]" in corps, f"image non nommée : {corps[:300]}")
    im = c.ok("mdviewer_get_image", {"path": p, "image": "illustration-1"})
    verifier(im.get("svg") == D.SVG_SAIN and im.get("alt") == "Un rond blanc", f"SVG relu : {str(im)[:200]}")
    verifier(im.get("display") == "adjusted" and any("viewBox" in n for n in im.get("notes", [])),
             f"diagnostic du SVG sans taille : {im.get('display')} {im.get('notes')}")
    r = c.rpc("tools/call", {"name": "mdviewer_get_image", "arguments": {"path": p, "image": "[image illustration-1]", "preview": True}})
    types = [x.get("type") for x in r["result"]["content"]]
    verifier(types == ["text", "image"], f"rendu du SVG non joint : {types}")
    r = c.rpc("tools/call", {"name": "mdviewer_get_image", "arguments": {"path": p, "image": "ILLUSTRATION-2"}})
    img = [x for x in r["result"]["content"] if x.get("type") == "image"]
    verifier(img and img[0].get("mimeType") == "image/png", "le PNG n'est pas joint")
    verifier(json.loads(r["result"]["content"][0]["text"]).get("width") == 1, "taille du PNG")
    refus = c.refus("mdviewer_get_image", {"path": p, "image": "illustration-9"})
    verifier("illustration-1" in refus, f"le refus ne liste pas les images : {refus[:200]}")
    c.refus("mdviewer_insert_image", {"path": p, "alt": "faux", "image_base64": base64.b64encode(b"pas une image").decode()})
    c.refus("mdviewer_insert_image", {"path": p, "svg": D.SVG_SAIN})  # sans texte de remplacement
    # 1.7 — mdviewer_replace_image : même place, même nom, même légende ; seule l'image change.
    avant = C.corps(p)
    c.ok("mdviewer_replace_image", {"path": p, "image": "[image illustration-1 : Un rond blanc]", "svg": D.SVG_A_REPARER,
                                    "alt": "Un rond corrigé", "reason": "Essai : corriger l'illustration"})
    t = C.corps(p)
    verifier(t.count("[illustration-1]:") == 1 and t.count("][illustration-1]") == 1, "l'image a été dédoublée")
    verifier(t.find("![Un rond corrigé][illustration-1]") == avant.find("![Un rond blanc][illustration-1]"),
             "l'image remplacée a changé de place ou de description")
    verifier("*Légende*" in t, "la légende de l'image remplacée a disparu")
    im = c.ok("mdviewer_get_image", {"path": p, "image": "illustration-1"})
    verifier("IA &amp; travail" in im.get("svg", ""), f"SVG non remplacé : {str(im)[:160]}")
    rev = C.revisions(p)
    verifier(rev and rev[-1].get("qui") == "assistant" and "corriger" in rev[-1].get("raison", ""),
             f"remplacement non signé : {rev[-1:] if rev else rev}")
    avant = C.fichier(p)
    c.refus("mdviewer_replace_image", {"path": p, "image": "illustration-9", "svg": D.SVG_SAIN})
    c.refus("mdviewer_replace_image", {"path": p, "image": "illustration-1", "svg": D.SVG_PIEGES["script"]})
    verifier(C.fichier(p) == avant, "un remplacement refusé a écrit")
    # mdviewer_remove_image : l'image, sa légende et son adresse data: s'en vont, le reste ne bouge pas.
    c.ok("mdviewer_remove_image", {"path": p, "image": "illustration-1", "reason": "Essai : retirer"})
    t = C.corps(p)
    verifier("illustration-1" not in t and "*Légende*" not in t, f"image ou légende restée : {t[:300]}")
    verifier("[illustration-2]:" in t and "![Un pixel][illustration-2]" in t, "le retrait a emporté une autre image")
    verifier("\n\n\n" not in t.split("[illustration-2]:")[0], f"des lignes vides en trop : {t[:300]!r}")
    c.refus("mdviewer_remove_image", {"path": p, "image": "illustration-1"})
    # Annulable : mdviewer_editor_undo remet l'image retirée.
    avant = C.corps(p)
    c.ok("mdviewer_remove_image", {"path": p, "image": "illustration-2"})
    c.ok("mdviewer_editor_undo", {"path": p})
    verifier(C.corps(p) == avant, "l'annulation n'a pas remis l'image retirée")
    # Un ajout à la fin passe avant les définitions d'images.
    c.ok("mdviewer_insert_markdown", {"path": p, "markdown": "Dernier paragraphe.", "position": "end"})
    t = C.corps(p)
    verifier(t.index("Dernier paragraphe.") < t.index("[illustration-2]:"), "l'ajout est passé après les définitions d'images")


def _valeurs(r):
    return {v["label"]: v["value"] for v in r["values"]}


@essai("diagrammes", "Diagrammes calculés : les totaux de md Viewer égaux à ceux calculés ici, CSV, JSON, Excel",
       plan=["Diagramme calculé"])
def diagrammes(C):
    c = C.client()
    lignes = D.ventes()
    p = c.ok("mdviewer_create_document", {"title": "Essai diagrammes", "content": "# Ventes 2025\n\n## Par mois\n\nTexte.\n"})["path"]
    mois = lambda iso, reg: iso[:7]
    # CSV à la suisse : somme par mois.
    r = c.ok("mdviewer_insert_chart", {"path": p, "data_path": "Données essais/ventes.csv", "x": "Date", "y": "Montant",
                                        "group_by": "month", "title": "Ventes", "unit": "CHF", "after_section": "Par mois"})
    attendu = D.totaux(lignes, mois)
    verifier(_valeurs(r) == attendu, f"CSV, somme par mois : écart {_ecart(_valeurs(r), attendu)}")
    verifier(r["rows_used"] == len(lignes) and r.get("rows_ignored") == 2, f"lignes : {r['rows_used']} lues, {r.get('rows_ignored')} ignorées")
    t = C.corps(p)
    verifier("```mermaid\nxychart-beta" in t and "*Données : ventes.csv" in t, "le diagramme ou sa source manque dans le fichier")
    # Moyenne, nombre, minimum, maximum par région ; un filtre ; un camembert.
    reg = lambda iso, r_: r_
    # Groupée par région, la ligne « pas une date;Vaud;100 » se lit : seule « illisible » est écartée.
    par_region = lignes + [("", "pas une date", "Vaud", 100.0, "100")]
    for calcul in ("average", "count", "min", "max"):
        r = c.ok("mdviewer_insert_chart", {"path": p, "data_path": "Données essais/ventes.csv", "x": "Région", "y": "Montant",
                                            "aggregate": calcul, "position": "end"})
        # « count » compte les lignes : celle dont le montant est illisible compte aussi.
        attendu = D.totaux(par_region + ([("", "", "Berne", 0.0, "illisible")] if calcul == "count" else []), reg, calcul)
        verifier(_valeurs(r) == attendu, f"{calcul} par région : écart {_ecart(_valeurs(r), attendu)}")
    r = c.ok("mdviewer_insert_chart", {"path": p, "data_path": "Données essais/ventes.csv", "x": "Date", "y": "Montant",
                                        "group_by": "quarter", "filter_column": "Région", "filter_value": "geneve", "position": "end"})
    trimestre = lambda iso, r_: f"2025 T{(int(iso[5:7]) - 1) // 3 + 1}"
    attendu = D.totaux(lignes, trimestre, filtre=lambda iso, r_: r_ == "Genève")
    verifier(_valeurs(r) == attendu, f"filtre Genève par trimestre : écart {_ecart(_valeurs(r), attendu)}")
    r = c.ok("mdviewer_insert_chart", {"path": p, "data_path": "Données essais/ventes.csv", "x": "Région", "y": "Montant",
                                        "chart": "pie", "position": "end"})
    verifier(_valeurs(r) == D.totaux(par_region, reg), "camembert par région")
    verifier(r.get("rows_ignored") == 1, f"camembert : {r.get('rows_ignored')} lignes ignorées")
    # Le même calcul depuis le JSON et depuis Excel (deuxième feuille).
    r = c.ok("mdviewer_insert_chart", {"path": p, "data_path": "Données essais/ventes.json", "x": "date", "y": "montant",
                                        "group_by": "month", "position": "end"})
    verifier(_valeurs(r) == D.totaux(lignes, mois), "JSON, somme par mois")
    r = c.ok("mdviewer_insert_chart", {"path": p, "data_path": "Données essais/ventes.xlsx", "sheet": "Ventes", "x": "Date",
                                        "y": "Montant", "group_by": "month", "position": "end"})
    verifier(_valeurs(r) == D.totaux(lignes, mois), f"Excel, somme par mois : écart {_ecart(_valeurs(r), D.totaux(lignes, mois))}")
    # Les refus : une colonne absente (le message liste les colonnes), une feuille absente.
    m = c.refus("mdviewer_insert_chart", {"path": p, "data_path": "Données essais/ventes.csv", "x": "Pays", "y": "Montant"})
    verifier("Région" in m, f"le refus ne liste pas les colonnes : {m}")
    c.refus("mdviewer_insert_chart", {"path": p, "data_path": "Données essais/ventes.xlsx", "sheet": "Absente", "x": "Date", "y": "Montant"})


def _ecart(vu, attendu):
    cles = sorted(set(vu) | set(attendu))
    return [(k, vu.get(k), attendu.get(k)) for k in cles if vu.get(k) != attendu.get(k)][:3]


@essai("supprimer", "Mettre à la Corbeille : refusé hors du Mac, le document reste", plan=["Supprimer"])
def supprimer(C):
    # Au simulateur iOS, seul le Mac met à la Corbeille (pas d'effacement sans Corbeille) : le refus
    # est clair et le fichier reste. La Corbeille du Mac reste un essai à la main.
    c = C.client()
    p = c.ok("mdviewer_create_document", {"title": "Essai à supprimer", "content": "# À supprimer\n"})["path"]
    m = c.refus("mdviewer_delete_document", {"path": p})
    verifier("Corbeille" in m, f"message : {m}")
    verifier((C.coffre / p).exists(), "le fichier a disparu sans Corbeille")
    c.refus("mdviewer_delete_document", {"path": "../hors du coffre.md"})


@essai("pensees", "Les pensées : créées par MCP avec leur couleur et leurs liens, lues, jamais modifiées ; un appareil relié les lit, en écrit et en réécrit",
       plan=["Pensées par MCP"])
def pensees(C):
    c = C.client()
    noms = c.outils()
    for o in ("mdviewer_list_thoughts", "mdviewer_get_thought", "mdviewer_create_thought"):
        verifier(o in noms, f"{o} absent")
    cite = c.ok("mdviewer_create_document", {"title": "Document cité par une pensée", "content": "# Cité\n\nTexte.\n"})["path"]
    a = c.ok("mdviewer_create_thought", {"text": "Une idée **à garder**\n- un point", "color": "bleu", "link_to": cite})
    p = a["path"]
    verifier(unicodedata.normalize("NFC", p).startswith("coffre md viewer/Pensées/"), f"rangée ailleurs : {p}")
    verifier(a["color"]["code"] == "#B5D8F5" and a["color"]["name"] == "blue", f"couleur : {a['color']}")
    verifier((a.get("author") or "").startswith("essais-mcp"), f"auteur : {a.get('author')}")
    f = C.fichier(p)
    verifier('couleur: "#B5D8F5"' in f and "auteur:" in f and "genre: pensée" in f, f"en-tête : {f[:200]}")
    verifier("[[Document cité par une pensée]]" in f, "le lien vers le document manque")
    g = c.ok("mdviewer_get_thought", {"path": p})
    verifier(any(l.get("path") == cite for l in g.get("links", [])), f"liens : {g.get('links')}")
    b = c.ok("mdviewer_create_thought", {"text": "Deuxième, en code", "color": "#f9c0d3"})
    verifier(b["color"]["code"] == "#F9C0D3", f"code : {b['color']}")
    c.refus("mdviewer_create_thought", {"text": "Couleur inconnue", "color": "chartreuse-fluo"})
    c.refus("mdviewer_create_thought", {"text": "Lien faux", "link_to": "nulle part.md"})
    l = c.ok("mdviewer_list_thoughts", {"color": "blue"})
    verifier(any(t["path"] == p for t in l["thoughts"]) and all(t["color"]["code"] == "#B5D8F5" for t in l["thoughts"]),
             f"filtre par couleur : {l}")
    verifier(any(t["path"] == p for t in c.ok("mdviewer_list_thoughts", {"query": "garder"})["thoughts"]), "recherche « garder »")
    # Jamais modifiée, déplacée ni supprimée par MCP.
    m = c.refus("mdviewer_update_document", {"path": p, "old_text": "Une idée", "new_text": "Changée"})
    verifier("pensée" in m, f"refus : {m}")
    c.refus("mdviewer_move_document", {"path": p, "new_name": "ailleurs"})
    c.refus("mdviewer_insert_markdown", {"path": p, "markdown": "ajout"})
    verifier("Une idée **à garder**" in C.fichier(p), "la pensée a changé")
    # Un appareil relié : la liste entière, une nouvelle (sans auteur), une réécrite.
    d = ClientMCP(C.url, Contexte.appareil, nom="Essai")
    toutes = d.ok("mdviewer_app_thoughts")["thoughts"]
    verifier(any(t["path"] == p for t in toutes), "l'appareil ne voit pas la pensée")
    n = d.ok("mdviewer_app_new_thought", {"text": "Écrite sur l'appareil", "color": "#C9E7A7"})
    verifier("author" not in n and "auteur:" not in C.fichier(n["path"]), f"une pensée de l'appareil signée : {n}")
    d.ok("mdviewer_app_write_thought", {"path": n["path"], "text": "Réécrite sur l'appareil", "color": "#FFCF9E"})
    f = C.fichier(n["path"])
    verifier("Réécrite sur l'appareil" in f and '"#FFCF9E"' in f, f"réécriture : {f}")


@essai("taches-pensees", "Une tâche laissée à un agent dans une pensée : posée par l'appareil, trouvée, rendue dans un document, close une seule fois",
       plan=["Pensées par MCP"])
def taches_pensees(C):
    c = C.client()
    noms = c.outils()
    for o in ("mdviewer_list_tasks", "mdviewer_complete_task"):
        verifier(o in noms, f"{o} absent")
    # Posée sur un appareil relié, comme dans la feuille d'une pensée.
    d = ClientMCP(C.url, Contexte.appareil, nom="Essai")
    t = d.ok("mdviewer_app_new_thought", {"text": "Résume en trois points le document de l'essai.", "color": "#FFCF9E", "task": True})
    verifier(t.get("task", {}).get("status") == "pending", f"tâche posée : {t.get('task')}")
    verifier("tache: agent" in C.fichier(t["path"]), f"en-tête : {C.fichier(t['path'])[:200]}")
    sans = c.ok("mdviewer_create_thought", {"text": "Une pensée sans tâche"})
    # L'agent la trouve, la plus ancienne d'abord, et seulement celles qui attendent.
    l = c.ok("mdviewer_list_tasks")
    chemins = [x["path"] for x in l["tasks"]]
    verifier(t["path"] in chemins and sans["path"] not in chemins, f"tâches : {chemins}")
    # Clore sans document, ou une pensée qui n'est pas une tâche : refusé.
    c.refus("mdviewer_complete_task", {"path": t["path"], "document": "nulle part.md"})
    c.refus("mdviewer_complete_task", {"path": sans["path"], "document": t["path"]})
    r = c.ok("mdviewer_create_document", {"title": "Réponse à la tâche", "content": "# Réponse\n\n1. Un.\n2. Deux.\n3. Trois.\n"})["path"]
    fin = c.ok("mdviewer_complete_task", {"path": t["path"], "document": r})
    tache = fin.get("task", {})
    verifier(tache.get("status") == "done" and (tache.get("by") or "").startswith("essais-mcp") and tache.get("done_at")
             and tache.get("document", {}).get("path") == r, f"tâche close : {tache}")
    f = C.fichier(t["path"])
    verifier("tache: faite" in f and "tache_par:" in f and "tache_le:" in f and "tache_document:" in f, f"en-tête : {f[:300]}")
    verifier("Résume en trois points le document de l'essai." in f and "[[Réponse à la tâche]]" in f, f"texte : {f}")
    c.refus("mdviewer_complete_task", {"path": t["path"], "document": r})
    verifier(t["path"] not in [x["path"] for x in c.ok("mdviewer_list_tasks")["tasks"]], "une tâche close attend encore")
    verifier(t["path"] in [x["path"] for x in c.ok("mdviewer_list_tasks", {"include_done": True})["tasks"]], "include_done")
    # L'appareil la reçoit close ; il peut retirer la tâche d'une autre pensée.
    vue = [x for x in d.ok("mdviewer_app_thoughts")["thoughts"] if x["path"] == t["path"]]
    verifier(vue and vue[0].get("task", {}).get("status") == "done", f"vue de l'appareil : {vue}")
    u = d.ok("mdviewer_app_new_thought", {"text": "Une autre tâche", "task": True})
    d.ok("mdviewer_app_write_thought", {"path": u["path"], "text": "Une autre tâche", "task": False})
    verifier("tache:" not in C.fichier(u["path"]), "la tâche retirée reste")
    C.notes.append(f"close par {tache.get('by')}")


@essai("outils", "Le serveur annonce tous ses outils et ses autorisations", plan=["tools_available"])
def outils(C):
    c = C.client()
    noms = c.outils()
    info = c.ok("mdviewer_vault_info")
    C.notes.append(f"{len(noms)} outils")
    verifier(len(noms) >= 39, f"{len(noms)} outils seulement")
    for o in ("mdviewer_insert_chart", "mdviewer_slide_insert", "mdviewer_editor_replace", "mdviewer_move_document",
              "mdviewer_read_link", "mdviewer_insert_link", "mdviewer_remove_link"):
        verifier(o in noms, f"{o} absent")
    verifier(info.get("can_create_documents") is True and info.get("can_edit_documents") is True, f"autorisations : {info}")


@essai("statistiques", "Les statistiques d'un document par MCP : texte, objets, SVG, code, révisions et auteurs")
def statistiques(C):
    c = C.client()
    texte = ("# Essai statistiques\n\nUne phrase courte. Une autre phrase.\n\n| A | B |\n|---|---|\n| 1 | 2 |\n\n"
             "![photo](photo.png)\n\n![schéma](schema.svg)\n\n- [x] fait\n- [ ] à faire\n\n```python\nprint(1)\n```\n")
    p = c.ok("mdviewer_create_document", {"title": "Essai statistiques", "content": texte})["path"]
    c.ok("mdviewer_insert_markdown", {"path": p, "markdown": "Un ajout de l'assistant."})
    s = c.ok("mdviewer_get_stats", {"path": p})
    o = s["objects"]
    verifier(o["tables"] == 1 and o["images"] == 1 and o["svg_illustrations"] == 1, f"objets : {o}")
    verifier(s["tasks"] == {"done": 1, "total": 2}, f"tâches : {s['tasks']}")
    verifier([x["language"] for x in s["code"]] == ["python"], f"code : {s['code']}")
    verifier(s["sentences"] >= 3 and s["words"] >= 10, f"texte : {s['sentences']} phrases, {s['words']} mots")
    h = s["history"]
    verifier(h["revisions"] >= 1 and any(a["kind"] == "assistant" for a in h["authors"]), f"révisions : {h}")
    verifier(h.get("days_of_work", 0) >= 1 and h.get("started") and h.get("last_modified"), f"jours de travail : {h}")
    C.notes.append(f"{s['words']} mots, {h['revisions']} révision(s), {len(h['authors'])} auteur(s)")


# ---------------------------------------------------------------------------------------------
# Phase « editeur » : un document ouvert dans l'éditeur, écrit et annulé par les assistants.

@essai("editeur", "L'éditeur ouvert : lire, remplacer, insérer, retirer, annuler ; l'éditeur égal au disque",
       phase="editeur", plan=["Ouvrir dans l'éditeur", "Édition fine", "Annuler", "Écriture en direct"])
def editeur(C):
    a, b = C.client("essais-claude"), C.client("essais-codex")
    texte = "# Éditeur\n\n## Une\n\nPremier paragraphe.\n\n## Deux\n\nUn mot à changer ici.\n\nÀ retirer.\n"
    p = a.ok("mdviewer_create_document", {"title": "Essai éditeur", "content": texte})["path"]
    a.ok("mdviewer_open_document", {"path": p})
    etat = a.ok("mdviewer_editor_state")
    verifier(etat.get("open") is True and etat.get("path") == p, f"éditeur : {etat}")
    a.ok("mdviewer_editor_replace", {"target": "text", "old_text": "mot à changer", "new_text": "mot changé"})
    a.ok("mdviewer_editor_insert", {"markdown": "Ajouté à la fin de Une.", "after_section": "Une"})
    a.ok("mdviewer_editor_delete", {"target": "text", "old_text": "À retirer."})
    sur_disque = lambda: C.corps(p)
    lu = a.ok("mdviewer_editor_read", {})["text"]
    verifier(lu.strip() == sur_disque().strip(), "l'éditeur et le disque diffèrent")
    verifier("mot changé" in lu and "Ajouté à la fin de Une." in lu and "À retirer." not in lu, "une écriture manque")
    sec = a.ok("mdviewer_editor_read", {"target": "section", "section": "Deux"})["text"]
    verifier("mot changé" in sec and "Premier paragraphe" not in sec, f"section Deux : {sec!r}")
    # Codex n'annule pas ce que Claude a écrit ; Claude, si, trois fois → le texte du départ.
    b.refus("mdviewer_editor_undo", {})
    for _ in range(3):
        a.ok("mdviewer_editor_undo", {})
    verifier(sur_disque().strip() == texte.strip(), "trois annulations ne rendent pas le texte de départ")
    verifier(a.ok("mdviewer_editor_read", {})["text"].strip() == texte.strip(), "l'éditeur n'a pas suivi les annulations")
    # Un autre document ne s'ouvre pas par-dessus.
    q = a.ok("mdviewer_create_document", {"title": "Essai éditeur bis", "content": "# Bis\n"})["path"]
    a.refus("mdviewer_open_document", {"path": q})
    # Déplacer le document ouvert : refusé.
    a.refus("mdviewer_move_document", {"path": p, "new_name": "Ailleurs"})


class Camera:
    """Filme une course : une capture de chaque simulateur toutes les ~2 s, puis une planche par
    simulateur (build/tests-mcp/captures/<essai>/). Patrick, 15/12/2026 : « Tu dois vérifier
    visuellement qu'aucune erreur ne se passe lors des accès simultanés » — une alerte, un bandeau
    « Ce document a changé ailleurs », un écran vide se voient sur la planche."""
    def __init__(self, nom, sims, pas=2.0):
        self.dossier = Path("build/tests-mcp/captures") / nom
        self.dossier.mkdir(parents=True, exist_ok=True)
        for f in self.dossier.glob("*.png"):
            f.unlink()
        self.sims, self.pas, self.stop = sims, pas, threading.Event()
        self.fil = threading.Thread(target=self._filmer, daemon=True)

    def __enter__(self):
        self.fil.start()
        return self

    def __exit__(self, *_):
        self.stop.set()
        self.fil.join()
        prefixes = sorted({f.stem.rsplit("-", 1)[0] for f in self.dossier.glob("*.png")})
        self.planches = [x for x in (self._planche(e) for e in prefixes) if x]

    def _filmer(self):
        n = 0
        while True:
            for etiquette, sim in self.sims.items():
                r = simctl("io", sim, "screenshot", "--type=png", str(self.dossier / f"{etiquette}-{n:03d}.png"), check=False)
                # Le Duo a deux écrans (plié, déplié) : chacun le sien, l'éteint reste noir.
                for ecran in re.findall(r"--display=(\d+)", r.stderr or ""):
                    simctl("io", sim, "screenshot", f"--display={ecran}", "--type=png",
                           str(self.dossier / f"{etiquette}{ecran}-{n:03d}.png"), check=False)
            n += 1
            if self.stop.wait(self.pas):
                break

    def _planche(self, etiquette):
        images = sorted(self.dossier.glob(f"{etiquette}-[0-9]*.png"))
        if not images:
            return None
        try:
            from PIL import Image, ImageDraw
        except ImportError:
            return None
        vues = [Image.open(f).convert("RGB") for f in images]
        h = 360
        vues = [v.resize((int(v.width * h / v.height), h)) for v in vues]
        par_ligne = 8
        w = max(v.width for v in vues)
        planche = Image.new("RGB", (w * min(par_ligne, len(vues)), (h + 18) * ((len(vues) + par_ligne - 1) // par_ligne)), "white")
        dessin = ImageDraw.Draw(planche)
        for i, v in enumerate(vues):
            x, y = (i % par_ligne) * w, (i // par_ligne) * (h + 18)
            planche.paste(v, (x, y + 18))
            dessin.text((x + 4, y + 3), images[i].stem, fill="black")
        sortie = self.dossier / f"planche-{etiquette}.jpg"
        planche.save(sortie, quality=80)
        return sortie


def _montrer(C, chemin):
    """Le document ouvert dans le lecteur du simulateur du coffre, pour que la planche le montre
    pendant la course (deux fois : la première ouverture réveille l'app)."""
    url = (C.coffre / chemin).as_uri()
    for _ in range(2):
        simctl("openurl", C.args.simulateur, url, check=False)
        time.sleep(2)


def _dans_l_editeur(cl, outil, args, reprises, essais=10):
    """Une écriture dans l'éditeur, comme le ferait un assistant : si l'éditeur répond qu'il vient
    d'être modifié (une frappe, ou ce qu'un autre a écrit et qui vient d'y entrer), relire et
    recommencer, comme la réponse le demande. Les reprises sont comptées."""
    for _ in range(essais):
        e, texte = cl.appel(outil, args)
        if not e:
            return
        if "vient de modifier" not in texte and "vient de changer" not in texte:
            raise EchecOutil(f"{outil} : {texte[:300]}")
        # Qui le refus désigne : l'assistant qui vient d'écrire, ou « Le document » — jamais
        # l'utilisateur à coup sûr (15/12/2026).
        verifier("L'utilisateur vient de modifier" not in texte, f"{outil} : le refus accuse l'utilisateur : {texte[:200]}")
        reprises.append(texte.split(" vient de")[0][-30:])
        cl.appel("mdviewer_editor_read", {})
        time.sleep(1)
    raise EchecOutil(f"{outil} : {essais} refus de suite (« vient de modifier »)")


def _veiller(lire, marques, stop, regressions, conflits=None, etat=None, pas=0.6):
    """Regarde un texte (l'éditeur ou le disque) tant que la course dure : une marque vue une fois
    ne doit plus disparaître (build 314 : l'ancienne version d'un paragraphe revenait à la pause) ;
    l'éditeur ne doit jamais dire « conflict » (build 318)."""
    vues = set()
    while not stop.is_set():
        try:
            t = lire()
            for m in marques:
                if m in t:
                    vues.add(m)
                elif m in vues and m not in regressions:
                    regressions.append(m)
            if etat and conflits is not None and etat().get("state") == "conflict":
                conflits.append(time.strftime("%H:%M:%S"))
        except Exception:  # noqa: BLE001 — une lecture qui échoue en pleine course n'est pas le sujet
            pass
        time.sleep(pas)


def _veiller_absence(lire, supprimes, stop, resurrections, pas=0.6):
    """Un paragraphe supprimé, une fois parti, ne revient pas (une ancienne version qui
    reparaîtrait le ramènerait)."""
    partis = set()
    while not stop.is_set():
        try:
            t = lire()
            for m in supprimes:
                if m not in t:
                    partis.add(m)
                elif m in partis and m not in resurrections:
                    resurrections.append(m)
        except Exception:  # noqa: BLE001
            pass
        time.sleep(pas)


def _lignes_course(n):
    """Le document d'une course : `n` lignes séparées d'une ligne vide. Les lignes impaires restent
    intactes : deux changements ne se collent jamais (collés, la fusion laisse choisir l'utilisateur)."""
    return "\n\n".join(f"Ligne {i}." for i in range(n)) + "\n"


@essai("course-editeur",
       "L'éditeur ouvert pendant qu'un autre assistant écrit et supprime dans le même document : rien ne revient, ni conflit, ni perte",
       phase="editeur-course", plan=["Écriture en direct", "Plusieurs assistants"])
def course_editeur(C):
    a, b, veille = C.client("essais-claude"), C.client("essais-codex"), C.client("essais-veille")
    n = 32  # k % 8 : 0 Claude réécrit, 2 Codex réécrit, 4 Claude supprime, 6 Codex supprime
    texte = "# Course de l'éditeur\n\n" + _lignes_course(n)
    p = a.ok("mdviewer_create_document", {"title": "Essai course éditeur", "content": texte})["path"]
    a.ok("mdviewer_open_document", {"path": p})
    reecrits = {k: ("Claude" if k % 8 == 0 else "Codex") for k in range(n) if k % 8 in (0, 2)}
    supprimes = [f"Ligne {k}." for k in range(n) if k % 8 in (4, 6)]
    marques = [f"Ligne {k}, par {q}." for k, q in reecrits.items()]
    erreurs, regressions, conflits, regressions_disque, resurrections, resurrections_disque = [], [], [], [], [], []
    reprises = []
    stop = threading.Event()

    def claude():
        try:
            for k in range(0, n, 8):
                _dans_l_editeur(a, "mdviewer_editor_replace", {"target": "text", "old_text": f"Ligne {k}.", "new_text": f"Ligne {k}, par Claude."}, reprises)
                time.sleep(0.3)
                _dans_l_editeur(a, "mdviewer_editor_delete", {"target": "text", "old_text": f"Ligne {k + 4}.\n\n"}, reprises)
                time.sleep(0.3)
        except Exception as e:  # noqa: BLE001
            erreurs.append(f"Claude (éditeur) : {e}")

    def codex():
        try:
            for k in range(2, n, 8):
                b.ok("mdviewer_update_document", {"path": p, "old_text": f"Ligne {k}.\n", "new_text": f"Ligne {k}, par Codex.\n"})
                time.sleep(0.3)
                b.ok("mdviewer_update_document", {"path": p, "old_text": f"Ligne {k + 4}.\n\n", "new_text": ""})
                time.sleep(0.3)
        except Exception as e:  # noqa: BLE001
            erreurs.append(f"Codex (disque) : {e}")

    lire_editeur = lambda: veille.ok("mdviewer_editor_read", {})["text"]  # noqa: E731
    lire_disque = lambda: C.corps(p)  # noqa: E731
    veilleurs = [threading.Thread(target=_veiller, args=(lire_editeur, marques, stop, regressions, conflits,
                                                         lambda: veille.ok("mdviewer_editor_state"))),
                 threading.Thread(target=_veiller, args=(lire_disque, marques, stop, regressions_disque)),
                 threading.Thread(target=_veiller_absence, args=(lire_editeur, supprimes, stop, resurrections)),
                 threading.Thread(target=_veiller_absence, args=(lire_disque, supprimes, stop, resurrections_disque))]
    [v.start() for v in veilleurs]
    with Camera("course-editeur", {"duo": C.args.simulateur}) as cam:
        fils = [threading.Thread(target=claude), threading.Thread(target=codex)]
        [f.start() for f in fils]; [f.join() for f in fils]

        def fini(t):
            return all(m in t for m in marques) and not any(s in t for s in supprimes)
        tout = C.attendre(lambda: fini(lire_disque()) and fini(lire_editeur()), delai=60, pas=1)
        time.sleep(3)  # la pause, où l'ancienne version revenait
    C.notes.append("planches : " + ", ".join(str(x) for x in cam.planches))
    stop.set(); [v.join() for v in veilleurs]
    verifier(not erreurs, "; ".join(erreurs)[:600])
    d = lire_disque()
    verifier(tout, f"après la course : manquent {[m for m in marques if m not in d]}, restent {[s for s in supprimes if s in d]}")
    verifier(not regressions, f"l'éditeur est revenu en arrière (build 314) : {regressions}")
    verifier(not regressions_disque, f"le disque est revenu en arrière : {regressions_disque}")
    verifier(not resurrections, f"un paragraphe supprimé est revenu dans l'éditeur : {resurrections}")
    verifier(not resurrections_disque, f"un paragraphe supprimé est revenu sur le disque : {resurrections_disque}")
    verifier(not conflits, f"l'éditeur a dit « conflict » sans raison (build 318) : {conflits[:3]}")
    verifier(lire_editeur().strip() == d.strip(), "l'éditeur et le disque diffèrent après la course")
    C.notes.append(f"{len(marques)} réécritures, {len(supprimes)} suppressions, {len(reprises)} reprise(s) après « vient de modifier »" + (f" ({', '.join(sorted(set(reprises)))})" if reprises else ""))


@essai("fusion-appareil", "Un appareil relié qui sait fusionner : le Mac rend son texte au lieu d'écraser le sien",
       phase="fusion", plan=["Fusion par paragraphes"])
def fusion_appareil(C):
    c = C.client()
    depart = "# Relié\n\nUn.\n\nDeux.\n"
    p = c.ok("mdviewer_create_document", {"title": "Essai fusion appareil", "content": depart})["path"]
    ident = "coffre:" + p
    d = ClientMCP(C.url, Contexte.appareil, nom="Essai")
    C.attendre(lambda: ident in (d.ok("mdviewer_app_changes", {"state": "", "since": 0, "all_ids": True}).get("ids") or []),
               delai=30, pas=2)
    base = C.corps(p)
    empreinte = hashlib.sha256(base.encode("utf-8")).hexdigest()
    # Le Mac change le premier paragraphe ; l'appareil, parti de l'ancienne version, écrit le second.
    f = C.coffre / p
    f.write_text(f.read_text(encoding="utf-8").replace("\nUn.\n", "\nUn, écrit sur le Mac.\n", 1), encoding="utf-8")
    sur_mac = C.corps(p)
    mien = base.replace("Deux.", "Deux, écrit sur l'appareil.")
    r = d.ok("mdviewer_app_write_document", {"id": ident, "base": empreinte, "text": mien, "merge": True})
    verifier(r.get("written") is False and r.get("changed") is True and "Un, écrit sur le Mac." in (r.get("current") or ""),
             f"le Mac aurait dû rendre son texte : {r}")
    verifier(C.corps(p) == sur_mac, "le Mac a écrit malgré la demande de fusion")
    # L'appareil renvoie le texte fusionné, depuis la version du Mac (son texte exact) : écrit.
    actuel = r["current"]
    fusionne = actuel.replace("Deux.", "Deux, écrit sur l'appareil.")
    r = d.ok("mdviewer_app_write_document", {"id": ident, "base": hashlib.sha256(actuel.encode("utf-8")).hexdigest(),
                                              "text": fusionne, "merge": True})
    verifier(r.get("written") is True, f"le texte fusionné n'est pas écrit : {r}")
    corps = C.corps(p)
    verifier("Un, écrit sur le Mac." in corps and "Deux, écrit sur l'appareil." in corps, f"après fusion : {corps!r}")
    # Le Mac relit son fichier sans le journal des révisions ni les blancs qui le précèdent : le texte
    # qu'il vient d'écrire, repris avec une frappe dans le dernier paragraphe, n'a pas « changé »
    # (Patrick, 14/12/2026 : « Ce document a changé ailleurs » en écrivant seul sur un Mac relié).
    suite = fusionne.replace("Deux, écrit sur l'appareil.", "Deux, écrit sur l'appareil, et la suite.")
    r = d.ok("mdviewer_app_write_document", {"id": ident, "base": hashlib.sha256(fusionne.rstrip().encode("utf-8")).hexdigest(),
                                              "text": suite, "merge": True})
    verifier(r.get("written") is True and not r.get("changed"), f"une frappe à la fin passe pour un changement : {r}")
    verifier("et la suite." in C.corps(p), "la frappe à la fin n'est pas écrite")
    # Un appareil d'avant le build 313 (sans `merge`) : le dernier qui écrit l'emporte, comme avant.
    r = d.ok("mdviewer_app_write_document", {"id": ident, "base": empreinte, "text": depart})
    verifier(r.get("written") is True, f"sans fusion : {r}")


# ---------------------------------------------------------------------------------------------
# Les accès simultanés (Patrick, 15/12/2026 : « une série de tests automatisés pour vérifier les
# problèmes d'accès simultané que nous avons rencontrés »). Chaque essai rejoue, en vrai et en même
# temps, un problème vu sur les appareils :
#   • build 313 — le même document écrit sur deux appareils : le dernier écrasait l'autre ;
#   • build 314 — à la pause, l'ancienne version d'un paragraphe revenait dans l'éditeur ;
#   • build 317 — un « Sans titre » renommé sur le Mac, écrit sous l'ancien nom ailleurs ;
#   • build 318 — seul à écrire, « Ce document a changé ailleurs » (un retour final en moins).
# La logique de fusion seule est dans Tests/Editeur/ConcurrenceFusionTests.swift.

def _sha(texte):
    return hashlib.sha256(texte.encode("utf-8")).hexdigest()


def _base(texte):
    """L'empreinte d'où part l'appareil, comme `ClientMac` : sans les blancs de la fin."""
    return _sha(texte.rstrip())


def _ecrire_comme_un_appareil(d, ident, connu, changer, journal, essais=12):
    """Écrit comme `ClientMac` : depuis la dernière version connue, avec fusion. Si le Mac répond
    « changed », refait ses changements sur la version du Mac (paragraphes différents : la fusion
    est sûre) et renvoie. Rend la version écrite."""
    texte = changer(connu)
    for _ in range(essais):
        r = d.ok("mdviewer_app_write_document", {"id": ident, "base": _base(connu), "text": texte, "merge": True})
        verifier(not r.get("replaced"), f"le Mac a remplacé une version qu'il n'aurait pas dû : {r}")
        if r.get("written"):
            return texte
        verifier(r.get("changed") and isinstance(r.get("current"), str), f"écriture ni faite ni rendue : {r}")
        journal.append("fusion")
        connu = r["current"]
        texte = changer(connu)
    raise Echec(f"{essais} fusions de suite sans pouvoir écrire")


@essai("course-appareil-assistant",
       "Un appareil relié et un assistant écrivent le même document en même temps : rien ne se perd, rien n'est écrasé",
       phase="fusion", plan=["Fusion par paragraphes", "Plusieurs assistants"])
def course_appareil_assistant(C):
    c = C.client("essais-course")
    n = 10
    depart = "# Course\n\n" + "\n\n".join(f"Paragraphe {i}." for i in range(2 * n)) + "\n"
    p = c.ok("mdviewer_create_document", {"title": "Essai course appareil", "content": depart})["path"]
    ident = "coffre:" + p
    d = ClientMCP(C.url, Contexte.appareil, nom="Essai")
    C.attendre(lambda: ident in (d.ok("mdviewer_app_changes", {"state": "", "since": 0, "all_ids": True}).get("ids") or []),
               delai=30, pas=2)
    erreurs, journal = [], []

    def assistant():
        try:
            for i in range(n):
                k = 2 * i
                c.ok("mdviewer_update_document", {"path": p, "old_text": f"Paragraphe {k}.\n",
                                                   "new_text": f"Paragraphe {k}, par l'assistant.\n"})
                time.sleep(0.05)
        except Exception as e:  # noqa: BLE001
            erreurs.append(f"assistant : {e}")

    def appareil():
        try:
            connu = C.corps(p)
            for i in range(n):
                faits = [2 * j + 1 for j in range(i + 1)]

                def changer(t, faits=faits):
                    for k in faits:
                        t = t.replace(f"Paragraphe {k}.\n", f"Paragraphe {k}, par l'appareil.\n")
                    return t
                connu = _ecrire_comme_un_appareil(d, ident, connu, changer, journal)
        except Exception as e:  # noqa: BLE001
            erreurs.append(f"appareil : {e}")

    _montrer(C, p)
    with Camera("course-appareil-assistant", {"duo": C.args.simulateur}) as cam:
        fils = [threading.Thread(target=assistant), threading.Thread(target=appareil)]
        [f.start() for f in fils]; [f.join() for f in fils]
    C.notes.append("planches : " + ", ".join(str(x) for x in cam.planches))
    verifier(not erreurs, "; ".join(erreurs)[:600])
    corps = C.corps(p)
    qui = {0: "l'assistant", 1: "l'appareil"}
    perdus = [k for k in range(2 * n) if f"Paragraphe {k}, par {qui[k % 2]}." not in corps]
    verifier(not perdus, f"écritures perdues : paragraphes {perdus}")
    noms = {r.get("nom", "").split(" ")[0] for r in C.revisions(p)}
    verifier({"Essai", "essais-course"} <= noms, f"signatures : {noms}")
    C.notes.append(f"{len(journal)} fusion(s) en course")


@essai("course-suppression",
       "Un appareil relié et un assistant suppriment et réécrivent des paragraphes du même document en même temps : un paragraphe supprimé ne revient jamais",
       phase="fusion", plan=["Fusion par paragraphes"])
def course_suppression(C):
    c = C.client("essais-course")
    n = 32  # k % 8 : 0 l'appareil supprime, 2 l'assistant réécrit, 4 l'assistant supprime, 6 l'appareil réécrit
    depart = "# Course aux suppressions\n\n" + "\n\n".join(f"Paragraphe {i}." for i in range(n)) + "\n"
    p = c.ok("mdviewer_create_document", {"title": "Essai course suppressions", "content": depart})["path"]
    ident = "coffre:" + p
    d = ClientMCP(C.url, Contexte.appareil, nom="Essai")
    C.attendre(lambda: ident in (d.ok("mdviewer_app_changes", {"state": "", "since": 0, "all_ids": True}).get("ids") or []),
               delai=30, pas=2)
    supprimes = [f"Paragraphe {k}." for k in range(n) if k % 8 in (0, 4)]
    qui = {2: "l'assistant", 6: "l'appareil"}
    marques = [f"Paragraphe {k}, par {qui[k % 8]}." for k in range(n) if k % 8 in (2, 6)]
    erreurs, journal, resurrections, regressions = [], [], [], []
    stop = threading.Event()

    def assistant():
        try:
            for k in range(2, n, 8):
                c.ok("mdviewer_update_document", {"path": p, "old_text": f"Paragraphe {k}.\n", "new_text": f"Paragraphe {k}, par l'assistant.\n"})
                time.sleep(0.05)
                c.ok("mdviewer_update_document", {"path": p, "old_text": f"Paragraphe {k + 2}.\n\n", "new_text": ""})
                time.sleep(0.05)
        except Exception as e:  # noqa: BLE001
            erreurs.append(f"assistant : {e}")

    def appareil():
        try:
            connu = C.corps(p)
            faits = []
            for k in range(0, n, 8):
                faits += [("x", k), ("r", k + 6)]  # une suppression et une réécriture par tour

                def changer(t, faits=list(faits)):
                    for g, i in faits:
                        if g == "x":
                            t = t.replace(f"Paragraphe {i}.\n\n", "")
                        else:
                            t = t.replace(f"Paragraphe {i}.\n", f"Paragraphe {i}, par l'appareil.\n")
                    return t
                connu = _ecrire_comme_un_appareil(d, ident, connu, changer, journal)
        except Exception as e:  # noqa: BLE001
            erreurs.append(f"appareil : {e}")

    lire = lambda: C.corps(p)  # noqa: E731
    veilleurs = [threading.Thread(target=_veiller_absence, args=(lire, supprimes, stop, resurrections, 0.2)),
                 threading.Thread(target=_veiller, args=(lire, marques, stop, regressions, None, None, 0.2))]
    [v.start() for v in veilleurs]
    _montrer(C, p)
    with Camera("course-suppression", {"duo": C.args.simulateur}) as cam:
        fils = [threading.Thread(target=assistant), threading.Thread(target=appareil)]
        [f.start() for f in fils]; [f.join() for f in fils]
    stop.set(); [v.join() for v in veilleurs]
    C.notes.append("planches : " + ", ".join(str(x) for x in cam.planches))
    verifier(not erreurs, "; ".join(erreurs)[:600])
    corps = lire()
    verifier(not [s for s in supprimes if s in corps], f"paragraphes supprimés encore là : {[s for s in supprimes if s in corps]}")
    verifier(not [m for m in marques if m not in corps], f"réécritures perdues : {[m for m in marques if m not in corps]}")
    verifier(not resurrections, f"un paragraphe supprimé est revenu : {resurrections}")
    verifier(not regressions, f"une réécriture a disparu en route : {regressions}")
    intacts = [k for k in range(1, n, 2) if f"Paragraphe {k}.\n" not in corps + "\n"]
    verifier(not intacts, f"des paragraphes que personne n'a touchés ont disparu : {intacts}")
    C.notes.append(f"{len(journal)} fusion(s) en course")


@essai("course-blancs-de-fin",
       "Seul à écrire sur un appareil relié : une fin de texte différente sur le Mac n'est jamais « changé ailleurs »",
       phase="fusion", plan=["Fusion par paragraphes"])
def course_blancs_de_fin(C):
    c = C.client()
    p = c.ok("mdviewer_create_document", {"title": "Essai blancs de fin", "content": "# Fin\n\nUn.\n\nLe dernier.\n"})["path"]
    ident = "coffre:" + p
    d = ClientMCP(C.url, Contexte.appareil, nom="Essai")
    C.attendre(lambda: ident in (d.ok("mdviewer_app_changes", {"state": "", "since": 0, "all_ids": True}).get("ids") or []),
               delai=30, pas=2)
    f = C.coffre / p
    for n, fin in enumerate(["", "\n", "\n\n", "\n\n\n", " \n", "\t\n", "\n \n"]):
        corps = C.corps(p).rstrip()
        f.write_text(corps + fin, encoding="utf-8")       # le Mac, avec cette fin-là
        texte = corps + f" Frappe {n}.\n"                   # l'appareil tape dans le dernier paragraphe
        r = d.ok("mdviewer_app_write_document", {"id": ident, "base": _base(corps + "\n"), "text": texte, "merge": True})
        verifier(r.get("written") is True and not r.get("changed"), f"fin {fin!r} : {r}")
    verifier(all(f"Frappe {n}." in C.corps(p) for n in range(7)), f"une frappe manque : {C.corps(p)!r}")


@essai("course-renommage",
       "Un « Sans titre » renommé pendant qu'un autre appareil écrit encore sous l'ancien nom : tout arrive au document renommé",
       phase="fusion", plan=["Appareil relié au Mac"])
def course_renommage(C):
    d = ClientMCP(C.url, Contexte.appareil, nom="Essai")
    autre = ClientMCP(C.url, Contexte.appareil, nom="Essai B")
    ancien = d.ok("mdviewer_app_new_document", {"title": "Sans titre"})["id"]
    titre = f"Essai course au renommage {int(time.time())}"
    texte = f"# {titre}\n\nLigne 0.\n"
    d.ok("mdviewer_app_write_document", {"id": ancien, "text": texte})
    erreurs, nouvel = [], {}

    def ecrire_sous_l_ancien_nom():
        t = texte
        try:
            for i in range(1, 16):
                t += f"\nLigne {i}.\n"
                r = autre.ok("mdviewer_app_write_document", {"id": ancien, "text": t})
                if r.get("written") is not True:
                    erreurs.append(f"ligne {i} : {r}")
                time.sleep(0.1)
        except Exception as e:  # noqa: BLE001
            erreurs.append(str(e))

    def renommer():
        time.sleep(0.6)
        try:
            r = d.ok("mdviewer_app_rename_by_title", {"id": ancien})
            nouvel["id"] = r.get("id", "")
            if r.get("renamed") is not True:
                erreurs.append(f"renommage : {r}")
        except Exception as e:  # noqa: BLE001
            erreurs.append(f"renommage : {e}")

    with Camera("course-renommage", {"duo": C.args.simulateur}) as cam:
        fils = [threading.Thread(target=ecrire_sous_l_ancien_nom), threading.Thread(target=renommer)]
        [f.start() for f in fils]; [f.join() for f in fils]
    C.notes.append("planches : " + ", ".join(str(x) for x in cam.planches))
    verifier(not erreurs, "; ".join(erreurs)[:600])
    verifier(unicodedata.normalize("NFC", nouvel.get("id", "")).endswith(f"/{titre}.md"), f"renommage : {nouvel}")
    chemin = nouvel["id"].split(":", 1)[1].lstrip("/")
    corps = C.corps(chemin)
    manque = [i for i in range(16) if f"Ligne {i}." not in corps]
    verifier(not manque, f"lignes perdues : {manque}")
    verifier(not (C.coffre / ancien.split(":", 1)[1].lstrip("/")).exists(), "l'ancien « Sans titre » a été recréé")
    doubles = [q for q in C.coffre.rglob("*.md") if f"# {titre}" in q.read_text(encoding="utf-8", errors="ignore")]
    verifier(len(doubles) == 1, f"le document existe {len(doubles)} fois : {[q.name for q in doubles]}")


# ---------------------------------------------------------------------------------------------
# Phase « atelier-client » (1.7) : deux simulateurs — le premier garde le coffre, le second est son
# client et n'ouvre que l'Atelier (Patrick, 11/12/2026 : le serveur dans une armoire, on écrit sur
# le MacBook ; « si un mac est client, il ne peut avoir que le mcp atelier »).

ATELIER = {"mdviewer_editor_state", "mdviewer_open_document", "mdviewer_editor_read", "mdviewer_editor_replace",
           "mdviewer_editor_insert", "mdviewer_editor_delete", "mdviewer_editor_undo", "mdviewer_read_link"}


def lancer_client(C, jeton):
    """Le second simulateur, client du premier (port + 1 pour son Atelier)."""
    sim, port = C.args.client, C.args.port + 1
    simctl("boot", sim, check=False)
    if C.args.app:
        simctl("install", sim, C.args.app)
    simctl("terminate", sim, BUNDLE, check=False)
    for cle, v in {"okia.mcp.actif": True, "okia.mcp.montrerAvant": False,
                   # Le réglage d'ici ne compte pas : c'est le Mac du coffre qui décide.
                   "okia.mcp.modificationDocuments": False}.items():
        reglage(sim, cle, "-bool", "YES" if v else "NO")
    reglage(sim, "okia.coffre.mode", "-string", "client")
    env = dict(os.environ)
    env.update({"SIMCTL_CHILD_OKIA_MCP": "1", "SIMCTL_CHILD_OKIA_MCP_PORT": str(port),
                "SIMCTL_CHILD_OKIA_MCP_JETON": jeton, "SIMCTL_CHILD_OKIA_ACHAT": "achete",
                "SIMCTL_CHILD_OKIA_CLIENT_LIEN": f"127.0.0.1:{C.args.port}",
                "SIMCTL_CHILD_OKIA_CLIENT_JETON": Contexte.appareil})
    time.sleep(1)
    simctl("launch", "--terminate-running-process", sim, BUNDLE, env=env)
    fin = time.time() + 60
    while time.time() < fin and not port_ouvert(port):
        time.sleep(0.5)
    if not port_ouvert(port):
        raise Echec(f"l'Atelier du client n'écoute pas sur le port {port}")
    return ClientMCP(f"http://127.0.0.1:{port}/mcp", jeton, nom="Claude")


@essai("atelier-client", "Un Mac client n'a que l'Atelier : l'assistant écrit dans l'éditeur du client, le texte arrive au coffre signé de son nom",
       phase="atelier-client", plan=["Atelier d'un Mac client"])
def atelier_client(C):
    c = C.client()
    texte = "# Atelier du client\n\nUn mot à changer ici.\n\nLa fin.\n"
    p = c.ok("mdviewer_create_document", {"title": "Essai Atelier client", "content": texte})["path"]
    a = lancer_client(C, "mdv_atelier_" + secrets.token_hex(12))
    try:
        info = a.init["result"]["serverInfo"]
        verifier("Atelier" in info.get("title", ""), f"le client ne s'annonce pas comme l'Atelier : {info}")
        outils = set(a.outils())
        verifier(outils == ATELIER, f"outils du client : {sorted(outils)}")
        # L'Atelier n'accepte que ce Mac : par une adresse du réseau, la porte est fermée.
        ip = subprocess.run(["ipconfig", "getifaddr", "en0"], capture_output=True, text=True).stdout.strip() \
            or subprocess.run(["ipconfig", "getifaddr", "en1"], capture_output=True, text=True).stdout.strip()
        if ip:
            ouvert = True
            try:
                socket.create_connection((ip, C.args.port + 1), timeout=3).close()
            except OSError:
                ouvert = False
            verifier(not ouvert, f"l'Atelier répond par l'adresse du réseau {ip}")
        verifier("Le document ouvert devant l'utilisateur, c'est ici" in a.init["result"].get("instructions", ""),
                 "l'Atelier ne dit pas que le document ouvert, c'est lui")
        a.refus("mdviewer_search", {"query": "Atelier"})
        verifier(a.rpc("resources/list")["result"].get("resources") == [], "le client montre des ressources du coffre")
        # Le document du coffre, ouvert dans l'éditeur du client (sa liste arrive à la première synchronisation).
        def ouvert():
            e, t = a.appel("mdviewer_open_document", {"path": p})
            return not e and json.loads(t).get("open") is True
        verifier(C.attendre(ouvert, delai=90, pas=3), "le document du coffre ne s'ouvre pas dans l'éditeur du client")
        etat = a.ok("mdviewer_editor_state")
        verifier(etat.get("path") == p and etat.get("vault_on"), f"état de l'éditeur du client : {etat}")
        a.ok("mdviewer_editor_replace", {"target": "text", "old_text": "mot à changer", "new_text": "mot changé par l'Atelier",
                                         "reason": "essai de l'Atelier"})
        verifier(C.attendre(lambda: "mot changé par l'Atelier" in C.corps(p), delai=30),
                 "l'écriture de l'Atelier n'est pas arrivée dans le fichier du coffre")
        revs = C.revisions(p)
        noms = [r.get("nom", "") for r in revs]
        verifier(any(n.startswith("Claude") and "(Essai)" in n for n in noms), f"révisions du coffre : {noms}")
        verifier(any(r.get("raison") == "essai de l'Atelier" or r.get("reason") == "essai de l'Atelier" for r in revs),
                 "la raison de l'assistant n'est pas dans la révision")
        a.ok("mdviewer_editor_undo", {})
        verifier(C.attendre(lambda: C.corps(p).strip() == texte.strip(), delai=30), "l'annulation n'est pas arrivée au coffre")
        derniere = C.revisions(p)[-1]
        verifier(derniere.get("geste") == "annulation" and derniere.get("qui") == "assistant"
                 and derniere.get("nom", "").startswith("Claude"),
                 f"l'annulation de l'Atelier n'est pas inscrite comme telle au coffre : {derniere}")
        C.notes.append(f"signé « {next(n for n in noms if n.startswith('Claude'))} »")
    finally:
        simctl("terminate", C.args.client, BUNDLE, check=False)


@essai("course-atelier-client",
       "Un appareil relié écrit et supprime pendant que le Mac en fait autant dans le même document : rien ne revient, ni conflit, ni perte",
       phase="atelier-client", plan=["Atelier d'un Mac client", "Fusion par paragraphes"])
def course_atelier_client(C):
    c = C.client("essais-mac")
    n = 16  # k % 8 : 0 l'appareil réécrit, 2 le Mac réécrit, 4 l'appareil supprime, 6 le Mac supprime
    texte = "# Course de l'appareil relié\n\n" + "\n\n".join(f"Ligne {i}." for i in range(n)) + "\n"
    # Un titre neuf : l'appareil relié garde en cache les documents d'un passage précédent, au même
    # chemin dans un autre coffre d'essai, et ouvrirait d'abord cette copie-là.
    p = c.ok("mdviewer_create_document", {"title": f"Essai course appareil relié {int(time.time())}", "content": texte})["path"]
    jeton = "mdv_atelier_" + secrets.token_hex(12)
    a = lancer_client(C, jeton)
    try:
        veille = ClientMCP(a.url, jeton, nom="Veille")

        def ouvert():
            e, t = a.appel("mdviewer_open_document", {"path": p})
            return not e and json.loads(t).get("open") is True
        verifier(C.attendre(ouvert, delai=90, pas=3), "le document du coffre ne s'ouvre pas dans l'éditeur de l'appareil relié")
        verifier(C.attendre(lambda: veille.ok("mdviewer_editor_read", {})["text"].strip() == C.corps(p).strip(), delai=60, pas=2),
                 "l'éditeur de l'appareil relié n'a pas la version du Mac avant la course")
        qui = {0: "l'appareil", 2: "le Mac"}
        marques = [f"Ligne {k}, par {qui[k % 8]}." for k in range(n) if k % 8 in (0, 2)]
        supprimes = [f"Ligne {k}." for k in range(n) if k % 8 in (4, 6)]
        erreurs, regressions, conflits, regressions_mac, resurrections, resurrections_mac = [], [], [], [], [], []
        reprises = []
        stop = threading.Event()

        def appareil():
            try:
                for k in range(0, n, 8):
                    _dans_l_editeur(a, "mdviewer_editor_replace", {"target": "text", "old_text": f"Ligne {k}.",
                                                                   "new_text": f"Ligne {k}, par l'appareil.", "reason": "course"}, reprises)
                    time.sleep(2)
                    _dans_l_editeur(a, "mdviewer_editor_delete", {"target": "text", "old_text": f"Ligne {k + 4}.\n\n", "reason": "course"}, reprises)
                    time.sleep(2)
            except Exception as e:  # noqa: BLE001
                erreurs.append(f"appareil : {e}")

        def mac():
            try:
                time.sleep(1)
                for k in range(2, n, 8):
                    c.ok("mdviewer_update_document", {"path": p, "old_text": f"Ligne {k}.\n", "new_text": f"Ligne {k}, par le Mac.\n"})
                    time.sleep(2)
                    c.ok("mdviewer_update_document", {"path": p, "old_text": f"Ligne {k + 4}.\n\n", "new_text": ""})
                    time.sleep(2)
            except Exception as e:  # noqa: BLE001
                erreurs.append(f"Mac : {e}")

        lire_appareil = lambda: veille.ok("mdviewer_editor_read", {})["text"]  # noqa: E731
        lire_mac = lambda: C.corps(p)  # noqa: E731
        veilleurs = [threading.Thread(target=_veiller, args=(lire_appareil, marques, stop, regressions, conflits,
                                                             lambda: veille.ok("mdviewer_editor_state"), 1.0)),
                     threading.Thread(target=_veiller, args=(lire_mac, marques, stop, regressions_mac)),
                     threading.Thread(target=_veiller_absence, args=(lire_appareil, supprimes, stop, resurrections, 1.0)),
                     threading.Thread(target=_veiller_absence, args=(lire_mac, supprimes, stop, resurrections_mac))]
        [v.start() for v in veilleurs]
        with Camera("course-atelier-client", {"mac": C.args.simulateur, "appareil": C.args.client}, pas=3.0) as cam:
            fils = [threading.Thread(target=appareil), threading.Thread(target=mac)]
            [f.start() for f in fils]; [f.join() for f in fils]

            def fini(t):
                return all(m in t for m in marques) and not any(s in t for s in supprimes)
            sur_mac = C.attendre(lambda: fini(lire_mac()), delai=120, pas=2)
            sur_appareil = C.attendre(lambda: fini(lire_appareil()), delai=120, pas=2)
            time.sleep(25)  # au moins une relève de l'appareil relié, et la pause de l'éditeur
        C.notes.append("planches : " + ", ".join(str(x) for x in cam.planches))
        stop.set(); [v.join() for v in veilleurs]
        verifier(not erreurs, "; ".join(erreurs)[:600])
        d = lire_mac()
        verifier(sur_mac, f"au coffre du Mac : manquent {[m for m in marques if m not in d]}, restent {[s for s in supprimes if s in d]}")
        verifier(sur_appareil, "l'éditeur de l'appareil relié n'a pas rejoint le coffre du Mac")
        verifier(not regressions, f"l'éditeur de l'appareil relié est revenu en arrière (build 314) : {regressions}")
        verifier(not regressions_mac, f"le coffre du Mac est revenu en arrière : {regressions_mac}")
        verifier(not resurrections, f"un paragraphe supprimé est revenu sur l'appareil relié : {resurrections}")
        verifier(not resurrections_mac, f"un paragraphe supprimé est revenu au coffre du Mac : {resurrections_mac}")
        verifier(not conflits, f"l'éditeur de l'appareil relié a dit « conflict » sans raison (build 318) : {conflits[:3]}")
        noms = {r.get("nom", "") for r in C.revisions(p)}
        verifier(any(x.startswith("essais-mac") for x in noms), f"révisions du Mac : {noms}")
        C.notes.append(f"{len(reprises)} reprise(s) après « vient de modifier »" + (f" ({', '.join(sorted(set(reprises)))})" if reprises else ""))
    finally:
        simctl("terminate", C.args.client, BUNDLE, check=False)


@essai("appareil-relie", "Un appareil relié (iPhone, iPad, MacBook client) : la liste, le texte, une écriture et un nouveau document passent par le Mac",
       plan=["Appareil relié au Mac"])
def appareil_relie(C):
    c = C.client()
    p = c.ok("mdviewer_create_document", {"title": "Essai appareil relié", "content": "# Appareil relié\n\nLe texte du Mac.\n"})["path"]
    ident = "coffre:" + p
    d = ClientMCP(C.url, Contexte.appareil, nom="Essai")
    verifier(d.ok("mdviewer_app_info").get("mac"), "mdviewer_app_info sans nom de Mac")
    # La liste : le document créé par l'assistant arrive à l'appareil.
    def liste():
        r = d.ok("mdviewer_app_changes", {"state": "", "since": 0, "all_ids": True})
        return r if ident in (r.get("ids") or []) else None
    r = C.attendre(liste, delai=30, pas=2)
    verifier(r, "le document n'arrive pas dans la liste de l'appareil")
    verifier(isinstance(r.get("protection"), dict), "le Mac n'envoie pas ses dossiers exclus et son masquage")
    verifier(r.get("read_only") is False and isinstance(r.get("assistants_edit"), bool),
             f"état du coffre pour l'appareil : read_only={r.get('read_only')}, assistants_edit={r.get('assistants_edit')}")
    # Le texte, pour lire et pour chercher.
    verifier("Le texte du Mac." in d.ok("mdviewer_app_file", {"id": ident}).get("markdown", ""), "mdviewer_app_file : texte absent")
    # 1.7 : la date du fichier, pour suivre un document ouvert sur l'appareil.
    verifier(isinstance(d.ok("mdviewer_app_watch", {"id": ident}).get("modified"), (int, float)), "mdviewer_app_watch : date absente")
    verifier("Le texte du Mac" in json.dumps(d.ok("mdviewer_app_texts", {"ids": ident}), ensure_ascii=False), "mdviewer_app_texts : texte absent")
    # L'utilisateur écrit sur l'appareil : le Mac l'inscrit, signé de l'appareil, pas d'un assistant.
    d.ok("mdviewer_app_write_document", {"id": ident, "text": "# Appareil relié\n\nTapé sur l'appareil.\n"})
    verifier("Tapé sur l'appareil." in C.corps(p), "l'écriture de l'appareil n'est pas arrivée")
    derniere = C.revisions(p)[-1]
    verifier(derniere.get("nom") == "Essai" and derniere.get("qui") != "assistant", f"révision de l'appareil : {derniere}")
    # 1.7 : un document de plus de 1 Mo (une capture collée, intégrée) arrive entier — la requête
    # était coupée à 1 Mo, et l'écriture de l'appareil échouait sans fin.
    gros = "# Appareil relié\n\nAvec une grande image.\n\n![capture](data:image/png;base64," + "QUJD" * 450_000 + ")\n\nLa fin.\n"
    d.ok("mdviewer_app_write_document", {"id": ident, "text": gros})
    verifier(C.corps(p).rstrip().endswith("La fin."), "un document de plus de 1 Mo n'arrive pas entier sur le Mac")
    # Un nouveau document, créé depuis l'appareil.
    n = d.ok("mdviewer_app_new_document", {"title": "Essai nouveau depuis l'appareil"})
    verifier(str(n.get("id", "")).startswith("coffre:"), f"nouveau document : {n}")
    verifier(C.attendre(lambda: n["id"] in (d.ok("mdviewer_app_changes", {"state": "", "since": 0, "all_ids": True}).get("ids") or []),
                        delai=30, pas=2), "le nouveau document n'est pas dans la liste")
    # 1.7 (Patrick, 14/12/2026) : un « Sans titre » qui prend son titre depuis un appareil ; l'autre
    # appareil, qui le connaît sous l'ancien nom, écrit encore sous ce nom : le texte va au document
    # renommé (il était refusé, « Document inconnu », et se perdait), sans recréer l'ancien fichier ;
    # la liste du Mac dit le renommage.
    s = d.ok("mdviewer_app_new_document", {"title": "Sans titre"})
    ancien = s["id"]
    texte = "# Essai renommé entre appareils\n\nPremière ligne.\n"
    d.ok("mdviewer_app_write_document", {"id": ancien, "text": texte})
    r = d.ok("mdviewer_app_rename_by_title", {"id": ancien})
    nouvel = r.get("id", "")
    verifier(r.get("renamed") is True and unicodedata.normalize("NFC", nouvel).endswith("/Essai renommé entre appareils.md"),
             f"renommage : {r}")
    r = d.ok("mdviewer_app_write_document", {"id": ancien, "text": texte + "\nÉcrite sous l'ancien nom.\n"})
    verifier(r.get("written") is True, f"écriture sous l'ancien nom refusée : {r}")
    chemin_nouvel, chemin_ancien = nouvel.split(":", 1)[1].lstrip("/"), ancien.split(":", 1)[1].lstrip("/")
    verifier("Écrite sous l'ancien nom." in C.corps(chemin_nouvel), "le texte écrit sous l'ancien nom n'est pas dans le document renommé")
    verifier(not (C.coffre / chemin_ancien).exists(), "l'ancien « Sans titre » a été recréé")
    r = d.ok("mdviewer_app_rename_by_title", {"id": ancien})
    verifier(r.get("renamed") is True and r.get("id") == nouvel, f"renommer sous l'ancien nom : {r}")
    verifier((d.ok("mdviewer_app_changes", {"state": "", "since": 0}).get("renamed") or {}).get(ancien) == nouvel,
             "la liste du Mac ne dit pas le renommage")


@essai("rafraichir", "Le bouton ↻ d'un appareil relié : le Mac relit son coffre sur le disque avant de répondre",
       plan=["Recharger le coffre du Mac"])
def rafraichir(C):
    d = ClientMCP(C.url, Contexte.appareil, nom="Essai")
    # Une liste toute fraîche : sans `refresh`, le Mac ne relit pas un coffre lu il y a moins de 5 s.
    d.ok("mdviewer_app_changes", {"state": "", "since": 0})
    # Un fichier posé sur le disque à l'instant, hors de l'app (le Finder, une synchronisation).
    nom = f"Essai rafraîchir {int(time.time())}.md"
    (C.coffre / nom).write_text("# Rafraîchir\n\nPosé sur le disque.\n", encoding="utf-8")
    r = d.ok("mdviewer_app_changes", {"state": "", "since": 0, "all_ids": True, "refresh": True})
    # L'identifiant d'un fichier à la racine du coffre : « coffre:/<nom> ».
    ident = next((i for i in r.get("ids") or [] if i.endswith("/" + nom)), None)
    verifier(ident, "avec refresh, le fichier posé à l'instant n'est pas dans la liste")
    # Et sa fiche, avec son titre : la base l'a lu avant la réponse.
    f = d.ok("mdviewer_app_changes", {"ids": ident}).get("documents") or []
    verifier(f and f[0].get("title"), f"fiche du fichier posé à l'instant : {f}")


@essai("coffre-distant", "Le Coffre appelé d'un autre appareil : toute la palette, et la consigne de préférer l'Atelier pour le document ouvert",
       plan=["Atelier d'un Mac client"])
def coffre_distant(C):
    local = C.client()
    distant = ClientMCP(C.url, C.jeton, nom="Claude", entetes={"X-Okia-Essai-Distant": "1"})
    verifier(set(distant.outils()) == set(local.outils()), "le Coffre à distance n'a pas la même palette qu'en local")
    verifier("md-viewer-atelier" in distant.init["result"].get("instructions", ""), "à distance, pas de renvoi à l'Atelier")
    verifier("md-viewer-atelier" not in local.init["result"].get("instructions", ""), "en local, un renvoi à l'Atelier inutile")
    # Et il marche à distance comme en local : chercher, lire, écrire.
    p = distant.ok("mdviewer_create_document", {"title": "Essai Coffre à distance", "content": "# Distant\n\nAvant.\n"})["path"]
    distant.ok("mdviewer_update_document", {"path": p, "old_text": "Avant.", "new_text": "Après."})
    verifier("Après." in distant.ok("mdviewer_get_document", {"path": p}).get("content", json.dumps(distant.ok("mdviewer_get_document", {"path": p}))),
             "à distance, la lecture ne rend pas l'écriture")


@essai("assistant-par-appareil", "Un assistant qui passe par un appareil relié suit les règles des assistants du Mac du coffre",
       phase="sans-modification", plan=["Atelier d'un Mac client"])
def assistant_par_appareil(C):
    c = C.client()
    p = c.ok("mdviewer_create_document", {"title": "Essai règles Atelier", "content": "# Règles\n\nAvant.\n"})["path"]
    appareil = ClientMCP(C.url, Contexte.appareil, nom="Essai")
    ident = "coffre:" + p
    refus = appareil.refus("mdviewer_app_write_document", {"id": ident, "text": "# Règles\n\nPar un assistant.\n", "assistant": "Claude"})
    verifier("assistants" in refus, f"refus inattendu : {refus[:200]}")
    verifier("Par un assistant." not in C.corps(p), "le texte de l'assistant est arrivé malgré la règle")
    # L'appareil lui-même (l'utilisateur qui tape) écrit toujours.
    appareil.ok("mdviewer_app_write_document", {"id": ident, "text": "# Règles\n\nPar l'utilisateur.\n"})
    verifier("Par l'utilisateur." in C.corps(p), "l'écriture de l'appareil n'est pas arrivée")


# ---------------------------------------------------------------------------------------------
# Phase « diaporama »

@essai("diapositives", "Un diaporama écrit diapositive par diapositive, puis présenté", phase="diaporama",
       plan=["Diapositives", "Présenter depuis"])
def diapositives(C):
    c = C.client()
    p = c.ok("mdviewer_create_document", {"title": D.DIAPORAMA_TITRE, "content": D.DIAPORAMA})["path"]
    def plan():
        s = c.ok("mdviewer_get_slides", {"path": p})["slides"]
        return [(x.get("title"), x["hidden"]) for x in s], s
    titres, _ = plan()
    verifier([t for t, _ in titres] == ["Un", "Deux", "Trois", "Quatre", "Cinq"], f"départ : {titres}")
    c.ok("mdviewer_slide_insert", {"path": p, "after": 2, "markdown": "# Colonnes\n\nGauche.\n\n<!-- okia:colonne -->\n\nDroite.",
                                    "notes": "Note des colonnes."})
    c.ok("mdviewer_slide_move", {"path": p, "number": 3, "to": 1})
    c.ok("mdviewer_slide_hide", {"path": p, "number": 4, "hidden": True})
    c.ok("mdviewer_slide_delete", {"path": p, "number": 6})
    c.ok("mdviewer_slide_update", {"path": p, "number": 2, "notes": "Note réécrite de la un."})
    titres, s = plan()
    verifier(titres == [("Colonnes", False), ("Un", False), ("Deux", False), ("Trois", True), ("Quatre", False)], f"après : {titres}")
    notes = {x.get("title"): x.get("speaker_notes", "") for x in s}
    verifier("Note des colonnes." in notes["Colonnes"] and "Note de la deux." in notes["Deux"]
             and "Note réécrite de la un." in notes["Un"], f"notes : {notes}")
    c.refus("mdviewer_slide_update", {"path": p, "number": 99, "markdown": "# X"})
    c.refus("mdviewer_slide_insert", {"path": p, "after": 1, "markdown": "# A\n\n---\n\n# B"})
    r = c.ok("mdviewer_present", {"path": p, "from": 2})
    verifier(r.get("presenting") is True, f"présentation : {r}")


# ---------------------------------------------------------------------------------------------
# Phases de réglages

@essai("lecture-seule", "Coffre en lecture seule : lire marche, toute écriture est refusée avec un message clair",
       phase="lecture-seule", plan=["Lecture seule"])
def lecture_seule(C):
    c = C.client()
    p = C.partage.get("voyage")
    if p:
        c.ok("mdviewer_get_document", {"path": p})
    m = c.refus("mdviewer_create_document", {"title": "Interdit", "content": "# Interdit\n"})
    verifier("lecture seule" in m.lower(), f"message : {m}")
    if p:
        avant = C.fichier(p)
        c.refus("mdviewer_update_document", {"path": p, "old_text": "Mot témoin", "new_text": "x"})
        c.refus("mdviewer_insert_markdown", {"path": p, "markdown": "x"})
        verifier(C.fichier(p) == avant, "le fichier a changé en lecture seule")


@essai("masquage", "Masquage et dossiers exclus : l'adresse n'est pas lue, ni dans l'éditeur ; rien ne l'efface ; un dossier exclu n'existe pas",
       phase="masquage", plan=["Masquage"])
def masquage(C):
    c = C.client()
    # Le document est déposé sur le disque (la création passe aussi par le masquage).
    chemin = "Essais/Masquage.md"
    (C.coffre / "Essais").mkdir(exist_ok=True)
    (C.coffre / chemin).write_text("# Masquage\n\nÉcrire à jean.dupont@exemple.ch avant lundi.\n\nUne ligne.\n", encoding="utf-8")
    lu = C.attendre(lambda: (lambda e_t: None if e_t[0] else json.loads(e_t[1]))(c.appel("mdviewer_get_document", {"path": chemin})))
    verifier(lu, "le document déposé n'est pas vu")
    verifier("jean.dupont@exemple.ch" not in lu["content"], "l'adresse est lue en clair")
    c.refus("mdviewer_update_document", {"path": chemin, "content": "# Tout remplacé\n"})
    c.ok("mdviewer_update_document", {"path": chemin, "old_text": "Une ligne.", "new_text": "Une ligne changée."})
    t = C.fichier(chemin)
    verifier("jean.dupont@exemple.ch" in t and "Une ligne changée." in t, "le vrai courriel a été remplacé par le masque")
    # 1.7 — dans l'éditeur : lu masqué ; un passage qui porte le courriel ne se remplace ni ne se retire.
    c.ok("mdviewer_open_document", {"path": chemin})
    verifier("jean.dupont@exemple.ch" not in c.ok("mdviewer_editor_read", {})["text"], "l'éditeur rend le courriel en clair")
    for outil, args in [("mdviewer_editor_replace", {"target": "section", "section": "Masquage", "new_text": "# Masquage\n\nRéécrit.\n"}),
                        ("mdviewer_editor_replace", {"target": "text", "old_text": "Écrire à [masqué] avant lundi.", "new_text": "Écrire avant mardi."}),
                        ("mdviewer_editor_delete", {"target": "section", "section": "Masquage"})]:
        c.refus(outil, args)
        verifier("jean.dupont@exemple.ch" in C.fichier(chemin), f"{outil} a effacé le courriel")
    c.ok("mdviewer_editor_replace", {"target": "text", "old_text": "Une ligne changée.", "new_text": "Une ligne changée deux fois."})
    t = C.fichier(chemin)
    verifier("jean.dupont@exemple.ch" in t and "deux fois" in t, "une retouche à côté du courriel ne passe pas")
    # Un dossier exclu : ni lu, ni ouvert, ni cherché.
    (C.coffre / "Privé").mkdir(exist_ok=True)
    (C.coffre / "Privé" / "Secret.md").write_text("# Secret\n\nLe mot zygomorphe.\n", encoding="utf-8")
    time.sleep(3)
    c.refus("mdviewer_get_document", {"path": "Privé/Secret.md"})
    c.refus("mdviewer_open_document", {"path": "Privé/Secret.md"})
    verifier("Secret" not in json.dumps(c.ok("mdviewer_search", {"query": "zygomorphe"}), ensure_ascii=False), "un document exclu est cherché")
    # Le même document ouvert par l'utilisateur lui-même dans l'éditeur (crochet OKIA_EDITER) : les
    # outils de l'éditeur ne le lisent pas, ne l'écrivent pas et ne le nomment pas.
    secret = C.coffre / "Privé" / "Secret.md"
    avant = secret.read_text(encoding="utf-8")
    ENV_PHASE["masquage"] = {"OKIA_RENDER_FILE": str(secret), "OKIA_EDITER": "1"}
    try:
        lancer(C.args, C.coffre, C.jeton, "masquage")
    finally:
        ENV_PHASE.pop("masquage", None)
    c = C.client()
    etat = C.attendre(lambda: (lambda e: e if e.get("open") else None)(c.ok("mdviewer_editor_state")), delai=30)
    verifier(etat and etat.get("excluded") is True, f"le document exclu ouvert dans l'éditeur n'est pas dit exclu : {etat}")
    verifier("Secret" not in json.dumps(etat, ensure_ascii=False) and "zygomorphe" not in json.dumps(etat, ensure_ascii=False),
             f"l'état de l'éditeur nomme le document exclu : {etat}")
    c.refus("mdviewer_editor_read", {})
    c.refus("mdviewer_editor_replace", {"target": "text", "old_text": "Le mot zygomorphe.", "new_text": "Réécrit."})
    c.refus("mdviewer_editor_delete", {"target": "text", "old_text": "Le mot zygomorphe."})
    verifier(secret.read_text(encoding="utf-8") == avant, "un outil de l'éditeur a écrit dans le document exclu")
    C.notes.append("document exclu ouvert par l'utilisateur : refusé, non nommé")


@essai("carte-coffre-exclu", "Carte d'un document d'un dossier exclu : refusée, rien de lui ne sort",
       phase="masquage", plan=["Masquage"])
def carte_coffre_exclu(C):
    c = C.client()
    (C.coffre / "Privé").mkdir(exist_ok=True)
    (C.coffre / "Privé" / "Secret carte.md").write_text("# Le titre secret\n\nUne ligne secrète.\n", encoding="utf-8")
    p = c.ok("mdviewer_create_document", {"title": "Essai carte exclue", "content": "# Carte exclue\n\nTexte.\n"})["path"]
    avant = C.fichier(p)
    for url in ("mdviewer://coffre/" + urllib.parse.quote("Privé/Secret carte.md"), "Privé/Secret carte.md"):
        e = c.refus("mdviewer_insert_link", {"path": p, "url": url})
        verifier("secret" not in e.lower(), f"le refus laisse passer le document exclu : {e[:200]}")
    e = c.refus("mdviewer_read_link", {"url": "mdviewer://coffre/" + urllib.parse.quote("Privé/Secret carte.md")})
    verifier("secret" not in e.lower(), f"la lecture laisse passer le document exclu : {e[:200]}")
    verifier(C.fichier(p) == avant, "une carte vers un document exclu a écrit quelque chose")


def _proposition(C, accepter):
    c = C.client("essais-proposition")
    p = c.ok("mdviewer_create_document", {"title": f"Essai proposition {'acceptée' if accepter else 'refusée'}",
                                           "content": "# Proposition\n\nTexte.\n"})["path"]
    c.ok("mdviewer_open_document", {"path": p})
    verifier(c.ok("mdviewer_editor_state").get("shows_changes_before_applying") is True, "le réglage n'est pas annoncé")
    e, t = c.appel("mdviewer_insert_markdown", {"path": p, "markdown": "Phrase proposée.", "position": "end"})
    decision = c.ok("mdviewer_editor_state").get("last_decision")
    if accepter:
        verifier(not e and json.loads(t).get("user_decision") == "accepted", f"acceptée : {t[:200]}")
        verifier("Phrase proposée." in C.corps(p), "acceptée mais pas écrite")
    else:
        verifier(e and "refusé" in t, f"refusée : {t[:200]}")
        verifier("Phrase proposée." not in C.corps(p), "refusée mais écrite")
    verifier(decision == ("accepted" if accepter else "refused"), f"last_decision : {decision}")


@essai("proposer-accepter", "Montrer, puis appliquer : acceptée, la modification s'écrit", phase="proposer-accepter",
       plan=["Montrer, puis appliquer"])
def proposer_accepter(C):
    _proposition(C, True)


@essai("proposer-refuser", "Montrer, puis appliquer : refusée, rien ne s'écrit et l'assistant le sait",
       phase="proposer-refuser", plan=["Montrer, puis appliquer"])
def proposer_refuser(C):
    _proposition(C, False)


@essai("proposer-tard", "Montrer, puis appliquer : sans réponse en 50 s, l'assistant apprend « pas encore écrit » ; acceptée ensuite, elle s'écrit",
       phase="proposer-tard", plan=["Montrer, puis appliquer"])
def proposer_tard(C):
    c = C.client("essais-proposition")
    p = c.ok("mdviewer_create_document", {"title": "Essai proposition tardive", "content": "# Tardive\n\nTexte.\n"})["path"]
    c.ok("mdviewer_open_document", {"path": p})
    e, t = c.appel("mdviewer_insert_markdown", {"path": p, "markdown": "Phrase acceptée plus tard.", "position": "end"}, delai=90)
    verifier(e and "Pas encore écrit" in t, f"après 50 s : {t[-400:]}")
    verifier("Phrase acceptée plus tard." not in C.corps(p), "écrite avant la décision")
    verifier(C.attendre(lambda: "Phrase acceptée plus tard." in C.corps(p), delai=20),
             "acceptée après le délai, la proposition ne s'est pas écrite")
    verifier(c.ok("mdviewer_editor_state").get("last_decision") == "accepted", "last_decision n'est pas « accepted »")


# ---------------------------------------------------------------------------------------------
# Phase « interdit » : une installation neuve, où aucun assistant n'écrit.

@essai("sans-autorisation", "Écriture non autorisée (réglages d'une installation neuve) : refus clair qui dit où l'autoriser, rien d'écrit",
       phase="interdit", plan=["Interrupteurs coupés"])
def sans_autorisation(C):
    c = C.client()
    info = c.ok("mdviewer_vault_info")
    verifier(info.get("can_create_documents") is False and info.get("can_edit_documents") is False,
             f"autorisations annoncées : {info.get('can_create_documents')}, {info.get('can_edit_documents')}")
    avant = sorted(str(x.relative_to(C.coffre)) for x in C.coffre.rglob("*.md"))
    m = c.refus("mdviewer_create_document", {"title": "Ne doit pas exister", "content": "# Non\n"})
    verifier("Réglages" in m or "réglage" in m.lower(), f"le refus ne dit pas où l'autoriser : {m[:200]}")
    cible = next((a for a in avant if not a.startswith("Données")), None)
    if cible:
        texte = C.fichier(cible)
        c.refus("mdviewer_update_document", {"path": cible, "old_text": texte.split("\n")[0], "new_text": "# Modifié"})
        verifier(C.fichier(cible) == texte, "un document a changé malgré le refus")
    apres = sorted(str(x.relative_to(C.coffre)) for x in C.coffre.rglob("*.md"))
    verifier(avant == apres, "un document est apparu malgré le refus")


# ---------------------------------------------------------------------------------------------
# Les révisions : le geste de chaque écriture, ce qu'on en garde.

@essai("revisions-gestes", "Révisions : un tableau inséré, un passage retiré (non gardé), un fichier changé hors de md Viewer",
       plan=["Révisions signées"])
def revisions_gestes(C):
    c = C.client("Claude")
    p = c.ok("mdviewer_create_document", {"title": "Essai gestes", "content": "# Gestes\n\nUne phrase à retirer, secrète.\n\nLa suite.\n"})["path"]
    c.ok("mdviewer_insert_markdown", {"path": p, "markdown": "| A | B |\n|---|---|\n| 1 | 2 |", "position": "end"})
    r = C.revisions(p)[-1]
    verifier(r.get("geste") == "ajout" and r.get("qui") == "assistant", f"insertion : {r}")
    c.ok("mdviewer_update_document", {"path": p, "old_text": "Une phrase à retirer, secrète.\n\n", "new_text": ""})
    r = C.revisions(p)[-1]
    verifier(r.get("geste") == "retouche", f"retrait : {r}")
    verifier("secrète" not in json.dumps(C.revisions(p), ensure_ascii=False), "le texte retiré est gardé dans les révisions")
    # Changé hors de md Viewer (Obsidian, TextEdit) : à la prochaine écriture, la révision « externe » d'abord.
    f = C.coffre / p
    t = f.read_text(encoding="utf-8")
    f.write_text(t.replace("La suite.", "La suite, changée dans un autre éditeur."), encoding="utf-8")
    time.sleep(1.5)
    c.ok("mdviewer_insert_markdown", {"path": p, "markdown": "Après le changement externe.", "position": "end"})
    gestes = [x.get("geste") for x in C.revisions(p)]
    verifier(gestes[-2:] == ["externe", "ajout"], f"gestes : {gestes}")


# ---------------------------------------------------------------------------------------------
# Phase « local » : sans l'app.

@essai("unitaires", "Tests de l'éditeur (Swift) et du rendu (render.js) : listes, révisions, diapositives, prompt, formules, coloration, illustration",
       phase="local")
def unitaires(C):
    r = subprocess.run(["scripts/tests.sh", "-q"], capture_output=True, text=True, timeout=900)
    sortie = r.stdout + r.stderr
    swift = re.search(r"Test run with (\d+) tests", sortie)
    rendu = re.search(r"ℹ pass (\d+)", sortie)
    C.notes.append(f"Swift {swift.group(1) if swift else '?'}, rendu {rendu.group(1) if rendu else '?'}")
    verifier(r.returncode == 0, "\n".join(l for l in sortie.splitlines() if "✘" in l or "✖" in l or "error:" in l)[:600]
             or sortie[-600:])


@essai("noms-du-coffre", "Le coffre a le même nom dans toute l'app : Ablage, archivo, archivio", phase="local")
def noms_du_coffre(C):
    cat = json.loads((ICI.parent.parent / "OKiaMarkdownViewer/Localizable.xcstrings").read_text(encoding="utf-8"))["strings"]
    fautes = []
    for langue, nom in (("de", "Ablage"), ("es", "archivo"), ("it", "archivio")):
        for cle, v in cat.items():
            # « coffre » d'une voiture (Kofferraum) : un autre mot.
            if not re.search(r"\bcoffres?\b", cle, re.I) or "voiture" in cle:
                continue
            t = v.get("localizations", {}).get(langue, {}).get("stringUnit", {}).get("value", "")
            if t and nom.lower() not in t.lower():
                fautes.append(f"{langue} : {t[:70]}")
    verifier(not fautes, f"{len(fautes)} texte(s) sans le nom du coffre : " + " ; ".join(fautes[:4]))


AIDE = "https://ok-ia.ch/api/mdviewer-chat"


def _aide(question, langue, libelles=None):
    corps = {"messages": [{"role": "user", "content": question}], "langue": langue,
             "plateforme": "iphone", "version": "1.7"}
    if libelles:
        corps["libelles"] = libelles
    r = subprocess.run(["curl", "-s", "--max-time", "90", "--cacert", "/etc/ssl/cert.pem", "-X", "POST", AIDE,
                        "-H", "Content-Type: application/json", "-H", "X-OKIA-Client: md-viewer-tests",
                        "--data-binary", json.dumps(corps)], capture_output=True, text=True)
    try:
        return json.loads(r.stdout).get("content", "")
    except ValueError:
        raise Echec(f"réponse de l'aide illisible : {r.stdout[:200]}")


@essai("aide-langues", "L'aide de l'app (ok-ia.ch) : répond dans la langue de l'app, avec les noms de son interface, et connaît la 1.7",
       phase="local")
def aide_langues(C):
    # Allemand, avec le nom des réglages tel que l'app l'affiche.
    de = _aide("Wo stelle ich die Größe der Vorschaubilder ein?", "de", {"Réglages": "Einstellungen",
                                                                        "Taille des vignettes": "Größe der Vorschaubilder"})
    verifier(re.search(r"\b(die|der|und|Sie|du)\b", de) and "Größe der Vorschaubilder" in de, f"allemand : {de[:200]}")
    ja = _aide("文書にイラストを追加するには？", "ja")
    verifier(re.search(r"[぀-ヿ]", ja), f"japonais : {ja[:200]}")
    fr = _aide("Comment insérer une illustration générée par l'IA en haut de mon document ?", "fr")
    verifier("Illustrer" in fr and "Analytic" in fr, f"illustration (1.7) : {fr[:200]}")
    C.notes.append("de, ja, fr")


# ---------------------------------------------------------------------------------------------
# Phase « exports » : l'app relancée sur un document du coffre, qui s'exporte seule ; on lit le
# fichier produit (Word : un zip OOXML ; PowerPoint : de même).

def _png(largeur=64, hauteur=48, rgb=(232, 151, 46)):
    import struct
    import zlib
    brut = b"".join(b"\x00" + bytes(rgb) * largeur for _ in range(hauteur))
    def bloc(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + bloc(b"IHDR", struct.pack(">IIBBBBB", largeur, hauteur, 8, 2, 0, 0, 0))
            + bloc(b"IDAT", zlib.compress(brut)) + bloc(b"IEND", b""))


def _conteneur(C):
    return Path(simctl("get_app_container", C.args.simulateur, BUNDLE, "data").stdout.strip())


def _document_export(C, nom, texte):
    d = C.coffre / "Essais exports"
    (d / "images").mkdir(parents=True, exist_ok=True)
    (d / "images" / "photo-essai.png").write_bytes(_png())
    f = d / nom
    f.write_text(texte, encoding="utf-8")
    return f


def _zip_texte(chemin, motif):
    import zipfile
    with zipfile.ZipFile(chemin) as z:
        return {n: z.read(n).decode("utf-8", "replace") for n in z.namelist() if re.search(motif, n)}, z.namelist()


CODE_EXPORT = "```python\ndef carre(x):\n    return x * x\n```\n\n```swift\nlet total = 42\n```\n"


@essai("exports-word", "Export Word : la photo rangée à côté et la formule dans le fichier, les blocs de code sans badge de langage",
       phase="exports")
def exports_word(C):
    f = _document_export(C, "Essai export Word.md",
                         "---\ntitre: Essai export Word\n---\n\n# Essai export Word\n\nUne photo rangée à côté :\n\n"
                         "![Une photo](images/photo-essai.png)\n\nUne formule $x^2 + y^2$ dans la ligne.\n\n" + CODE_EXPORT)
    cible = _conteneur(C) / "Documents" / "export-essai.docx"
    if cible.exists():
        cible.unlink()
    lancer(C.args, C.coffre, C.jeton, "exports", {"OKIA_RENDER_FILE": str(f), "OKIA_EXPORT_WORD": "1"})
    verifier(C.attendre(lambda: cible.exists() and cible.stat().st_size > 0, delai=40), "pas de fichier Word exporté")
    time.sleep(1)
    xml, noms = _zip_texte(cible, r"^word/document\.xml$")
    texte = " ".join(re.findall(r"<w:t[^>]*>([^<]*)</w:t>", xml["word/document.xml"]))
    medias = [n for n in noms if n.startswith("word/media/")]
    C.notes.append(f"{len(medias)} image(s)")
    verifier(len(medias) >= 2, f"images dans le Word : {medias} (attendu : la photo et la formule)")
    verifier("carre" in texte and "total = 42" in texte, "le code manque dans le Word")
    for badge in ("Python", "Swift", "PY", "SW"):
        verifier(not re.search(rf"(?<![\w]){badge}(?![\w])", texte), f"badge « {badge} » dans le Word")


@essai("exports-pptx", "Export PowerPoint : deux colonnes côte à côte, la photo rangée à côté, pas de badge de langage",
       phase="exports")
def exports_pptx(C):
    f = _document_export(C, "Essai export diaporama.md",
                         "# Essai diaporama\n\nPremière diapositive.\n\n---\n\n## Deux colonnes\n\nColonne gauche.\n\n"
                         "<!-- okia:colonne -->\n\nColonne droite.\n\n---\n\n## Une photo\n\n"
                         "![Photo](images/photo-essai.png)\n\n---\n\n## Du code\n\n" + CODE_EXPORT)
    tmp = _conteneur(C) / "tmp"
    debut = time.time()
    lancer(C.args, C.coffre, C.jeton, "exports", {"OKIA_RENDER_FILE": str(f), "OKIA_EDITER": "1",
                                                  "OKIA_DIAPO": "Première diapositive.|presenter", "OKIA_EXPORT_PPTX": "1"})
    def trouve():
        l = [x for x in tmp.glob("*.pptx") if x.stat().st_mtime >= debut - 1 and x.stat().st_size > 0]
        return max(l, key=lambda x: x.stat().st_mtime) if l else None
    pptx = C.attendre(trouve, delai=50)
    verifier(pptx, "pas de fichier PowerPoint exporté")
    time.sleep(1)
    xml, noms = _zip_texte(pptx, r"^ppt/slides/slide\d+\.xml$")
    diapos = [xml[n] for n in sorted(xml, key=lambda n: int(re.search(r"(\d+)", n).group(1)))]
    C.notes.append(f"{len(diapos)} diapositives")
    deux = next((d for d in diapos if "Colonne gauche" in d), "")
    formes = re.findall(r"<p:sp>.*?</p:sp>", deux, re.S)
    g = next((x for x in formes if "Colonne gauche" in x), None)
    d = next((x for x in formes if "Colonne droite" in x), None)
    verifier(g and d and g is not d, "les deux colonnes ne sont pas deux zones de texte")
    xg, xd = (int(re.search(r'<a:off x="(\d+)"', x).group(1)) for x in (g, d))
    verifier(xd > xg, f"la colonne droite n'est pas à droite ({xg} → {xd})")
    photo = next((d for d in diapos if "Une photo" in d), "")
    verifier("<p:pic>" in photo and any(n.startswith("ppt/media/") for n in noms), "la photo manque sur sa diapositive")
    tout = " ".join(" ".join(re.findall(r"<a:t>([^<]*)</a:t>", x)) for x in diapos)
    verifier("carre" in tout, "le code manque dans le PowerPoint")
    for badge in ("Python", "Swift", "PY", "SW"):
        verifier(not re.search(rf"(?<![\w]){badge}(?![\w])", tout), f"badge « {badge} » dans le PowerPoint")


# ---------------------------------------------------------------------------------------------
# Le simulateur

def simctl(*a, env=None, check=True):
    return subprocess.run(["xcrun", "simctl", *a], env=env, capture_output=True, text=True, check=check)


def reglage(sim, cle, *valeur):
    """Un réglage de l'app, écrit dans son domaine ET dans les préférences de son conteneur. Les
    captures (scripts/captures-1.7.py) écrivent dans le conteneur, et ce qu'elles y laissent
    l'emportait sur le domaine : le 12/12/2026, lecture seule, « montrer avant » et « sans
    modification » échouaient tous les quatre après une séance de captures sur le Duo."""
    simctl("spawn", sim, "defaults", "write", BUNDLE, cle, *valeur)
    c = simctl("get_app_container", sim, BUNDLE, "data", check=False).stdout.strip()
    if c:
        simctl("spawn", sim, "defaults", "write", f"{c}/Library/Preferences/{BUNDLE}", cle, *valeur)


def port_ouvert(port):
    with socket.socket() as s:
        s.settimeout(0.5)
        return s.connect_ex(("127.0.0.1", port)) == 0


def lancer(args, coffre, jeton, phase, extra=None):
    simctl("terminate", args.simulateur, BUNDLE, check=False)
    for cle, defaut in REGLAGES.items():
        v = PHASES[phase].get(cle, defaut)
        reglage(args.simulateur, cle, "-bool", "YES" if v else "NO")
    for cle, v in REGLAGES_TEXTE.items():
        reglage(args.simulateur, cle, "-string", v)
    for cle, defaut in REGLAGES_LISTE.items():
        reglage(args.simulateur, cle, "-array", *PHASES[phase].get(cle, defaut))
    env = dict(os.environ)
    env.update({"SIMCTL_CHILD_OKIA_MCP": "1", "SIMCTL_CHILD_OKIA_MCP_PORT": str(args.port),
                "SIMCTL_CHILD_OKIA_MCP_JETON": jeton, "SIMCTL_CHILD_OKIA_ACHAT": "achete",
                "SIMCTL_CHILD_OKIA_COFFRE": str(coffre), "SIMCTL_CHILD_OKIA_APPAREIL_JETON": Contexte.appareil})
    for k, v in {**ENV_PHASE.get(phase, {}), **(extra or {})}.items():
        env["SIMCTL_CHILD_" + k] = v
    time.sleep(1)
    simctl("launch", "--terminate-running-process", args.simulateur, BUNDLE, env=env)
    fin = time.time() + 60
    while time.time() < fin and not port_ouvert(args.port):
        time.sleep(0.5)
    if not port_ouvert(args.port):
        raise RuntimeError(f"le serveur MCP n'écoute pas sur le port {args.port}")
    time.sleep(3)  # le coffre se lit


def preparer_coffre(coffre):
    d = coffre / "Données essais"
    d.mkdir(parents=True)
    lignes = D.ventes()
    (d / "ventes.csv").write_text(D.ventes_csv(lignes), encoding="utf-8")
    (d / "ventes.json").write_text(D.ventes_json(lignes), encoding="utf-8")
    (d / "ventes.xlsx").write_bytes(D.ventes_xlsx(lignes))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--simulateur", default=os.environ.get("TESTS_MCP_SIMULATEUR", DUO))
    ap.add_argument("--app", help="le .app à installer d'abord (sinon celui déjà installé)")
    ap.add_argument("--port", type=int, default=5297)
    ap.add_argument("--client", default=os.environ.get("TESTS_MCP_CLIENT", CLIENT),
                    help="le second simulateur, client du premier (l'Atelier d'un Mac client)")
    ap.add_argument("--plan-plus-tard", action="store_true",
                    help="inscrire au plan les résultats du dernier passage (build/tests-mcp/resultats.json)")
    ap.add_argument("--seulement", help="un nom d'essai ou de phase (plusieurs : séparés par des virgules)")
    ap.add_argument("--rapport", default="build/tests-mcp/rapport.md")
    ap.add_argument("--plan", action="store_true",
                    help="écrire les résultats dans le plan de test du coffre de l'iMac (Tests/MCP/plan.py)")
    args = ap.parse_args()
    if args.plan_plus_tard:
        import plan
        g = json.loads((ICI.parent.parent / "build/tests-mcp/resultats.json").read_text(encoding="utf-8"))
        faits = plan.ecrire([tuple(r) for r in g["resultats"]], g["simulateur"], quand=g["quand"], complet=g["complet"])
        print(f"Plan de test de l'iMac mis à jour ({g['quand']}) : {len(faits)} écritures")
        return
    if args.port == 5287:
        sys.exit("Le port 5287 est celui du md Viewer de Patrick : jamais pour les tests.")

    simctl("boot", args.simulateur, check=False)
    if args.app:
        simctl("install", args.simulateur, args.app)
    coffre = Path(tempfile.mkdtemp(prefix="okia-tests-mcp-"))
    preparer_coffre(coffre)
    jeton = "mdv_essai_" + secrets.token_hex(16)
    C = Contexte(args, coffre, jeton)
    choisis = [e for e in ESSAIS if not args.seulement or set(args.seulement.split(",")) & {e["nom"], e["phase"]}]
    resultats, debut = [], time.time()
    print(f"Coffre d'essai : {coffre}")
    for phase in PHASES:
        lot = [e for e in choisis if e["phase"] == phase]
        if not lot:
            continue
        print(f"\n▸ Phase « {phase} »")
        try:
            if phase not in SANS_APP:
                lancer(args, coffre, jeton, phase)
        except Exception as ex:  # noqa: BLE001
            for e in lot:
                resultats.append((e, False, f"lancement : {ex}", [], 0))
                print(f"  ✗ {e['nom']} — lancement : {ex}")
            continue
        for e in lot:
            C.notes = []
            t0 = time.time()
            try:
                e["f"](C)
                ok, detail = True, ""
            except Saute as ex:
                ok, detail = None, str(ex)
            except (Echec, EchecOutil) as ex:
                ok, detail = False, str(ex)
            except Exception as ex:  # noqa: BLE001
                ok, detail = False, f"{type(ex).__name__} : {ex}\n{traceback.format_exc(limit=3)}"
            duree = time.time() - t0
            resultats.append((e, ok, detail, list(C.notes), duree))
            extra = f" ({'; '.join(C.notes)})" if C.notes else ""
            print(f"  {'–' if ok is None else '✓' if ok else '✗'} {e['nom']} — {e['titre']}{extra} [{duree:.0f} s]")
            if ok is None:
                print(f"      sauté : {detail}")
            elif not ok:
                print("      " + detail.replace("\n", "\n      "))
    simctl("terminate", args.simulateur, BUNDLE, check=False)

    echecs = [r for r in resultats if r[1] is False]
    sautes = [r for r in resultats if r[1] is None]
    joues = len(resultats) - len(sautes)
    rapport = Path(args.rapport)
    rapport.parent.mkdir(parents=True, exist_ok=True)
    lignes = [f"# Tests MCP de bout en bout — {time.strftime('%Y-%m-%d %H:%M')}", "",
              f"{joues - len(echecs)} sur {joues} réussis, en {time.time() - debut:.0f} s"
              + (f" ; {len(sautes)} sauté(s)." if sautes else "."), "",
              "| Essai | Phase | Résultat | Couvre | Remarques |", "|---|---|---|---|---|"]
    for e, ok, detail, notes, _ in resultats:
        res = "– sauté : " + detail if ok is None else "✓" if ok else "✗ " + detail.splitlines()[0][:160]
        lignes.append(f"| {e['titre']} | {e['phase']} | {res.replace('|', '/')} "
                      f"| {', '.join(e['plan'])} | {'; '.join(notes)} |")
    rapport.write_text("\n".join(lignes) + "\n", encoding="utf-8")
    print(f"\n{joues - len(echecs)}/{joues} réussis" + (f", {len(sautes)} sauté(s)" if sautes else "")
          + f" — rapport : {rapport}")
    # Les résultats gardés : `--plan-plus-tard` les inscrit au plan si l'iMac ne répondait pas.
    (rapport.parent / "resultats.json").write_text(json.dumps(
        {"quand": time.strftime("%d/%m/%Y %H:%M"), "simulateur": args.simulateur, "complet": not args.seulement,
         "resultats": [[e, ok, detail, notes, d] for e, ok, detail, notes, d in resultats]},
        ensure_ascii=False, default=str), encoding="utf-8")
    if args.plan and resultats:
        import plan
        try:
            faits = plan.ecrire(resultats, args.simulateur, complet=not args.seulement)
            print(f"Plan de test de l'iMac mis à jour : {len(faits)} écritures")
        except Exception as ex:  # noqa: BLE001
            print(f"⚠️ Le plan de test de l'iMac n'a pas pu être mis à jour : {ex}")
    # Le coffre d'essai reste dans le dossier temporaire du système (macOS le vide de lui-même) :
    # rien n'est effacé ici.
    print(f"Coffre d'essai : {coffre}")
    sys.exit(1 if echecs else 0)


if __name__ == "__main__":
    main()
