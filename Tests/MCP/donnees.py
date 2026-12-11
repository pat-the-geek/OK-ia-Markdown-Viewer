"""Les données d'entrée des tests de bout en bout : des documents et des fichiers de données dont on
connaît d'avance ce que md Viewer doit y retrouver (entités, lieux, dates, totaux).

Tout est fabriqué ici, avec une graine fixe : deux passages donnent les mêmes fichiers.
"""
import io
import json
import random
import zipfile
from collections import defaultdict

# ---------------------------------------------------------------------------------------------
# Un document dont l'analyse doit retrouver les personnes, les organisations, les lieux et les dates.

VOYAGE_TITRE = "Voyage d'essai en Suisse romande et alémanique"
VOYAGE = f"""# {VOYAGE_TITRE}

Le 14 mars 2025, Marie Curie et Albert Einstein ont visité Genève, puis Lausanne et Zurich.
Henri Dunant les attendait au siège du Comité international de la Croix-Rouge.

## Les rencontres

Le 2 avril 2025, l'Organisation mondiale de la santé les a reçus à Berne, avec le CERN.
Guillaume-Henri Dufour les a rejoints à Bâle le 1er août 2025, puis à Lugano le 12 septembre 2025.

Mot témoin pour la recherche : zéphyrolithe.

## Budget

| Ville | Montant (CHF) |
|---|---|
| Genève | 1200 |
| Zurich | 800 |
| Lugano | 450 |
"""

VOYAGE_ATTENDU = {
    "personnes": ["Marie Curie", "Albert Einstein", "Henri Dunant", "Guillaume-Henri Dufour"],
    "organisations": ["Croix-Rouge", "Organisation mondiale de la santé", "CERN"],
    # Nom, latitude, longitude (à 0,3° près).
    "lieux": [("Genève", 46.20, 6.14), ("Lausanne", 46.52, 6.63), ("Zurich", 47.37, 8.54),
              ("Berne", 46.95, 7.45), ("Bâle", 47.56, 7.59), ("Lugano", 46.00, 8.95)],
    # La fiche Wikidata attendue de chaque ville (la ville, pas le lac ni le canton homonymes).
    "qid_lieux": {"Genève": "Q71", "Lausanne": "Q807", "Zurich": "Q72", "Berne": "Q70", "Bâle": "Q78", "Lugano": "Q7024"},
    # Et celle des personnes et organisations dont un homonyme guette (un arrêt de bus, un bâtiment).
    "qid_autres": {"Henri Dunant": "Q12091", "Comité international de la Croix-Rouge": "Q5987345"},
    "dates": ["2025-03-14", "2025-04-02", "2025-08-01", "2025-09-12"],
    "sections": [VOYAGE_TITRE, "Les rencontres", "Budget"],
    "mot_temoin": "zéphyrolithe",
    # Au moins tant de personnes, d'organisations et de lieux retrouvés : l'analyse est statistique.
    "seuils": {"personnes": 3, "organisations": 2, "lieux": 5},
}

# ---------------------------------------------------------------------------------------------
# Un diaporama de cinq diapositives, dont une a des notes de l'orateur.

DIAPORAMA_TITRE = "Diaporama d'essai"
DIAPORAMA = """# Un

Première diapositive.

---

# Deux

Deuxième.

<!--
Note de la deux.
-->

---

# Trois

Troisième.

---

# Quatre

Quatrième.

---

# Cinq

Cinquième.
"""

# ---------------------------------------------------------------------------------------------
# Des ventes : un CSV à la suisse, le même en JSON et en Excel ; les totaux attendus calculés ici,
# depuis les nombres d'origine (pas en relisant le fichier).

REGIONS = ["Genève", "Vaud", "Berne", "Zurich", "Tessin"]


def _suisse(v, style):
    """Le montant écrit comme dans un vrai fichier : « 1'234.50 », « 1 234,50 », « 1234.5 »."""
    entier, dec = f"{v:.2f}".split(".")
    groupes = []
    while len(entier) > 3:
        groupes.insert(0, entier[-3:]); entier = entier[:-3]
    groupes.insert(0, entier)
    if style == 0:
        return "'".join(groupes) + "." + dec
    if style == 1:
        return " ".join(groupes) + "," + dec
    return "".join(groupes) + "." + dec


def ventes(graine=1291):
    """Les lignes (date ISO, date écrite, région, montant, montant écrit), plus deux lignes illisibles."""
    r = random.Random(graine)
    lignes = []
    for _ in range(180):
        mois, jour = r.randint(1, 12), r.randint(1, 28)
        montant = round(r.uniform(20, 4000), 2)
        iso = f"2025-{mois:02d}-{jour:02d}"
        ecrite = iso if r.random() < 0.5 else f"{jour:02d}.{mois:02d}.2025"
        lignes.append((iso, ecrite, r.choice(REGIONS), montant, _suisse(montant, r.randint(0, 2))))
    return lignes


def ventes_csv(lignes):
    t = "Date;Région;Montant\n" + "".join(f"{e};{reg};{m}\n" for _, e, reg, _, m in lignes)
    return t + "05.04.2025;Berne;illisible\npas une date;Vaud;100\n"


def ventes_json(lignes):
    return json.dumps([{"date": iso, "region": reg, "montant": v} for iso, _, reg, v, _ in lignes],
                      ensure_ascii=False, indent=1)


def ventes_xlsx(lignes):
    """Un classeur minimal (deux feuilles : « Notes » vide, puis « Ventes »), textes partagés."""
    partages, index = [], {}

    def s(t):
        if t not in index:
            index[t] = len(partages); partages.append(t)
        return index[t]

    def cellule(ref, v):
        if isinstance(v, (int, float)):
            return f'<c r="{ref}"><v>{v}</v></c>'
        return f'<c r="{ref}" t="s"><v>{s(v)}</v></c>'

    rangees = [["Date", "Région", "Montant"]] + [[iso, reg, v] for iso, _, reg, v, _ in lignes]
    xml_lignes = "".join(
        f'<row r="{i + 1}">' + "".join(cellule(f"{'ABC'[j]}{i + 1}", v) for j, v in enumerate(rg)) + "</row>"
        for i, rg in enumerate(rangees))
    ns = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
    nsr = 'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"'
    f = io.BytesIO()
    with zipfile.ZipFile(f, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("[Content_Types].xml", '<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="xml" ContentType="application/xml"/><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/></Types>')
        z.writestr("_rels/.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>')
        z.writestr("xl/workbook.xml", f'<?xml version="1.0" encoding="UTF-8"?><workbook {ns} {nsr}><sheets><sheet name="Notes" sheetId="1" r:id="rId1"/><sheet name="Ventes" sheetId="2" r:id="rId2"/></sheets></workbook>')
        z.writestr("xl/_rels/workbook.xml.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/></Relationships>')
        z.writestr("xl/worksheets/sheet1.xml", f'<?xml version="1.0" encoding="UTF-8"?><worksheet {ns}><sheetData/></worksheet>')
        z.writestr("xl/worksheets/sheet2.xml", f'<?xml version="1.0" encoding="UTF-8"?><worksheet {ns}><sheetData>{xml_lignes}</sheetData></worksheet>')
        echap = lambda t: t.replace("&", "&amp;").replace("<", "&lt;")
        z.writestr("xl/sharedStrings.xml", f'<?xml version="1.0" encoding="UTF-8"?><sst {ns} count="{len(partages)}" uniqueCount="{len(partages)}">' + "".join(f"<si><t>{echap(t)}</t></si>" for t in partages) + "</sst>")
    return f.getvalue()


def totaux(lignes, cle, calcul="sum", filtre=None):
    """Les valeurs attendues : {catégorie: valeur}, à deux décimales."""
    g = defaultdict(list)
    for iso, _, reg, v, _ in lignes:
        if filtre and not filtre(iso, reg):
            continue
        g[cle(iso, reg)].append(v)
    f = {"sum": sum, "count": len, "average": lambda x: sum(x) / len(x), "min": min, "max": max}[calcul]
    return {k: round(f(v), 2) for k, v in g.items()}


# ---------------------------------------------------------------------------------------------
# Des images : un SVG sain, des SVG piégés, un PNG d'un pixel.

SVG_SAIN = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 60"><rect width="100" height="60" '
            'fill="#E8972E"/><circle cx="50" cy="30" r="20" fill="#fff"/></svg>')
SVG_PIEGES = {
    "script": '<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>',
    "onload": '<svg xmlns="http://www.w3.org/2000/svg" onload="alert(1)"></svg>',
    "foreignObject": '<svg xmlns="http://www.w3.org/2000/svg"><foreignObject><p>x</p></foreignObject></svg>',
    "lien externe": '<svg xmlns="http://www.w3.org/2000/svg"><image href="https://exemple.ch/a.png"/></svg>',
    "entité": '<!DOCTYPE svg [<!ENTITY x "y">]><svg xmlns="http://www.w3.org/2000/svg"></svg>',
}
# Ce qu'écrivent les assistants (Codex, 11/12/2026) et qui ne s'affichait pas dans <img> : réparé.
SVG_A_REPARER = '<svg viewBox="0 0 100 60"><text x="5" y="30">IA & travail&nbsp;: < 5 %</text></svg>'
# Pas du XML : refusé, il ne s'afficherait pas.
SVG_MAL_FORME = '<svg xmlns="http://www.w3.org/2000/svg"><g><rect width="10" height="10"></svg>'


def png_un_pixel():
    import struct, zlib
    def bloc(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + bloc(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
            + bloc(b"IDAT", zlib.compress(b"\x00\xff\x00\x00")) + bloc(b"IEND", b""))
