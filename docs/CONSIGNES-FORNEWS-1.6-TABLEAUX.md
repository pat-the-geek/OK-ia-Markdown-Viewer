# Consignes pour fornews : des tableaux de chiffres que md Viewer 1.6 change en graphique

Rédigé le 02/12/2026, à la demande de Patrick : « donne des instructions pour que fornews génère
des rapports avec des tableaux de chiffres ».

Avec l'option Analytic, md Viewer 1.6 (build 236 et suivants) pose une pastille sur chaque tableau
qui porte des nombres. Elle change le tableau en graphique : barres, barres couchées, empilées,
courbes, aires, anneau ou radar. Le graphique passe dans les exports Word et PowerPoint. Sans
l'option, ou dans une autre app, le tableau reste un tableau : rien ne se perd.

Ce document dit **quelle forme de tableau** donne un bon graphique du premier coup. Il s'adresse
à qui travaille sur `fornews.ai` (§ 1 à 5) et aux routines Cowork qui écrivent leurs rapports avec
Claude (§ 6, bloc à coller). md Viewer ne modifie pas fornews.

Suite de `docs/CONSIGNES-FORNEWS-1.5.1.md` : la protection des dollars (`\$`) et la règle « aucun
chiffre inventé » valent toujours.

## 1. Où, dans fornews

Les tableaux sont assemblés par le code, à partir de comptes que fornews possède déjà. Le modèle
de l'appareil n'écrit pas de tableau de chiffres : il en inventerait.

| Compositeur | Tableau à produire | Graphique obtenu |
|---|---|---|
| `CompositeurRapportAnalyste` | articles par source | barres (couchées si les noms sont longs) |
| `RythmeCouverture` | articles par jour, sur la période | aires (une série dans le temps) |
| `RythmeCouverture`, deux sujets | articles par jour, une colonne par sujet | courbes |
| `DossierEntite` | entités co-citées et nombre d'articles communs | barres couchées |
| `RapportHistoire` | part de chaque source dans la couverture, en % | anneau |
| Revue de la semaine | mentions par entité, semaine passée et cette semaine | barres groupées |

Un tableau par mesure. Un tableau dont les colonnes mêlent des unités (« Chiffres clés » : un
montant, un pourcentage, un nombre de personnes) reste lisible en tableau, mais son graphique ne
dit rien : garder ces chiffres en liste, ou en bandeau SVG comme le propose la 1.5.1.

## 2. La forme du tableau

```markdown
| Jour | Articles |
|---|---|
| 2026-11-24 | 12 |
| 2026-11-25 | 18 |
| 2026-11-26 | 41 |
| 2026-11-27 | 27 |
```

- **Première colonne : les noms** (catégories, dates). Les autres : **une mesure par colonne**,
  chacune avec son nom dans l'en-tête. Ce nom devient la légende du graphique.
- **Une ligne d'en-tête**, toujours. Sans elle, les séries s'appellent « #2 », « #3 ».
- **Une seule unité par colonne**, de préférence dans l'en-tête : « Articles », « Part (%) »,
  « Montant (CHF) ». Dans la cellule, le moteur accepte un préfixe court (`CHF 1'200`, `\$3.5`)
  ou un suffixe court (`12 %`, `3,2 Mds`). Au-delà de 4 caractères devant ou 8 derrière
  (`12 articles de presse`), la cellule n'est plus un nombre.
- **Un seul nombre par cellule.** `2024-2025`, `3 sur 5`, `12 (+4)` ne sont pas des mesures : la
  cellule est ignorée. Mettre la variation dans sa propre colonne.
- **Les nombres** : chiffres seuls, ou avec le séparateur de milliers de la langue du rapport
  (`1'250`, `1 250`, `1.250`, `1,250`). Virgule ou point décimal sont reconnus colonne par
  colonne. Un négatif : `-320` ou `(320)`. Pas d'approximation écrite (`env. 40`) : `~40` passe.
- **Une case sans valeur** : vide ou `—`. Elle ne compte pas et ne fait pas tomber la colonne.
- **Pas d'appel de note dans une cellule de nombre** : `12[^1]` s'affiche « 12¹ », mais le
  graphique lit **121** (vérifié au moteur le 02/12/2026). La source va dans une colonne à part
  ou sous le tableau. Le gras passe.

## 3. Ce que le moteur décide seul, et comment l'aider

- **Les dates font des courbes.** Une première colonne de dates donne des aires (une série) ou des
  courbes (plusieurs), dès trois lignes. Formes reconnues : `2026`, `2025-26`, `2026-11`,
  `2026-11-28`, `28.11.2026`, `28/11/2026`, `T1 2026`, `Q1 2026`, `S1`, `H2`, un mois en toutes
  lettres (`janvier`, `Jan 2026`), et `11月`, `2026年`. **Pas** `28/11` ni `lun. 24` : sans année,
  ce sont des barres. fornews écrit donc la date **ISO** (`2026-11-28`) ou `28.11.2026`.
- **L'anneau** vient seul quand une colonne unique de parts **en %** fait 100 (à 3 près), ou quand
  son en-tête dit la part (« Part », « Share », « Répartition », « Anteil »…), sur 2 à 8 lignes.
  Plus de huit parts : regrouper les plus petites dans une ligne « Autres ».
- **Les barres couchées** viennent avec plus de 14 lignes ou des noms longs (plus de 14
  caractères en moyenne). Au-delà de 25 lignes, couper : les 15 premières et une ligne « Autres ».
- **La ligne de total** (`Total`, `Gesamt`, `Somme`, `合計`, `Итого`… en 15 langues) est écartée
  du graphique et signalée dessous. Elle peut donc rester dans le tableau. Son libellé doit
  **commencer** la cellule : `Total`, pas `Nombre total`.
- **Une colonne de rang** (`#`, `Rang`, `Rank`, `Platz`, ou 1, 2, 3…) est masquée d'abord. Inutile
  de la retirer, mais mieux vaut ne pas en mettre : l'ordre des lignes suffit.
- **Une colonne d'une autre unité**, ou 40 fois plus grande ou plus petite que la première
  (une population et son taux de croissance), est masquée d'abord. Le lecteur peut la rajouter.
  Mettre la mesure principale **en deuxième colonne**, juste après les noms.
- **L'ordre des lignes est celui du graphique.** Trier dans le code : par date pour le temps, du
  plus grand au plus petit pour un classement.

## 4. Ce qui ne devient pas un graphique

Pas de pastille, sans rien à faire : un tableau sans colonne de nombres (noms, rôles, lieux), un
tableau d'une seule ligne de données, et une colonne dont moins de 60 % des cases sont des
nombres. C'est voulu : un tableau de sources avec leurs liens, ou une chronologie
`Période | Événement`, reste un tableau.

## 5. Le rapport reste lisible partout

- Le tableau Markdown standard (GFM) se lit dans Obsidian, sur GitHub, dans un navigateur et dans
  fornews lui-même. Pas de HTML (`<table>`) : md Viewer lirait aussi un tableau HTML, mais le
  briefing et les exports de fornews s'en tirent moins bien.
- Le moteur copié dans fornews (`MoteurMdViewer/render.js`, copie du 04/10/2026) n'a pas
  `graphiques.js` : dans fornews, le tableau reste un tableau. C'est sans perte. La reprise du
  moteur est reportée à fornews 2.0 (décision de Patrick du 29/10/2026).
- Un tableau de chiffres ne remplace pas un `xychart-beta` déjà posé : garder l'un **ou** l'autre
  pour une même mesure. Le tableau a l'avantage de rester lisible sans moteur de rendu, et de
  laisser le lecteur choisir la forme.
- Le choix du lecteur (forme, options) est gardé sur son appareil, d'après le contenu du tableau.
  Un rapport régénéré avec les mêmes chiffres retrouve le même graphique.

## 6. Le bloc à coller dans les routines Cowork

À la fin du prompt des routines qui écrivent tout le rapport avec Claude (« Rapport de veille
fornews — IA quotidien », « Veille hebdomadaire espace et environnement »). **C'est Patrick qui
modifie leur prompt, dans Cowork** (voir `docs/CONSIGNES-RAPPORTS-1.5.1.md`).

````text
## Tableaux de chiffres (md Viewer 1.6)

md Viewer change un tableau de chiffres en graphique. Quand le rapport compare ou suit des
chiffres tirés des sources, présente-les en tableau Markdown :

- Première colonne : les noms ou les dates. Puis une colonne par mesure, avec un en-tête.
- Une seule unité par colonne, dans l'en-tête : « Montant (Mds USD) », « Part (%) ».
- Un seul nombre par cellule, sans texte autour : 1 250, 12,5 %, -320. Une variation va dans
  sa propre colonne.
- Dates en 2026-11-28, 28.11.2026, 2026-11, T1 2026 ou 2026 : jamais sans l'année.
- Des parts en % qui font 100 : au plus huit lignes, les plus petites dans « Autres ».
- Une ligne « Total » peut fermer le tableau ; pas de colonne de rang.
- Lignes triées : par date pour une évolution, du plus grand au plus petit pour un classement.
- Une mesure par tableau ; des chiffres d'unités différentes restent en liste.
- Chaque chiffre vient d'une source citée. Pas de source : pas de chiffre, pas de tableau.
````

## 7. Vérifier

Les exemples du § 1 ont été passés au moteur de md Viewer le 02/12/2026 : articles par jour en
dates ISO → aires ; deux sujets en `28.11.2026` → courbes ; même tableau en `28/11` → barres ;
articles par source avec « Total » → barres, total écarté ; parts en % → anneau ; noms
d'organisations longs → barres couchées ; deux semaines → barres groupées ; une colonne
« Variation » en % à côté de montants → masquée d'abord ; « Chiffres clés » aux unités mêlées →
pas de pastille.

Ouvrir le rapport dans md Viewer 1.6 avec l'option Analytic : chaque tableau de chiffres porte la
pastille orange à gauche de ⤢. Le graphique qui s'ouvre au premier toucher est celui que le
moteur a choisi. S'il n'est pas le bon (barres au lieu de courbes, colonne masquée), relire le § 3.
Le document d'essai `docs/essai-graphiques-1.6.md` montre chaque cas.
