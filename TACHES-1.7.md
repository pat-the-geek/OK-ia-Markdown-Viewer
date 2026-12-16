# md Viewer après la 1.6 : écrire, veiller, de nouvelles sources, présenter partout

Le 13 novembre 2026, Patrick a demandé une analyse de la feuille de route publiée
(https://ok-ia.ch/mdviewer/roadmap.html) et quinze évolutions, puis : « planifie les toutes. est-ce
qu'on peut prévoir effectivement un éditeur markdown ? pour des documents et pour les
présentations ». Rien n'est commencé. Rien n'est annoncé sur le site. La répartition entre les
versions est une proposition, à valider.

Contraintes publiques, à tenir pour chacune : pas de compte, pas de serveur, pas d'IA distante (pas
même Private Cloud Compute), pas de pistage. La lecture reste gratuite.
**Exception décidée par Patrick le 8/12/2026** (« Ajoute l'option pcc ») : Private Cloud Compute
**en option** pour l'insertion seulement, désactivé par défaut, par document. Le site et la
politique de confidentialité sont à réécrire avant de la livrer.

## Répartition proposée

| Version | Thème | Contenu |
|---|---|---|
| 1.6 | Le coffre ouvert à vos assistants | revue le 13/11/2026 : un coffre qui s'explique (`AGENTS.md`), un serveur MCP sur Mac, « Envoyer à un assistant », puis l'interrogation sur l'appareil (TACHES-1.6.md) |
| 1.7 | Écrire | l'éditeur de documents (1), l'éditeur de présentations (1 bis, avec six idées reprises d'iA Presenter), écrire avec l'IA de l'appareil (1 ter), des diagrammes sur demande (1 quater), parler à l'IA (1 quinquies), piloter l'éditeur par MCP depuis Claude ou Codex (1 sexies), les modèles (2), deux widgets (dernier document ajouté, documents récents) et une commande du Centre de contrôle reportés de la 1.6 (2 bis), l'essai d'`AGENTS.md` dans les assistants (2 ter) ; ~~comparer deux versions (3)~~ avancé à la 1.6 |
| 1.8 | Le coffre qui veille | étiquettes (4) ; ~~liens entre documents (5), surveiller un nom (6), frise (7), réseau des entités (8)~~ avancés à la 1.6 |

**29/11/2026** : les points 3, 5, 6, 7 et 8 passent à la 1.6 (Patrick : « Ajoute tous dans 1.6 »,
TACHES-1.6.md, « Dix fonctions de plus ») ; leur conception ci-dessous reste la référence.
| 1.9 | De nouvelles sources | l'audio (9), l'EPUB et les e-mails (10) |
| 2.0 | Présenter partout | la montre (11), SharePlay (12), le diaporama traduit (13), vidéo et page web autonome (14) |
| au fil des versions | Pour tous | VoiceOver (15), les formules mathématiques (16), avec le graphique d'un tableau, la voix et les widgets déjà annoncés |

L'éditeur passe en tête : c'est le manque le plus visible (on ne peut écrire que les notes de
l'orateur), et plusieurs évolutions en dépendent (modèles, étiquettes, liens, diapositives).

---

## 1.7 — Écrire

### 1. L'éditeur de documents

**Faisable : oui.** Deux choses, vérifiées dans le code le 13/11/2026, le rendent sûr :

- **Les annotations survivent aux retouches.** Elles s'ancrent par citation (`annotations.js`,
  `ancrerTexte` : le texte exact, avec ce qui le précède et le suit), comme les sélecteurs de
  citation du W3C, pas par position : une retouche ailleurs ne les déplace pas, et une annotation
  dont le texte a disparu se dit introuvable. Ce qui change, c'est leur **clé** : le nom du fichier
  et l'empreinte de son contenu (`IdentiteDocument.cle`, SHA-256 sans les commentaires). À chaque
  enregistrement, l'éditeur doit donc les faire passer sous la nouvelle clé, comme le fait déjà
  « Relier à un document… » (`AnnotationsStore.relier`).
- **L'app réécrit déjà les fichiers sans risque** : notes de l'orateur (`NotesOrateur.enregistrer`)
  et annotations dans le document (`AnnotationsIntegrees`) passent par une écriture coordonnée, hors
  du fil principal, seulement dans un fichier Markdown hors de l'app, lisible en UTF-8, et qui n'a
  pas changé depuis l'ouverture.

**Le choix de fond : le Markdown visible, avec l'aperçu à côté — pas un traitement de texte.**

- Un éditeur « tel quel » (WYSIWYG, `contenteditable`) ferait l'aller-retour Markdown → HTML →
  Markdown à chaque frappe : il perdrait des tableaux, des blocs Mermaid, des cartes, des
  commentaires, des images `data:`. Le fichier ne serait plus celui que Patrick a écrit.
- Donc : le texte Markdown, coloré (titres, gras, listes, liens, code, commentaires en gris), dans
  une vue TextKit 2 ; à côté, l'aperçu rendu par `render.js`, rafraîchi pendant la frappe.
  - Côte à côte sur le Duo déplié, l'iPad et le Mac ;
  - sur l'iPhone et le Duo plié, une bascule « Texte / Aperçu ».
- L'aperçu suit le curseur : toucher un paragraphe de l'aperçu place le curseur dans le texte, et
  inversement.

**Ce qu'il faut savoir faire :**

- **La barre d'outils :**
  - titre, gras, italique, liste, liste numérotée, citation, lien, tableau, bloc de code,
    séparateur `---` ;
  - insérer une image : depuis Photos ou Fichiers, copiée à côté du document en chemin relatif ;
    `data:` seulement si le document l'est déjà (import) ;
  - insérer un diagramme Mermaid ou une carte depuis un modèle.
- **Ce qu'il faut protéger :**
  - **Les longues images `data:` des documents importés** (lignes de centaines de milliers de
    caractères) sont repliées en une puce « image » : jamais affichées en clair, jamais coupées par
    une frappe.
  - **Le bloc des annotations en fin de fichier** (`md-viewer-annotations`) et l'en-tête YAML ne
    s'éditent pas en clair : l'en-tête passe par une feuille « Propriétés » (titre, date,
    étiquettes du point 4).
  - **Les notes de l'orateur** (commentaires) restent visibles, en gris, modifiables.
- **Enregistrer :**
  - enregistrement automatique quelques secondes après la dernière frappe ;
  - annuler et rétablir, y compris au clavier sur Mac ;
  - si le fichier a changé ailleurs entre-temps (iCloud, Obsidian sur le Mac, autre appareil) :
    jamais d'écrasement silencieux. La version de l'autre est gardée à côté (`NSFileVersion`), avec
    un choix « Garder la mienne / Prendre l'autre / Comparer » (le point 3 sert ici).
- **Où l'éditeur est possible :**
  - les fichiers `.md`, `.markdown` et `.txt` du coffre, d'iCloud Drive et des dossiers choisis ;
  - **pas** les pièces jointes en lecture seule, les rapports distants ni les documents convertis à
    la volée : là, « Enregistrer une copie dans le coffre » d'abord.
- **Créer :**
  - « Nouveau document » dans le coffre (au mois en cours, comme les imports) ;
  - « Dupliquer pour modifier » sur une carte de l'accueil.

**Pour tous** (décidé par Patrick le 13/11/2026 : « Pour tous ») : écrire un document ne demande pas
l'option. Un lecteur Markdown qui ne permet pas de corriger une coquille déçoit. Restent proposés
dans l'option Analytic, sauf avis contraire : l'éditeur de présentations, l'écriture avec l'IA, les
modèles et la comparaison.

**Confirmé par Patrick le 8/12/2026** (« Écriture par ia et modèle dans option ») — fait le même
soir : demandent l'option « Écrire avec Apple Intelligence » et le micro de la barre, Siri
« Insère dans md Viewer » (`ActionInsertion`), « Décrire l'image », les cinq modèles livrés, « Mes
modèles » et « Enregistrer comme modèle » ; le document vide reste à tous, comme la carte depuis
une liste de villes, les diagrammes, les images et l'historique. Sans l'option : dans l'éditeur,
l'alerte de l'option ; dans « Nouveau document », sa vitrine, et le document se crée dès l'achat.
La vitrine (`OptionAnalyticView`) a deux lignes de plus, en 15 langues. Essayé au simulateur
(OKIA_ACHAT=vitrine) : modèle → vitrine, document vide → éditeur, bouton Apple Intelligence →
alerte. Pas essayé : Siri, « Décrire l'image », le Mac.

**Le widget du point de la semaine, pour tous** (Patrick, 8/12/2026 : « Corrige le code ») : la 1.6
l'annonçait « pour tous », mais `WidgetCoffre.publier()` ne publiait rien sans l'option, et le
widget restait sur « Ouvrez l'analyse du coffre ». Maintenant, sans l'option : le nombre de
documents arrivés et leurs titres, tirés de la liste du coffre ; les noms qui ressortent et les
noms suivis (de l'analyse) restent à l'option. Le widget vide dit « Ouvrez md Viewer pour voir ce
qui est entré dans le coffre » (15 langues). Essayé au simulateur (OKIA_ACHAT=vitrine) : le fichier
du groupe passe à 17 documents, titres à jour, sans noms. Pas vu le widget lui-même à l'écran.

**« Sans titre » alors que le document a un titre** (Patrick, 8/12/2026 : « Je vois toujours sans
titre alors qu'il y en a un ») — trois causes, corrigées :
- **Les appareils reliés à un Mac** ne renommaient pas : à la fermeture de l'éditeur, le
  renommage selon le titre n'était fait que pour un fichier local. Le client le demande maintenant
  au Mac (outil d'appareil `mdviewer_app_rename_by_title`, écriture), puis déplace sa copie en
  cache et son récent. Il faut le build sur le Mac ET sur l'appareil. Pas essayé de bout en bout
  (il faudrait écrire dans le vrai coffre).
- **Les cartes de l'accueil** préféraient le `titre:` de l'en-tête, resté « Sans titre » : un nom
  par défaut y est maintenant ignoré au profit du premier titre (`formeExtrait = 4`).
- **Le titre du lecteur et l'en-tête de page** (`render.js`, `buildHeader`) : même règle.
- Le nom par défaut est reconnu dans les 15 langues (Swift `estNomParDefaut`, JS
  `TITRES_PAR_DEFAUT`) : un document créé en allemand, l'app passée en français.
Essayé au simulateur : la carte et le lecteur de « Sans titre 9 » affichent « Essai du
renommage » ; Modifier → Terminé renomme le fichier et corrige son `titre:`. Les fichiers déjà mal
nommés le restent tant qu'on ne les ouvre pas dans l'éditeur.

**Correction (Patrick, 8/12/2026 : « C'est faux : il n'y a pas de fichier qui appartient au Mac »)**
: le coffre de Patrick n'est pas celui d'un Mac relié, la première cause ne le concerne pas. Son
`coffre md viewer/2026/12/Sans titre.md` montre la vraie panne : l'en-tête a bien pris
`titre: It’s a mini mac` à la sortie de l'éditeur (build 260), mais le fichier n'a pas été renommé
— le déplacement a échoué en silence. Renommer écrit dans le DOSSIER : l'accès au seul fichier
(celui d'un récent) suffit pour enregistrer, pas pour renommer. L'accès au coffre est maintenant
ouvert dès que le fichier y est, chemins comparés liens résolus (`/private/var` et `/var`), et un
échec est écrit dans le journal (catégorie `renommage`). Cause probable, pas prouvée : à vérifier
sur le Duo avec le build suivant. Et le nom sous la carte dit le titre du document quand le
fichier porte encore un nom par défaut, sans attendre le renommage (vu au simulateur : « Sans
titre 3 » → « Listes »).

**Relier un appareil sans appareil photo** (Patrick, 8/12/2026 : « comment relier un macbook comme
client sans appareil de photo ? ») : le mode Client existe sur Mac et md Viewer pour Mac ouvre les
liens `mdviewer://relier`, mais « Relier un appareil » ne montrait que le code QR. Sous le code :
« Copier le lien » (presse-papiers partagé, effacé après dix minutes : le lien porte le jeton) et
« Partager » (AirDrop…), avec une note en 15 langues. Essayé au simulateur : le lien copié a bien
la forme `mdviewer://relier?h…&p…&j…&n…&m…`, la feuille de partage s'ouvre. Pas essayé : un vrai
MacBook relié par ce lien. **Validé par Patrick le 8/12/2026 (build 262)** : quatre machines reliées
à l'iMac, le lien envoyé par AirDrop — « ça marche du tonnerre ». Clients nommés par Patrick :
l'iPhone Duo, le MacBook Air et l'iPad Air.

**Tests automatiques de la frappe Markdown** (Patrick, 8/12/2026 : « comment peut-on automatiser le
test de l'éditeur markdown » → « Oui, commence ») : cible `TestsEditeur` (paquet de tests Mac, sans
l'app ni simulateur, Swift Testing), `Tests/Editeur/FrappeMarkdownTests.swift` : Retour, Effacer,
Tab / Maj-Tab, renumérotation, boutons puce / numéro / case, adresse collée sur une sélection,
reconnaissance des lignes — environ 70 cas, notation « | » pour le curseur. `scripts/tests.sh`
(≈ 9 s) ; `deploy-testflight.sh` les lance avant d'archiver et s'arrête s'ils échouent. Contre-
épreuve faite : un cas faussé exprès est bien signalé. Suite possible : le nom par défaut et
l'en-tête (`EditionDocument`), quelques parcours XCUITest.

**Tests automatiques du rendu** (Patrick, 8/12/2026 : « Oui le rendu ») : `Tests/Rendu/`, Node
(`node:test` + `node:vm`, sans rien télécharger) charge `render.js` avec marked et KaTeX dans un faux
DOM. `render.js` sépare désormais `htmlDuDocument` (texte → HTML) de `renderDocument` (pose dans la
page) et expose ses fonctions sous `OKIA._tests` quand `OKIA_TESTS` est posé (jamais dans l'app).
31 cas : en-tête et titre, front matter, cartes Leaflet, Mermaid et xychart, encadrés, surlignage,
liens wiki, notes de bas de page, formules, CJK, tableaux, images, légende des entités, langues de
l'app. `scripts/tests.sh` les lance après ceux de l'éditeur (≈ 3 s en tout), donc avant chaque
archive. **Défaut trouvé et corrigé** : `marker: default, 46.8065, 7.1620, Fribourg` — la forme
qu'écrit le bouton Carte de l'éditeur et que donne `docs/PROMPT-CARTE.md` — affichait la bulle
« default, , , Fribourg ». Le type de marqueur Obsidian (premier champ sans chiffre, suivi de deux
nombres) est maintenant écarté ; vérifié au simulateur (bulle « Lausanne »). Contre-épreuve : sans la
correction, trois tests échouent.

**Une galerie pour choisir son diagramme** (Patrick, 8/12/2026 : « Lorsqu'on choisit Mermaid on doit
proposer une liste des diagrammes possibles mais sous forme visuelle agréable à lire »). Insérer →
Diagramme Mermaid, et le bouton de la barre au-dessus du clavier, ouvrent une feuille « Choisir un
diagramme » : 16 cartes (processus, séquence, carte mentale, chronologie, Gantt, camembert, barres et
courbe, matrice à quatre cases, kanban, parcours, états, classes, entités-relations, Sankey, radar,
branches Git), chacune avec son aperçu dessiné par le moteur de l'app (`galerie-mermaid.html`,
`OKIA.renderFragment`), son nom et une phrase. Un toucher insère l'exemple au curseur, dans la langue
de l'app (`ModelesMermaid.swift`, 89 textes en 15 langues). Vérifié : les 16 aperçus dans les
15 langues (navigateur), la galerie et l'insertion au simulateur. **Défaut de Mermaid trouvé et
contourné** : son Sankey refuse tout nom non ASCII, même entre guillemets (« Énergie », « Жильё »,
« 住居 » → « Parse error »). `reparerSankey` (render.js) remplace ces noms par des jetons le temps du
rendu et les remet dans le dessin ; vaut aussi pour les Sankey des documents. Deux tests de plus
(38). L'entités-relations s'écrit avec les noms entre guillemets : les alias `C["Client"]` en ligne
ne passent pas.

**Vos données, en une phrase, et les couleurs du document** (Patrick, 8/12/2026 : « selon l'option
on insère un modèle facile à changer », des thèmes de couleur pour les diagrammes, « demander des
données à utiliser pour dessiner le diagramme », « facile et instinctif » ; ses choix : une phrase
avec Apple Intelligence, selon la sorte choisie, couleurs par document gardées dans le fichier).
Un toucher sur une carte ouvre la sorte en grand avec son exemple ; un champ « Vos données, en une
phrase » (l'exemple de la sorte en indication, « Mon budget : loyer 1200… ») et la baguette font
redessiner le diagramme par le modèle de l'appareil (`InsertionIA.diagramme`, Private Cloud Compute
si le document l'a permis) ; « Insérer » pose ce qu'on voit. Le modèle remplit une structure, le
code écrit le Mermaid (`InsertionIADiagrammes.swift`), comme pour l'insertion IA. Sans Apple
Intelligence, et pour les branches Git, une note dit d'insérer l'exemple et de changer ses libellés.
Les exemples et tout ce qui est dessiné sont sans accents ni signes (règle du 8/12 : lisibles dans
GitHub et Obsidian). **Couleurs** : en haut de la galerie et dans le menu Affichage de l'éditeur
(« Couleurs des diagrammes ») — OK-ia, Océan, Forêt, Pastel, Noir et blanc ; le choix s'écrit dans
l'en-tête du document (`diagram-colors: ocean`, `EnteteYAML`), le lecteur, l'aperçu et les
présentations le suivent (`okiaMermaidConfig`, mermaid-okia-theme.js). Vérifié : les 16 sortes
générées par le vrai modèle sur ce Mac (1 à 4 s chacune ; le simulateur ne fait pas tourner le
modèle), toutes dessinées dans les 5 couleurs ; les 16 exemples sans accents dans les 15 langues ;
au simulateur la galerie, le choix Océan gardé dans le fichier après relance, l'insertion et
l'aperçu. Corrigé en route : le modèle reliait les flux Sankey en chaîne (une phrase « Total :
part, part » se lit maintenant sans lui), datait un Gantt en 2023 (année du jour si la phrase n'en
cite pas) et inventait des sous-branches de carte mentale. 24 tests Swift (en-tête), 41 du rendu
(palettes). Limites vues : le sens d'une flèche (séquence, classes) est parfois inversé ; la
matrice et le processus gardent les générateurs de l'insertion IA, plus faibles.

**On parle au modèle jusqu'à ce que le diagramme soit juste** (Patrick, 8/12/2026 : « pour le
diagramme on devrait pouvoir chatter avec le LLM jusqu'à ce que le diagramme est ok — si on utilise
PCC ça doit pouvoir aider »). La page d'une sorte devient une conversation : la première phrase
dessine, les suivantes retouchent (« ajoute repas 10 », « enlève sport », « renomme… »), chacune en
bulle avec « Redessiné » (nuage si Private Cloud Compute) ; « Revenir » défait la dernière ;
« Insérer » pose ce qu'on voit. Le bouton nuage règle Private Cloud Compute pour ce document (le
même réglage que l'insertion IA). **Sur l'appareil**, le modèle reçoit le diagramme actuel et les
demandes et remplit la structure de la sorte, le code écrit le Mermaid (sûr, mais seulement ce que
la structure sait dire). **Avec Private Cloud Compute**, il corrige le Mermaid lui-même : toute
retouche (un participant de plus, un cache entre serveur et base, une flèche à inverser) ; le code
le nettoie (clôtures, accents ; doit garder sa sorte) et la page le fait dessiner avant de le
garder — refusé par Mermaid, on redemande par la structure. Vérifié : sur ce Mac, des conversations
de 2 à 5 tours sur le modèle de l'appareil (camembert, barres, carte mentale, séquence, processus,
Gantt) ; au simulateur avec Private Cloud Compute, une séquence en trois tours (dessin juste du
premier coup, cache ajouté, lecteur renommé) et « Revenir ». Corrigé en route : les retouches
repassaient à l'anglais (la langue se lisait sur la consigne, plus sur les phrases :
`langueDesDemandes`) ; le modèle de l'appareil recopiait les alias du code (« P1 as lecteur ») ;
un code renvoyé identique laissait « Je redessine… » tourner sans fin ; la ligne de temps d'une
chronologie disparaissait dans les couleurs autres qu'OK-ia. Limite : le petit modèle de
l'appareil rate encore des retouches de logique (sens d'une flèche, « avant la revue ») — c'est là
que Private Cloud Compute aide.

**Laptop Mode** (Patrick, 8/12/2026 : « On appelle le mode mini Mac laptop mode », d'après Claude
Duet, qui nomme ainsi l'iPhone Duo à demi plié, charnière horizontale, posé comme un portable) : le
mot remplace « mini Mac » dans le code (`laptopMode`, EditeurDocumentView) et dans ce plan. Aucun
texte de l'app ne nommait la posture. L'illustration du slogan (« It was a book. Now it also has
a keyboard. », store/slogan-1.7) dit en pied « en Laptop Mode » / « in Laptop Mode », images refaites.

**Une carte au milieu du texte ne capte plus le défilement** (Patrick, 8/12/2026 : « lorsqu'on arrive
sur une carte, le geste pour continuer à faire défiler fait un zoom dans la carte au lieu de
continuer à descendre »). `gestesDeCarte` (render.js) : au doigt, un doigt fait défiler la page, deux
doigts pincent et déplacent la carte ; à la molette ou au trackpad, la page défile, et un clic sur
la carte lui rend la molette jusqu'à ce que le pointeur en sorte (le glisser à la souris reste à la
carte). En plein écran, dans la carte seule (plein écran natif, carte des entités) et au diaporama,
la carte garde tous ses gestes. Vérifié au simulateur (Duo ouvert) : un glisser parti de la carte
fait défiler la page, le pincement zoome. 5 tests de plus (36). **À vérifier sur le Mac** : la
molette et le trackpad (l'app de développement Mac n'est pas lancée).

**Un Mac client ne sert pas de coffre aux assistants** (Patrick, 8/12/2026 : un MacBook client d'un
iMac peut-il ouvrir son serveur MCP et laisser une IA lire le coffre « via la machine relai » ?).
Non : en mode client, le Mac ne lit pas son disque, mais son serveur MCP lisait `VaultStore` et le
disque — l'assistant aurait trouvé un coffre vide (ou un ancien coffre local), sans erreur. Retouche
(« Renvoyer vers l'iMac ») : en mode client, le serveur ne démarre plus (`appliquerReglage`) ;
« Assistants (MCP) » montre « Sur le Mac fournisseur » et, à la place des réglages, le nom et
l'adresse Tailscale du Mac fournisseur, avec la marche à suivre (y ouvrir le coffre aux assistants
« Aussi par Tailscale », copier la ligne « Autre machine »). Textes en 15 langues. Essayé au
simulateur en mode client (sans Mac relié : la marche à suivre seule). Le relais lui-même : 1.8,
voir TACHES-1.8.md.

**Les essais :**

- un document du coffre annoté : retouches avant, dans et après un passage surligné ; les
  annotations restent, sous la nouvelle clé, sur l'appareil et dans le bloc du fichier ;
- un import PDF avec des images `data:` : rien n'est cassé après dix minutes de frappe ;
- conflit : le même fichier modifié dans TextEdit sur le Mac pendant l'édition sur l'iPad ;
- Duo plié et déplié, clavier matériel sur iPad, Mac.

**Où on en est (8/12/2026, projet en 1.7, build 245 inchangé, rien d'envoyé) :**

- **Fait** (`EditeurDocumentView.swift`, `EditionDocument.swift`) :
  - « Modifier » (⌘E) dans la barre et le menu « … » du lecteur, seulement sur un fichier
    modifiable (`EditionDocument.modifiable` : comme les notes de l'orateur, et pas la copie en cache
    d'un document du Mac relié) ;
  - texte TextKit 2 coloré ; aperçu `render.js` côte à côte dès 600 pt de large (Duo déplié, iPad,
    Mac), bascule Texte / Aperçu sur l'iPhone et le Duo plié ; l'aperçu suit le titre où est le
    curseur ;
  - barre de mise en forme : titres 1–4, gras ⌘B, italique ⌘I, barré, code, listes, tâches,
    citation, lien ⌘K, tableau, bloc de code, séparateur ; diagramme Mermaid et carte depuis le menu ;
  - images `data:` repliées en puce `⟦image N⟧`, en-tête YAML dans la feuille « Propriétés », bloc
    des annotations jamais montré et toujours réécrit ;
  - enregistrement automatique 2 s après la dernière frappe, ⌘S, en quittant et en passant en
    arrière-plan ; annuler / rétablir ; annotations passées sous la nouvelle clé ;
  - conflit : « Garder les deux » (copie « nom (ma version).md » à côté) / « Garder la mienne » /
    « Prendre l'autre » / « Plus tard » ;
  - « Nouveau document » en tête du menu du dossier de l'accueil, au mois en cours du coffre ; caché
    en mode client ;
  - **images**, bouton « Image » de la barre (Photos, Fichiers, adresse web), deux façons au choix :
    - **lien** : vers le fichier s'il est déjà dans le coffre (chemin relatif), sinon vers une copie
      rangée dans `images/` à côté du document (`ImagesDocument.swift`) ; une adresse web reste un
      lien `https://` ;
    - **intégrée** : `data:` dans le fichier .md, réduite à 1 600 px, montrée en puce `⟦image N⟧` ;
    - un document hors du coffre n'a que l'image intégrée ; une image n'est jamais insérée au milieu
      d'une ligne (elle passe à la fin, sinon elle cassait une liste) ;
  - les images locales (chemin relatif ou `file:`) s'affichent enfin dans le lecteur et l'aperçu :
    la WKWebView ne lit que son paquet, `ImagesLocales.integrer` les passe en `data:` avant le rendu ;
  - toucher un passage de l'aperçu place le curseur dessus (`blocTouche` dans `render.js`) ;
  - « Dupliquer pour modifier » sur une carte du coffre (« nom copie.md » à côté, ouvert dans
    l'éditeur) ; « Modifier une copie » dans le lecteur pour un document non modifiable du coffre
    (l'exemple, un document hors coffre) : la copie va au mois en cours et s'ouvre dans l'éditeur ;
  - **« Enregistrer dans le coffre »** (Patrick, 10/12/2026 : « il manque une option : enregistrer
    dans le coffre, pour un document ouvert depuis une autre source ») : menu Partager du lecteur,
    pour un document ouvert depuis Fichiers, une pièce jointe, un lien — pas un document du coffre,
    ni la copie d'un document du Mac relié, ni un document analysé (lui a « Mettre dans le
    coffre », qui le déplace). Le fichier tel quel (annotations comprises) est copié au mois en
    cours (« nom 2.md » si le nom est pris), l'original ne bouge pas ; la copie s'ouvre dans le
    lecteur, une alerte dit où elle est. Sur un appareil relié, le Mac la crée dans son coffre
    (`mdviewer_app_new_document`). Essayé au simulateur depuis « Sur mon iPhone » : copie
    identique, original en place, l'option disparaît sur la copie. **Pas essayé** : le Mac, un
    appareil relié ; les images à chemin relatif ne suivent pas (le système ne donne accès qu'au
    fichier ouvert).
  - conflit : « Comparer » en premier, une feuille avec les paragraphes « Seulement dans l'autre
    version » / « Seulement dans la vôtre » et les trois choix ;
  - **images venues d'ailleurs** : glisser-déposer depuis une autre app ou depuis l'aperçu (au point
    de dépôt, plusieurs images à la suite), « Coller » du menu d'édition et ⌘V quand le
    presse-papiers ne tient qu'une image (capture d'écran, photo copiée : `VueTexteMarkdown`),
    « Coller l'image » dans le menu Image ; puis le même choix lien / intégrée ;
  - glisser-déposer, les cas particuliers : une image glissée depuis Fichiers ou le Finder est lue
    à sa place, donc liée sans copie si elle est déjà dans le coffre ; une image glissée depuis
    Safari propose en plus « Lien vers l'image sur le web » (son adresse) ; un lien web glissé
    d'une autre app devient `[titre](adresse)` (déplacer du texte dans l'éditeur ne change rien) ;
    une image sans vrai nom (la fin d'une image `data:`, « 2Q== ») prend `image-date-heure` ;
  - « Adresse web… » est une feuille avec le bouton « Coller » du système (`PasteButton`) : iOS
    refuse de lire le presse-papiers hors d'un geste de l'utilisateur (`detectedValues` → erreur 13),
    donc pas de pré-remplissage automatique ;
  - **« Décrire l'image… »** (menu Image, et menu contextuel du texte quand le curseur est sur
    une image ; `AnalyseImage.swift`) : le contenu de l'image et un libellé proposé pour son
    `![…]`, modifiable, puis « Utiliser ce libellé » (annulable) et, au choix, la description en
    italique sous l'image. Toutes les images : lien relatif, `file:`, web, intégrée `⟦image N⟧`,
    par référence `![…][ref]`. Uniquement le modèle de l'appareil, jamais Private Cloud Compute :
    - iOS / macOS 27 avec la vue (`capabilities.contains(.vision)`) : le modèle regarde l'image,
      aidé des objets et du texte reconnus par Vision ;
    - Apple Intelligence sans la vue : rédigé d'après Vision seulement, sans rien ajouter ;
    - sans Apple Intelligence : les objets et le texte reconnus, tels quels ;
    - dans la langue des réponses d'Apple Intelligence (`LangueIA`), la mention si elle diffère ;
  - **« Écrire avec Apple Intelligence »** (bouton ✦ de la barre de l'éditeur, `InsertionIA.swift`)
    et **par Siri** : « Insère dans md Viewer » → « Que faut-il insérer ? » → la demande
    (`InsererDansDocumentIntent`, `ActionInsertion.swift`, 10ᵉ raccourci de l'app, le maximum).
    Inséré au curseur du document ouvert dans l'éditeur ; sans éditeur ouvert, Siri le dit.
    Le modèle comprend la demande et remplit une structure, **le code écrit le Markdown** :
    - tableau : toujours les dimensions demandées (« 3 lignes et 4 colonnes »), rempli seulement si
      la demande donne un sujet ;
    - quadrants (magic quadrant) → Mermaid `quadrantChart`, flux → `flowchart`, chronologie →
      `timeline` : la syntaxe Mermaid n'est jamais tapée par le modèle, le diagramme se rend toujours ;
      un point n'est placé que si la demande le nomme (sinon « Élément 1… 4 » à renommer) ;
    - texte (une biographie, un paragraphe) : rédigé librement, « Relisez-le : le modèle peut se
      tromper sur les faits » dans la feuille et dans la réponse de Siri ;
    - la langue de la demande est nommée au modèle (sinon les étiquettes courtes restaient en
      anglais) ;
    - **Mermaid sans accents ni caractères spéciaux** (Patrick, 8/12) : chaque libellé passe par une
      liste blanche (`mermaidSur`) — lettres et chiffres ASCII, lettres des écritures non latines,
      `'`, `-`, `.` ; « é » → « e », « œ » → « oe ». Le Mermaid 11.15 de l'app acceptait accents,
      `&` et `'` (essayé : quadrant, flux, chronologie), mais le fichier est aussi lu ailleurs. Un
      bloc Mermaid écrit par le modèle dans un texte perd ses accents ;
    - **micro dans la barre** (« Dicter une insertion… », `DicteeAppareil.swift`) : une app ne peut
      pas ouvrir Siri ; le micro écoute la demande, s'arrête après 1,5 s de silence, puis rédige et
      insère sans autre geste ; la phrase Siri rappelée (`SiriTipView`, pas sur Mac Catalyst).
      `SpeechAnalyzer` + `DictationTranscriber`, sur l'appareil seulement : **pas
      `SFSpeechRecognizer`**, dont l'alerte système dit « Les données vocales… seront envoyées à
      Apple » (vu au simulateur). Seule la permission du micro est demandée ;
  - **thèmes** dans le menu « … » de l'éditeur (`ThemesEditeur.swift`) : « Thème du texte »
    (Document, Texte coloré, Code, Solarized, clair et sombre, gardé dans `okia.themeEditeur`) et
    « Thème de l'aperçu », qui est le thème de lecture de l'app (le changer change aussi le lecteur) ;
  - textes en 15 langues.
- **Corrigé en chemin :** une image `data:` de 2 millions de caractères n'était pas repliée (la regex
  ICU rend 0 résultat sans erreur sur une si longue chaîne) : l'éditeur montrait 2 Mo de texte brut
  et s'ouvrait en 10 s. Le repli parcourt maintenant le texte à la main.
  Le Markdown rédigé était inséré pendant que le champ de la feuille avait encore le clavier : ses
  tirets « intelligents » changeaient `| --- |` en `| — |` et le tableau ne se rendait plus. Il est
  inséré à la fermeture de la feuille, l'éditeur au clavier.
- **Essais passés au simulateur** (iPhone 18 Pro Max, Duo plié et déplié) : en-tête YAML et image
  `data:` intacts après enregistrement ; surlignage gardé sous la nouvelle clé, dans l'app et dans
  le bloc du fichier ; conflit détecté après une modification extérieure, « Garder les deux » crée
  la copie, « Comparer » liste les bons paragraphes, « Plus tard » laisse l'icône orange ; nouveau
  document créé et ouvert au clavier ; photo liée (copie dans `images/`) et photo intégrée ; image
  relative avec `%20` affichée ; toucher l'aperçu place le curseur ; « Dupliquer pour modifier » et
  « Modifier une copie » (sur « Voir un exemple ») ; adresse web collée puis liée ; photo copiée
  dans Photos puis collée (menu d'édition et « Coller l'image ») ; thème Code clair et sombre ;
  aperçu passé en Éditorial ; sur iPad, image glissée de l'aperçu vers le texte, liée au point de
  dépôt ; « Décrire l'image » au simulateur iPad (iOS 27.2) : la photo de fleurs → « fleurs
  colorées » et une description juste, faite par le modèle qui voit ; l'image intégrée par
  référence (un dégradé) → « fond d'écran arc-en-ciel » ; « Écrire avec Apple Intelligence » au
  simulateur iPad : tableau 3 × 4 juste, magic quadrant rendu dans l'aperçu (axes en français),
  biographie de Napoléon en trois parties (« famille modeste en France » : approximatif, d'où
  l'avertissement).
- **Un fichier glissé ou collé** dans l'éditeur (9/12/2026) : un PDF, un Word, un autre Markdown,
  depuis Fichiers ou le Finder, devient un lien. Un document du coffre est lié par son chemin
  relatif ; un fichier d'ailleurs est copié dans `fichiers/` à côté du document (« nom 2.pdf » si le
  nom est pris). Un document hors du coffre refuse le fichier (« Fichier non lié »). Une image, un
  lien web, du texte riche restent traités comme avant. Tests : `DepotFichiersTests`. Vu au
  simulateur Duo : un .md copié dans Fichiers puis collé → copié dans `fichiers/`, lien posé.
- **Reste à faire :** glisser-déposer depuis une autre app (Photos, Safari, Fichiers, le Finder) :
  le simulateur iPad est en apps plein écran, on n'a pas pu poser deux apps côte à côte (le collage
  d'un fichier, lui, est vu) ;
  ~~« Décrire l'image » sur un appareil sans la vue (iOS 26) et sans Apple Intelligence, et sur
  Mac~~ — fonctionne (Patrick, 9/12/2026, build 272) ;
  l'insertion **par Siri** sur un vrai appareil (le simulateur ne l'essaie pas), et sur Mac ;
  la **dictée** sur un vrai appareil : le simulateur n'a pas la reconnaissance vocale locale
  (`localspeechrecognition` invalidé, aucun format audio) ; le téléchargement du modèle de langue ;
  **PCC en option** (voir ci-dessous) ; « Intégrer » une
  adresse web et « Fichiers… » ; regarder Texte coloré et Solarized de près ; essais sur iPad
  (clavier matériel) et sur Mac ; ~~l'aperçu met quelques secondes à rendre un document de 2 Mo~~ ;
  ~~une image web cassée laisse son bouton d'agrandissement flotter dans l'aperçu~~ (les deux
  corrigés le 9/12/2026, voir ci-dessous).
- **Deux défauts de l'aperçu corrigés** (9/12/2026) :
  - **une image cassée** part avec son enveloppe et son bouton ⤢ (`dropBrokenImage`, `render.js`) :
    retirée seule depuis que le bouton l'enveloppe, elle laissait le bouton flotter. Vu dans le
    moteur de rendu : image seule sur sa ligne (paragraphe et légende retirés) et image au milieu
    d'une ligne ;
  - **un document illustré de 2 Mo** : les images `data:` partent à la page une seule fois
    (`window.__okiaImages`, clé SHA-256), le texte n'en porte que la clé
    (`okia-image-embarquee:g…`, remplacée par `imagesRetenues` une fois le texte rendu) ; à chaque
    pause de la frappe, quelques kilo-octets au lieu de 2 Mo. La page ne garde que les images du
    document affiché. Le repérage des `data:` (`TexteEditable.replier`) cherche les fins
    d'adresse par `rangeOfCharacter`, plus caractère par caractère ; tout ce travail se fait hors
    du fil principal. Mesuré au simulateur (Debug) : l'envoi à la page passe de 0,11 s à 0,008 s
    par frappe, le fil principal n'est plus retenu ; la photo reste affichée, le fichier enregistré
    garde son image. Tests du rendu : 43.
- **« Nouveau document » : où le ranger** (Patrick, 8/12/2026 : « on doit pouvoir indiquer où on
  le stocke ») — un sous-menu du bouton dossier : « Dans le coffre » (au mois en cours, comme
  avant) ou « Ailleurs (Fichiers)… », un dossier choisi dans Fichiers (iCloud Drive, Sur l'iPad,
  un partage, un fournisseur) ; sans coffre, « Nouveau document… » va droit à Fichiers. Le fichier
  est rendu par son signet résolu, pour que l'éditeur puisse l'écrire ensuite. **Un bouton ✎ « Nouveau
  document » en vue dans la barre de l'accueil** (Patrick, 9/12/2026, build 254 : « Je ne vois pas
  comment créer un nouveau fichier ») : le menu du dossier ne s'ouvre que par un appui long. **Un « + » plutôt que ✎** (Patrick, 8/12/2026, Duo replié : le ✎ se confondait avec le surligneur juste au-dessus), et « Nouveau document » aussi dans le lecteur (menu « Ouvrir un fichier », et « … » sur iPhone) : on crée sans repasser par l'accueil. Essayé au simulateur Duo replié : accueil et lecteur ouvrent l'éditeur. **Sur le vrai Duo replié, le « + » et le dossier n'étaient pas dans la colonne** (Patrick : « Je ne vois pas le bouton du dessous », seuls réglages, recherche et surligneur) : sur écran étroit, ils passent juste après les réglages, avant la recherche, et « Toutes les annotations » va dans le menu du dossier. Simulateur : réglages, puis + / dossier / recherche. Reste : le vrai Duo. **Build 256 sur le vrai Duo : toujours pas de « + »** (capture de Patrick, 8/12/2026 : réglages, dossier, recherche) — son Duo est relié au coffre du Mac, et le « + » était caché en mode client. Il y est maintenant, et mène droit à Fichiers (le coffre du Mac ne s'écrit pas d'ici) ; même chose dans le lecteur. Essayé au simulateur iPhone relié : le « + » ouvre le choix du dossier. **Les annotations, quatrième onglet de la recherche** (Patrick, 8/12/2026 : « placer la recherche des annotations comme 4ème option de recherche ») : Par les mots, Par le sens, Interroger, Annotations ; le surligneur quitte la barre de l'accueil (et le menu du dossier sur écran étroit) ; « Toutes les annotations » du menu du Mac ouvre la recherche sur cet onglet ; « Revoir » garde sa feuille. Essayé : iPad (onglet, liste, retour aux mots), Duo replié (les quatre onglets tiennent en français). **Créer et écrire dans le coffre du Mac depuis un appareil relié** (Patrick, 8/12/2026 : « On doit pouvoir créer un fichier dans le coffre ») : « + » › « Dans le coffre » demande au Mac de créer le document (outil réservé aux appareils `mdviewer_app_new_document`, au mois en cours, comme sur le Mac) ; sa copie arrive et s'ouvre dans l'éditeur. Un document du coffre du Mac se modifie désormais sur l'appareil relié : chaque enregistrement part au Mac (`mdviewer_app_write_document`), le bloc d'annotations du Mac gardé ; le Mac injoignable, le texte attend (la copie d'ici n'est alors ni retéléchargée ni écrasée) et part à la synchronisation suivante, avant les annotations. Le dernier qui écrit l'emporte ; si le fichier avait changé sur le Mac depuis la version connue de l'appareil, le texte remplacé est gardé dans l'historique des versions du Mac (« Avant une écriture depuis un appareil relié »). Pas les documents analysés. Essayé : l'iPad simulateur en fournisseur, l'iPhone relié — création, frappe arrivée dans le fichier de l'iPad, dates alignées ; par curl, écriture, conflit gardé dans l'historique, document inconnu refusé. Reste : le Mac injoignable pendant l'écriture, le vrai Mac et le vrai Duo. Essayé au simulateur
  iPad : créé dans « Sur mon iPad », ouvert dans l'éditeur, la frappe enregistrée. Reste : le Mac.
- **Le coffre trié par la date des documents, et tous ses fichiers à portée** (Patrick, 8/12/2026 :
  « On doit avoir les plus récents d'abord. En plus on ne peut plus ouvrir tous les fichiers du
  coffre ») — fait. Les listes triaient par la date du fichier, que l'app change en y écrivant des
  annotations ou les entités : dans le coffre réel, des documents du 22, 24 et 29 novembre étaient
  datés du 7 décembre et passaient en tête. Un document prend maintenant la date de son en-tête
  (`date:`), sinon celle de son nom (AAAA-MM-JJ, où qu'elle soit), sinon sa modification ; le jour
  même, l'heure de la modification départage (`RechercheCoffre.dateDuDocument`). Une fois, tout le
  coffre est relu pour lire les en-têtes ; le Mac le dit aux appareils reliés (`dates`), qui
  reprennent alors toutes les fiches et corrigent leurs dates sans retélécharger les textes.
  S'applique à l'accueil (coffre de l'appareil et coffre du Mac), à « Fichiers du coffre » et à ses
  envois. Pour les fichiers : l'accueil s'arrêtait aux quinze plus récents sans rien dire —
  « Tous les fichiers du coffre (N) » en bas, comme sur un appareil relié ; et le filtre « Non lus
  seulement » de « Fichiers du coffre », gardé d'une ouverture à l'autre, cachait les documents
  lus sans le dire : un bandeau le dit, « Tout afficher » le lève. Aucun document trouvé
  qui refuse de s'ouvrir. Essayé : iPad simulateur (en-tête du 20 novembre et nom du 25 novembre
  rangés dans « 30 derniers jours », Demo en juin, lien à 16 documents, bandeau), iPhone relié
  (dates reprises du coffre de l'iPad). Reste : le vrai coffre de Patrick et ses appareils.
- **L'éditeur côte à côte respecte la charnière du Duo** (Patrick, 8/12/2026 : « il faut respecter
  la charnière et les orientations portrait et paysage […] À gauche ou en bas le code ») — fait.
  « Côte à côte » coupait la fenêtre en deux moitiés égales, sans regarder le pli. L'éditeur lit
  maintenant la charnière comme le lecteur (`reservedRegions(.division)`) : **charnière verticale**,
  le code à gauche et l'aperçu à droite, chacun s'arrêtant au bord du pli, la barre de format sous
  le code seulement, et le sélecteur texte / côte à côte / aperçu passé à gauche de la barre du haut
  (centré, il tombait sur la charnière) ; **charnière horizontale, le Duo en Laptop Mode** (Patrick,
  8/12/2026 : « il faut le clavier en bas et le code en haut avec option de visualiser le mode
  document ») : le code en haut avec la barre de format juste au-dessus du pli, le clavier sur la
  moitié du bas, où l'aperçu attend quand le clavier est fermé (le clavier ne pousse plus rien vers
  le haut) ; un bouton de la barre (« Le document en haut » / « Le code en haut », gardé d'une
  ouverture à l'autre) met le document rendu en haut : on écrit au clavier et le document se met à
  jour au-dessus. Sans charnière (iPhone, iPad, Mac), rien ne change.
  Essayé : Duo simulateur ouvert à plat, puis à demi ouvert et tourné (clavier à l'écran en bas,
  code puis document en haut, frappe reprise dans le document). Reste : le vrai Duo, où le
  simulateur ne montre pas la marge d'environ 82 points que le système met autour du pli en Laptop Mode.
  **Le son du clavier, en option** (Patrick, 8/12/2026 : « Avec une option on peut activer le son
  du clavier », puis « option 2 car nous devons tenir compte du multilingue ») : le clavier reste
  celui du système (toutes ses langues, sa correction, sa dictée) ; en Laptop Mode, « Son du clavier »
  dans le menu « … » de l'éditeur fait cliquer chaque frappe avec les sons du système (lettre,
  effacement, espace et retour), muets quand l'appareil est en silencieux. Essayé au simulateur :
  la coche se met et se garde ; le son ne s'y entend pas. Reste : l'oreille, sur le vrai Duo.
  **La barre de format sous le clavier : pas faisable avec le clavier du système** (Patrick,
  8/12/2026 : « Pourrait-on mettre la barre d'outils en bas du clavier ? », puis « Colle au
  clavier »). Essayé au simulateur, rien de gardé : en Laptop Mode, le système donne toute la moitié
  du bas aux touches ; un accessoire du clavier (`inputAccessoryView`) se pose au-dessus du pli, à
  412 points, là même où la barre est déjà ; les boutons de la rangée des suggestions
  (`inputAssistantItem`) n'y paraissent pas, le clavier du Duo étant celui de l'iPhone. Seul un
  clavier dessiné par l'app le permettrait, et il perdrait les langues, la correction et la dictée.
  **Le lecteur en Laptop Mode, sur toute la largeur** (Patrick, build 258 sur le vrai Duo : « le mode
  visualisation est étrange », le texte tassé dans une colonne à gauche, la droite vide) : la partie
  du haut ne touche pas la pliure et n'en recevait aucune région ; le lecteur la croyait verticale
  et coupait la page en deux, texte à 239 points. La pliure se lit maintenant aussi sur tout
  l'écran (à défaut, la forme de la fenêtre : plus haute que large, pliure en travers), et la
  largeur du texte se remesure une demi-seconde après un changement de pliure. Essayé au
  simulateur : ouvert en Laptop Mode, page du haut et page du bas sur 669 points ; livre tenu
  ouvert puis tourné, et retour. Reste : le vrai Duo.
- **La carte d'un document modifié se met à jour** (Patrick, 8/12/2026, capture du Duo : la carte
  restait « Sans titre », vide, après l'écriture ; « La vignette du document modifié doit être mise
  à jour ») : l'accueil gardait l'aperçu en mémoire tant que l'app tournait. Chaque enregistrement
  de l'éditeur refait l'aperçu (titre, premières lignes, vignette), sous le chemin du fichier et,
  sur un appareil relié, sous l'identifiant du document du Mac ; la carte se redessine. Essayé au
  simulateur : « Bon » écrit dans un document, la carte le montre au retour à l'accueil. Reste :
  le vrai Duo relié au Mac.
- **La liste continue au retour, un élément vide la termine** (Patrick, 8/12/2026 : « Lorsque on
  choisi un style comme list ou check-list tout ce qui suit doit rester dans ce style jusqu'au
  prochain return vide qui termine le groupe ») : Retour dans une liste à puces, une liste de
  tâches, une liste numérotée ou une citation reprend la marque à la ligne suivante, au même
  retrait (une tâche repart décochée, un numéro prend le suivant). Retour sur un élément vide
  retire la marque et laisse une ligne vide, qui ferme le groupe en Markdown. Dans un bloc de
  code, Retour reste Retour. En passant : sur une ligne vide, les boutons liste, tâche, numéro et
  citation ne faisaient rien (la ligne vide passait pour « déjà en liste ») ; ils posent la marque.
  Essayé au simulateur : tâches « Lait », puis Retour, Retour, « fin » ; liste numérotée 1., 2.,
  puis Retour sur l'élément vide, le texte suivant sort de la liste. Reste : le vrai Duo.
- **La frappe Markdown des éditeurs de référence** (Patrick, 8/12/2026 : « Pour le fonctionnement
  classique du markdown peux tu t'inspirer d'éditeur sur GitHub ? ») — repris du module Markdown
  de CodeMirror (`insertNewlineContinueMarkup`, `deleteMarkupBackward`) et du collage des
  commentaires de GitHub (`github/paste-markdown`), dans `ListesMarkdown` :
  - Retour sur un élément vide **imbriqué** remonte d'un niveau, avec la marque du parent, au lieu
    de fermer toute la liste ; au premier niveau, il ferme le groupe comme avant ;
  - les listes numérotées **se renumérotent** à chaque élément ajouté, retiré ou déplacé (une suite
    part du numéro de son premier élément) ; une ligne sans marque ne coupe pas la liste
    (continuation du Markdown) ;
  - **Effacer juste après la marque** la retire d'un coup, case comprise (« - [ ] » ne demande plus
    six effacements). CodeMirror la remplace d'abord par des blancs ; ici elle part tout de suite,
    plus simple au doigt ;
  - **Tab et Maj-Tab** (clavier physique, Mac) font descendre ou remonter l'élément d'un niveau,
    au retrait du contenu de l'élément au-dessus ; un numéro qui change de niveau repart de 1 ;
  - une **adresse collée sur une sélection** devient un lien `[sélection](adresse)` ;
  - chaque geste s'annule en une fois (seule la partie qui change est remplacée).
  Vérifié : 24 cas d'essai de la logique seule (scratchpad), et au simulateur : Retour au milieu
  de 1. 2. 3. (renumérotés 3., 4.), Effacer après « 2. » (renumérotés), Annuler en un geste,
  adresse collée sur « trois ». Pas essayé : Tab et Maj-Tab (pas de clavier physique au
  simulateur Duo), à voir sur le Mac. Pas repris de GitHub : le tableau d'un tableur collé en
  tableau Markdown, possible plus tard.
- **La carte montre le document, pas son code** (Patrick, 8/12/2026 : « La vignette doit être
  calculée sur le document pas sur le code markdown ») — l'extrait d'une carte de l'accueil
  montrait « Pain [ ] Lait [ ] » : il suit maintenant le rendu, une ligne par paragraphe ou
  élément ; puces •, cases ☐ ☑, citations │, retraits des sous-listes ; titres en gras, gras et
  italique gardés ; liens, images et adresses retirés. Les numéros sont **ceux du rendu**
  (« 1. 1. 1. » s'affiche 1, 2, 3 ; une liste part de son premier numéro). Les aperçus déjà
  rangés (cache, base du coffre, Mac relié) portent une forme : une ancienne forme est refaite
  une fois. Vérifié au simulateur (carte « Sans titre 3 ») et par un essai de la logique seule
  (numéros imbriqués, liste reprise après un paragraphe).
- **Jour ou nuit, pour le texte et pour l'aperçu séparément** (Patrick, 8/12/2026 : « On doit
  pouvoir choisir le mode jour / nuit indépendamment pour chaque partie : éditeur / document ») —
  deux réglages dans le menu « … » : « Jour ou nuit du texte » et « Jour ou nuit de l'aperçu »
  (Comme l'appareil, Jour, Nuit). L'aperçu part du réglage commun d'avant. La barre de format
  et le clavier suivent le texte ; la barre du haut suit la partie qu'elle couvre (le texte, ou
  l'aperçu quand il est seul) ; la charnière du Duo prend leur couleur quand les deux sont
  d'accord. Rien n'est imposé au reste de l'app. Vérifié au simulateur Duo : texte nuit +
  aperçu jour, puis aperçu passé en nuit en direct, réglages retenus à la réouverture ; Mac
  compilé, pas essayé.
- **Liste à puces, numérotée ou à cocher : l'une ou l'autre** (Patrick, 8/12/2026 : « Il faut
  éviter de cumuler les style : liste à numéro et checkbox. C'est un ou l'autre ») — les trois
  boutons de liste de la barre remplacent la marque déjà là au lieu d'en ajouter une
  (« - [ ] 1. lait » n'arrive plus) : une case devient « 1. », un numéro devient « - [ ] », une
  puce l'un ou l'autre ; le texte et le retrait sont gardés, les numéros comptés par niveau. Le
  même bouton sur des lignes qui ont toutes déjà cette sorte retire la marque. Les citations
  gardent leur bouton à part. Vérifié : 10 cas d'essai de la logique seule (scratchpad), et au
  simulateur Duo puce → case → numéro sur une ligne.
- **Une carte depuis une liste de villes** (Patrick, 8/12/2026 : « On doit encore ajouter une carte
  de géographie en sélectionnant une liste de ville ») — sélectionner la liste, puis « Carte des
  lieux » dans le menu de la sélection (ou menu « … » › Insérer une carte avec une sélection) :
  chaque ligne est un lieu (une seule ligne : séparés par virgules ou points-virgules), nettoyée
  de ses puces, numéros, cases, gras et liens, et coupée à « : » ou « — » (« **Berne** : la
  capitale » → Berne). Les lieux sont cherchés par MapKit (40 au plus, quatre à la fois, dans la
  langue de l'appareil) et un bloc ` ```leaflet ` est inséré sous la sélection, centré et zoomé
  pour les montrer tous, un repère par lieu. Les lieux introuvables sont nommés dans une alerte ;
  sans réseau, rien n'est inséré. Sans sélection, le bouton insère la carte d'exemple comme avant.
  Vérifié au simulateur Duo : Genève, Lausanne, Berne placées, « Atlantisxyzq » signalée, carte
  rendue dans l'aperçu ; Mac compilé, pas essayé. À savoir : sur l'iPhone, « Carte des lieux »
  est au bout du menu de la sélection (flèche ›, puis faire défiler), après Partager.
- **Le menu « … » de l'éditeur tronqué au-dessus du clavier** (Patrick, 8/12/2026, capture du
  Duo plié : « Comment insérer une carte », puis « Le menu est tronqué ») — à plat, la quinzaine
  d'entrées ne tenait pas entre le bouton « … » de la barre latérale et le clavier. Fait :
  - le menu n'a plus que quatre sous-menus : **Insérer** (Diagramme Mermaid, Carte, Liste des
    entités), **Retoucher la sélection**, **Document** (Propriétés, Enregistrer maintenant,
    Historique des versions, Annuler depuis l'ouverture, Enregistrer comme modèle), **Affichage**
    (thèmes et jour ou nuit du texte et de l'aperçu, son du clavier) ; ⌘S marche toujours ;
  - **Carte** et **Diagramme Mermaid** sont aussi des boutons de la barre de mise en forme
    au-dessus du clavier (elle défile : la carte après l'image, le diagramme après le bloc de
    code), le chemin le plus court sur le Duo plié.
  Essayé au simulateur Duo plié, clavier ouvert : les quatre entrées tiennent, le sous-menu
  Insérer montre Diagramme et Carte (la liste des entités en faisant défiler), le bouton Carte de
  la barre insère la carte. Mac compilé.
- **Une carte de Siri collée sans son bloc** (Patrick, 8/12/2026, après le prompt carte : il a
  collé d'abord `id: carte` et trois lignes `marker:`, puis le titre et la phrase, chacun à part)
  — Siri affiche bien tout le fichier, mais son bouton Copier ne copie que l'intérieur de chaque
  bloc de code : les lignes ` ```leaflet ` et ` ``` ` se perdent et le lecteur montre du texte.
  Fait : au collage dans l'éditeur, une suite de lignes de clés Leaflet (`id`, `lat`, `long`,
  `zoom`, `marker`…) qui contient au moins un repère à deux nombres est entourée de
  ` ```leaflet ` … ` ``` `, avec une ligne vide autour ; le front matter et les blocs déjà
  fermés ne sont pas touchés (`CarteDesLieux.entourerCartesNues`). Le lecteur, lui, reste au
  format d'Obsidian : un bloc nu dans un fichier n'est pas réparé. La note est aussi dans
  docs/PROMPT-CARTE(.en).md. Essayé au simulateur Duo plié : les trois lignes de Patrick collées
  sous sa phrase donnent la carte de Fribourg, du Cervin et de Genève. Mac compilé.
- **Historique des versions et retour à l'ouverture** (Patrick, 8/12/2026 : « un historique des
  modifications du fichier en édition et pouvoir revenir en arrière ou annuler les modifications
  depuis la dernière ouverture ») — fait, dans le menu « … » de l'éditeur :
  - une version est gardée **à l'ouverture**, puis **toutes les cinq minutes d'écriture**, et
    **avant chaque retour en arrière** (le texte qu'on quitte n'est jamais perdu) ; 60 au plus par
    document, compressées, dans Application Support (`HistoriqueEdition`), **sur cet appareil
    seulement** : rien dans le coffre, ni dans iCloud ;
  - « Historique des versions… » : la liste datée ; une version montre ce qui n'est que dans elle
    et ce qui n'est que dans le texte actuel (les paragraphes, comme « Depuis votre lecture »), puis
    « Revenir à cette version » ;
  - « Annuler les modifications depuis l'ouverture… », grisé tant que rien n'a changé ;
  - un retour se défait par « Annuler » (↶) et se refait par « Rétablir » ; les images insérées
    entre-temps restent attachées.
  - Corrigé en essayant : remplacer le texte par la saisie (`replace(_:withText:)`) changeait toutes
    les apostrophes droites en ’ malgré la ponctuation typographique coupée ; le texte passe
    maintenant par son stockage, avec son propre « Annuler ».
  - Essayé au simulateur iPad : retour à l'ouverture et à une version (fichier identique, 432
    apostrophes droites, aucune ’), ↶ et ↷, liste et comparaison. Reste : le Mac, un vrai appareil.
- **Private Cloud Compute en option** (Patrick, 8/12/2026 : « Ajoute l'option pcc ») — écrit,
  **allumé le 8/12/2026 au soir** (voir la fin de ce point) :
  - un interrupteur « Private Cloud Compute » dans la fenêtre d'insertion, **désactivé par défaut
    et réglé document par document** (`OptionPCC`, sur cet appareil) ; le texte dit ce qui part :
    la demande et le passage autour du curseur ; Siri suit le réglage du document ouvert ;
  - sans réseau, quota atteint, service indisponible ou plus de 90 s : la rédaction se refait sur
    l'appareil (Siri le dit) ; quota proche : un avertissement ;
  - l'analyse, les entités et « Décrire l'image » restent sur l'appareil ;
  - ⛔ **il faut l'entitlement géré `com.apple.developer.private-cloud-compute`**, accordé par
    Apple sur demande (conditions publiées : programme Small Business, moins de 2 millions de
    premiers téléchargements ; formulaire sur developer.apple.com/private-cloud-compute). Sans
    lui, `isAvailable` répond vrai mais la première requête **fait planter l'app** (« Fatal error:
    Missing entitlement », vu au simulateur le 8/12/2026). Le code est donc derrière la condition
    `PCC_AUTORISE`, absente : l'interrupteur ne s'affiche pas ;
  - pour l'allumer, une fois l'entitlement accordé : l'ajouter à `iOS.entitlements` et
    `macOS.entitlements` (et au profil), poser `PCC_AUTORISE` dans `project.yml`, xcodegen,
    essayer, puis réécrire le site (« pas même Private Cloud Compute ») et la politique de
    confidentialité **avant** la sortie.
  - **Fait le 8/12/2026** (« Branche PCC ») : Apple a accordé l'entitlement le matin (demande
    8557U67JY9), la capacité « Access to models on Private Cloud Compute » est cochée sur l'App ID
    `ch.ok-ia.markdownviewer` (l'API la liste : `PRIVATE_CLOUD_COMPUTE`), la clé est dans
    `iOS.entitlements` et `macOS.entitlements`, `PCC_AUTORISE` dans `project.yml` (iOS, simulateur
    et Mac Catalyst, Debug et Release). Essayé au simulateur Duo : l'interrupteur s'affiche, éteint
    par défaut ; allumé, « Un tableau des cantons romands avec leur chef-lieu » part vraiment sur
    PCC (journal : `modelType` PrivateCloudComputeLanguageModel, modèles `instruct_server_v2`,
    `pcc=true parPCC=true replie=false`), sans plantage. ⚠️ Le tableau n'avait que Genève, Vaud et
    Valais (ni Fribourg, ni Neuchâtel, ni le Jura) : PCC n'est pas exhaustif pour autant. Mac
    compilé, pas essayé. **Reste avant la sortie** : un essai sur un vrai appareil (build
    TestFlight signé), le site (« pas même Private Cloud Compute ») et la politique de
    confidentialité.
- **« Insérer la liste des entités… »** (Patrick, 8/12/2026 : « une option pour insérer une liste
  d'entités au format md Viewer dans le code markdown ») — fait, dans le menu « … » de l'éditeur,
  réservé à l'option Analytic (sinon l'alerte habituelle). Les entités du texte en cours
  (`DetecteurEntites`, sur l'appareil, plus celles qu'une section déjà présente déclare) sont
  proposées par genre, une case par entité ; « Insérer » pose au curseur `## Entités`, un
  `### <genre>` par groupe (Personnalités, Organisations, Lieux, Produits, Événements, Œuvres,
  Santé, Autres) et une ligne `- [[Nom]]` par entité — la forme que `LecteurRapportFornews` et
  render.js relisent. Le titre de section suit la langue de l'app, pris dans la liste close que
  le lecteur reconnaît (`SectionEntites.titres`, pas `tr` : le hindi de l'interface n'y est pas).
  Essayé au simulateur iPad : Fribourg sous « Lieux », pastille d'entité dans l'aperçu ; Bulle,
  seulement dans un tableau, n'a pas été trouvé (repli de NLTagger au simulateur, à revoir sur
  l'appareil). Reste : le Mac.
- **Les outils d'écriture du système coupés, « Retoucher la sélection » à la place** (8/12/2026,
  point 1 ter) — les Writing Tools d'Apple étaient actifs dans l'éditeur ; ils peuvent passer par
  Private Cloud Compute ou par l'extension ChatGPT, réglée dans le système hors de la vue de l'app.
  Comme prévu au point 1 ter : `writingToolsBehavior = .none`, et nos commandes, **sur l'appareil
  seulement** (même quand l'option PCC du document est active : elle ne vaut que pour l'insertion) :
  - Plus court, Plus clair, Plus formel, Plus simple, En liste, En tableau, Corriger l'orthographe ;
    dans le menu contextuel du texte sélectionné (« Retoucher ») et dans le menu « … » ; option
    Analytic ; cachées sans Apple Intelligence ;
  - la proposition s'affiche **en différences mot à mot** (ajouts soulignés, retraits barrés en
    rouge), avec « Remplacer », « Annuler » et « Une autre proposition » ; rien ne change sans
    geste ; le remplacement est annulable et refusé si le passage a changé entre-temps ;
  - **les chiffres absents du passage d'origine sont signalés** (les numéros de liste exceptés) ;
  - « En tableau » : le modèle remplit une structure, le code écrit le tableau ; une liste ou un
    tableau prend ses propres lignes ; une sélection avec une image ou de plus de 3 000 signes est
    refusée avec un message ;
  - harnais Debug `OKIA_RETOUCHE=<passage>|<retouche>` et `OKIA_RETOUCHE_PROPOSITION=<texte>`,
    ajoutés à la liste que refuse le script de livraison.
  Essayé au simulateur iPad avec une proposition injectée : différences, chiffre « 2025 » signalé,
  remplacement puis Annuler, liste au milieu d'un paragraphe posée sur ses lignes. Les consignes
  essayées avec le modèle du Mac (`fm`) sur un paragraphe sur Fribourg : Plus court 84 → 61 mots,
  Plus simple 53 mots, aucun chiffre ajouté ; « Corriger l'orthographe » a laissé « puisque on ».
  ⚠️ Le modèle de l'appareil ne tourne plus au simulateur ce jour-là (« Simulator is not
  supported », même après redémarrage) : la retouche par le vrai modèle reste à voir sur un
  appareil. Reste aussi : le Mac (compilé, pas essayé).
- **Le texte et l'aperçu défilent ensemble** (Patrick, 9/12/2026 : « se positionner au même
  endroit. Si on bouge un ça bouge l'autre ») — `SynchroDefilement` : les titres servent de
  repères (le même titre en haut des deux côtés, appariés par leur texte, hors des blocs de code),
  la position est interpolée entre eux, le début et la fin se répondent. Un diagramme plus haut que
  son code ne décale que sa section. L'aperçu ne mène que sous le doigt (ou le trackpad) : ses
  défilements à lui (rendu, lien) ne bougent pas le texte, et il n'y a pas d'écho. Après une
  frappe, le nouveau rendu rejoint le texte. L'ancien suivi « au titre du curseur » est remplacé.
- **Choisir l'affichage : Texte, Côte à côte, Aperçu** (Patrick, 9/12/2026 : « comment choisir le
  mode d'affichage : split, code, document ? ») — avant, le côte à côte était imposé dès 600
  points de large. Trois boutons dans la barre sur iPad, Mac et Duo déplié (deux sur l'iPhone),
  le choix gardé d'une ouverture à l'autre sur grand écran. Une seule mise en page pour les trois :
  changer d'affichage ne recrée plus le texte (curseur, annulations et position gardés) ; la
  vue qui apparaît se place au passage que l'on lisait.
- **Jour ou nuit dans l'éditeur** (Patrick, 9/12/2026 : « Pour l'éditeur on doit pouvoir choisir
  le mode nuit ») — menu « … » › Jour ou nuit : Comme l'appareil, Jour, Nuit. Le texte (chaque
  thème a ses couleurs sombres) et l'aperçu ensemble, l'éditeur seulement ; un nouveau rendu
  reprend le fond des cartes. Les diagrammes restent sur leur cadre clair, comme dans le lecteur.
  Essayé au simulateur iPad (texte → aperçu, aperçu → texte, autour d'un diagramme ; Aperçu seul
  puis Côte à côte ; Nuit) et iPhone (Texte → Aperçu au même passage). Reste : le Mac au trackpad
  et à la molette (compilé, pas essayé), le Duo.

### 1 bis. L'éditeur de présentations

Le format ne change pas : un document Markdown, des diapositives séparées par `---`, les notes en
commentaire. L'éditeur de présentations est une autre façon de regarder le même fichier.

- ~~**Le plan des diapositives**~~ (fait le 9/12/2026) :
  - ~~la vue d'ensemble du diaporama (déjà là), qui devient modifiable : glisser pour réordonner~~ ;
  - ~~dupliquer, supprimer, masquer (le masquage `okia:masquee` existe), ajouter après~~.
  - Fait : « Modifier le plan » dans la vue d'ensemble ouvre une feuille (`PlanDiapositivesView`) :
    glisser, « … » ou appui long pour dupliquer, masquer / montrer, ajouter après, supprimer. Le
    fichier ne change qu'à « Enregistrer » : `presentation.js` le réécrit (`texteDuPlan`, même
    découpage que le diaporama, masquées comprises), en gardant l'en-tête YAML, les notes avec leur
    diapositive et les définitions de référence (celles d'une diapositive supprimée vont à la fin,
    pour que ses images restent aux autres) ; l'app l'enregistre (`NotesOrateur.enregistrer`), les
    annotations suivent, le diaporama repart du nouveau fichier. Pour tous, quand le fichier peut
    s'écrire (écrire un document est pour tous). 15 langues. 4 tests (`rendu.test.mjs`), vu au
    simulateur (Duo) : réordonné, masqué, ajouté, note restée avec sa diapositive.
- ~~**Une diapositive**~~ (fait le 10/12/2026) :
  - ~~à gauche, son Markdown, et seulement le sien~~ ;
  - ~~à droite, son aperçu en 16:9, avec le thème, la marque et la transition du diaporama~~ ;
  - ~~dessous, ses notes de l'orateur (le champ d'aujourd'hui)~~.
  - **Fait** : « … » › Diapositive › « Modifier cette diapositive… » ouvre une feuille
    (`EditeurDiapositiveView`) sur la diapositive du curseur (`plageDiapositive`, qui saute les
    blocs de code) : son texte, son aperçu 16:9 (la page du diaporama en mode aperçu, avec l'en-tête
    du document et la marque ; suit la frappe ; montrée même masquée), ses notes à part. Le découpage
    texte / notes et la recomposition sont ceux de `presentation.js` (`diapositiveSeule`,
    `recomposer` : la note revient en commentaire à sa place, le repère « masquée » reste en tête).
    « Terminé » remplace la diapositive d'un seul geste annulable, si elle n'a pas changé entre-temps.
    Côte à côte à partir de 700 points de large (iPad, Mac, Duo ouvert), l'un sous l'autre sinon.
    Pour tous. Tests : `rendu.test.mjs`, `laDiapositiveDuCurseur`. Vu au simulateur Duo (harnais
    `OKIA_DIAPO=…|modifier` et `OKIA_DIAPO_ESSAI`) : « Berne » ajoutée, la note réécrite.
- ~~**Des mises en page prêtes**~~ (fait le 10/12/2026), posées comme du Markdown ordinaire :
  - titre seul, titre et liste, image pleine page, deux colonnes, citation, chiffre clé, carte,
    diagramme ;
  - ce que `presentation.js` sait déjà mettre en page ; il faut les nommer, les proposer, et
    ajouter deux colonnes si le rendu ne le fait pas encore.
  - **Fait** : éditeur › « … » › Diapositive › Nouvelle diapositive › huit mises en page
    (`MiseEnPageDiapositive.swift`, 15 langues), posées en diapositive neuve après celle du curseur
    (jamais au milieu d'une diapositive ni d'un bloc de code), le titre sélectionné pour être
    retapé ; « Grande image » ouvre ensuite Photos. Le diaporama les reconnaît à leur forme
    (`miseEnPage` dans `presentation.js`), pour qu'un fichier écrit ailleurs en profite aussi :
    titre seul (et sous-titre) centré, chiffre en titre (« 42 % ») en très grand, citation seule
    en grand et centrée, son « — Auteur » plus petit ; **deux colonnes** de part et d'autre du
    repère `<!-- okia:colonne -->` (un commentaire, invisible ailleurs), le titre de tête au-dessus.
    Vu dans le navigateur (presentation.html) et au simulateur Duo. **Pas fait** : les deux colonnes
    dans l'export PowerPoint (le contenu s'y empile).
- ~~**De l'éditeur au diaporama, sans enregistrer à part**~~ (fait le 10/12/2026) : « Présenter
  depuis cette diapositive » (« … » › Diapositive, ⌥⌘P comme Keynote) enregistre, puis ouvre le
  diaporama sur la diapositive du curseur : `rangDe` (`presentation.js`) la retrouve par le
  découpage du diaporama (une ligne repère posée au curseur ; masquée → la suivante ; dans l'en-tête
  YAML → la première), `allerA` passe aux pages d'un long tableau coupé. Au retour, l'éditeur
  reprend ce que le diaporama a écrit (note de l'orateur, plan). Le menu « Diapositive » ne paraît
  que dans un diaporama (deux diapositives au moins). Tests : `rendu.test.mjs` (rangDe),
  `MiseEnPageDiapositiveTests`. Vu au simulateur Duo : 4/6, le chiffre clé.
- ~~**La conversion en présentation** (1.3) ouvre son résultat dans l'éditeur, pour retoucher avant de
  l'enregistrer.~~ (fait le 10/12/2026) : un bouton crayon « Retoucher dans l'éditeur » à côté de
  « Lancer le diaporama » ; la présentation (fichier temporaire, diapositives masquées marquées)
  s'ouvre dans l'éditeur, puis dans le lecteur, d'où « Enregistrer dans le coffre » ou le
  diaporama. Compilé, **pas vu** au simulateur (il faut Apple Intelligence pour convertir).
- Le découpage est celui de `splitSlides` (`presentation.js`) : un seul découpage, jamais un second
  côté Swift (même règle que pour les notes, voir le commentaire de `avecNote`).

**Repris d'iA Presenter** (analyse de https://ia.net/presenter le 25/11/2026 ; Patrick : « Ok on
fait les 7 ». La septième, les formules, est au point 16, pour tous) :

- **Écrire son discours d'un seul tenant.** Une vue « Texte suivi » de l'éditeur : toute la
  présentation comme un seul texte, ce qui est dit (les notes) en clair, ce qui est montré (les
  diapositives) en retrait et en couleur. On écrit d'abord ce qu'on dira, puis on choisit ce qui
  s'affiche : une ligne passée de « dit » à « montré » sort du commentaire et entre dans la
  diapositive. **Le fichier ne change pas** : diapositives séparées par `---`, notes en commentaire
  `<!-- -->`. Pas de syntaxe à la iA (tabulation pour montrer, `//` pour l'auteur) : nos fichiers
  doivent rester lisibles partout.
  **Fait le 10/12/2026** (option Analytic) : « … » › Diapositive › « Texte suivi… »
  (`TexteSuiviView`) : chaque diapositive, masquées comprises, son texte en retrait, en code et en
  couleur, ses notes en grand dessous ; « Montrer » fait passer la sélection du dit au montré,
  « Dire » l'inverse ; l'aperçu 16:9 suit le champ qui a le focus. `texteSuivi` / `deTexteSuivi`
  (`presentation.js`, même découpage que le plan) réécrivent seulement les diapositives changées,
  en gardant l'en-tête, les lignes du bord et les définitions de la fin ; si le découpage a changé
  entre-temps, rien n'est écrit. Un seul geste annulable dans l'éditeur. Test : `rendu.test.mjs`.
  Vu au simulateur Duo (harnais `OKIA_DIAPO=…|suivi`, `OKIA_SUIVI_ESSAI`) : la note « Suisse »
  passée dans sa diapositive, le reste du fichier identique. **Pas vu** : les boutons Montrer / Dire
  avec une vraie sélection au doigt (le simulateur ne sélectionne pas de façon fiable).
- **La durée estimée.** Pour chaque diapositive et pour le total, tirée du nombre de mots des notes
  (environ 130 mots par minute, à régler), affichée dans le plan des diapositives et au lancement
  (« environ 12 min »). Une diapositive sans notes compte un temps fixe. Quand une répétition existe
  (1.5), ses temps réels passent devant l'estimation.
- **Le temps qui se voit sans chronomètre.** En mode présentateur (et sur la télécommande), une
  barre ou un liseré dont la couleur passe du calme à l'alerte à mesure qu'on approche du temps
  prévu de la diapositive (répétition, sinon estimation), puis du total. Couleurs lisibles par les
  daltoniens (pas seulement vert → rouge), et jamais sur l'écran du public.
- **Le pied de page des diapositives.** Dans « Vos couleurs » : numéro de la diapositive (« 3 / 12
  »), date, texte libre (nom, événement), logo ; chacun activable, masqué sur la diapositive de
  titre. Repris tel quel dans l'export PowerPoint (champs de pied de page du masque), le PDF et le
  polycopié.
- **L'export en images.** Une image PNG par diapositive, dans un dossier ou à partager : 16:9, carré
  ou portrait 4:5 (la diapositive est remise en page, pas rognée), pour un carrousel sur Mastodon
  ou LinkedIn. La photo d'une diapositive existe déjà pour la télécommande : la même capture, en
  pleine définition.
- **Deux variantes du polycopié.** En plus d'une à trois diapositives par page : la diapositive et
  ses notes côte à côte, ou la diapositive et des lignes vides pour que le public prenne des notes.

Ces six-là ne dépendent pas de l'éditeur, sauf la première : la durée, la couleur du temps, le pied
de page, les images et le polycopié peuvent sortir avant lui, dans une 1.6.x.

**Le partage** (décidé par Patrick le 25/11/2026 : « On prend la nouvelle version », après « je
souhaite toucher le plus grand nombre d'utilisateurs ») :

| Pour tous | Option Analytic |
|---|---|
| l'export en images | la vue « Texte suivi » |
| la durée totale estimée, au lancement du diaporama (« environ 12 min ») | la durée de chaque diapositive, dans le plan |
| les formules mathématiques (point 16) | la couleur du temps (mode présentateur, télécommande) |
| | le pied de page (« Vos couleurs ») |
| | les deux variantes du polycopié |

**Avancement** (commencé le 25/11/2026, Patrick : « commence les travaux ») :

- [x] **L'export en images** (pour tous) : diaporama › ⚙ › Export › « Images (PNG)… » ; 16:9
      (1920 × 1080), carré (1440 × 1440) ou portrait 4:5 (1440 × 1800) ; la toile se recompose au
      format (`preparerCapture(i, format)`, classes `okia-format-*`), la photo sort à la largeur
      voulue (`snapshotWidth`). Partage des images sur iPhone et iPad (Photos : permission
      `NSPhotoLibraryAddUsageDescription` ajoutée), dossier à enregistrer sur Mac. Vu au simulateur
      (Duo plié) dans les trois formats ; harnais `OKIA_IMAGES=16:9|carre|portrait`.
- [x] **La durée estimée** : `dureeEstimee()` dans `presentation.js` (130 mots/min, 280 signes/min
      pour le japonais et le chinois, 30 s sans notes, 8 s par page de suite). Pour tous : annoncée
      au lancement (« Durée estimée : ≈ 2 min », 5 s, jamais sur l'écran du public) et dans le
      titre de la vue d'ensemble ; avec l'option : sur chaque vignette. Seulement si le diaporama a
      des notes. Vu au simulateur.
- [x] **Les dispositions du polycopié** : notes dessous, notes à côté, lignes, diapositives seules,
      selon le nombre par page (`DispositionPolycopie`) ; harnais `OKIA_POLYCOPIE_DISPO`. Vu au
      simulateur (deux par page avec les notes à côté, une par page avec les lignes).
- [x] **La couleur du temps** (26/11/2026) : dans la colonne du présentateur, une barre pour la
      diapositive et une pour le total (`JaugeTemps`) ; bleue, jaune aux trois quarts, vermillon
      au-delà avec « +0:12 » (bleu, jaune et vermillon d'Okabe et Ito, et la longueur dit la même
      chose que la couleur). Sur la télécommande, un liseré sous le chronomètre, recalé sur celui
      de l'appareil qui présente (`PaquetTelecommande.prevu`, `ecoule`), même après une pause. Le
      temps prévu : la durée visée de la dernière répétition de ce document, répartie selon les
      notes ; sinon l'estimation tirée des notes ; rien sans notes ni répétition. Vu au simulateur
      (présentateur : bleu puis vermillon ; télécommande : liseré jaune).
- [x] **Le pied de page** (26/11/2026) : « Vos couleurs » › Pied de page : numéro (« 3 / 12 »),
      date du jour, texte libre ; jamais sur la première diapositive. Dans le diaporama avec le
      thème « Ma marque », donc aussi dans les images et le polycopié ; dans l'export PowerPoint,
      en espaces réservés `dt`, `ftr` et `sldNum` (le numéro est un champ). Les thèmes enregistrés
      avant se relisent sans lui. Harnais `OKIA_PIED=numero,date|<texte>`. Vu au simulateur
      (diaporama, image carrée) ; le PowerPoint est produit et son XML valide, **pas encore ouvert
      dans PowerPoint ni Keynote**.
- [x] Le pied de page vu dans le rendu Quick Look du PowerPoint (date, texte, « 2 / 4 ») ; dans
      PowerPoint et Keynote eux-mêmes, pas encore (les deux n'ont pas répondu à l'automatisation).
- [x] **Agrandir le texte des images carrées et portrait** (26/11/2026) : une diapositive courte
      y est agrandie (`zoom`, qui remet le texte en page) au plus grand de 1,5, 1,35 ou 1,2 qui
      tient sans déborder ; jamais à l'écran, en 16:9 ni dans le polycopié. Vu au simulateur.
- [ ] Sur Mac : l'enregistrement du dossier d'images (compilé, pas essayé ; l'app de développement
      ne se lance pas sur le Mac : à essayer avec TestFlight, diaporama › ⚙ › Export › Images).

La règle suivie : lire et faire sortir un document est pour tous (comme les exports PDF, Word,
PowerPoint et ePub) ; préparer et présenter devant un public est dans l'option (comme le mode
présentateur, la répétition, la télécommande, le polycopié et « Vos couleurs »). Les prix restent
bas : pas de hausse ni d'abonnement au motif que l'option vaut plus.

### 1 ter. Écrire avec l'IA de l'appareil

Patrick, 13/11/2026 : « on pourrait utiliser l'ia pour editer les documents. qu'en penses-tu ? »
Oui, à trois règles, celles de la conversion en présentation et des imports :

1. **Sur l'appareil seulement** : le modèle d'Apple Intelligence (Foundation Models), jamais un
   serveur.
2. **L'IA propose, l'auteur décide** : chaque proposition s'affiche en différences (point 3),
   acceptée ou refusée passage par passage. Rien ne remplace le texte sans un geste.
3. **Jamais un fait inventé** : le contrôle de la conversion (`noteVerifiee`, `MoteurRedaction`)
   s'applique. Un chiffre, un nom ou une date absents de la source ou du coffre sont refusés ou
   signalés.

**Pour un document (option Analytic) :**

- **Retoucher une sélection** : plus court, plus clair, plus formel, plus simple, en liste, en
  tableau, corriger l'orthographe.
- **Rédiger depuis des notes** : quelques puces deviennent un paragraphe, sans rien ajouter qui
  n'y soit pas.
- **Les consignes dans le texte** : une ligne `<!-- ia: résumer la section en trois phrases -->`,
  exécutée sur demande. C'est la généralisation de l'import, qui rédige déjà ce que demandent les
  commentaires de relecture. La consigne disparaît une fois la proposition acceptée.
- **Relire** : les répétitions, les phrases trop longues, les incohérences (deux dates pour le même
  fait), les chiffres sans source. Avec la 1.6 (le coffre ouvert, interrogé sur l'appareil) : « ce chiffre ne se trouve
  dans aucun document du coffre ».
- **Titres et chapeau** : proposer un titre, un sous-titre, un résumé d'en-tête.
- **Une formule dite en mots** (Patrick, 25/11/2026 : « Pour l'éditeur on pourra générer du ktex
  par ia ») : « la racine carrée de x au carré plus y au carré », « la somme de i égale 1 à n de
  i » devient `$\sqrt{x^2 + y^2}$`, `$\sum_{i=1}^{n} i$`. Aussi à la voix (1 quinquies), et
  dans l'autre sens : « expliquer cette formule » en une phrase. Voir le point 16.

**Fait le 10/12/2026** (option Analytic, dans le menu « … » de l'éditeur, à côté de « Retoucher la
sélection ») :

- [x] **Rédiger depuis des notes**, **Proposer un titre et un chapeau**, **En formule**,
      **Expliquer la formule** : quatre retouches de plus d'une sélection (`Retouche`), avec la
      même feuille avant / après et la même vérification des chiffres. Le titre prend le niveau de
      la section (un cran sous le titre qui précède) ; la formule s'écrit `$$…$$` quand elle est
      seule sur sa ligne, `$…$` sinon ; son explication suit dans la ligne, ou dessous pour un bloc.
- [x] **Les consignes dans le texte** : « Exécuter la consigne « ia: » » prend celle du curseur
      (sinon la suivante, sinon la première), la rédige d'après sa seule section ; « Remplacer » met
      le texte à la place du commentaire. Les chiffres sont vérifiés contre la section.
- [x] **Relire…** (la sélection, sinon tout le document) : phrases de plus de 35 mots, mot de six
      lettres repris à moins de 12 mots dans le même paragraphe, mot doublé (« que que ») — trouvés
      par le code, hors code, liens, titres, tableaux et en-tête ; puis les **incohérences**
      (deux dates, deux chiffres pour un même fait), cherchées par le modèle sur la sélection ou la
      section du curseur, chacune retrouvée dans le texte. Un appui sélectionne le passage.
- Ce que le code fait autour du modèle est dans `EcritureIA.swift` (consignes et leur section,
  formules, titres, relecture), testé (`EcritureIATests`, 5 tests). Consignes essayées avec `fm`
  (le modèle de l'appareil du Mac) : la consigne générale laissait des notes en liste, elles ont
  la leur.
- Vu au simulateur Duo (harnais `OKIA_RETOUCHE=<passage>|consigne|relire|depuisNotes|…`) : la
  consigne « résumer la section en deux phrases » ; la racine carrée devenue
  `$$\sqrt{x^2 + y^2}$$` ; trois notes en une phrase ; un titre, un sous-titre et un chapeau ;
  l'incohérence « 3 mars / 3 mai » trouvée — avec **une fausse alerte** (« durée et coût »), que
  la feuille donne pour ce qu'elle est (« le modèle peut se tromper »).
- **Pas fait** : « ce chiffre ne se trouve dans aucun document du coffre » ; ces commandes à la
  voix (1 quinquies). **Pas vu** : « Expliquer la formule » au simulateur, le Mac.

**La partie présentation, faite le 10/12/2026** (menu « … › Diapositive », dans un diaporama) :

- [x] **Paragraphe en diapositive** (option Analytic) : la sélection devient un titre et deux à cinq
      puces tirés d'elle seule, et le paragraphe lui-même devient la note de l'orateur (ce qu'on
      dit) ; un `---` est posé avant ou après quand il manque (`DiapositiveIA.bords`).
- [x] **Découper cette diapositive** (pour tous : le code seul, sans modèle) : partagée à peu près
      par moitié entre deux paragraphes ou deux puces, jamais dans un bloc de code ; le titre en
      tête des deux, « … (suite) » sur la seconde ; les notes restent à la première, le repère
      « masquée » sur les deux.
- [x] **Proposer les notes de l'orateur** (option Analytic) : deux à quatre phrases dites, vérifiées
      comme celles de la conversion (`noteVerifiee` : une phrase dont un nombre n'est pas sur la
      diapositive est écartée) ; elles remplacent les notes qu'elle avait.
- [x] **En diagramme** (retouche de la sélection, pour un document aussi) : une liste d'étapes en
      diagramme de flux Mermaid, par le code de l'insertion (`flux`).
- `DiapositiveIA` dans `EcritureIA.swift`, testé (3 tests de plus). Vu au simulateur Duo : la
  coupe des « villes », des notes proposées, le paragraphe du chantier devenu une diapositive à
  quatre puces avec sa note. **Pas vu** : « En diagramme » au simulateur ; les notes proposées
  restent générales sur une diapositive courte (le modèle n'a que la diapositive).

**Pour une présentation (option Analytic) :**

- un paragraphe devient une diapositive ;
- une diapositive trop chargée se découpe en deux ;
- une liste devient un tableau ou un diagramme Mermaid ;
- les notes de l'orateur se proposent pour la diapositive en cours (la conversion le fait déjà
  pour tout un diaporama).

**Les outils d'écriture du système** (Writing Tools d'Apple) arrivent d'eux-mêmes dans une vue
TextKit 2. À vérifier avant de les laisser actifs :

- qu'ils restent sur l'appareil pour nos usages (relire, réécrire, résumer) ;
- que l'extension ChatGPT d'Apple, réglage du système, ne les fait pas sortir de l'appareil.

Si ce n'est pas garanti, `writingToolsBehavior = .none` dans l'éditeur, et nos propres commandes à
la place. La promesse « pas d'IA distante » passe avant.

**Décidé (Patrick, 9/12/2026) : on les laisse actifs.** Les outils d'écriture restent dans
l'éditeur, à côté de nos propres commandes.

**Limites à dire, pas à cacher :**

- le modèle de l'appareil a une petite fenêtre : il travaille section par section, jamais sur un
  long document d'un bloc ;
- sa qualité varie selon les quinze langues : comme aujourd'hui, md Viewer propose une autre langue
  quand Apple Intelligence ne parle pas celle choisie ;
- sans Apple Intelligence (appareil trop ancien, désactivée), les commandes ne s'affichent pas ;
  l'éditeur reste entier.

### 1 quater. Des diagrammes sur demande, depuis une consigne et des données

Patrick, 13/11/2026 : « dans le cadre de l'éditeur de document ou de présentation, on pourra créer
des diagrammes mermaid en donnant des instructions à l'IA et en important des fichiers de
données ». Option Analytic, dans l'éditeur de documents comme dans celui des présentations.

**Le geste :**

- « Insérer un diagramme… » ;
- une consigne : « l'évolution du chiffre d'affaires par trimestre », « les étapes du processus
  décrit dans cette section », « qui dépend de qui » ;
- et, si besoin, une source : un fichier de données (CSV, TSV, Excel, JSON), un tableau du
  document, la sélection, ou la section en cours.

Le diagramme arrive dans l'aperçu ; on le garde, on le retouche par une nouvelle consigne (« en
barres », « seulement 2025 », « en français ») ou à la main dans son bloc ` ```mermaid `. Dans
l'éditeur de présentations, il peut devenir une diapositive à lui seul.

**La règle : le modèle choisit, le code calcule — jamais un chiffre inventé.** Le modèle de l'appareil
est petit et compte mal. Il ne voit donc pas les données entières :

1. md Viewer lit le fichier lui-même : `ImportTableur` sait déjà lire Excel, CSV et TSV ; JSON est
   à ajouter, tableaux d'objets et objets de séries. Il en tire le **schéma** (colonnes, types
   devinés : date, nombre, catégorie) et quelques lignes d'exemple.
2. Le modèle reçoit la consigne, le schéma et l'exemple. Il rend une **spécification**, en sortie
   guidée (`@Generable` de Foundation Models) :
   - le type de diagramme ;
   - les colonnes à prendre ;
   - le regroupement (par mois, par catégorie) et le calcul (somme, moyenne, nombre) ;
   - le filtre, le tri ;
   - le titre et les libellés.
3. Le **code Swift** applique la spécification à toutes les lignes : il regroupe, calcule, trie,
   puis écrit le Mermaid (`xychart-beta` en barres ou en courbes, `pie`, `gantt`,
   `quadrantChart`, `sankey-beta`…). Les chiffres du diagramme viennent du fichier, au calcul
   près.
4. Sous le diagramme, une ligne discrète dit d'où il vient (« données : ventes-2025.xlsx, feuille
   T4, somme de Montant par Mois »), pour qu'on puisse vérifier.

**Les diagrammes de structure** (organigramme, séquence, états, carte mentale, frise `timeline`,
relations entre entités) se tirent d'un texte, pas d'un tableau. Là, le modèle écrit lui-même le
Mermaid, section par section, avec le contrôle des inventions : chaque libellé doit se trouver dans
le texte source, ou être signalé.

**Valider avant de montrer :**

- le Mermaid passe par `mermaid.parse` dans la vue web avant d'être proposé ;
- en cas d'erreur, le message repart au modèle, deux essais au plus ;
- les réparations connues s'appliquent (`reparerXychart`, les dates sans guillemets) ;
- jamais un bloc cassé dans le document.

**À ne pas confondre avec « Un tableau devient un graphique » (pour tous)** : ce point est sans IA,
un geste sur un tableau déjà dans le document, en barres ou en courbes. Les deux partagent le même
code de calcul et d'écriture Mermaid (étape 3) ; on le fait une fois.

**Limites :**

- au-delà de 50 000 lignes, un échantillon, et le diagramme le dit ;
- un fichier Numbers passe par l'export CSV ou Excel (TACHES-1.6.md : on ne lit pas ses
  cellules) ;
- sans Apple Intelligence, la commande ne s'affiche pas ; le graphique d'un tableau reste.

**Les essais :**

- un classeur Excel de ventes ;
- un CSV d'export bancaire, avec des dates au format suisse et des montants à virgule ;
- un JSON d'API ;
- la consigne « organigramme » sur une section de rapport fornews ;
- vérifier chaque chiffre du diagramme contre un calcul fait à la main dans Numbers.

### 1 quinquies. Parler à l'IA

Patrick, 13/11/2026 : « pour le 1.7 on pourra parler à l'IA par la voix ». Option Analytic, dans les
deux éditeurs. Les consignes des points 1 ter et 1 quater se disent au lieu de s'écrire.

**Le geste :**

- un bouton micro dans la barre de l'IA. Tenir pour parler sur iPhone ; toucher pour commencer et
  finir sur iPad et Mac, avec un raccourci clavier ;
- la phrase s'écrit pendant qu'on parle ; on la corrige au clavier si besoin, puis elle part au
  modèle comme une consigne écrite ;
- le contexte est celui du curseur : « ce paragraphe », « cette diapositive », « la section
  précédente » désignent la sélection, ou le bloc où se trouve le curseur ;
- la proposition s'affiche en différences, comme toujours. On l'accepte ou la refuse du doigt, ou
  à la voix : « garde », « annule », « encore plus court ».

**Ce qu'on peut dire, par exemple :**

- « raccourcis ce paragraphe » ;
- « mets ça en liste » ;
- « ajoute une diapositive sur les chiffres de 2025 après celle-ci » ;
- « fais un graphique des ventes par mois avec le fichier ventes.xlsx » (point 1 quater) ;
- « déplace cette diapositive à la fin » ;
- « écris une note de l'orateur pour cette diapositive ».

**Dicter le texte lui-même** : le même bouton, en mode « Dicter », insère ce qui est dit au curseur,
ponctuation comprise. C'est la dictée de md Viewer, sur l'appareil, et non celle du clavier du
système, dont on ne maîtrise pas où elle calcule.

**Sur l'appareil, rien de gardé :**

- la reconnaissance vocale d'Apple (`SpeechAnalyzer`, iOS 26 et macOS 26), modèles téléchargés sur
  l'appareil ; jamais un serveur ;
- l'audio n'est ni enregistré ni gardé : seul le texte reste ;
- le micro ne s'ouvre que pendant le geste, avec l'indicateur orange du système ;
- autorisation du micro et de la reconnaissance vocale demandées à la première utilisation, textes
  en 15 langues.

**Le même socle que l'audio (1.9)** : la transcription des consignes et celle des enregistrements
importés (point 9) partagent le même code. On le fait une fois, dès la 1.7.

**La réponse à voix haute, sur réglage** : la proposition du modèle peut être lue par les voix de
l'appareil (`AVSpeechSynthesizer`). C'est le socle de « La lecture à voix haute », annoncée pour
tous.

**Limites et essais :**

- les langues que `SpeechAnalyzer` reconnaît hors ligne. Pour une langue absente, le bouton ne
  s'affiche pas, ou propose une langue voisine, comme pour Apple Intelligence ;
- le bruit (salle de réunion) et les noms propres : les entités du coffre servent de vocabulaire
  de contexte, si l'API le permet ;
- essais en français, anglais et allemand, sur iPhone, Duo, iPad et Mac, avec des écouteurs et
  sans.

**Fait le 10/12/2026** (le micro de la barre d'édition, « Dicter une insertion », déjà là depuis le
8/12, sert de porte d'entrée) :

- [x] **La phrase devient une commande** (`CommandeVocale`, `EcritureIA.swift`, testé) : reconnue par
      des mots en français, anglais et allemand — le modèle, essayé avec `fm`, classait « écris une
      note de l'orateur » et « remplace Berne par Zurich » en insertions. Dite ou tapée dans
      « Écrire avec Apple Intelligence », une phrase qui n'est pas une insertion ferme la feuille et
      part à l'éditeur ; une phrase nominale (« un tableau de 3 lignes ») ou « écris… » s'insère comme
      avant (Private Cloud Compute compris).
- [x] **Le contexte du curseur** : « cette phrase », « ce paragraphe », « cette section », « cette
      diapositive », « tout le document » ; sans mot, la sélection, sinon le paragraphe du curseur.
- [x] **Ce qu'on peut dire** : les retouches du menu (« raccourcis ce paragraphe », « mets ça en
      liste », « en tableau », « en diagramme », « explique cette formule »…) ; « écris une note de
      l'orateur pour cette diapositive » ; « découpe cette diapo en deux » ; « fais de ce paragraphe
      une diapositive » ; « ajoute une diapositive sur … après celle-ci » (proposée, puis insérée
      après la diapositive du curseur) ; « déplace cette diapositive à la fin / au début » (fait
      tout de suite, annulable) ; et tout le reste (« remplace Rhône par Aar dans ce paragraphe »,
      « traduis cette section en anglais », « mets les chiffres en gras ») part au modèle tel quel
      (`Retouche.libre`, consigne essayée avec `fm`).
- [x] **Répondre à la voix** dans la feuille de la proposition : « garde », « annule », ou une autre
      demande (« encore plus court ») qui retouche la proposition à son tour, le titre la rappelle.
- Vu au simulateur Duo (harnais `OKIA_RETOUCHE=<passage>|dire:<phrase>`, `OKIA_REPONSE`) : Rhône →
  Aar sur le paragraphe du curseur ; la diapositive « Capitales européennes » insérée au bon endroit ;
  le déplacement à la fin ; « encore plus court » relancé.
- **Pas fait** : tenir pour parler sur iPhone (on touche, un silence d'une seconde et demie finit) ;
  le raccourci clavier ; la réponse lue à voix haute ; les entités du coffre comme vocabulaire ;
  « la section précédente » ; les autres langues que fr/en/de passent au modèle telles quelles
  (`libre`) quand un passage est visé. **Pas vu** : avec un vrai micro (le simulateur n'a pas servi
  à dicter), le Mac ; « encore plus court » raccourcit peu un paragraphe déjà serré.

### 1 sexies. Piloter l'éditeur depuis Claude, Codex ou un autre assistant (MCP)

**Le nom : « Atelier »** (Patrick, 10/12/2026 : « Atelier, c'est quelque chose qui va très bien. On
va l'utiliser. »). Même mot en français et en anglais. Il couvre tout ce qu'un assistant écrit dans
le coffre par MCP : retoucher un passage (`mdviewer_update_document`), insérer un bloc
(`mdviewer_insert_markdown`, `mdviewer_insert_mermaid`), créer, mettre à la Corbeille ; demain,
construire un document bloc par bloc. La séance « Construire avec Claude » devient « une séance à
l'Atelier ». Accroche : « Votre assistant travaille dans vos documents, un passage à la fois. Vous
gardez la main. » À décrire dans la documentation du site (Patrick : « quelque chose de très
original »).

Patrick, 13/11/2026 : « est-ce qu'on pourrait mettre à disposition des commandes MCP pour éditer le
document et on utiliserait claude ou codex pour passer les commandes en vocal ». Oui : le serveur
MCP du coffre (TACHES-1.6.md, B et B bis) gagne des commandes qui agissent sur **le document ouvert
dans l'éditeur**. L'assistant est la voix et le raisonnement ; md Viewer exécute, montre et garde la
main. Option Analytic, sur le Mac (là où vit le serveur).

**Premier outil d'écriture, fait le 9/12/2026** (Patrick : « Ajoute l'écriture au mcp », pour
mettre le plan de test dans le coffre de l'iMac) : `mdviewer_create_document` (`title`, `content`)
**ajoute** un nouveau document, rangé comme « Nouveau document » (`coffre md viewer/AAAA/MM/`,
`EditionDocument.creerDansCoffre`). L'assistant ne choisit pas de chemin : les barres obliques du
titre deviennent des espaces, pas de fichier caché, rien hors du coffre ; un nom pris devient
« titre 2.md », aucun document n'est modifié, remplacé ni supprimé ; 5 Mo au plus. Coupé par défaut :
Réglages › Assistants (MCP) › « Autoriser un assistant à ajouter des documents » (15 langues) ;
`mdviewer_vault_info` dit `can_create_documents` et `read_only` (faux quand l'interrupteur est
allumé) ; annotations MCP `readOnlyHint` et `idempotentHint` faux ; le document créé entre au
journal. Essayé au simulateur contre le vrai serveur (port de test `OKIA_MCP_PORT`, Debug) : refus
interrupteur coupé, création, « Essai MCP 2.md », titre piégé `../../.cache/x.md` → « cache x.md »
dans le dossier du mois, titre ou contenu vides refusés, document relu aussitôt par
`mdviewer_get_document`.

**Modifier et supprimer, fait le 9/12/2026** (Patrick : « Écriture, delete, update, création ») :
- `mdviewer_update_document` (`path`, et `old_text` + `new_text`, ou `content` + `etag`) : un passage
  exact et unique remplacé (vide : retiré) — à préférer ; ou le document entier, seulement avec
  l'`etag` que rend maintenant `mdviewer_get_document` (empreinte SHA-256 du texte sans le bloc des
  annotations). Refusé si le document a changé depuis, si des images intégrées disparaîtraient
  (`get_document` les montre en « [image : …] »), ou si le masquage des données est actif
  (les masques remplaceraient les vraies valeurs). Le texte d'avant va dans l'historique des
  versions (sorte `assistant`, « Avant une modification par un assistant ») ; les annotations
  restent (`AnnotationsIntegrees.reporter`).
- `mdviewer_delete_document` (`path`, `etag` facultatif) : à la Corbeille du Mac, jamais effacé ;
  si la Corbeille refuse, rien ne se fait (pas de repli sur un effacement, contrairement à
  `SuppressionDocument`) ; ailleurs que sur le Mac, refusé.
- Second interrupteur, coupé par défaut : « Autoriser un assistant à modifier et supprimer des
  documents » (15 langues) ; `vault_info` dit `can_edit_documents` ; la présentation des réglages
  ne dit plus « En lecture seule » quand l'un des deux est allumé.
- Essayé au simulateur contre le serveur : remplacement d'un passage, passage introuvable ou en
  double refusé, `content` sans `etag` ou avec un `etag` périmé refusé, remplacement qui perdait
  l'image refusé, qui la gardait accepté, passage retiré, chemin hors coffre refusé, interrupteur
  coupé refusé ; 3 versions gardées dans l'historique. **Pas essayé** : la Corbeille elle-même
  (seulement sur le Mac, où je ne lance pas l'app de développement) — à vérifier sur l'iMac.
- Pas fait : renommer ou déplacer un document.

**Coffre en lecture seule, fait le 9/12/2026** (Patrick : « ajouter un réglage dans les options du
Mac serveur : coffre en lecture seule ») : Réglages › Base locale du coffre, sur le Mac (autonome
ou fournisseur). Allumé, ni assistant ni appareil relié n'écrit dans le coffre : les outils
d'écriture des assistants refusent (`vault_info` : `read_only`, `vault_read_only`, `can_*` faux),
comme ceux des appareils (`OutilsAppareils.ecrivent` : document créé, écrit, renommé, modèle,
annotations, balise d'entités). Les deux interrupteurs des assistants sont grisés ; la barre des
menus le dit. L'appareil relié l'apprend par `mdviewer_app_changes` (`read_only`) et l'affiche ; ce
qu'il écrit attend dans sa file et part quand le Mac rouvre. Sur le Mac lui-même, on écrit comme
d'habitude. Essayé au simulateur pour les assistants ; **pas essayé** : le refus côté appareil relié.

**Journal des opérations et auteur des versions, fait le 9/12/2026** (Patrick : « mémoriser des
informations sur l'appareil qui a fait les updates et tenir un log des opérations sur le Mac » ;
« dans le Mac serveur il y a une option pour afficher le log ») :
- `JournalOperations` : chaque écriture venue d'un appareil relié ou d'un assistant (ou son refus),
  avec qui, quoi, quel document, jamais le texte ; JSON Lines dans Application Support, 90 jours,
  5 000 lignes. Réglages › Base locale du coffre › « Journal des opérations » (sur le Mac) :
  liste, « Refus seulement », partage en Markdown, effacer.
- Pas dans le document lui-même (pas d'en-tête `modifie_par`) : le fichier ne change pas pour ça.
- L'auteur suit la version gardée dans l'historique (fichier `.qui` à côté de la version ;
  « Écrit ensuite par … ») : l'assistant tel qu'il se présente, ou le nom de l'appareil
  (`AuteurEcriture`, une TaskLocal posée par le serveur). Nouvelle sorte `appareil` : le texte
  d'avant l'écriture d'un appareil relié, au plus une version toutes les 5 minutes par appareil.
- Essayé au simulateur pour les assistants (journal relu après redémarrage, écran vu) ; **pas
  essayé** : un vrai appareil relié.

**Gel de l'iMac après un ajout par MCP (9/12/2026)** : le plan de test ajouté au coffre de l'iMac
(build 274) pendant que Patrick était dans les Réglages ; md Viewer a répondu encore 3 secondes
(trois relectures du document), puis s'est figé — « Forcer à quitter », sans rapport. Pas reproduit
au simulateur (même document, Réglages puis Assistants ouverts). Cause pas trouvée à la lecture
du code. Fait :
- après une écriture d'un assistant, la liste du coffre est relue en arrière-plan
  (`rafraichirEnArrierePlan`), plus sur le fil principal (`refresh()` y relisait tout le dossier) ;
- `DiagnosticsBlocage` : les rapports de blocage et de plantage que remet le système (MetricKit)
  sont gardés sur l'appareil (Application Support, 30 jours, 20 fichiers) ; Journal des
  opérations › « Partager les rapports de blocage (n) » quand il y en a. Rien ne part sur le réseau.
- **Pas vérifié** : la réception d'un vrai rapport (le système les remet au plus tard le lendemain).
  Si le gel revient, partager le rapport depuis le journal.

**Insérer du Markdown et des diagrammes, fait le 9/12/2026** (Patrick, 13/11 : « insérer dans le
document du code Markdown et des diagrammes mermaid ») : deux outils sur un document du coffre
(`path`), derrière l'interrupteur « modifier et supprimer », par le même chemin d'écriture que la
modification (`ecrireDocument` : coordonné, `etag` facultatif, version d'avant dans l'historique,
annotations gardées, journal « Texte inséré » / « Diagramme inséré » en 15 langues) :
- Où : `after_section` (titre ou numéro du plan : à la fin de la section, sous-sections comprises),
  `after_text` (passage exact et unique : après son paragraphe), `position` start (sous le titre
  du document) ou end (par défaut). Rien d'autre ne bouge que les lignes vides autour du bloc.
- `mdviewer_insert_markdown` (`markdown`) : refusé s'il porte un en-tête YAML, le bloc des
  annotations, `<script>`, `<iframe>`, un attribut `on…=` ou `javascript:` ; chaque bloc
  ```mermaid du texte est validé, un seul cassé et rien n'entre.
- `mdviewer_insert_mermaid` (`code`, `caption` facultative en italique dessous) : les ``` envoyés
  par l'assistant sont retirés ; validé par Mermaid lui-même (`ValidationMermaid` : une page
  WebKit cachée qui charge `galerie-mermaid.html`, donc `render.js` et ses réparations, puis
  `mermaid.parse` ; 10 s au plus, page libérée après une minute). Refusé : le message de Mermaid
  (ligne fautive, ce qui était attendu) revient à l'assistant pour corriger. Un xychart aux
  étiquettes sans guillemets est écrit réparé, pour se dessiner aussi hors de md Viewer.
- Essayé au simulateur contre le serveur : les quatre emplacements, organigramme avec légende,
  xychart réparé, sankey aux noms accentués, ``` retirés ; refusés : diagramme cassé, texte qui
  n'est pas un diagramme, Markdown avec un pie cassé, `onerror=`, `<script>`, en-tête YAML, section
  introuvable, passage en quatre exemplaires, `etag` périmé. Document relu dans le lecteur : les
  diagrammes se dessinent. **Pas essayé** : sur le Mac (iMac), où vit le vrai serveur.

**Les révisions du document, dans le fichier** (Patrick, 10/12/2026 : « Est-ce qu'on pourrait
intégrer dans une zone cachée du document toutes les informations ? », puis « une fois qu'on est sur
le document, on pourrait voir toutes les révisions, date, heure et qui les a faites », « écris le
plan et ensuite code-le ») :
- **Le journal caché** : un commentaire HTML en fin de fichier, `<!-- md-viewer-revisions … -->`,
  juste avant celui des annotations et sur le même modèle (`RevisionsDocument`). Invisible au rendu,
  gardé par tout éditeur Markdown, retiré du texte dès la lecture (`AnnotationsIntegrees.separer`,
  donc ni le lecteur, ni l'éditeur, ni l'analyse, ni la recherche, ni les assistants par MCP, ni les
  exports ne le voient), hors de l'empreinte du document (les annotations gardent leur clé). Chaque
  écriture de l'app le reporte (`AnnotationsIntegrees.reporter`), comme le bloc des annotations.
- **Une révision** : quand (début et fin d'une séance), qui (`assistant` avec son nom tel qu'il se
  présente, `vous` avec le type d'appareil — iPhone, iPad, Mac —, `appareil` relié avec le nom
  donné en le reliant, `externe`), le geste (retouche, ajout, remplacement entier, écriture,
  annulation), la section touchée (le titre au-dessus du changement), le nombre de lignes ajoutées
  et retirées, et pour un assistant le passage d'avant et celui d'après (2 000 caractères chacun au
  plus, jamais une image `data:`) avec sa raison (`reason`, nouveau paramètre facultatif de
  `mdviewer_update_document`, `_insert_markdown`, `_insert_mermaid`). Jamais un nom de personne.
- **Les séances** : dans l'éditeur, une révision par séance (de l'ouverture de l'éditeur à sa
  fermeture : la même ligne s'allonge, son compte de lignes est l'écart depuis l'ouverture), pas une
  par enregistrement ; un appareil relié, une révision tant qu'il écrit à moins de 30 minutes
  d'intervalle (sans compte de lignes). Un assistant : une révision par écriture.
- **Hors de md Viewer** : chaque révision garde l'empreinte du texte qu'elle laisse. À l'écriture
  suivante, si le texte ne correspond plus, une révision « Modifié hors de md Viewer » (date du
  fichier) est ajoutée d'abord ; à l'affichage, la même différence se montre sans rien écrire.
  Ouvrir un document n'écrit jamais dans le fichier.
- **La taille** : 50 révisions au plus, les plus anciennes s'en vont ; les versions complètes
  restent dans l'historique des versions de l'appareil (`HistoriqueEdition`), inchangé.
- **La liste « Révisions »** : un bouton dans la barre du lecteur (document modifiable avec au
  moins une révision). Groupées par jour : heure, qui, geste et section, raison, +n −m. Toucher une
  révision montre le passage d'avant et celui d'après.
- **Annuler ce changement** : pour une révision qui garde ses deux passages, le passage d'après
  (présent une seule fois) redevient celui d'avant ; sinon refusé proprement (« le passage a changé
  depuis »). L'annulation est elle-même une révision.
- **Confidentialité** : le bloc ne sort jamais par un export ni un partage du texte (il est retiré à
  la lecture) ; un passage retiré par un assistant n'est pas gardé dans le journal (« passage
  retiré » seulement) ; « Effacer les révisions » dans la liste. Seul le fichier lui-même, copié
  tel quel, l'emporte.
- **Pas dans ce premier jet** : le changement surligné dans le texte du lecteur, « Comparer avec
  maintenant », un outil MCP qui lit les révisions, la fusion de deux journaux écrits sur deux
  appareils (le fichier le plus récent l'emporte, comme aujourd'hui).
- **Fait le 10/12/2026** : `RevisionsDocument` (bloc, écart ligne à ligne, séances, empreinte,
  annulation ; 11 tests dans `TestsEditeur`), branché sur l'éditeur, les outils d'écriture MCP et
  les écritures d'un appareil relié ; `RevisionsView` (liste, détail, annuler, effacer) dans le
  lecteur, à côté de « Modifier » ; 33 textes en 15 langues. Essayé au simulateur (Duo) contre le
  serveur de test : trois écritures de Claude Code inscrites avec raison et section, le passage
  retiré non gardé, le tableau ajouté annulé depuis la liste (le reste du document intact,
  l'annulation inscrite « Vous, sur iPhone »). **Pas essayé** : une séance de l'éditeur au
  simulateur (couverte par les tests), un appareil relié, une modification faite dans Obsidian puis
  une écriture de md Viewer, « Effacer les révisions », le Mac.
- **L'appareil relié et la simple lecture, le 10/12/2026** (Patrick : « ajouter dans l'application
  cliente ou l'application qui lit la visualisation du journal des modifications ») :
  - l'appareil client recevait bien le journal avec le fichier, mais ne voyait jamais ses propres
    révisions : le Mac les inscrit chez lui, et la copie d'ici, datée comme celle du Mac, n'était
    pas relue. `mdviewer_app_write_document` rend désormais le journal (`revisions`), que l'appareil
    relit et réécrit dans sa copie (`AnnotationsIntegrees.avecJournalRecu`, un bloc illisible ne
    remplace rien) ;
  - « Annuler ce changement » sur l'appareil part au Mac avec l'identifiant de la révision
    (`undo`) : le Mac l'inscrit « Changement annulé » au nom de l'appareil, plus « Écriture » ;
  - un texte écrit ici et pas encore parti n'est pas donné pour « Modifié hors de md Viewer » ;
  - tout document lu depuis un fichier montre ses révisions, même quand l'app ne peut pas l'écrire
    (pièce jointe, fichier d'une autre app, document analysé) : en lecture seule, sans « Annuler »
    ni « Effacer ».
  Un test de plus (le bloc rendu par le Mac se relit, annulation comprise). **Pas essayé** : de bout
  en bout entre le Mac et un appareil (il faut le build des deux côtés), un document en lecture
  seule au simulateur.

**L'éditeur ouvert suit l'Atelier, en direct — fait le 10/12/2026** (Patrick : « Continue le
code ») : quand un assistant écrit par MCP (`mdviewer_update_document`, `mdviewer_insert_markdown`,
`mdviewer_insert_mermaid`) dans le document ouvert dans l'éditeur, ce qui vient d'y être tapé
s'enregistre d'abord (l'`etag` de l'assistant le voit), puis l'éditeur reprend le texte écrit
(`SessionEdition.ouverte`, `reprendreEcritureAssistant`, dans `OutilsMCPCoffre.ecrireDocument`) :
- le passage touché défile en vue et s'éclaire en orange 1,6 s (`EditeurTexte.montrer`) ; l'aperçu
  suit ;
- le curseur de l'utilisateur reste où il était, décalé si le texte a changé avant lui ;
- le bandeau « Claude écrit dans ce document » (nom court du client : Claude, Claude Code, Codex,
  VS Code, GitHub Copilot ; « Un assistant » sinon), 4 s, 15 langues ;
- une frappe pendant l'écriture même : l'enregistrement suivant tombe sur le conflit habituel.
Vu au simulateur Duo (serveur de test, port 5297) : ajout après une section, retouche d'un passage,
ajout en tête, deux lettres tapées juste avant l'écriture gardées. **Pas fait** : l'écriture d'un
appareil relié (`mdviewer_app_write_document`) dans un document ouvert sur le Mac ; les autres
outils `mdviewer_editor_*` et les `mdviewer_slide_*`. **Pas vu** : sur Mac.

**`mdviewer_editor_state` et `mdviewer_open_document` — faits le 10/12/2026**
(`OutilsMCPEditeur.swift`) :
- `mdviewer_editor_state` (lecture) : le document ouvert dans l'éditeur, son chemin, son titre,
  `state` (saved, modified, saving, conflict, error), son `etag` (le même que
  `mdviewer_get_document`), la sélection de l'utilisateur, la section et le paragraphe du curseur ;
  un document hors du coffre est signalé ;
- `mdviewer_open_document` (Atelier allumé) : ouvre un document du coffre dans l'éditeur ; déjà
  ouvert → son état ; un autre ouvert → refusé, l'utilisateur ferme d'abord ;
- la présentation du serveur (`instructions`) les cite.
Vu au simulateur Duo : état vide, ouverture, `etag` égal à celui de `mdviewer_get_document`, refus
d'un second document, un mot sélectionné lu avec sa section. 25 outils.

**L'édition fine dans l'éditeur — faite le 10/12/2026** (`OutilsMCPEditionFine.swift`, 30 outils) :
- `mdviewer_editor_read` : le texte de l'éditeur tel que l'utilisateur le voit (sélection, ligne du
  curseur, section, ou tout par pages de 20 000 caractères), images en « ⟦image N⟧ », avec l'`etag` ;
- `mdviewer_editor_replace` / `mdviewer_editor_delete` : sur la sélection, la ligne du curseur, une
  section entière (titre compris) ou un passage cité (`old_text`), trouvés dans le texte de l'éditeur
  après avoir enregistré la frappe ; écrits avec l'`etag` de ce texte — l'utilisateur tape entre-temps,
  c'est refusé. Les marques d'images doivent rester dans `new_text` ; un retrait qui emporterait une
  image est refusé ;
- `mdviewer_editor_insert` : au curseur dans la ligne, après le bloc du curseur (par défaut), après la
  sélection, au début, à la fin, après une section ou un passage ; vérifié comme
  `mdviewer_insert_markdown` (Mermaid validé) ;
- `mdviewer_editor_undo` : la dernière modification de cet assistant (tout outil d'écriture) depuis le
  lancement (`EcrituresAssistants`, 30 au plus) : le texte d'avant si rien n'a bougé, sinon le passage
  écrit retrouvé une seule fois avec 40 caractères de contexte — la frappe de l'utilisateur ailleurs
  est gardée. Un autre assistant ne l'annule pas (l'utilisateur, si : révisions du document) ;
- le curseur de l'utilisateur pris dans un passage réécrit va à la fin du nouveau texte.
Vu au simulateur Duo : remplacement de la ligne du curseur, insertion après le bloc et au curseur,
section remplacée, passage retiré, cinq annulations de suite → texte identique au départ ; un mot
sélectionné lu puis remplacé ; une lettre tapée ailleurs gardée par l'annulation ; Claude Code refusé
sur l'écriture de Codex ; l'éditeur égal au disque. **Pas vu** : sur Mac. La proposition et ⌘Z :
faits ensuite (ci-dessous).

**Le reste de l'Atelier — fait le 10/12/2026** (Patrick : « Ok termine le code », 39 outils) :
- **les diapositives** (`OutilsMCPDiapositives.swift`) : `mdviewer_slide_insert`, `_update`, `_move`,
  `_delete`, `_hide` écrivent un diaporama diapositive par diapositive, notes de l'orateur comprises,
  par le plan de `presentation.js` (dans JavaScriptCore) — en-tête, définitions d'images et notes
  restent avec leur diapositive ; un `---` dans le texte d'une diapositive est refusé.
  `mdviewer_present` ouvre le document dans l'éditeur et lance le diaporama à la diapositive donnée
  (`_debutsDuPlan`). Vu au simulateur : insertion en deux colonnes avec note, déplacement, masquage,
  refus de la diapositive 99 ; présentation depuis la 4 ;
- **renommer, déplacer** (`mdviewer_move_document`) : nouveau nom, autre dossier du coffre (ni `..`
  ni `:`), refusé si le document est ouvert dans l'éditeur ou si la cible existe ; l'historique des
  versions suit. Vu au simulateur ;
- **une image** (`mdviewer_insert_image`) : SVG (≤ 500 Ko, sans script, `on…=`, `foreignObject`,
  lien externe ni entité) ou PNG/JPEG en base64 (lu par ImageIO, réduit à 2000 px au-delà de 3 Mo),
  avec un texte de remplacement obligatoire ; posée en `![alt][illustration-N]`, sa définition à la
  fin du fichier. Vu : SVG sain inséré, SVG piégé et faux PNG refusés ;
- **un diagramme tiré de données** (`mdviewer_insert_chart`, `OutilsMCPGraphiques.swift`) : CSV,
  TSV, Excel, JSON du coffre ; l'assistant donne la spécification (x, y, sum/average/count/min/max,
  regroupement par jour/mois/trimestre/année, barres/courbe/camembert, tri, limite, filtre), md
  Viewer lit toutes les lignes et calcule — nombres à la suisse (« 1'200.50 »), à la française
  (« 950,25 », « 1 100,00 »), dates ISO et « 14.01.2025 » — puis écrit le Mermaid validé et, dessous,
  la source et le calcul (« somme de Montant par mois de Date (6 lignes, 1 ignorées) »). Les
  valeurs calculées reviennent à l'assistant, pour qu'il les cite sans les inventer. Vu au
  simulateur sur un CSV suisse ;
- tout ajout « à la fin » passe **avant les définitions d'images** de la fin du fichier ;
- **⌘Z de l'éditeur** défait une écriture d'assistant (l'annulation est inscrite à la reprise du
  texte, « Écriture de l'assistant ») ; vu au simulateur (bouton ↶ du Duo) ;
- **une écriture d'un appareil relié** arrive en direct dans l'éditeur ouvert sur le Mac
  (`mdviewer_app_write_document`, comme une écriture d'assistant) — compilé, pas vu ;
- **le PowerPoint en deux colonnes** : une diapositive à repère `<!-- okia:colonne -->` sort en deux
  zones de texte côte à côte sous le titre (`blocksRight`) — compilé, pas vu dans PowerPoint ;
- **tenir pour parler sur iPhone** (1 quinquies) : le micro de la feuille « Écrire avec l'IA »
  écoute tant que le doigt est posé ; une touche brève garde l'ancien geste (fin au silence) ; iPad
  et Mac gardent toucher pour commencer et finir, avec ⇧⌘D — compilé, pas essayé (le micro du
  simulateur) ;
- **« Montrer, puis appliquer »** (Réglages › Assistants (MCP), sous l'autorisation de modifier) :
  dans un document ouvert dans l'éditeur, chaque écriture d'assistant s'affiche d'abord dans une
  carte (ce qui part barré en rouge, ce qui arrive en vert, la raison) ; rien ne s'écrit avant
  « Accepter ». L'assistant attend 50 s ; au-delà, il reçoit « pas encore écrit, ne pas renvoyer »
  et la carte reste : acceptée plus tard, elle s'écrit. `mdviewer_editor_state` dit
  `shows_changes_before_applying`, `proposal`, `last_decision`. Vu au simulateur : accepter,
  refuser (l'assistant reçoit le refus), accepter après le délai.

**Plusieurs assistants sur le même document — 10/12/2026** (Patrick : « Comment gères-tu les accès
concurrents par 2 ou 3 agents simultanément sur un document ») :
- pas de verrou : chaque écriture se fait dans un `NSFileCoordinator` en écriture, sur le texte
  relu à cet instant. Des passages différents passent tous ; le même `old_text` : le premier passe,
  le second est refusé (« ne se trouve pas ») ; un remplacement entier exige l'`etag` ;
- l'éditeur ouvert : les retours d'écriture pouvaient revenir dans le désordre et ramener un texte
  plus ancien. Chaque écriture prend un numéro pendant que le fichier est tenu (`OrdreEcritures`) ;
  l'éditeur écarte une reprise plus ancienne que la dernière vue ;
- la signature : le serveur reconnaissait l'assistant à son User-Agent (sinon le dernier branché),
  deux clients pareils se confondaient. Il donne maintenant un `Mcp-Session-Id` à chaque
  `initialize` et signe les révisions par session ; sans elle, le User-Agent comme avant.
Vu au simulateur Duo : trois clients × 6 insertions, 5 fois, l'éditeur toujours sur le texte du
disque ; deux clients sur le même passage, un seul écrit et c'est lui qui signe ; 50 révisions sur
50 bien signées. Le désordre lui-même n'a pas été reproduit (fenêtre trop étroite).

**À faire avant la sortie** : le site (page MCP, confidentialité) dit « lecture seule » ; à
réécrire, sur « publie ».

**Finitions** (Patrick, 11/12/2026 : « on doit mieux gérer ces noms longs », capture du Duo
replié) :
- **un lien `[[…]]` au nom long** sort de l'écran : dans « Les principaux thèmes du coffre MD
  Viewer », `[[Novembre 2026 en cinq fils : Nvidia sans Huang, Anthropic en Bourse, agents offensifs,
  orbite, gigawatts]]` s'affiche en une seule pastille rose qui ne passe pas à la ligne ; elle file
  sous la colonne de boutons et hors de l'écran, début et fin coupés. Le lien doit revenir à la ligne
  comme du texte (ou être abrégé, nom entier au toucher) ; vérifier aussi les entités, les liens de
  la carte et les titres de la barre.

✅ **Remplacer une image par MCP** (Patrick, 11/12/2026, remarque d'un assistant ; fait le 12/12/2026 :
`mdviewer_replace_image` et `mdviewer_remove_image`, signés, annulables par `mdviewer_editor_undo`,
essai `images` de Tests/MCP) : le serveur MCP
sait insérer une image (`mdviewer_insert_image`), mais ni la remplacer ni la retirer par son
identifiant (`illustration-3`, celui que nomment `mdviewer_get_document` et `mdviewer_get_image`).
Une nouvelle illustration d'ouverture s'est donc ajoutée avant l'ancienne, restée dans la note :
les mises à jour empilent les images. À faire : `mdviewer_replace_image` (ou `replace` dans
`mdviewer_insert_image`), qui garde l'emplacement et la légende de l'image remplacée, et un retrait
par identifiant ; les deux signés et annulables dans les révisions, comme les autres écritures de
l'Atelier. Avancé de la 1.8 (la note « ⏭ 1.8 » de `mdviewer_get_image`, plus haut).

✅ **Nom du fichier illisible, éditeur en nuit** (captures du Duo, 11/12/2026 ; corrigé le 12/12/2026 :
texte et aperçu de jour ou de nuit différents, le titre reste dans la colonne du texte) : texte et aperçu côte à
côte, l'éditeur en nuit et l'aperçu en jour, le nom du fichier de la barre du haut s'écrit en blanc
et déborde sur l'aperçu clair, où il disparaît (« Note de veille — saison d'h… »). Le borner à la
colonne du texte, ou lui donner la couleur de ce qu'il recouvre. Après les captures.

**Avant la soumission de la 1.7** (Patrick, 10/12/2026) :
- **refaire les captures d'écran App Store dans le style de fornews 1.9.1** (« Note dans la todo
  list de refaire les capture d'écran dans le style du fornews 1.9.1 avant la soumission ») : celui de
  `fornews.ai/captures/maquette-style-flit` — fond crème, Nunito, filet orange, un mot d'accent dans
  l'accroche, dimensions d'origine (`1.9.1-appstore/legender_pcc.py`), et les images d'en-tête 21:9 et
  de résultat de recherche 3:2 (`1.9.1-creatives/composer.py`). Fin du « on garde le jeu 1.4 » ;
  montrer l'éditeur, l'Atelier, le Duo déplié ;
- **des tests automatiques de bout en bout par MCP** (idée de Patrick : des données connues en
  entrée → un document créé par MCP → analysé → on doit retrouver les données) : voir la proposition
  du 10/12 — un script qui lance l'app au simulateur sur un coffre neuf (port 5297), joue les
  scénarios et compare ; à lancer avant chaque soumission. **Fait le 10/12** : `scripts/tests-mcp.sh`
  (`Tests/MCP/`), 17 essais en sept phases, 16 passent ; le plan de test de l'iMac marque 🤖 ce
  qu'ils couvrent. Ils ont trouvé et fait corriger deux défauts (l'annulation et l'`etag` après un
  texte finissant par des lignes vides ; « CERN » et les mots seuls perdus quand Wikidata est
  accepté) ;
- **le choix des fiches Wikidata par le contexte du document** (trouvé par l'aller-retour, à
  corriger) : « Lugano » devient le lac (Q14418) au lieu de la ville (Q68), le « Comité international
  de la Croix-Rouge » un bâtiment à Genève (Q29479487), « Henri Dunant » une fiche qui n'est pas une
  personne (il disparaît). Les autres villes sont justes. Regarder `ContexteWikidata.choisir` et
  `ChoixWikidata.candidats` ; l'essai `aller-retour` repassera au vert. **Corrigé le 10/12** : le
  contexte ne départage plus qu'à 2 points d'écart (le même mot, adjectif chez l'un et nom propre
  chez l'autre, valait 1 point de plus) ; une personne trouvée par un alias (« Henry Dunant ») reste
  une personne ; cache des fiches en v6. Tests unitaires `ContexteWikidataTests`, 17/17 aux tests MCP.
- **à tester** : l'accès simultané avec un vrai agent Codex (Patrick, 10/12) — noté dans le plan
  de test. **Automatisé le 11/12** : l'essai `codex` lance `codex exec` (sans la configuration de
  l'utilisateur, jeton par variable d'environnement, bac à sable en lecture seule) qui remplace
  cinq phrases par MCP pendant que la suite en remplace dix autres ; on vérifie les 15, sans
  doublon, et les deux signatures. Sauté (ni vert ni rouge) tant que `codex login` n'est pas fait
  sur le Mac des tests. **Passé le 11/12** (19/19, Codex signe « Codex »). Un passage raté le même
  matin (Henri Dunant manquant, Wikidata à 91 s) n'a pas été reproduit, cache vide ou plein.
- **L'Atelier d'un Mac client** (Patrick, 11/12/2026 : « le serveur dans une armoire », on écrit sur le
  MacBook ; « si un mac est client, il ne peut avoir que le mcp atelier », « il doit s'annoncer comme
  atelier avec fonction d'édition uniquement »). Deux modes : le **Coffre** sur le Mac qui le garde,
  l'**Atelier** sur l'appareil où l'on écrit. Fait pour le 290 : un Mac client ouvre l'Atelier seul
  (7 outils de l'éditeur, « md Viewer — Atelier (édition seule) », ni ressources ni invites, jamais
  par Tailscale) ; l'assistant écrit dans l'éditeur du client, le texte part au Mac du coffre, qui
  l'inscrit au nom de « Claude (MacBook…) » avec passages, section et raison ; les règles des
  assistants sont celles du Mac du coffre (annoncées, et revérifiées par lui). Réglages : « Atelier
  de ce Mac », lignes sous le nom `md-viewer-atelier`. Essais `atelier-client` (deux simulateurs)
  et `assistant-par-appareil`. L'annulation de l'assistant (`mdviewer_editor_undo`) arrive au Mac
  comme une « annulation » à son nom (`assistant_undo` de `mdviewer_app_write_document`, 11/12),
  vérifié dans `atelier-client`.
- **Coffre et Atelier ensemble** (Patrick, 11/12/2026 : « un même claude peut utiliser les 2 modes
  mcp : 1 local et 1 à distance », « on n'accepte que des adresses locales sur la même machine »).
  Fait pour le 291 : le Coffre appelé d'un autre appareil garde toute sa palette, mais dit de préférer
  l'Atelier pour le document ouvert ; l'Atelier dit que le document ouvert devant l'utilisateur, c'est
  lui ; il refuse tout appel qui ne vient pas de ce Mac, et ses réglages ne montrent que son adresse
  locale. Essais `coffre-distant`, `appareil-relie` (le protocole d'un appareil relié de bout en bout)
  et, dans `atelier-client`, la porte fermée par l'adresse du réseau.
- **Masquage et dossiers exclus dans l'éditeur** (11/12/2026, après le 291) : un document ouvert
  dans un dossier exclu n'est ni lu ni écrit par les outils de l'éditeur, ni nommé ; aucune écriture
  d'assistant n'efface une donnée masquée (garde dans `ecrireDocument`, sauf l'annulation) ; un Mac
  client applique les exclusions et le masquage du Mac du coffre (`protection` dans
  `mdviewer_app_changes`). Essai `masquage` étendu, y compris un document exclu ouvert par
  l'utilisateur lui-même dans l'éditeur (crochet `OKIA_RENDER_FILE` + `OKIA_EDITER`) : dit exclu,
  jamais nommé, ni lu ni écrit.
- **L'option Analytic proposée plus souvent** (Patrick, 11/12/2026, sans insister) : sur Mac, sans
  l'option, « Assistants (MCP) » et « Mode serveur » restent dans les Réglages, verrouillés, et mènent
  à la présentation de l'option ; dans le lecteur, un bandeau discret sur un document qui cite au
  moins 8 personnes, lieux et organisations (compté sur l'appareil), au plus une fois par semaine
  (`BandeauAnalytic`). Vu au simulateur (iPad, 28 noms) ; la recherche, l'import et le dossier
  surveillé ouvraient déjà la présentation (`avecOption`). Lignes verrouillées du Mac pas vues.
- **`mdviewer_get_image`** (Patrick, 11/12/2026 : « c'est à réfléchir… », puis « Fais-le pour la
  1.7 ») : aucun outil ne rendait une image d'un document, et la cause des illustrations invisibles
  n'a pu être confirmée que par reproduction. `mdviewer_get_document` nomme désormais les images
  (« [image illustration-3 : texte] ») ; `mdviewer_get_image` rend le code d'un SVG et ce que le
  lecteur en fait (`display` ok / adjusted / broken, `notes`), son rendu avec `preview: true`, ou
  l'image même pour un PNG / JPEG (1 568 px au plus). Lecture seule ; aucune image jointe quand le
  masquage est actif (il ne lit pas dans une image). Essai MCP « images » complété. Remplacer et
  retirer une image : avancé à la 1.7 (« Remplacer une image par MCP », plus bas).
- **Les illustrations de Codex invisibles** (Patrick, 11/12/2026 : « je peux voir la vignette de
  présentation du fichier mais pas les images dans le contenu ») : les SVG d'assistants n'ont souvent
  pas de taille en pixels (`viewBox` seul, `width="100%"`). Dans l'enveloppe du bouton ⤢ (1.7,
  `width: fit-content`), ils tombaient à zéro : la légende et le bouton seuls. La vignette les
  montrait, car `RenduSVG.avecTaille` leur donne une taille. **Corrigé** à la lecture
  (`svgRepare` de render.js) : la taille du `viewBox` ; et le XML que `<img>` refuse (sans
  `xmlns`, `&` nu, `&nbsp;`, `<` nu) réparé. Les documents déjà écrits s'affichent sans être
  réécrits. À l'insertion (`mdviewer_insert_image`), même réparation, et un SVG mal formé refusé
  avec sa ligne. Vu au simulateur, pas sur le document de l'iMac.
- **Les Réglages bloqués sur l'iMac** (Patrick, 11/12/2026, build 293 : « cette situation bloque
  l'app », « je pense que toi, tu as modifié le document plan de test au même moment ») : sur Mac,
  `VaultWatcher` ouvrait toutes les 5 s le document modifié le plus récent, pas seulement un rapport
  nouveau. L'écriture par MCP dans le plan l'a ouvert sous les Réglages ; l'accueil masqué est
  désactivé, et sa feuille avec lui : tout grisé, seul Échap la fermait. **Corrigé** : seul un
  document nouveau s'ouvre de lui-même, jamais quand une feuille, une alerte ou l'éditeur est
  ouvert. Et chaque page des Réglages a son « Fermer ». Compilé pour Mac, pas vu sur l'iMac.
- **l'aller-retour qui ratait une fois sur deux** (11/12) : ni Wikidata ni l'index. Au simulateur,
  `NLTagger` ne trouve aucun nom (pas de modèle de noms) ; la détection passe au repli d'Apple
  Intelligence (le modèle du Mac), qui tirait ses réponses au hasard : le même document gagnait ou
  perdait Henri Dunant d'une analyse à l'autre (« entities_removed: 1 » en relançant), et l'essai
  attendait 90 s une fiche qui ne viendrait pas. **Corrigé** : `NERConstant`, le repli en tirage
  glouton (mêmes consignes et même ancrage que `NERFoundationModels` de fornews, qu'on ne touche
  pas) — 5 passages sur 5 et 15 relances sans écart. Vaut aussi sur un appareil sans modèle de
  noms : une relance ne fait plus apparaître ni disparaître d'entités. ⏭ fornews 2.0 : l'option
  `.greedy` dans `NERFoundationModels`, et le double disparaît.


**Deux chemins pour la même envie, au choix de l'utilisateur :**
- **Parler à l'IA de l'appareil (1 quinquies)** : rien ne sort de l'appareil ; marche sur
  l'iPhone ; modèle plus petit.
- **Piloter par un assistant (ici)** : Claude, Codex, ChatGPT ou Copilot, avec leur propre voix (mode
  vocal de l'app Claude ou ChatGPT sur Mac) ou la dictée du Mac. Ils sont plus puissants, mais le
  texte du document part chez leur éditeur, Anthropic ou OpenAI. C'est le choix de l'utilisateur,
  et md Viewer le montre (bandeau « Claude modifie ce document »).

**Les commandes (lot 4 du serveur MCP)** :

| Outil | Ce qu'il fait |
|---|---|
| `mdviewer_editor_state` | Ce qui est ouvert : chemin, mode (document ou présentation), sélection, bloc du curseur, diapositive en cours, `etag` du texte |
| `mdviewer_open_document` | Ouvre un document du coffre dans l'éditeur (ou en crée un depuis un modèle, point 2) |
| `mdviewer_editor_read` | Le texte de l'éditeur : la sélection, une section, le bloc du curseur, ou tout, paginé |
| `mdviewer_editor_replace` | Remplace un passage, désigné comme les annotations : citation exacte, texte avant et après (robuste aux retouches), ou une section par son titre |
| `mdviewer_editor_insert` | Insère du Markdown : au curseur, après une section, après un passage cité |
| `mdviewer_editor_delete` | Retire un passage désigné de même |
| `mdviewer_editor_undo` | Annule la dernière modification de l'assistant |
| `mdviewer_slides_list` | Les diapositives de la présentation ouverte : rang, titre, masquée, notes |
| `mdviewer_slide_insert` / `_update` / `_move` / `_delete` / `_hide` | Ajouter, réécrire, déplacer, retirer ou masquer une diapositive |
| `mdviewer_slide_set_notes` | La note de l'orateur d'une diapositive |
| `mdviewer_insert_chart` | Un diagramme depuis un fichier de données du coffre et une spécification : **le calcul reste celui de md Viewer** (1 quater), l'assistant ne fournit pas les chiffres |
| `mdviewer_present` | Lance le diaporama, depuis une diapositive (« lance la présentation à la diapo 3 ») |
| `mdviewer_insert_image` | Insère une illustration que l'assistant a produite : SVG ou image PNG/JPEG en base64, rangée dans le document comme les images importées (voir ci-dessous) |
| `mdviewer_insert_markdown` | Insère du Markdown que l'assistant a écrit (titres, listes, tableaux, citations, liens, notes), au curseur, après une section ou un passage cité. Le texte est vérifié avant d'entrer : rendu par `render.js` sans erreur, aucun bloc `md-viewer-annotations`, aucun `<script>` ni attribut `on*=` dans le HTML embarqué |
| `mdviewer_insert_mermaid` | Insère un diagramme Mermaid écrit par l'assistant (organigramme, séquence, Gantt, frise, carte mentale, `xychart`…), en bloc ` ```mermaid `. **Validé avant d'entrer** : `mermaid.parse` dans la vue web, avec les réparations connues (`reparerXychart`). En cas d'erreur, rien n'est écrit, et l'outil rend à l'assistant le message de Mermaid et la ligne fautive, pour qu'il corrige et renvoie ; jamais un bloc cassé dans le document |

Patrick, 13/11/2026 : « il y aura une fonction MCP pour insérer dans le document du code Markdown et
des diagrammes mermaid ». Ce sont les deux commandes d'écriture les plus courantes d'une séance
« Construire avec Claude ». `mdviewer_editor_insert` reste la commande générale ; ces deux-là
ajoutent la vérification propre à leur contenu et un retour d'erreur utile à l'assistant.

Les chiffres d'un diagramme tiré de données passent toujours par `mdviewer_insert_chart`, où
md Viewer calcule (1 quater). `mdviewer_insert_mermaid` est pour les diagrammes de structure et
ceux dont l'assistant a les chiffres d'une source qu'il cite.

**Une illustration de l'assistant, dans le document** (Patrick, 13/11/2026 : « on pourra demander à
claude de générer une illustration et l'intégrer dans le document par MCP (avec notre système de
stockage base64) ») :

- **Ce que l'assistant fournit** :
  - Claude dessine en **SVG**, du code. C'est sa façon de faire une illustration, un schéma, une
    icône, une couverture ;
  - un assistant qui produit des images (ChatGPT, par exemple) fournit un **PNG ou un JPEG en
    base64** ;
  - toujours avec un texte de remplacement, obligatoire (VoiceOver, point 15).
- **Le stockage de md Viewer** : l'image est écrite en `data:` dans le fichier, comme celles des
  imports Word, PDF et PowerPoint. Le document reste un seul fichier, lisible partout :
  - par référence en fin de document, `![texte][illustration-1]`, puis
    `[illustration-1]: data:image/png;base64,…` ;
  - le texte reste lisible dans l'éditeur, où la ligne `data:` est repliée (point 1) ;
  - le code sait déjà les retrouver (`premiereImage` des vignettes, export Word, PowerPoint et
    PDF).
  - Un SVG est rangé en `data:image/svg+xml;base64`, ou en clair s'il est court : les `<svg>` en
    clair sont déjà bornés en largeur (1.5). Les exports le rastérisent comme aujourd'hui.
  - Réglage : « Ranger les images à côté du document » (fichier `.png` ou `.svg` dans un dossier
    `images/`, lien relatif), pour qui préfère des fichiers légers.
- **Contrôles avant d'écrire** :
  - le PNG/JPEG doit se décoder (ImageIO) ; jamais plus de 3 Mo, sinon réduit à 2 000 px de large ;
  - le SVG est **assaini** : ni `<script>`, ni `on*=`, ni `<foreignObject>`, ni lien externe
    (`href` vers http, `@import`) ; jamais plus de 500 Ko ;
  - une légende discrète, réglable, dit d'où vient l'image (« illustration générée par Claude »),
    et l'en-tête YAML le garde (`illustrations: claude`).
- **Dans une présentation** : l'illustration peut devenir une diapositive pleine page, ou
  s'insérer dans la diapositive en cours.
- **Pendant une séance « Construire avec Claude »** : l'illustration apparaît dans l'aperçu dès
  qu'elle est écrite, éclairée comme le reste.
- **À vérifier** : la taille d'un message MCP que Claude Desktop et Codex acceptent pour un
  paramètre base64. Sinon, l'outil prend l'image en plusieurs morceaux
  (`mdviewer_insert_image_chunk`).

**Montrer, puis appliquer :**
- par défaut, chaque commande d'écriture arrive dans l'éditeur **en proposition** : les
  différences surlignées, et « Accepter » ou « Refuser » au clavier, à la souris ou à la voix
  (si l'assistant appelle `accept`) ;
- un réglage « Appliquer directement » pour qui veut enchaîner. Tout se défait alors en un geste
  (`mdviewer_editor_undo`, ⌘Z) ; chaque modification est au journal ;
- une commande sur un texte qui a changé depuis sa lecture (`etag` différent) est refusée, avec le
  nouvel état : l'assistant relit avant de réécrire ;
- le bloc des annotations, l'en-tête YAML (hors `mdviewer_add_tags`) et les images `data:` ne
  sont jamais réécrits par ces commandes. Les annotations suivent le texte (ancrage par citation,
  point 1).

**Voir le document se fabriquer** (Patrick, 13/11/2026 : « au fur et à mesure des prompts dans
claude, on verrait le document se fabriquer dans md viewer »). C'est le cœur de l'expérience :
Claude à gauche, md Viewer à droite, et le document qui pousse à chaque consigne.

- **Une séance « Construire avec Claude »** (ou Codex…) : ouverte par l'assistant
  (`mdviewer_open_document`, `mdviewer_create_document`) ou depuis l'éditeur. Pendant la séance,
  les changements **s'appliquent en direct**, sans proposition à valider, car on construit et on
  regarde. Le mode « proposition » reste celui des retouches d'un document existant.
- **Chaque changement se voit** :
  - l'aperçu défile jusqu'au passage touché ;
  - le texte ajouté s'éclaire brièvement (orange de l'app), le texte retiré s'efface en fondu ;
  - une diapositive ajoutée glisse à sa place dans le plan ;
  - un diagramme apparaît rendu, jamais en code Mermaid brut.
- **Ça avance par morceaux** : les commandes d'écriture acceptent une suite de blocs, et
  l'assistant est invité (description des outils, invite `construire_document`) à écrire section
  par section plutôt qu'en un bloc. Le document se lit au fur et à mesure. Les notifications de
  progression de MCP font avancer un fil « Claude écrit la section 3… ».
- **Le fil de la séance**, en marge :
  - chaque étape avec ce qu'elle a changé (« + section Contexte », « diapositive 4 réécrite », «
    graphique des ventes ») ;
  - toucher une étape y place l'aperçu ;
  - « Revenir ici » défait tout ce qui suit.

  En fin de séance, on garde, ou l'on revient au document d'avant (version gardée par
  `NSFileVersion`).
- **Le bandeau** « Claude construit ce document » pendant la séance, avec « Arrêter » qui coupe
  les écritures de l'assistant. La frappe de l'utilisateur reste possible : ses propres
  modifications passent avant, et une commande sur un passage qu'il vient de toucher est refusée
  (`etag`).
- **Sur les autres écrans** : le fichier est enregistré à chaque étape ; l'iPad ou l'iPhone qui
  l'ont ouvert (coffre iCloud ou partage) le voient se mettre à jour, si le lecteur suit les
  changements du fichier ouvert (`NSFilePresenter` : à vérifier, ou à ajouter). En présentation,
  l'écran du public peut montrer le diaporama qui se construit : une démonstration en soi.
- **La vitesse** : l'animation ne ralentit jamais l'écriture. Au-delà de trois changements par
  seconde, on regroupe l'éclairage.

**La voix, concrètement :**
- **Claude Desktop sur le Mac** (mode vocal ou dictée), branché sur le serveur MCP : « dans le
  deuxième paragraphe, remplace "Q3" par "troisième trimestre" », « ajoute une diapositive de
  conclusion avec trois points », « fais un graphique des ventes par mois depuis ventes.xlsx », «
  lance la présentation ». md Viewer, à côté, montre chaque changement ;
- **Codex CLI ou Claude Code** dans le Terminal, avec la dictée du Mac (touche de dictation) :
  même chose, pour qui travaille déjà dans un terminal ;
- **depuis l'iPhone** : les connecteurs de l'app Claude ou ChatGPT passent par les serveurs de
  leur éditeur, qui ne peuvent pas joindre un Mac sur un réseau privé (Tailscale). Pas de tunnel
  public fourni par nous. Sur l'iPhone, la voix passe par 1 quinquies.

**Pourquoi le serveur et pas l'automatisation de l'interface** : les commandes connaissent le
Markdown, les diapositives, les notes et les annotations. Un assistant qui « clique » dans l'app
casserait le fichier.

**À vérifier :**
- le mode vocal de Claude Desktop et de ChatGPT sur Mac appelle-t-il les outils MCP en cours de
  conversation vocale, ou seulement en texte ?
- la latence d'une commande, de la parole au changement dans l'éditeur ; viser moins de 2
  secondes hors temps du modèle.

### 2. Partir d'un modèle

« Nouveau » propose des modèles :

- document vide ;
- compte rendu de réunion ;
- fiche de lecture ;
- note de veille, à la manière de fornews ;
- diaporama (titre, plan, trois parties, conclusion) ;
- diaporama de rapport.

Les modèles sont des fichiers Markdown livrés avec l'app. On en ajoute à soi en mettant un document
dans un dossier « Modèles » du coffre. Rangé dans le coffre au mois en cours.

- **Fait** (Patrick, 8/12/2026 : « Les modèles » ; `ModelesDocument.swift`) :
  - le « + » de l'accueil (et « Nouveau document » du lecteur) ouvre la liste : **Dans le coffre**,
    document vide, compte rendu de réunion, fiche de lecture, note de veille (les parties d'un
    rapport fornews : synthèse exécutive, acteurs clés, chronologie, points clés, perspectives,
    sources), diaporama (titre, plan, trois parties, conclusion, merci, avec des notes de
    l'orateur en exemple), diaporama de rapport (l'essentiel, les chiffres, constats,
    recommandations, prochaines étapes, sources) ; puis **Mes modèles** ; puis « Ailleurs
    (Fichiers) › » avec la même liste. Sans coffre, la liste mène droit à Fichiers ;
  - les modèles livrés ne sont pas des fichiers mais du texte écrit dans la langue de l'app
    (66 chaînes, 15 langues) ; le titre est daté pour une réunion ou une veille (« Réunion du
    8 décembre 2026 »), l'en-tête `titre` / `date` mis comme pour un document vide. Aucun chiffre
    d'exemple dans les modèles (règle de 1 ter : jamais un chiffre inventé) ;
  - **Mes modèles** : tout document d'un dossier « Modèles » (ou « Templates », celui d'Obsidian,
    ou son nom dans la langue de l'app) n'importe où dans le coffre lu. Les variables d'Obsidian
    sont remplacées (`{{title}}`, `{{date}}`, `{{time}}`, et `{{titre}}`, `{{heure}}`), l'en-tête
    `titre`/`title` et `date` mis au nouveau document, ses autres champs gardés, son bloc
    d'annotations retiré ;
  - **« Enregistrer comme modèle »** dans le menu « … » de l'éditeur : le document, enregistré,
    est recopié dans `coffre md viewer/Modèles/` (nom traduit), sans ses annotations ;
  - relié au coffre du Mac : le Mac crée le document avec le texte du modèle
    (`mdviewer_app_new_document` prend un `text` facultatif) ; « Mes modèles » n'y est pas
    proposé, leurs fichiers étant sur le Mac.
  Essayé au simulateur Duo replié : la liste, un compte rendu créé et ouvert dans l'éditeur, un
  modèle du coffre (« Fiche projet », variables et en-tête remplis, `tags` gardé), le diaporama
  (sept diapositives et leurs notes), « Enregistrer comme modèle » puis le modèle dans la liste.
  Mac compilé, pas essayé. Pas essayés : « Ailleurs (Fichiers) › » avec un modèle, l'appareil
  relié, une autre langue que le français à l'écran.
- **Fait — le fichier prend le nom du titre** (Patrick, 8/12/2026, capture du Duo : une carte
  « It's a mini mac » nommée « Sans titre » dessous, « Attention il y a un titre ») :
  - à « Terminé », un document encore nommé par défaut (« Sans titre », « Sans titre 3 »,
    « Untitled »… dans la langue de l'app) est renommé d'après son titre : le `titre`/`title` de
    l'en-tête, sinon le premier `# ` du texte. Un nom déjà choisi n'est jamais touché ;
  - si l'en-tête dit encore « Sans titre » et que le texte a un `# Titre`, l'en-tête le prend
    aussi (la fiche et la carte de l'accueil le montrent) ;
  - nom de fichier propre (`/` et `:` remplacés, 80 caractères au plus), « Titre 2.md » si le nom
    est pris ; déplacé avec `NSFileCoordinator` (iCloud suit), l'historique des versions suit le
    fichier, les récents de l'accueil aussi ; le lecteur ne propose pas de « retour » vers l'ancien
    nom. Pas pour un document du Mac relié (le Mac garde ses noms).
  Essayé au simulateur Duo replié : « Sans titre 8 » (en-tête « It's a mini mac ») devenu
  « It's a mini mac.md », « Sans titre 9 » (en-tête « Sans titre », `# Ma liste de courses`)
  devenu « Ma liste de courses.md » avec l'en-tête corrigé ; l'accueil montre les deux noms.
  Mac compilé. ⚠️ Un document déjà enregistré avant ce build garde son nom tant qu'on ne le rouvre
  pas dans l'éditeur (il suffit de « Modifier » puis « Terminé »).

### 2 bis. Widgets et contrôle — reporté de la 1.6 (6/12/2026)

Patrick, le 6/12/2026 : « reporte pour la prochaine version ». La 1.6 livre le widget « Point de la
semaine » (`Widget/PointSemaineWidget.swift`, TACHES-1.6.md point 10) ; le reste de la case
« Widgets et contrôles » de la 1.6 vient ici, dans la même extension `Widget` :

- [x] **Un widget du dernier document ajouté dans le coffre** (Patrick, 9/12/2026 : « pas le
      widget du dernier rapport fornews mais le widget du dernier document ajouté dans le coffre ») :
      son titre, ses premières lignes, sa date ; un appui l'ouvre (`mdviewer://coffre/…`). Petit et
      moyen. « Ajouté » = un chemin que l'app n'avait encore jamais vu dans le coffre (UserDefaults
      `okia.widget.documentsConnus`) ; la première fois, le plus récemment modifié. En mode client
      du Mac, la liste du Mac relié.
      Sa vignette est la première page rendue, comme dans le Finder (Patrick, 9/12/2026 : « placer
      le thumbnail du document dans le widget du dernier document ») : `RenduPage`, le moteur de la
      vignette Quick Look, partagé avec l'app — Quick Look appelé depuis l'app rendait la vignette
      texte du système. Un appareil client du Mac, sans le fichier, garde l'aperçu de l'accueil.
- [x] **Un widget des documents récents** : les derniers documents ouverts ; un appui sur l'un
      l'ouvre (`mdviewer://recent?id=`, ou `mdviewer://open?url=` pour un document distant). Petit,
      moyen (3) et grand (5, avec un extrait). Un document disparu est signalé et retiré de la liste.
- [x] **La recherche dans le coffre depuis le Centre de contrôle** : `RechercheCoffreControle`
      (`ControlWidget`) ouvre `mdviewer://recherche`, comme le bouton loupe de l'accueil : sans
      l'option Analytic, c'est l'offre Analytic qui s'ouvre.

L'app publie un instantané (`InstantaneDocuments`, `md-viewer-documents.json` dans le groupe
d'apps, aperçus JPEG dans `md-viewer-vignettes`) à chaque changement des récents ou du coffre ; le
widget ne fait que le lire. Vérifié au simulateur le 9/12/2026 (galerie de widgets, appuis, liens) ;
reste à voir la commande sur un vrai appareil et les widgets sur Mac.

**Le dernier document ajouté** (build 273, Patrick, 9/12/2026 : « il me semble pas » que le widget
donne le dernier) : l'app retenait les noms déjà vus et prenait le plus récemment modifié des
nouveaux — un renommage, une liste du Mac reçue en plusieurs fois ou une annotation réécrite
désignaient un document ancien. Désormais, le plus récent selon sa date à lui (en-tête `date:`,
sinon nom, sinon modification), comme l'accueil ; sans l'option Analytic, l'en-tête des 40 plus
récents est lu directement. Vu au simulateur : un ancien rapport réécrit ne passe plus devant le
rapport du jour.

### 2 ter. AGENTS.md essayé dans les assistants — reporté de la 1.6 (7/12/2026)

Patrick, le 7/12/2026 : « Reporter à la 1.7 ». La 1.6 écrit `AGENTS.md` dans le coffre (réglage
coupé par défaut, popover des réglages du coffre ; TACHES-1.6.md, « Le coffre ouvert à vos
assistants », point A) ; il n'a été vu qu'au simulateur iPad, sur un coffre d'essai.

- [x] **Ouvrir le dossier du coffre dans Claude Code, Codex et VS Code** et voir si chacun lit
      `AGENTS.md` et s'en sert (où sont les documents, les annotations, les diaporamas).
      Patrick, 9/12/2026 : « agents.md cela fonctionne ».
- [x] **Voir le réglage à l'écran** (popover des réglages du coffre), et la mise à jour du fichier
      après une annotation posée à l'écran.

### 2 quater. Notes pour l'assistant, et qui a changé le document (13/12/2026)

Patrick, le 13/12/2026, après l'analyse des concurrents (Twain MD ancre des commentaires pour
l'agent, Mochi.md surligne ce qui a changé) : « Ajoute pour la 1.7. Commence maintenant ».

- [x] **Une note pour l'assistant** : un cinquième outil du mode Annoter (la bulle), posé sur un
      passage comme le stabilo ; la note s'écrit dans `Annotation.note`, donc dans le bloc
      `md-viewer-annotations` du fichier, et voyage avec lui. Orange pointillé à traiter, vert une
      fois traitée ; la toucher ouvre sa fiche (`NoteAssistantView`). Pas dans le diaporama.
- [x] **Par MCP** : `mdviewer_list_notes` (open, done, all ; le passage, la note, l'état) et
      `mdviewer_resolve_note` (une écriture : `can_edit_documents`) qui marque la note traitée dans le
      fichier, avec la réponse et le nom de l'assistant ; les annotations locales et un lecteur
      ouvert suivent (`NotesDuCoffre.suivre`). Les notes se lisent dans le fichier, seul à les garder
      quand l'assistant a déjà réécrit le texte. Essai « notes » de `Tests/MCP/essais.py`.
- [x] **Qui a changé** : le bandeau « Depuis votre lecture… » finit par « · par Claude, vous » (le
      journal des révisions après la dernière lecture) ; « Détails » ajoute la section « Qui a
      changé », avec la raison de chaque révision ; `mdviewer_get_changes` rend `changed_by`.
- [x] **Le rouge et le vert d'un diff** (Patrick : « comme dans le code ») : une note traitée montre
      « Avant » (rouge, barré) et « Après » (vert), tirés des révisions du fichier ou donnés par
      `new_passage` dans `mdviewer_resolve_note` ; la note se rattache au passage réécrit si l'ancien
      a disparu. « Ce qui a changé » : nouveaux en vert « + », retirés en rouge barré « − » ; le compte
      « +3 −1 » des révisions en couleur ; le trait des paragraphes nouveaux vert dans la page
      (`PassageModifie`).
- [x] **La bulle et le compteur** : une petite bulle au bout de chaque passage noté, dans la ligne
      comme un appel de note (orange à traiter, verte traitée ; la toucher ouvre la note) ; en tête
      du document, « 2 notes pour l’assistant à traiter · Voir ».
- [x] Le lecteur relit le document qu'un assistant vient d'écrire par MCP (avis
      `okiaDocumentEcrit`, sans éditeur ouvert dessus) : la retouche, le bandeau « par Claude » et la
      note verte paraissent sans rouvrir le document ; avant, il fallait le rouvrir.
- [x] dot cité avec Claude, Codex et Copilot dans les six textes du coffre par MCP (15 langues) ;
      pas dans ceux de l'Atelier ni d'AGENTS.md (dot n'est pas sur ce Mac et n'ouvre pas de dossier).
- [ ] Sur un vrai appareil : poser une note au Pencil, la faire traiter par Claude ou Codex ; une
      note posée sur l'iPhone relié au Mac.

### 2 quinquies. Le document prompt (13/12/2026)

Patrick, le 13/12/2026 : « Peut-on donner de l'assistance pour les documents où on travaille sur un
prompt ? Suivant les bonnes pratiques. Peut-être un modèle de document et des fonctions d'édition ? »,
puis « On fait maintenant ». Les conseils suivis sont ceux qu'Anthropic et OpenAI publient : le rôle
et le pourquoi, un objectif, les données entre balises et en tête, des consignes numérotées dites en
positif, un format de sortie, des exemples variés, une vérification ; pas de cris en capitales.

- [x] **Un document est un prompt** quand son en-tête porte `type: prompt` (`PromptDocument`) ;
      « Document prompt » dans le menu Document le pose ou l'ôte. `limite:` (en caractères, celle de
      Siri par exemple) est vérifiée.
- [x] **Le modèle « Prompt »** (option, comme les autres modèles) : en-tête `type`, `modele`,
      `limite`, `version` ; rubriques Rôle et contexte, Objectif, Données (`<document>{{document}}`),
      Consignes, Contraintes, Format de sortie, Exemples (`<exemple>`), Vérification ; un commentaire
      de conseil sous chaque rubrique. 15 langues.
- [x] **Vérifier et copier** (pour tous, par le code) : caractères, jetons estimés, la limite en
      barre verte ou rouge ; les variables `{{…}}` à remplir, dans le texte copié seulement ; les
      remarques — rubrique essentielle absente (objectif, format de sortie, exemples, seulement si le
      prompt a des rubriques), balise jamais fermée ou fermée sans ouverture, variable, mots qui crient
      (au-delà de deux), consigne en négatif, consigne en double, longueur au-delà de la limite. Un
      appui sélectionne le passage. « Copier le prompt » ôte l'en-tête et les commentaires.
- [x] **Insérer** (pour tous) : une balise de données, un exemple, une variable `{{nom}}` (le nom
      sélectionné).
- [x] **Retouches du prompt** (option, Apple Intelligence sur l'appareil) : « Plus précis »,
      « Consignes en positif », « Proposer des exemples » (lit tout le prompt ; remplace le bloc
      d'exemple vide du modèle, sinon écrit à la fin de la rubrique Exemples, sinon au curseur ou à la
      fin) et « Version mini » (la longueur visée : ce que le passage doit perdre pour que le prompt
      tienne dans sa limite, au plus les deux tiers ; sans limite, la moitié).
- [x] 10 tests (`PromptDocumentTests`) ; vu au simulateur du Duo : la feuille, les remarques, la
      sélection, les exemples (trois, au format demandé, à la place du bloc vide), la version mini,
      le verrou de l'option. Harnais `OKIA_PROMPT` (debug seulement, refusé à l'archive).
- [x] **Private Cloud Compute pour les retouches du prompt** (Patrick, 13/12/2026 : « propose
      l'option pcc dans les outils d'assistance au prompt ») : une bascule dans le menu Prompt,
      l'option PCC du document (la même que l'écriture par Apple Intelligence), éteinte par défaut.
      Avec elle, un passage jusqu'à 12 000 caractères ; sans réseau ou au-delà du quota, la retouche
      se fait sur l'appareil, et la feuille le dit. Vu au simulateur : « Proposer des exemples » par
      PCC (`useCase=FMFramework.PCC.Public`, aucun repli).
- [ ] Sur un vrai appareil, et sur Mac.

### 2 sexies. La taille des vignettes (13/12/2026)

Patrick, le 13/12/2026 : « Je propose de pouvoir agrandir ou rétrécir la taille des vignettes de
document dans la page principale ou les listes de fichiers. La taille choisie est persistée sur
l'appareil », puis « On devrait pouvoir lire le contenu du document avec une grande vignette ».

- [x] L'accueil : les crans de 70 % à 200 % du Mac (1.4) partout ; sur iPhone et iPad, pincer, ou
      Réglages › « Taille des vignettes » (− et +). Gardée sur l'appareil (`UserDefaults`, pas iCloud).
- [x] La liste des fichiers du coffre : sa propre taille (44 à 176 points), pincer ou le menu de tri.
- [x] Une grande vignette se lit : à partir de 145 %, le texte du document remplit la carte et
      s'efface en bas ; une carte illustrée garde son image en haut. L'extrait va jusqu'à 1 400
      caractères (forme 5 : les aperçus gardés sont refaits). Le titre n'est plus répété dans le texte.
- [x] **La plus petite et la plus grande** (Patrick, 13/12/2026 : « Pour la taille on ajoute 2
      options : min et max ») : le menu « Taille des vignettes » a quatre boutons (la plus petite,
      −, +, la plus grande), dans l'accueil et dans la liste des fichiers (`ReglageTailleVignettes`).
      − et + laissent le menu ouvert. Vu au simulateur du Duo.
- [ ] Sur un vrai appareil (iPhone, iPad, Duo) et sur Mac.

### 2 septies. Le prompt coloré comme un langage (13/12/2026)

Patrick, le 13/12/2026 : « Est-ce qu'il est possible d'avoir une colorisation adaptée au prompt du
style langage de code », « Les 2 » (lecteur et éditeur), puis « On pourrait mettre le texte colorisé
dans la vignette pour les prompts ou les parties de code ».

- [x] Le lecteur : un bloc ```prompt (aussi `prompts`, `llm`, `system-prompt`) a son badge
      « Prompt » et ses couleurs (`coloration.js`) : rubriques, rôles (`System:`, `User:`…),
      balises, `{{variables}}` surlignées, mots qui crient en rouge (la liste de
      `PromptDocument.motsQuiCrient`), commentaires en gris. « Prompt » est dans le choix du langage.
- [x] L'éditeur : un document `type: prompt` prend ces couleurs pendant qu'on écrit, clair et
      sombre ; un bloc ```prompt aussi, dans tout document (`Surligneur.colorerPrompt`).
- [x] La vignette : l'extrait garde les deux premiers blocs de code (huit lignes chacun) et tout un
      document prompt, en chasse fixe et colorés (`ColorationExtrait`) ; les balises n'y sont plus
      retirées. Forme 6 : les aperçus gardés sont refaits.
- [ ] Vu au simulateur Duo (lecteur, éditeur sombre, accueil petit et grand) ; pas vu : l'éditeur
      clair, un bloc ```prompt dans l'éditeur, la liste des fichiers, le Mac, un vrai appareil.
- [x] **Le widget aussi** (Patrick, 13/12/2026 : « Tu colorise aussi dans les widgets ») : l'extrait
      garde ses blocs de code, colorés par `ColorationExtrait` (partagé avec le widget, avec
      `MotsQuiCrient`). Compilé ; pas vu sur l'écran d'accueil du simulateur.

---

### 2 octies. L'aide dans l'app (13/12/2026)

Patrick, le 13/12/2026 (capture du terminal d'assistance d'ok-ia.ch) : « Est-ce qu'on pourrait
intégrer l'assistance en ligne de ok-ia dans l'app mais optimisée pour l'application et qui ne parle
que de md Viewer ? », puis « Pour la 1.7 ».

- [x] **Réservée à l'option Analytic** (Patrick, 13/12/2026 : « L'aide intégrée est possible
      uniquement avec l'option ») : sans elle, la vitrine, puis l'aide après l'achat
      (`BrancheAide`, pour le menu de l'accueil comme pour celui du Mac) ; une ligne dans la vitrine.
- [x] **L'écran** (`AideView`) : menu de la roue dentée de l'accueil › « Aide » ; sur Mac, aussi
      Aide › « Aide de md Viewer » (⌘?). Quatre questions toutes prêtes, la conversation, le compte
      des questions du jour, « Écrire à OK-ia ». Réponse en Markdown simple (gras, code, puces).
- [x] **Ce qui part** : la conversation en cours (12 messages au plus), la langue de l'app et le
      genre d'appareil (`iphone`, `ipad`, `mac`) ; jamais un document. Dit en tête de l'écran et sur
      la page de confidentialité du site.
- [x] **Le serveur** (dépôt du site, `api/main.py`) : `/api/mdviewer-chat`, la base
      `mdviewer-kb.md` seule, les 15 langues de l'app, les gestes de l'appareil. **Euria seul** : pas
      de secours chez Claude, l'app promet que la question reste en Suisse. Son propre quota
      (`aide-app`, 10 par jour). nginx : même garde que le terminal (`X-OKIA-Client`, 20 par minute).
- [x] **La base de connaissances** : une section « La 1.7 « Écrire » » (éditeur, modèles et comment
      les modifier, écrire avec l'IA, document prompt, Atelier, notes pour l'assistant, l'aide).
- [x] Essayé au simulateur du Duo avec un serveur local et un faux Euria (`OKIA_AIDE=1`,
      `OKIA_AIDE_URL`, debug seulement) : la question, la réponse, le compte ; tests et Mac compilés.
- [x] **La version et les noms de l'interface** (Patrick, 13/12/2026 : « Oui corrige ») : une vraie
      question en allemand à Euria répondait que les modèles étaient « encore en test » (la base
      dit la 1.7 en test) et nommait le coffre « Safe » (l'app dit « Ablage »). L'app envoie sa
      version et les noms de son interface dans sa langue (`ClientAide.nomsInterface`) ; le serveur
      les met dans le prompt (OK-ia#793). La question toute prête « … mon coffre ? » reprend le mot
      de l'app (de, es, hi, vi).
- [ ] **Avant la sortie** : publier la PR du site (sinon l'aide répond « ne répond pas »), puis une
      vraie question par Euria depuis un appareil ; l'étiquette de confidentialité de l'App Store
      (« Autre contenu de l'utilisateur », non lié, pas de suivi) à revoir avec Patrick.

### 2 nonies. Illustrer avec Apple Intelligence (13/12/2026)

Patrick, le 13/12/2026 : « Est-ce qu'on a une option pour insérer une illustration svg générée par le
LLM intégré : en haut du document pour tout le texte ou avant ou après le texte sélectionné pour la
génération. Option pcc proposée », puis « Fais l'illustration SVG pour la 1.7 ».

- [x] **« Illustrer avec Apple Intelligence… »** (option Analytic) : bouton Image de la barre, et
      « Illustrer… » dans le menu d'une sélection. Une feuille : l'aperçu, « Une autre proposition »,
      la légende (modifiable), l'emplacement — en haut du document (sous l'en-tête YAML et le titre ;
      elle illustre tout le texte), avant ou après la sélection (elle illustre le passage, lu avec le
      titre du document). Rien n'entre sans « Insérer ».
- [x] **Sur l'appareil, le code dessine** (`DessinIllustration`) : le modèle choisit une scène
      (paysage, montagnes, ville, vagues, réseau, croissance, cosmos, idées), une palette et une
      légende ; huit scènes vectorielles, 1200 × 600, une graine par proposition. Le modèle de
      l'appareil écrit des SVG pauvres : une scène dessinée par le code s'affiche toujours. Sans
      réponse du modèle, la scène vient des mots du texte et la légende de son titre.
- [x] **Avec Private Cloud Compute** (l'option PCC du document, éteinte par défaut) : le modèle
      dessine lui-même ; le SVG est vérifié comme ceux des assistants (pas de script, pas de lien,
      pas d'image, XML bien formé, réparé) ; refusé, sans réseau ou au-delà du quota, la scène se
      choisit sur l'appareil, et la feuille le dit.
- [x] L'image est rangée dans le document (`data:`), avec sa description pour VoiceOver ; la légende
      dessous, en italique. Notée « Apple Intelligence » (ou PCC) dans les révisions. 28 chaînes en
      15 langues. 3 tests (`DessinIllustrationTests`) ; harnais `OKIA_RETOUCHE=<passage>|illustrer`
      ou `|illustrer-haut` (debug). Vu au simulateur du Duo : en haut (montagnes, « Le Cervin, sommet
      alpin majestueux et défiant ») et après une sélection ; l'aperçu, le fichier enregistré.
- [ ] Private Cloud Compute sur un vrai appareil ; sur Mac.

### 3. Comparer deux versions — avancé à la 1.6 (29/11/2026)

- Les différences entre deux documents, ou entre un document et une version précédente : versions
  d'iCloud (`NSFileVersion`), copie gardée lors d'un conflit (point 1).
- Diff par paragraphe, puis par mot dans un paragraphe changé ; ajouts en vert, retraits barrés, en
  texte rendu, pas en Markdown brut.
- Les fenêtres côte à côte existent déjà (Mac, iPad) ; il manque le calcul et la vue.

---

## 1.8 — Le coffre qui veille

### 4. Étiquettes et collections

**16/12/2026** : repris et complété dans TACHES-1.8.md, section « Étiquettes et collections ».

- Les étiquettes vivent dans l'en-tête YAML (`tags: [veille, ia]`), le format d'Obsidian : tout
  éditeur les lit.
- Les poser :
  - depuis l'éditeur (feuille « Propriétés ») ;
  - sans éditeur, depuis le menu d'une carte (même écriture coordonnée).
- Le coffre filtre par étiquette. Une collection est une recherche enregistrée : étiquettes, mots,
  entité, période.

### 5. Les liens entre documents — avancé à la 1.6 (29/11/2026)

**Par un lien `mdviewer://`** (décidé par Patrick le 13/11/2026 : « le lien entre les documents se
fera par un lien de type mdviewer »). L'app déclare déjà ce schéma (`Info.plist`,
`CFBundleURLSchemes`) et le reçoit (`handleIncoming`, routes `open`, `render`, `fichier`, `page`).
Une route s'y ajoute pour les documents du coffre, et le même format sert partout : dans les
documents, dans Mail, Notes ou un terminal, et comme adresse des ressources MCP (TACHES-1.6.md).

**Le format :**

| Lien | Ouvre |
|---|---|
| `mdviewer://coffre/2026/11/rapport.md` | le document, par son chemin dans le coffre |
| `…/rapport.md#chiffres-cles` | à une section (l'ancre du titre, comme le sommaire) |
| `…/rapport.md?diapo=4` | une présentation à sa quatrième diapositive |
| `…/rapport.md?annotation=<id>` | à une annotation, comme la liste des annotations |
| `mdviewer://entite/Q182477` (ou `/entite/Jensen%20Huang`) | la fiche d'une entité du coffre |

Dans un document, c'est un lien Markdown ordinaire :
`[le rapport du 12](mdviewer://coffre/2026/11/rapport.md#chiffres-cles)`.

**Résister aux déplacements** : un chemin casse quand on range un fichier ailleurs. Le lien porte
donc aussi une empreinte courte du document, `?id=` : les 12 premiers caractères de la clé
d'identité (`IdentiteDocument`, sans les commentaires), la même que celle des annotations.
- **Le chemin d'abord.**
- **S'il ne mène à rien**, le document du coffre de même empreinte.
- **À défaut**, celui de même nom de fichier.
- **Sinon**, « Document introuvable », avec « Relier à un document… », comme pour les annotations.

Un lien réparé se réécrit, sur demande, avec le nouveau chemin.

**Créer un lien sans le taper :**
- « Copier le lien md Viewer » dans le menu d'une carte, du lecteur, d'un titre (lien vers la
  section) et d'une annotation ;
- dans l'éditeur, « Lier un document… » : un sélecteur qui cherche dans le coffre (titre, mots,
  entités) et insère le lien ; taper `[[` ouvre le même sélecteur ;
- par MCP : `mdviewer_insert_link` (un document, une section, une entité), et chaque réponse des
  outils donne le lien `mdviewer://` de ses documents, que l'assistant peut recopier tel quel.

**Lire les liens d'Obsidian aussi** : `[[Titre]]` et `[[Titre|texte]]` restent compris (résolus par
nom de fichier), pour les coffres venus d'Obsidian. md Viewer, lui, écrit des liens `mdviewer://`.
Le prix est connu : hors de md Viewer, un lien `mdviewer://` n'ouvre rien ; Obsidian et GitHub le
montrent comme un lien inerte. Au besoin, l'éditeur propose de convertir.

**Rétroliens et graphe :**
- en bas de chaque document, « Cité dans » : les documents qui pointent vers lui, depuis l'index
  du coffre (les liens `mdviewer://` et `[[ ]]` y sont relevés à chaque lecture) ;
- dans l'analyse du coffre, une vue « Liens » : le graphe des documents ;
- par MCP : `mdviewer_get_links`.

**Sécurité** :
- la route `coffre` ne lit **que dans le coffre** : chemin normalisé, sans `..`, refusé s'il sort
  de la racine. C'est la règle de `BoiteAuxLettres` pour `fichier`.
- un lien `mdviewer://coffre/…` venu d'ailleurs (Mail, une page web) ne fait qu'**ouvrir** un
  document. Il n'écrit rien, n'importe rien, ne lance rien ;
- un lien vers un document introuvable ne dit pas ce que contient le coffre.

**Dans la vue web** : `MarkdownWebView` annule aujourd'hui tout lien qui n'est ni `file` ni web ;
les liens `mdviewer://` y seront passés à `handleIncoming`, avec ouverture dans la même fenêtre,
ou une nouvelle sur Mac et iPad avec ⌘ ou un appui long.

### 6. Surveiller un nom — avancé à la 1.6 (29/11/2026)

- Sur la fiche d'une entité, ou depuis une recherche : « Me prévenir ». Le nom est gardé dans le
  stockage clé-valeur d'iCloud, comme l'emplacement du coffre : le même sur tous les appareils.
- À chaque relecture du coffre, y compris en arrière-plan (`BGAppRefreshTask` sur iOS, la
  relecture périodique sur Mac) : un nouveau document qui le mentionne déclenche une notification
  locale. Rien ne sort de l'appareil.
- Le point de la semaine (1.5) les met en tête.

### 7. La frise chronologique — avancé à la 1.6 (29/11/2026)

- Les dates des documents (« le 12 mars 2026 », « en 2019 », « hier » rapporté à la date du
  document), via `NSDataDetector` et `NLTagger`, reliées aux entités de la même phrase.
- Une quatrième vue de l'analyse du coffre, à côté de la semaine, de la liste, de la galerie et de
  la carte ; et une frise par entité sur sa fiche.
- Chaque point de la frise cite sa phrase et ouvre son document à cet endroit.

### 8. Le réseau des entités — avancé à la 1.6 (29/11/2026)

- Qui apparaît avec qui : l'analyse le calcule déjà, sans le dessiner. Un graphe des
  co-occurrences : épaisseur d'un lien selon le nombre de documents partagés, couleur selon le
  genre.
- Toucher un lien : les documents où les deux noms se croisent.
- Dessin en JavaScript dans la vue web (comme la carte), placé hors du fil principal ; au-delà de
  200 nœuds, seuls les plus cités.

---

## 1.9 — De nouvelles sources

### 9. L'audio

- Importer un enregistrement (Dictaphone, réunion, podcast téléchargé) : transcription sur
  l'appareil (framework Speech, `SpeechAnalyzer` d'iOS 26), dans la langue choisie, horodatée.
- Le document obtenu suit le chemin des autres imports : entités, résumé et rapport d'analyse
  proposés (jamais cochés d'avance), rangé dans le coffre.
- Chaque paragraphe garde son temps : le toucher rejoue le passage. Le fichier audio est copié à
  côté du document.
- À vérifier : les langues que `SpeechAnalyzer` couvre hors ligne, et la durée de transcription
  d'une heure d'audio sur l'iPhone.

### 10. EPUB et e-mails

- EPUB : un livre (sans DRM) devient un document Markdown, chapitre par chapitre, avec ses images,
  ouvert dans le mode livre (1.3).
- E-mails `.eml`, par « Ouvrir avec » depuis Mail ou Fichiers : l'en-tête (de, à, date, objet) dans
  le YAML, le corps en Markdown, les pièces jointes Word, PDF et PowerPoint importées et liées.

---

## 2.0 — Présenter partout

### 11. L'Apple Watch en télécommande

- Une app de montre : suivante et précédente (couronne ou toucher), le chronomètre, le rang.
- Une vibration quand une diapositive dépasse le temps prévu à la répétition (1.5).
- Par l'iPhone (`WatchConnectivity`), qui relaie à la télécommande d'aujourd'hui : pas de second
  protocole.

### 12. Présenter à distance par SharePlay

- Pendant un appel FaceTime : « Présenter avec SharePlay ». Chaque participant qui a md Viewer voit
  la diapositive en direct, le pointeur et les dessins compris. Les autres reçoivent la photo de la
  diapositive, comme la télécommande.
- `GroupActivities` : les données passent par FaceTime, pas par un serveur de l'éditeur.
- À vérifier : une app tierce peut-elle rejoindre sans l'avoir ? Sinon, la photo seule.

### 13. Le diaporama traduit pour le public

- Au lancement, « Langue du public » : l'écran du public (second écran, AirPlay, SharePlay) montre
  les diapositives traduites ; le présentateur garde les siennes et ses notes.
- Le framework Translation de la 1.2, sur l'appareil, diapositive par diapositive à l'avance. La
  traduction est gardée avec le document pour les fois suivantes.

### 14. Vidéo et page web autonome

- **Vidéo** : la répétition (1.5) enregistrée avec la voix du micro, les dessins et le pointeur ;
  export `.mp4` en 1080p (`AVAssetWriter`).
- **Page web autonome** : le diaporama en un seul fichier `.html`, images, thème et transitions
  compris. Il s'ouvre dans n'importe quel navigateur, Windows et Linux compris, sans md Viewer ;
  `presentation.js` est déjà autonome dans la vue web.

---

## Pour tous, au fil des versions

### 15. Des descriptions pour VoiceOver

- Les images sans texte de remplacement en reçoivent un, calculé sur l'appareil (Vision pour la
  scène, le modèle de l'appareil pour la phrase) ; gardé, jamais écrit dans le fichier sans
  accord.
- Les diagrammes Mermaid : une description tirée de leur source (« organigramme : A mène à B, puis
  à C ou D »).
- Les diapositives suivent la taille du texte du système en lecture, pas en présentation.
- Revue VoiceOver de tout le parcours : accueil, lecteur, diaporama, télécommande, analyse.

À tenir avec ce qui est déjà annoncé pour tous : le graphique d'un tableau, la lecture à voix
haute, les widgets (TACHES-1.6.md).

### 16. Les formules mathématiques

Repris d'iA Presenter (Patrick, 25/11/2026 : « Ok on fait les 7 »). md Viewer n'affiche pas
aujourd'hui les formules : `$…$` et `$$…$$` restent en clair, dans les documents comme dans les
diapositives.

- Le rendu par KaTeX, embarqué dans l'app (comme Mermaid) : hors ligne, rien n'est chargé du web.
  À vérifier d'abord : `vendor/mermaid.min.js` contient déjà KaTeX (pour les formules des
  diagrammes) ; s'il est exposé, pas de seconde copie.
- La syntaxe habituelle de GitHub et d'Obsidian : `$…$` dans la ligne, `$$…$$` en bloc, et les blocs
  ```` ```math ````. Un `$` de prix (« 5 $ et 10 $ ») ne doit pas devenir une formule : mêmes règles
  que GitHub (pas d'espace juste après le `$` ouvrant ni juste avant le fermant).
- Partout où le Markdown est rendu : lecteur, diaporama, PDF, polycopié, livre. Dans les exports
  Word, PowerPoint et ePub : la formule en image (ou en MathML pour l'ePub), jamais le code brut.
- Pour VoiceOver (point 15) : la formule lue à partir de sa source.
- Pour tous.

**Avancement** (26/11/2026) :

- [x] KaTeX 0.16.25 dans `Web/vendor/katex.min.js` (le paquet npm officiel, empreinte vérifiée,
      licence MIT à côté) : la copie de Mermaid est enfermée dans son paquet, rien n'y est exposé.
      Rendu en MathML, que WebKit dessine lui-même : ni feuille de style ni polices de plus.
- [x] `$…$`, `$$…$$` (en bloc, ou au milieu d'une ligne) et ```` ```math ```` dans `render.js`
      (extensions de marked), donc dans le lecteur et le diaporama. Les prix restent des prix
      (« 5 $ et 10 $ », « $5 à $10 »), le code reste du code, `\$` reste un dollar. Une formule
      que KaTeX refuse reste en clair, en rouge, l'erreur au survol. La source est gardée
      (`data-tex`) ; la traduction et la recherche passent à côté. Vu au simulateur.
- [x] Les exports (26/11/2026) : chaque formule part avec sa source, son MathML et son image
      (`formuleEnImage` : le MathML dessiné par un SVG `foreignObject`, ramené au texte de Word).
      Word : l'image dans la ligne, posée sur la ligne de base (`w:position`), un bloc centré.
      PowerPoint : un bloc devient une image à sa taille (×1,8) ; dans une ligne de texte, la
      formule reste écrite, PowerPoint ne posant pas d'image dans un texte. ePub : le MathML
      (`properties="mathml"`). Une formule cachée ou refusée par KaTeX garde sa source. Vu par
      Quick Look (Word, PowerPoint) ; le XHTML de l'ePub est bien formé.
- [ ] Plus tard : des équations Word natives (OMML), modifiables dans Word ; et dans les lignes de
      texte du PowerPoint.
- [ ] VoiceOver : lit le MathML ; à écouter sur un appareil.

**Écrire une formule par l'IA** (Patrick, 25/11/2026 : « Pour l'éditeur on pourra générer du ktex
par ia ») — dans l'éditeur (1), avec l'option Analytic comme le reste de l'écriture par l'IA
(1 ter) :

- **Décrire, pas coder** : une phrase (« l'intérêt composé sur n années »), et l'IA de l'appareil
  propose le LaTeX ; la formule rendue s'affiche avant d'entrer dans le texte, à côté de sa source,
  modifiable.
- **KaTeX juge** : la proposition est d'abord passée à `katex.renderToString` avec
  `throwOnError`. Une formule que KaTeX refuse n'est jamais insérée : une seconde demande au modèle
  avec l'erreur, puis, à défaut, « Formule non reconnue, à écrire à la main ».
- **Le modèle de l'appareil est petit** : fiable pour les formules courantes (fractions, racines,
  puissances, sommes, intégrales, matrices simples), pas pour une démonstration. Une consigne
  serrée (le LaTeX seul, sans texte autour, seulement les commandes que KaTeX connaît), et des
  exemples dans la consigne.
- **Pas de calcul** : l'IA écrit la formule, elle ne donne pas de résultat chiffré (même règle que
  les diagrammes du point 1 quater : jamais un chiffre de l'IA).
- **Par Claude ou Codex** (1 sexies) : par le serveur MCP du Mac, l'assistant écrit lui-même le
  LaTeX ; le même contrôle par KaTeX s'applique avant l'écriture dans le fichier.
- **Expliquer une formule** : sélectionner une formule d'un document, « Expliquer », une phrase
  qui dit ce qu'elle calcule ; jamais écrite dans le fichier sans accord.

---

## À décider par Patrick

- ~~La répartition ci-dessus~~ **Tout reste dans la 1.7** (8/12/2026, Patrick : « Pour le moment on
  garde tout dans la 1.7. On développe tellement vite ») : pas de 1.7.x ni de report à la 1.8.
  Reste l'ordre : l'éditeur d'abord ?
- ~~Écrire un document : pour tous, ou dans l'option Analytic ?~~ **Pour tous** (13/11/2026).
- ~~Les outils d'écriture du système : les laisser actifs (après vérification) ou les remplacer par
  nos seules commandes ?~~ **On les laisse actifs** (Patrick, 9/12/2026).
- La 2.0 : un nouveau numéro majeur pour « Présenter partout », ou continuer en 1.x ?
- Annoncer ou non ces versions sur la feuille de route publique, et quand.
- ~~Les idées reprises d'iA Presenter (1 bis) : pour tous ou dans l'option Analytic ?~~ Partagées
  (25/11/2026, voir 1 bis). Reste : les sortir avant l'éditeur, dans une 1.6.x ?

## L'aperçu Quick Look

Patrick, 8/12/2026, après l'analyse de Telescopo (TACHES-1.8.md) : « On fait Quick Look ». La barre
d'espace dans le Finder, un document touché dans Fichiers, montrent le Markdown rendu par le moteur
du lecteur — diagrammes Mermaid, formules, tableaux, cases, code — sans ouvrir l'app. Une extension
(`ApercuQuickLook`, `QuickLook/`) qui charge la page du lecteur (`Web`, copiée dans l'extension :
5,6 Mo) et y rend le fichier, au thème OK-ia. Vérifié au simulateur (Fichiers) ; le Finder se
vérifie avec le build TestFlight (pas d'app Mac de développement).

Limites : Quick Look ne donne que le fichier, pas son dossier — une image rangée à côté
(`images/photo.jpg`) ne s'affiche pas ; intégrée (`data:`) ou du web, si. Pas de graphiques de
l'option Analytic (l'extension ne voit pas l'achat). Piège : le lien à QuickLook doit être explicite
(`OTHER_LDFLAGS`), sinon l'extension s'arrête au lancement (SIGTRAP dans `_extensionContextClass`).

## La vignette Quick Look

Patrick, 9/12/2026 : « est-ce que tu arrives à placer le rendu des images dans les vignettes Quick
Look ? » Une seconde extension (`VignetteQuickLook`, `Vignette/`) : l'icône d'un document Markdown,
dans le Finder et dans Fichiers, montre le haut de sa première page rendue — titre, images, tableaux,
diagrammes — au lieu du texte brut (où une image intégrée s'affichait en base64). Vérifié au
simulateur (Fichiers).

Pièges : une page web hors écran ne se dessine pas — sa photo (`takeSnapshot`) sort blanche — d'où
une page tirée en PDF (`createPDF`) puis dessinée. Au simulateur, après une réinstallation, le service
des vignettes (`com.apple.quicklook.ThumbnailsAgent`) garde l'ancienne liste d'extensions et retombe
sur la vignette texte d'Apple : l'arrêter (`kill -9` de son pid, `launchctl list`) et toucher les
fichiers. Une page de 440 points de large : plus large, le texte devient illisible dans la vignette.

Sur Mac (build 272) : le Finder montrait le texte brut avec le 271. L'extension Catalyst y plantait à
chaque vignette — sa fenêtre hors écran demande une NSApplication, qu'une extension n'a pas
(« NSApplication has not been created yet », vu dans le journal). Sans fenêtre, la page ne finit
jamais de charger (essayé au simulateur). D'où une jumelle AppKit (`VignetteQuickLookMac`,
`VignetteMac/`, même identifiant), embarquée sur Mac seulement : en AppKit, la page web se rend
sans fenêtre (essayé hors extension, diagrammes compris). Sur ce Mac, Quick Look prend toujours la
copie de /Applications : l'essai dans le Finder se fait avec le build TestFlight.
