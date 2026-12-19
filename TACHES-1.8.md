# md Viewer 1.8 — idées notées

Rien n'est décidé ni commencé : ce fichier garde les idées de Patrick pour la 1.8, avec ce qu'il
faudra trancher.

**Déjà fait dans la 1.7** (vérifié dans le code le 18/12/2026, sur la remarque de Patrick « il y a des
points qui sont déjà faits dans la 1.7 ») — ne plus les compter dans la 1.8 :
- l'aperçu **Quick Look** dans le Finder et dans Fichiers (cibles `ApercuQuickLook`, `VignetteQuickLook`,
  `VignetteQuickLookMac`) ;
- LaTeX : les délimiteurs `\(…\)` et `\[…\]` ;
- remplacer ou retirer une image par MCP (`mdviewer_replace_image`, `mdviewer_remove_image`) ;
- des Pensées : le cœur (fichiers, mur, accueil Coffre / Pensées, MCP, appareil relié), le papier
  (couleur, grain, ombre, inclinaison), la dictée par Siri (« Note une pensée », `NoterPenseeIntent`,
  le texte en paramètre), les cases à cocher, « Relier à un document… », « En faire un document »,
  les pensées dans le « Cité par » d'un document, la carte d'une pensée dans un document ;
- une tâche laissée à un agent dans une pensée (`mdviewer_list_tasks`, `mdviewer_complete_task`).

**Premier travail de la 1.8** (Patrick, 19/12/2026) : le serveur MCP passé au SDK Swift officiel — voir « Le serveur MCP à jour du protocole ».

**Reste à faire pour la 1.8** : l'écran des nouveautés ; la balise `[REVISIONS]` ; le choix de police (éditeur, documents, pensées) ; le serveur MCP passé au SDK Swift officiel, au plus haut du protocole (2026-07-28, conformité au vert), et les MCP Apps ; ce qui reste des Pensées (widget, regroupement
par sens, liens proposés, ajouter à la fin d'un document, bouton micro) ; les notifications ; les liens
vérifiés ; la sauvegarde ; qui a écrit ce passage ; étiquettes et collections, puis le classement par
modèle ; un lieu dans un document ; l'app de montre ; LaTeX (mhchem, macros, OMML, numéros, `.tex`) ;
de Telescopo, l'export d'un diagramme, le PDF réglable, l'import EPUB, ZenUML ; le relais maillé, si le
nombre d'utilisateurs le justifie.

## Les nouveautés de la 1.8 (à faire pour chaque version)

Décidé le 18/12/2026 : **chaque version a son écran de nouveautés**, comme la 1.7. À la 1.8 :

- `BrancheNouveautes.version` passe à `"1.8"` : l'écran s'ouvre une fois chez chacun, au premier
  lancement de la nouvelle version ;
- `NouveautesView` reprend les nouveautés de la 1.8 : une page illustrée par nouveauté marquante,
  « Pour tous » ou « Option Analytic », puis « Et aussi » pour le reste ;
- les illustrations viennent de la galerie de la version sur ok-ia.ch, dans les 15 langues
  (`OKiaMarkdownViewer/Nouveautes/<langue>/`, anglais à défaut) : les captures légendées se font
  donc **avant** l'écran, et les images de la 1.7 partent (pas d'empilement de versions) ;
- « Nouveautés de la 1.8 » dans Réglages et dans le menu Aide du Mac ; les textes en 15 langues par
  `scripts/ajouter-traductions.py`.

## La liste des révisions dans le document : `[REVISIONS]`

Patrick, 18/12/2026 : « Comme on a maintenant TM pour table des matières, on va ajouter un tag […]
qui indique la liste des révisions qui ont été effectuées, par qui, à quelle heure et quelle date. »

**Pas de balise officielle** : ni CommonMark, ni GFM, ni Obsidian, ni Typora n'en ont une. Les
voisins : l'en-tête de révision d'AsciiDoc (`{revnumber}`, `{revdate}`, une seule révision), les
greffons de MkDocs tirés de Git (`{{ git_revision_date_localized }}`, `{{ git_page_authors }}`), la
macro « Change History » de Confluence. On invente donc, sur le patron de `[TOC]`.

**Ce qui change** (Patrick, 18/12/2026) : aujourd'hui les révisions sont gardées dans le fichier pour un
but technique, cachées ; avec la balise, elles deviennent **visibles dans le document**, là où on la pose.

**Nom retenu : `[REVISIONS]`** (Patrick, 18/12/2026 : « Oui, c'est parfait »), seul sur sa ligne — le même mot en français et en anglais, comme
« Révisions » dans l'app ; lisible tel quel dans un autre éditeur, comme `[TOC]`.

**Ce qui existe déjà** : chaque document garde ses révisions dans le fichier, en fin de texte, dans
un commentaire caché (`RevisionsDocument`, 1.7) : début et fin, qui (vous et le type d'appareil, un
assistant par son nom, un appareil relié par le nom qu'on lui a donné — jamais un nom de personne),
le geste (écriture, retouche, ajout, remplacement, annulation, changement hors de md Viewer), les
sections touchées, les lignes ajoutées et retirées, la raison donnée par un assistant. Il ne manque
que de le montrer à l'endroit de la balise.

À faire :
- **Le rendu** (`render.js`, à côté de `transformTableDesMatieres`) : un tableau Date · Heure · Qui ·
  Quoi · Sections, de la plus récente à la plus ancienne, titré dans la langue du document
  (« Révisions », « Revisions »…), l'icône de l'assistant ou de l'appareil devant « Qui ». Un
  document sans révisions connues : « Aucune révision enregistrée », rien d'inventé.
- **Insérer › Liste des révisions** dans l'éditeur, à côté de la table des matières.
- **Les exports** (PDF, Word, ePub, PowerPoint) : la liste telle qu'elle est au moment d'exporter.
- **MCP et AGENTS.md** : la balise expliquée aux assistants ; elle ne s'écrit que si l'utilisateur la
  demande.
- **Pour tous**, comme `[TOC]`.

À trancher :
- Tout montrer, ou les N dernières (`[REVISIONS 10]`) ; regrouper les séances d'un même jour.
- Montrer les passages avant / après d'un assistant (gardés dans le fichier), ou seulement le résumé.

## Choisir sa police : l'éditeur, les documents, les pensées

Patrick, 18/12/2026 : « note pour la 1.8 de donner un choix de police pour l'éditeur, les documents
et les pensées : ajoute à la roadmap ».

**Ce qui existe** (1.7) : les documents se lisent dans la police du système (`--font-body` de
`style.css`), titres en Nunito embarquée ; l'éditeur écrit dans la police du système, ou en chasse
fixe pour les thèmes « code » (`Surligneur.fonte`, `ThemesEditeur`) ; les pensées, depuis le
18/12/2026, en Noteworthy (`PolicePensees`), pour les distinguer des documents.

À faire :
- **Trois choix dans Réglages › Apparence** : la police de l'éditeur, celle des documents (le
  lecteur, et ce qui en sort : PDF, impression), celle des pensées (mur et éditeur d'une pensée).
- **Les polices proposées** : d'abord celles déjà installées sur iPhone, iPad et Mac, rien à
  embarquer — le système (SF Pro), l'arrondie (SF Pro Rounded), une avec empattements (New York),
  la chasse fixe (SF Mono), et pour les pensées Noteworthy (par défaut), Marker Felt, Chalkboard.
  Ensuite, peut-être, quelques polices libres embarquées (une manuscrite comme Caveat, une lisible
  pour la dyslexie), à peser contre leur poids.
- **Ce qui ne bouge pas** : le fichier reste du Markdown pur, la police n'y est jamais écrite ; un
  document s'ouvre partout pareil. Le japonais, le chinois, le cyrillique, le devanagari prennent
  la police de repli du système quand la police choisie ne les a pas.
- **L'italique et le gras** : une police sans italique (Noteworthy, l'arrondie) montre l'italique
  dans la police du système, penchée, comme les pensées aujourd'hui ; jamais un italique simulé.
- **Un aperçu** dans le réglage : une phrase, un titre, du gras et de l'italique dans la police
  choisie, avant de valider.
- **Pour tous.**

À trancher :
- Une police par thème de l'éditeur, ou un choix indépendant du thème.
- Les titres des documents : garder Nunito, ou suivre la police choisie.
- Les exports Word et ePub : garder leur police à eux, ou reprendre celle des documents.

## Le serveur MCP à jour du protocole (SDK Swift 1.0)

Patrick, 18/12/2026, sur l'annonce du SDK Swift pour MCP en 1.0 (swift.org, 17/12/2026 ;
github.com/modelcontextprotocol/swift-sdk) : « Qu'en penses-tu ? », puis « Oui ajoute ».

**Où en est md Viewer** : un serveur MCP écrit à la main (`ProtocoleMCP.swift`, `ServeurMCPCoffre.swift`,
environ 900 lignes ; 73 outils), aucune dépendance, protocole **2025-03-26** — trois révisions de
retard (2025-06-18, 2025-11-25, 2026-07-28). Claude, Codex, ChatGPT et WebMCP s'en accommodent.

**Ce que dit l'annonce** : SDK officiel, maintenu par la communauté avec Apple ; API stabilisée ;
« Tier 1 » (chaque révision du protocole suivie le jour même) ; 100 % de la suite de conformité
officielle, client et serveur ; Swift 6.2.3, tout en acteurs ; macOS, iOS, iPadOS, visionOS, Linux
(Mac Catalyst pas cité) ; les transports HTTP n'ouvrent pas de socket : l'app garde son serveur et
leur passe les requêtes. Résultats structurés, ressources et modèles d'URI, invites, élicitation,
tâches longues, MCP Apps (`ui://`), interopérabilité avec Foundation Models.

À faire, dans cet ordre :
1. **Passer notre serveur dans la suite de conformité officielle** (github.com/modelcontextprotocol/conformance),
   sans rien migrer : quelques heures, et la liste exacte des écarts.
   **Fait le 19/12/2026** (suite 0.2.0, build 352 au simulateur du Duo, coffre d'essai, port 5297) :
   - **2025-03-26** (notre version) : 1/1, conforme.
   - **2025-11-25** : 38 réussis, 24 échoués. Sur les 24, 17 demandent les outils, invites et
     ressources de démonstration de la suite (`test_simple_text`, `test://static-text`…) : pas des
     manques. Restent `logging/setLevel`, `completion/complete` et `resources/subscribe` (ni
     annoncés ni requis), et `dns-rebinding-protection`, qui attend qu'une `Origin` localhost passe :
     nous refusons toute `Origin`, exprès (pas de page web), c'est plus strict que la spec.
     **Rien d'obligatoire ne manque pour la 2025-11-25.**
   - **2026-07-28** : 41 réussis, 64 échoués. Les vrais manques, tous liés à la nouvelle forme
     sans session : `server/discover` ; chaque requête sans `initialize` (version et capacités dans
     `_meta`) ; `ttlMs` et `cacheScope` sur les listes et `resources/read` ; les codes HTTP (400
     pour une requête invalide, 404 pour une méthode retirée) et les erreurs -32020 à -32022 ;
     -32602 au lieu de -32002 pour une ressource absente ; les allers-retours `input_required`
     (MRTR) pour demander une confirmation.
   - Conclusion : peu d'écarts en 2025-11-25 (monter la version annoncée suffit presque) ; la
     2026-07-28 est un vrai chantier de transport, à faire en gardant `initialize` pour les clients
     d'aujourd'hui — c'est là que le SDK Swift peut faire gagner du temps.
   - Pour rejouer : `npx @modelcontextprotocol/conformance server --url … --spec-version 2025-11-25`,
     avec un relais qui pose le jeton (la suite n'en envoie pas).
2. **Selon le résultat** :
   - peu d'écarts : monter nous-mêmes en 2025-11-25 et ajouter les résultats structurés
     (`outputSchema`, `structuredContent`) ;
   - beaucoup : un essai de migration vers le SDK sur une branche — garder `NWListener` sur Tailscale,
     le jeton et les 73 outils, remplacer le cœur du protocole ; décider sur pièces, avec
     `scripts/tests-mcp.sh` (47 essais) comme filet.
3. **Ce que les révisions récentes nous apporteraient** :
   - l'**élicitation** : une écriture qui demande confirmation en cours d'appel (à rapprocher de
     « voir chaque modification avant qu'elle s'écrive », `shows_changes_before_applying`) ;
   - les **tâches longues**, suivies et annulables (l'analyse du coffre, `mdviewer_run_analysis`).

**Décision de Patrick, 19/12/2026 : « je souhaite qu'on utilise le SDK pour la 1.8 ».** Le cœur du
protocole passe au SDK Swift officiel (github.com/modelcontextprotocol/swift-sdk, 1.0.0 du 16/12/2026) ;
plus de serveur écrit à la main. Vérifié le 19/12 dans son `Package.swift` et son README :
- **Mac Catalyst 18**, iOS 18, macOS 15 au minimum : nos cibles (26.4) passent ;
- **les deux époques servies par le même `Server`** : `initialize` et sessions (2024-11-05 à 2025-11-25)
  et la forme sans session (2026-07-28) — les assistants d'aujourd'hui ne sont pas laissés de côté ;
- à la 2026-07-28 : `server/discover`, en-têtes SEP-2243, `subscriptions/listen`, MRTR avec
  `requestState` scellé, indications de cache, extension des tâches ; **les vues des MCP Apps**
  (SEP-1865) servies ; conformité à 100 % en 2025-11-25 et 2026-07-28 ;
- dépendances tirées par la bibliothèque `MCP` : swift-system, swift-log, swift-crypto, Yams (pas
  swift-nio, réservé aux exemples) — les premières dépendances de l'app ;
- Swift 6.2.3 (Xcode 26.2 ou plus) ; l'intégration Foundation Models demande l'OS 26.

Comment :
1. le paquet ajouté par `project.yml` (XcodeGen, `packages:`), version `upToNextMajor(from: "1.0.0")` ;
2. garder `NWListener` sur Tailscale, le jeton, la protection des assistants et le refus de toute
   `Origin` ; passer au `Server` du SDK chaque requête HTTP reçue (ses transports n'ouvrent pas de socket) ;
3. les 73 outils, les ressources et les invites déclarés au SDK, avec `outputSchema` et annotations ;
4. `scripts/tests-mcp.sh` (47 essais) au vert à chaque étape, puis la suite de conformité ;
5. le client de l'app (`ClientMac`, relève et suivi d'un document) : à décider après le serveur ;
6. le serveur d'exemple `mcp-apps` du SDK comme point de départ des vues de md Viewer.

Ce qui suit reste la liste des buts ; le SDK en apporte l'essentiel.

**Décision de Patrick, 19/12/2026 : « on fait le max dans la 1.8 », MCP Apps comprises.** La 1.8 vise
donc la **2026-07-28** entière, en gardant `initialize` et les sessions pour les clients d'aujourd'hui
(les deux époques détectées par requête, comme la spec le décrit) :
- 2025-11-25 d'abord : version annoncée, résultats structurés (`outputSchema`, `structuredContent`),
  annotations des outils (lecture seule, destructif) ;
- puis la forme sans session : `server/discover`, version et capacités dans `_meta`, `ttlMs` et
  `cacheScope`, en-têtes `Mcp-Method` / `Mcp-Name`, codes HTTP et erreurs -32020 à -32022, -32602
  pour une ressource absente ;
- les allers-retours `input_required` (MRTR) : la confirmation d'une écriture
  (`shows_changes_before_applying`) demandée dans la conversation, au lieu d'une erreur « en attente » ;
- l'extension des tâches (`io.modelcontextprotocol/tasks`) pour l'analyse du coffre ;
- **MCP Apps** (`ui://`), avancées de la 1.9 à la 1.8 : un document rendu — diagrammes, cartes,
  post-it — montré dans la conversation de Claude ou de ChatGPT, par le même `render.js` ; et toutes
  les images (entités, articles, illustrations, formules) passées à la conversation — voir « Toutes
  les images du coffre passées à la conversation » ;
- critère de fin : la suite de conformité au vert pour 2025-11-25 et 2026-07-28 (hors outils de
  démonstration de la suite), et `scripts/tests-mcp.sh` au vert, Claude, Codex, ChatGPT et WebMCP
  essayés.

Plus tard (1.9 ou 2.0) :
- **Foundation Models** : les mêmes outils du coffre pour les assistants (MCP) et pour Apple
  Intelligence sur l'appareil (« Écrire avec Apple Intelligence »).

À vérifier avant toute migration :
- Mac Catalyst (la cible du Mac), pas cité dans l'annonce ;
- les dépendances que tire le SDK : ce serait la première de l'app ;
- le client de l'app (`ClientMac`, la relève et le suivi d'un document) : le garder tel quel ou
  passer au client du SDK (reprises avec attente croissante, `Retry-After`).

## Toutes les images du coffre passées à la conversation (MCP Apps)

Patrick, 19/12/2026 : « Dans la 1.8 : concernant MCP : on mettra en œuvre les apps MCP et les
images de toute sorte pourront être passées au chat Claude ou autre : entité, image d'article,
illustration, formule etc. »

Aujourd'hui (1.7), seule une image **rangée dans un document** (`data:`) passe à l'assistant :
`mdviewer_get_image`, en bloc `image` du résultat (PNG/JPEG réduits à 1 568 px, SVG en code, et en
rendu avec `preview: true`). Le reste, l'assistant ne le voit qu'en texte ou pas du tout.

Pour la 1.8, toute image que md Viewer montre doit pouvoir être donnée à Claude, ChatGPT ou un autre
client, de deux façons :
- **en image** dans le résultat d'un outil (bloc `image`, que tout client lit) ;
- **en vue** dans la conversation, par les MCP Apps (`ui://`), là où le client les affiche.

Les images visées (Patrick a ajouté ensuite « Il y a aussi diagramme mermaid etc » et « Vignette du document ») :
- **la vignette d'un document**, celle de l'accueil et des widgets ;
- **entités** : la photo ou le logo d'une personne, d'une organisation, d'un lieu (ceux de l'analyse
  du coffre, `qid` de Wikidata, comme fornews.ai) ;
- **articles** : l'image d'une carte de lien (article, vidéo, album, publication) et d'une fiche de
  page web ;
- **illustrations** : celles des documents (déjà là), et les images importées (Word, PDF, PowerPoint) ;
- **formules** : le rendu d'une formule KaTeX / LaTeX ;
- et ce que `render.js` dessine : diagrammes Mermaid, graphiques, cartes, diapositives, post-it des
  pensées.

À trancher pendant le travail : un outil par genre ou un seul `mdviewer_get_image` élargi (par
entité, lien, formule, bloc) ; la taille et le poids des images envoyées ; le masquage
(confidentialité), qui retient déjà toute image aujourd'hui ; les droits des images d'articles et
d'entités (montrées à l'utilisateur, pas republiées). Avec le SDK Swift (premier travail de la 1.8),
l'exemple `mcp-apps` sert de départ aux vues.

## Ce que Telescopo fait et md Viewer pas encore

Patrick, 8/12/2026 (analyse de telescopo.app, le concurrent le plus proche : lecteur et éditeur
Markdown pour Mac, iPhone et iPad, Mermaid et ZenUML, LaTeX, IA sur l'appareil, abonnement pour
écrire) : « Ajoute-les. On fait Quick Look ».

1. ✅ **L'aperçu Quick Look** dans le Finder et dans Fichiers : le document rendu, diagrammes et
   formules compris, sans ouvrir l'app. **Fait pour la 1.7** (Patrick : « On fait Quick Look ») —
   voir TACHES-1.7.md.
2. **Exporter un diagramme** en SVG ou PNG.
3. **Un export PDF réglable** : format du papier, orientation, marges, en-têtes et pieds de page,
   sauts de page. Aujourd'hui md Viewer choisit seul A4 ou Letter selon la région.
4. **Importer un EPUB**, et faire des graphiques d'un classeur Excel des diagrammes Mermaid (pas
   seulement leurs tableaux).
5. **Le diagramme ZenUML.** (Les rétroliens, md Viewer les a déjà : « Cité par », au pied du
   document, depuis la 1.6.)

À côté, pour le site : Telescopo a des pages de comparaison (contre Bear, Obsidian, iA Writer,
Ulysses, Typora, VS Code…) et 200 modèles gratuits à télécharger, qui attirent les recherches.

## Ce que Lacuna nous apprend

Patrick, 19/12/2026 (lacunamethod.net : un coffre Obsidian ouvert dans une IA qui interroge sur
les lacunes, n'enseigne que depuis les notes et fait revenir chaque erreur à 3, 10 et 30 jours) :
« est-ce que nous pouvons en tirer des éléments pour la prochaine version », puis « Ajoute à la
1.8 ». Le graphe des étiquettes, tiré de la même page, est dans « Étiquettes et collections ».
Laissé de côté : le tuteur socratique, les questions à choix multiples, la médecine — c'est le cœur
de Lacuna, pas le rôle de md Viewer.

1. **Chercher sous tous les noms** — « DKA » trouve aussi « acidocétose diabétique ».
   - Les autres noms des entités : l'analyse connaît leur identifiant Wikidata (`qid`), donc leurs
     alias, dans les langues de l'app.
   - Les sigles que les notes définissent elles-mêmes : « Acidocétose diabétique (DKA) » relie les
     deux formes dans tout le coffre, sans option.
   - Partout où l'on cherche : la recherche du coffre, `mdviewer_search` (qui dit sous quel nom il a
     trouvé), Siri.
2. **« Le coffre ne le dit pas » devient une lacune notée** — un assistant qui ne trouve pas la
   réponse dans le coffre (les instructions MCP lui demandent déjà de le dire) l'écrit : un outil
   `mdviewer_log_gap` pose une pensée « À documenter », avec la question et la date. Elle se
   referme d'elle-même quand un document du coffre couvre le sujet (la recherche le retrouve), et
   la pensée le dit. Même mécanique que les tâches laissées aux agents.
3. **Une révision active** — « Revoir » (1.6, `RevisionSurlignages`) espace déjà les passages
   surlignés (2, 5, 12, 30, 75, 180 jours), mais on relit seulement.
   - Se souvenir d'abord : le passage masqué, son document et ce qui l'entoure visibles ; toucher
     pour le découvrir.
   - « Je m'en souvenais » ou « Pas du tout » : le prochain retour se rapproche ou s'éloigne, au lieu
     d'avancer toujours. Un passage ne compte comme acquis qu'après deux rappels réussis, des jours
     différents.
   - Honnête : les passages jamais revus, et les documents dont rien n'a été revu, listés à part.
   - Prépare le thème « mémoire » de la 2.0.
4. **Une boîte d'entrée** — le dossier surveillé (1.4, `DossierSurveille`, Mac, option Analytic)
   n'importe que Word, PDF et PowerPoint. Il accepterait aussi les notes (Markdown, texte), et
   proposerait pour chacune un dossier et des étiquettes (avec « Classer les documents par
   modèle ») — proposés, jamais rangés en silence.
5. **Des citations précises et des skills livrés avec le coffre**
   - Un assistant qui répond depuis le coffre cite le document et la section, en lien
     `mdviewer://coffre/<chemin>#<section>` qui ouvre le passage (le lien existe depuis la 1.6) ;
     `mdviewer_search` et `mdviewer_get_document` rendent ce lien tout fait.
   - À côté d'AGENTS.md, des skills pour Claude dans le coffre (`.claude/skills/`) : la revue de la
     semaine, un diaporama tiré d'un document, une réponse depuis le coffre avec citations, la
     relève des lacunes. Les autres assistants reçoivent les mêmes étapes en simples consignes.
6. **Pour le site** — une section « Ce que md Viewer n'est pas » : pas de nuage, pas de compte, pas
   d'abonnement (voir « Prix pour le plus grand nombre »), pas de modèle qui apprend sur vos notes ;
   et sous les captures, « coffre d'exemple aux notes inventées ».

## LaTeX, au-delà des formules

Patrick, 11/12/2026 : « Analyse la possibilité d'intégrer latex dans une prochaine version ».
Rien n'est décidé : l'état des lieux, puis les pistes par ordre de rapport entre l'effort et le gain.

**Ce qui existe déjà** (depuis le 26/11/2026, pour tous) : les formules LaTeX en `$…$`, `$$…$$` et
blocs ```` ```math ````, rendues par KaTeX 0.16.25 embarqué (`Web/vendor/katex.min.js`, rien du
web), en MathML que WebKit dessine et que VoiceOver lit ; une formule fausse reste en clair,
signalée. Les exports : l'ePub garde le MathML ; Word reçoit une **image** de la formule ; le
PowerPoint, sa **source** `$…$` en texte. L'IA écrit une formule dite en mots (`FormuleIA`,
« en formule »). Quick Look (1.7) rend les formules. La lecture à voix haute les **saute**.
Telescopo, Lede et Markify font tous les formules : c'est la parité, pas une différence.

**Les pistes**

1. **Les délimiteurs `\(…\)` et `\[…\]`** — petit, le plus utile. C'est la notation que ChatGPT et
   souvent Claude écrivent. Aujourd'hui marked y voit des caractères échappés : `\(x^2\)` s'affiche
   « (x^2) », la formule est perdue (vérifié le 11/12/2026). Les reconnaître dans `render.js` avant
   marked, comme `$…$`, hors des blocs de code. **Fait le 11/12/2026** (Patrick : « Oui,
   fais-les »), pour le prochain build de la 1.7 : `\(…\)` dans la ligne, `\[…\]` en bloc ; au
   milieu d'une phrase, `\[…\]` n'est une formule que s'il en a l'air (`\[1\]`, `\[sic\]` restent
   des crochets). Vu dans le simulateur. Les consignes aux assistants gardent `$…$`, que lisent
   aussi GitHub et Obsidian.
2. **La chimie et les macros** — petit. L'extension mhchem de KaTeX (`\ce{H2O}`, quelques dizaines
   de Ko) ; un `\newcommand` valable pour tout le document, et des macros dans l'en-tête YAML.
3. **De vraies équations dans Word** (OMML) — moyen, une vraie différence. Une formule exportée
   devient une équation que Word modifie, au lieu d'une image ; de même dans le PowerPoint, qui ne
   reçoit aujourd'hui que la source. Convertir le MathML de KaTeX en OMML (le sous-ensemble courant :
   fractions, racines, indices, sommes, matrices) ; la feuille de style de Microsoft n'est pas à
   reprendre sans vérifier sa licence.
4. **Numéroter et citer les équations** — moyen. KaTeX sait `\tag`, pas la numérotation
   automatique ni `\label` / `\eqref` d'un bloc à l'autre (à vérifier dans la 0.16) : un compteur
   et des liens dans `render.js`.
5. **Exporter en `.tex`** — moyen. Pour qui finit son texte dans Overleaf ou chez une revue : titres,
   listes, tableaux, images, citations, les formules telles quelles. Le format d'export qu'aucun
   concurrent ne propose.
6. **Ouvrir un `.tex`** — moyen à gros. Un convertisseur maison du sous-ensemble courant (sections,
   `\emph`, listes, `tabular`, `equation`, `figure`), comme l'import Word ; ce qu'il ne comprend pas
   reste en bloc de code, jamais perdu. Pandoc ne s'embarque pas sur iOS.
7. **Lire les formules à voix haute** — moyen, du poids. Une formule dite en mots demande un moteur
   (Speech Rule Engine, en JavaScript, plusieurs langues dont le français) : à peser contre sa
   taille.

**À ne pas faire** : compiler un document LaTeX en PDF sur l'appareil, ou dessiner du TikZ. Il
faudrait un moteur TeX (en WebAssembly, des dizaines de Mo, des paquets à télécharger) : trop lourd
pour le gain, et le réseau en plus. Mermaid et les graphiques couvrent déjà les diagrammes.

**Proposition** : 1 et 2 dans une 1.7.x ou au début de la 1.8 ; 3 et 5 font une « 1.8 pour les
étudiants et les chercheurs », avec 4 ; 6 et 7 plus tard, si la demande vient.

## Un relais pour partager le coffre sur un réseau maillé

Patrick, 8/12/2026 : « pour la 1.8, on pourra faire un relai pour partager le coffre sur un réel
réseau mesh » ; « chaque poste connecté pourrait disposer de sa propre copie du coffre mais qui
pourrait être partagé avec un grand nombre de personnes ».

**Condition** (Patrick, 8/12/2026) : le réseau maillé ne se construit que si le nombre
d'utilisateurs le justifie. D'ici là, le partage de machine de Tailscale (ci-dessous) suffit, sans
rien construire côté réseau.

**Pourquoi répliquer** (Patrick, 8/12/2026 : « un système mesh avec coffre répliqué, cela évite la
surcharge sur les machines ») : avec un seul Mac fournisseur, chaque client l'interroge (toutes les
trente secondes, app active) et y télécharge les documents ; la charge du Mac croît avec le nombre
de personnes, et tout s'arrête quand il dort. Répliqué, chaque poste lit sa copie, et un nouveau
document se propage de proche en proche : chaque poste ne sert que quelques voisins.

**Aujourd'hui (1.7)** : un Mac fournisseur sert ses appareils clients par Tailscale ; un client ne
sert personne (son serveur MCP ne démarre pas en mode client, TACHES-1.7.md). Un assistant se
branche directement sur le Mac fournisseur.

**L'idée** : chaque poste garde sa copie du coffre (la base locale du client l'a déjà en partie) et
peut à son tour la servir — à ses assistants, et à d'autres postes. Le coffre se propage de proche
en proche, et reste lisible quand le Mac d'origine dort.

**Le cas d'usage** (Patrick, 8/12/2026 : « une personne demande à son assistant de créer un fichier,
de le placer dans son coffre et chacun pourrait en bénéficier ») : l'assistant écrit un document
(une synthèse, une présentation, selon les prompts du site), le dépose dans le coffre de cette
personne, et le document arrive chez tous ceux qui partagent ce coffre, analysé sur chaque poste.
Le serveur MCP reste en lecture seule : l'assistant écrit le fichier dans le dossier lui-même
(Claude Code, Codex le font déjà), c'est la propagation qui le partage.

**Une première étape sans rien construire côté réseau : le partage de machine de Tailscale**
(Patrick, 8/12/2026 : « Oui, ajoute-le »). Tailscale partage une machine avec une personne d'un
autre compte : invitation par e-mail ou lien, la machine apparaît dans son Tailscale à elle, seule
(pas le reste du réseau). Une machine partagée ne fait que répondre, elle n'ouvre pas de connexion
— c'est le sens de md Viewer, où le client appelle le Mac fournisseur. Donc, en partageant l'iMac :
le MacBook ou l'iPhone d'une autre personne se relie comme client, et son assistant se branche
directement sur l'iMac ; chacun garde son jeton d'appareil, que l'iMac peut retirer.
Limites (documentation Tailscale) : les règles d'accès des deux comptes doivent l'admettre ; le nom
complet (`imac.xxx.ts.net`) est nécessaire d'un compte à l'autre ; pas de Taildrop ; pas de machine
étiquetée (tag) ; le partage déclaratif entre réseaux (alpha) va jusqu'à trois autres réseaux.
**À vérifier, rien n'est essayé** : l'adresse que porte le lien de « Relier un appareil » (`h=`)
doit être joignable depuis l'autre compte (adresse 100.x ou nom complet ?) ; le filtre
`AdressesTailscale.admise` accepte les plages Tailscale (100.64.0.0/10, IPv6 Tailscale) — un
appareil d'un autre compte devrait y entrer, à confirmer sur un vrai partage.
Sources : tailscale.com/docs/features/sharing, …/reference/inviting-vs-sharing,
…/features/declarative-node-sharing.

**À trancher** :

- **Qui écrit ?** Une seule source (le Mac d'origine reçoit les écritures et les annotations, les
  copies ne font que lire) ou plusieurs (alors des conflits à fusionner, comme le conflit
  d'édition de la 1.7, mais entre postes).
- **Qui a le droit de lire ?** Un jeton par poste, donné par qui ? Retirer un poste doit couper
  aussi ceux qu'il a relayés. Avec beaucoup de personnes : des droits par dossier ?
- **Quel réseau ?** Tailscale est déjà un maillage, mais un seul compte (ou le partage de
  machines entre comptes Tailscale) ; au-delà, un vrai mesh sans compte demanderait autre chose.
- **Fraîcheur** : une copie relayée dit de quand elle date ; les marques lu / non lu restent par
  personne (voir la mémoire « coffre pas forcément iCloud »).
- **Chiffrement** : le partage d'ok-ia.ch reste « usage interne à OK-ia pour l'instant ».

## Remplacer une image d'un document (MCP)

✅ Avancé et fait dans la 1.7 (12/12/2026) : `mdviewer_replace_image` (même place, même nom, même
légende) et `mdviewer_remove_image`, plutôt qu'un `replace` dans `mdviewer_insert_image`.

1.7 : `mdviewer_get_image` relit une illustration (code SVG, diagnostic, rendu) ; l'assistant qui
veut la corriger doit encore en insérer une nouvelle. À faire : `replace: "illustration-3"` dans
`mdviewer_insert_image`, qui réécrit la définition `data:` sous le même nom, sans toucher au texte
ni à la légende (une écriture : mêmes autorisations, inscrite dans les révisions).

## Les Pensées : des notes simples, comme des post-it

Patrick, 15/12/2026 : « un nouveau type de note plus simple comme des post-it, qui permet de mettre
simplement des pensées et les retrouver ». Aujourd'hui tout est un document (un titre, un dossier,
l'éditeur) : noter une idée en passant coûte trop, et elle part ailleurs (Notes, un message à soi).

✅ **Le cœur est dans la 1.7** (Patrick, 15/12/2026 : « On fait le coeur dans la 1.7 ») : un fichier par
pensée dans « Pensées/AAAA/MM », l'écriture rapide en mini Markdown sur son papier de couleur (9
couleurs, gras, italique, liste, `[[lien]]`), le mur simple, l'accueil en deux pages Coffre / Pensées
d'un balayage, les outils MCP (`mdviewer_list_thoughts`, `mdviewer_get_thought`,
`mdviewer_create_thought` ; une pensée ne se modifie ni ne se supprime par MCP) et l'appareil relié
(relais par le Mac, file d'attente hors connexion). Faits ensuite dans la 1.7 (builds 325–347,
vérifié le 18/12/2026) : le papier (grain, ombre, inclinaison), la dictée par Siri (« Note une
pensée »), les cases à cocher, « Relier à un document… », « En faire un document », les pensées dans
« Cité par ». Restent pour la 1.8 : le widget des pensées, les regroupements par sens, les liens
proposés pendant qu'on écrit, ajouter une pensée à la fin d'un document, le bouton micro.

Décidé :
- **Un fichier par pensée** (Patrick, 15/12/2026) : un petit `.md` dans un dossier « Pensées » du
  coffre, nommé par sa date (`2026-12-15 08.12.md`), sans titre à choisir ; lisible partout,
  synchronisé comme le reste. Il se relie, se déplace et devient un document plus facilement qu'un
  fichier par jour ; le mur évite de voir le dossier.
- **Par MCP : lire et créer, jamais modifier** (Patrick, 15/12/2026 : « on doit pouvoir gérer les
  pensées par mcp », puis « Lire et créer ») : les assistants lisent, cherchent et citent les pensées,
  et en créent une quand l'utilisateur la leur dicte (« note cette pensée ») — `mdviewer_list_thoughts`,
  `mdviewer_get_thought`, `mdviewer_create_thought`. **La couleur se choisit par MCP** (Patrick,
  15/12/2026 : « On peut choisir la couleur par mcp ») : un nom de la palette (« jaune », « rose
  pastel »…, la liste dans la description de l'outil, en anglais et dans la langue de l'app) ou un
  code `#RRGGBB` ; sans couleur, la dernière utilisée. La lecture rend la couleur de chaque pensée
  (son nom et son code), et `mdviewer_list_thoughts` filtre par couleur. Une pensée créée
  par un assistant porte sa marque (dans l'en-tête et les révisions) et se reconnaît sur le mur. Mais
  aucune ne se modifie ni ne part à la Corbeille par MCP, même celle qu'un assistant a créée : une
  fois écrite, la pensée est à soi. La création suit l'autorisation « créer des documents » du coffre
  (`can_create_documents`) ; l'Atelier d'un appareil client la relaie au Mac du coffre. Un document
  fait à partir de pensées, à la demande, porte la marque de l'assistant dans ses révisions ; les
  pensées restent intactes. (Retour d'un lecteur de r/PKMS, 15/12/2026 : « mon IA peut lire mes
  notes, mais elle n'y écrit jamais » — ici, elle n'y réécrit jamais.)

À faire :
- **Écrire en deux secondes** : un bouton à l'accueil, un widget, une action Siri (« Note une pensée
  dans md Viewer », sur le modèle d'`InsererDansDocumentIntent` ; pas « Apple » dans l'intent), la
  montre de la 1.8 ; le partage d'un texte ou d'un lien depuis une autre app.
- **Un widget des pensées** (Patrick, 15/12/2026 : « Il faut un widget pour les pensées et pour créer
  rapidement une pensée ») : les dernières pensées sur leur papier et leur couleur, une touche en ouvre
  une sur le mur ; un bouton « Nouvelle pensée » dans le widget (et sur l'écran verrouillé, dans le
  Centre de contrôle et sur le bouton Action) qui ouvre une pensée vierge, clavier sorti, sans passer
  par l'accueil. Dans l'extension WidgetCoffre de la 1.7 (catalogue Widget/Localizable.xcstrings).
- ✅ 1.7 pour Siri, reste le bouton micro — **Une pensée dictée** (Patrick, 15/12/2026 : « On doit pouvoir créer une pensée directement par la
  voix ») : l'action Siri prend le texte dit (« Dis Siri, note une pensée dans md Viewer : … ») et
  range la pensée sans ouvrir l'app ; dans l'app, un bouton micro sur une pensée vierge dicte le texte
  (la dictée du système, sur l'appareil). Le paramètre de l'intent est le texte lui-même, demandé par
  Siri s'il manque.
- ✅ 1.7 — **De vrais post-it en papier** (Patrick, 15/12/2026 : « les notes devront vraiment ressembler à un
  post-it en papier, avec une texture de papier et une multitude de couleurs possibles ») : une
  texture de papier (grain léger, fibres, faite par le code — un bruit — plutôt qu'une image, pour
  rester nette à toutes les tailles), une ombre portée, un coin légèrement relevé, une petite
  inclinaison différente pour chacune. Les couleurs : une large palette prête (les jaunes, roses,
  oranges, verts, bleus, violets des vrais blocs, en tons vifs et pastel) et n'importe quelle autre
  au nuancier ; la couleur est gardée dans l'en-tête du fichier (`couleur: "#FCE79A"`), une pensée
  sans couleur prend la dernière utilisée. Le texte reste lisible sur chaque couleur (contraste
  calculé) ; en mode sombre, le papier garde sa couleur, un peu assourdie, sans devenir noir.
- **Une édition minimale : un mini Markdown** (Patrick, 15/12/2026 : « Pour les notes il y aurait des
  possibilités minimales d'édition — mini markdown ») : sur son papier, une pensée s'écrit avec le
  **gras**, l'*italique*, les listes à puces, le lien vers un document (`[[Titre]]`) et les liens web
  — et rien d'autre : ni titres, ni tableaux, ni images, ni diagrammes, ni blocs de code, ni cases à
  cocher (voir « Jamais »). Une petite barre au-dessus du clavier (G, I, liste, lien) et les
  raccourcis du clavier (⌘B, ⌘I) ; le texte reste du Markdown pur dans le fichier. Le post-it
  l'affiche mis en forme ; ce qui dépasse (un `#` collé d'ailleurs, un tableau) reste du texte tel
  quel, sans casser la pensée. Pour aller plus loin, « En faire un document » ouvre l'éditeur complet.
- **Deux pages à l'accueil : Coffre et Pensées** (Patrick, 15/12/2026, sur une capture de l'accueil
  du Duo replié : « Pour les pensées on affichera 2 options : coffre et pensées. On peut passer
  d'un à l'autre horizontalement ») : en haut de l'accueil, un choix à deux segments « Coffre » et
  « Pensées » ; un balayage horizontal passe de l'une à l'autre, comme des pages côte à côte (le
  segment suit). « Coffre » est l'accueil d'aujourd'hui (récents, documents du coffre) ; « Pensées »
  est le mur. Le choix est gardé d'un lancement à l'autre. Sur le Duo replié, le segment tient dans
  la barre du haut, à côté d'« Analyse », et la colonne de droite garde ses boutons ; le « + » de la
  colonne crée un document sur « Coffre », une pensée sur « Pensées ». ⚠️ Le balayage horizontal ne
  doit pas gêner celui des diapositives ni le geste de retour du système (bord gauche) : seulement
  sur l'accueil, pas dans un document ouvert.
- **Le mur** : ces post-it du plus récent au plus ancien, la recherche — y compris par le sens —,
  le tri ou le filtre par couleur, et les étiquettes de la 1.8. Une pensée s'ouvre en grand, toujours
  sur son papier, et s'écrit là, pas dans l'éditeur des documents.
- **Rassemblées par le sens** (Patrick, 15/12/2026 : « les pensées pourront être rassemblées dans le
  même contexte sémantique ») : sur le mur, une vue « Par sujet » regroupe les pensées qui parlent de
  la même chose, chaque tas sous un nom court ; sur une pensée ouverte, « Pensées proches ». Le
  regroupement est une vue : il ne déplace aucun fichier, n'écrit rien dans les pensées et ne crée
  aucun lien (une pensée reste à soi). Les tas se refont quand une pensée arrive.
  - ⚠️ Mesuré le 30/11/2026 (`RechercheSens.swift`) : les vecteurs de passage calculés sur
    l'appareil (`NLEmbedding` par phrase, `NLContextualEmbedding` moyenné) ne départagent pas les
    sujets. Le regroupement ne s'y fie donc pas seul. Il combine les mots qui portent le sens,
    étendus à leurs voisins (`NLEmbedding` des mots, comme la recherche par le sens), les documents
    que les pensées citent, et, avec l'option Analytic, leurs entités et lieux. Apple Intelligence,
    quand elle est là, nomme les tas et départage les cas douteux ; sans elle, un tas prend pour nom
    ses mots les plus fréquents. À mesurer sur de vraies pensées avant de choisir.
  - Par MCP : `mdviewer_list_thoughts` peut rendre les pensées par sujet (`group_by: "topic"`), et
    `mdviewer_get_thought` ses pensées proches — en lecture, comme le reste.
- **Dans le coffre, reliée aux documents** (Patrick, 15/12/2026 : « une pensée est dans le coffre et
  peut être reliée à une note qui n'est pas une pensée », puis « On peut lier une pensée à une note
  mais pas une note à une pensée ») : une pensée est un fichier du coffre comme les autres — la
  recherche, l'analyse et la synchronisation la voient. Le lien va **dans un seul sens, de la pensée
  vers le document** :
  - une pensée cite un document (`[[Titre]]`) et paraît dans son « Cité par » : dans le lecteur, un
    document montre les pensées qui le citent (un petit post-it dans la marge, ou une section
    « Pensées » en bas) ; sur le mur, une pensée montre les documents qu'elle cite ;
  - ~~un document ne cite jamais une pensée~~ — **revu le 15/12/2026 dans la 1.7** (Patrick : « insérer
    une note dans un document à l'image de ce qu'on fait pour podcast ou autres formats ») : un
    document porte la **carte** d'une pensée, par « Insérer › Pensée… » (ou « Lien internet › Pensée… ») —
    sa première ligne, son post-it en vignette, la suite, chacun en option comme pour les autres
    cartes ; la toucher ouvre la pensée sur son papier. `[[` dans l'éditeur des documents ne propose
    toujours pas les pensées, et un `[[2026-12-15 08.12]]` écrit à la main ne se suit pas ;
  - relier se fait depuis la pensée : `[[` en l'écrivant, ou « Relier à un document… » sur elle.
  - **Des liens proposés pendant qu'on écrit** (retour d'un lecteur sur Reddit, transmis par Patrick
    le 15/12/2026 : il n'utilise l'IA que pour l'aider à faire des liens — un petit greffon Dokuwiki
    qui liste, par des embeddings, les notes proches de celle qu'il écrit ; « rien n'est rédigé
    automatiquement ») : sous la pensée en cours, quelques documents du coffre qui en parlent,
    trouvés sur l'appareil par la recherche par le sens ; un toucher ajoute `[[Titre]]`. Rien ne
    s'écrit sans ce toucher, et aucun texte n'est généré.
  - Par MCP : `mdviewer_create_thought` accepte les documents à citer (`link_to`, leurs chemins). Une
    pensée ne se modifiant pas par MCP, un assistant ne relie une pensée qu'en la créant ;
    `mdviewer_get_thought` rend les documents qu'elle cite, et la lecture d'un document (`mdviewer_get_links`)
    rend les pensées qui le citent.
- ✅ 1.7 pour « En faire un document », reste l'ajout à la fin d'un document — **Les faire grandir** : un geste fait d'une pensée un document, ou l'ajoute à la fin d'un document
  (la pensée reste, reliée à lui).
- **Hors connexion, le plus grand nombre** (Patrick, 15/12/2026 : « plus tard dans la 1.8 on
  conservera le plus grand nombre de pensées personnelles ») : sur un appareil relié, les pensées
  se téléchargent avec la priorité des documents gardés hors connexion (1.7, build 325), avant les
  lectures en cours et les derniers fichiers ; minuscules, elles tiennent presque toutes dans le
  cache, et ne le quittent qu'en dernier, les plus anciennes d'abord. Une pensée écrite sans réseau
  attend le retour du Mac, comme un texte écrit ici (1.7).
- **Pour tous** : l'écriture et le mur. **Avec l'option Analytic** : entités et lieux d'une pensée,
  sa place dans la frise, la vieille pensée qui parle du document que l'on lit.
- **Jamais** : un format propre à md Viewer ; des rappels à heure fixe (un autre produit). Les cases
  à cocher sont venues dès la 1.7 (build 326, Patrick : « On doit ajouter la checkbox aux pensées »),
  avec Retour qui continue la liste.

### Une tâche laissée à un agent, dans une pensée

✅ **Fait dans la 1.7** (Patrick, 15/12/2026 : « Tout de suite ») : en-tête `tache: agent` / `tache: faite`
(`tache_par`, `tache_le`, `tache_document`), bouton baguette dans la feuille, marque et vignette sur le mur,
`mdviewer_list_tasks` et `mdviewer_complete_task`, appareil relié (`task` dans `mdviewer_app_*_thought`) ; essai MCP
`taches-pensees`.

Patrick, 15/12/2026 : « Si une IA peut lire mes pensées : est-ce que je peux lui laisser une tâche à
faire ? », puis : « l'IA répond par un document dans le coffre, et le lien et la vignette du document
sont mis dans la note. Et dans la note on met le nom de l'agent, la date et l'heure de la tâche
accomplie. Il faut ajouter dans la note : tâche à effectuer par un agent. »

Aujourd'hui (1.7) un assistant relié par MCP lit déjà les pensées et peut faire ce qu'une pensée lui
demande, si on le lui dit ; mais rien ne marque une pensée comme une tâche, il ne peut pas dire
qu'elle est faite (une pensée ne se modifie pas par MCP), et sa réponse ne revient pas sur le mur.

- **Marquer** : un geste dans la feuille d'une pensée (la barre ou « … ») y ajoute la mention
  « Tâche à effectuer par un agent », en clair dans le fichier (pas de format propre à md Viewer) ;
  sur le mur, la pensée porte une marque discrète tant que la tâche attend.
- **Trouver** : un outil MCP (`mdviewer_list_tasks`, ou `mdviewer_list_thoughts` avec `tasks`) rend
  les tâches en attente, la plus ancienne d'abord.
- **Répondre par un document** : l'agent fait le travail et le rend dans un document du coffre
  (`mdviewer_create_document`), jamais dans la pensée elle-même.
- **Clore** : un seul outil peut écrire dans une pensée, et seulement pour clore sa tâche
  (`mdviewer_complete_task`, sur le modèle de `mdviewer_resolve_note`) : la mention devient « Tâche
  accomplie par <agent> le <date> à <heure> » (le nom de l'agent, celui qui signe déjà ses pensées),
  et le lien `[[Document]]` de la réponse s'ajoute à la fin. Le reste du texte ne bouge pas.
- **Sur le mur** : la pensée accomplie montre la vignette du document de réponse (la même que les
  cartes du coffre) ; un toucher l'ouvre. Le nom de l'agent, la date et l'heure se lisent sous le
  texte.
- **Sur un appareil relié** : la tâche se pose et se lit comme toute pensée (relais par le Mac du
  coffre) ; l'agent travaille sur le Mac du coffre.
- **Ce qui ne change pas** : un agent ne se réveille pas tout seul — il faut lui parler, ou une tâche
  planifiée de son côté. **C'est à l'utilisateur de créer ses tâches planifiées** (Patrick,
  15/12/2026), dans son assistant (une routine Cowork, une tâche planifiée de Claude…) : md Viewer
  n'en crée aucune, n'appelle aucune IA pour faire la tâche, et ne propose pas de planificateur.
  L'aide peut montrer un exemple de consigne à donner à son assistant (« chaque matin, fais les
  tâches de mes pensées »).
- **À corriger en passant** : la description de `mdviewer_create_thought` interdit encore les cases à
  cocher aux assistants, alors que les pensées les ont depuis le build 326.

## Qui a écrit ce passage (le « blame » de md Viewer)

Idée venue de r/PKMS (berzanmikaili, 15/12/2026, en réponse à la question de Patrick « dans un an,
quelles phrases sont de moi et lesquelles de l'IA ? ») : committer ses propres changements, puis
ceux de l'IA sous un autre auteur (`git commit --author="AI <ai@local>"`) ; `git blame` dit ensuite,
ligne par ligne, qui a écrit quoi, et une ligne réécrite avec ses propres mots redevient la sienne.
Patrick, 15/12/2026 : « note l'idée ».

md Viewer a déjà de quoi le faire sans Git, et sur l'iPhone : les révisions du document (1.6–1.7,
`RevisionsDocument`) disent pour chaque écriture qui (l'utilisateur, un assistant nommé, un autre
appareil), quand, quelles sections et quels passages. Il manque la vue par passage.

À faire :
- **Une vue « Qui a écrit »** dans le lecteur : chaque paragraphe porte, discrètement, l'auteur de
  sa dernière écriture (vous, Claude, Codex, l'iPad…) et sa date ; une couleur par auteur dans la
  marge, le détail au toucher. Un filtre « ce qu'un assistant a écrit et que je n'ai pas repris ».
- **La règle de berzanmikaili** : un passage que l'utilisateur réécrit redevient le sien ; un
  passage seulement déplacé, ou dont seule la ponctuation change, garde son auteur.
- **Le calcul** : rejouer les révisions du document de la plus ancienne à la plus récente, et
  attribuer chaque ligne à la dernière écriture qui l'a changée (comme `git blame`). Un document
  sans révisions (écrit ailleurs) : tout à « inconnu », rien d'inventé.
- **Les assistants (MCP)** : `mdviewer_get_stats` ou un nouvel outil rend la part de chaque auteur et
  les passages d'un assistant jamais repris — sans jamais les réécrire (voir les Pensées).
- **Pour tous** : c'est la réponse à « mes mots ou ceux de l'IA ? », pas une analyse.

## Vérifier les liens du coffre (option Analytic)

Patrick, 15/12/2026 : « option analytique : une option vérifie les liens dans les documents du
coffre » — pour la 1.8 (la 1.7 reste figée pour sa sortie), les liens du coffre **et** ceux
d'internet. Avec l'option Analytic, pas « pour tous ».

Ce qui existe : `LiensCoffre` relève déjà les liens entre documents (`mdviewer://coffre/…` et
`[[Titre]]`, hors blocs de code) et sait ceux qui ne mènent à rien (`introuvables`) ; seul le MCP
le dit (`broken` dans `mdviewer_get_links`), l'app ne le montre nulle part. Les liens internet d'un
document sont relevés (`OutilsMCPLiens.liensWeb`), jamais vérifiés.

À faire :
- **Le réglage** : « Vérifier les liens » dans les réglages de l'option Analytic, éteint par défaut —
  vérifier un lien internet, c'est une requête au site, qui voit l'adresse IP ; le réglage le dit.
- **Les liens du coffre** : sur l'appareil, sans réseau. Un document déplacé ou renommé : proposer
  le document de même titre trouvé ailleurs, et réécrire le lien d'un toucher (une écriture,
  inscrite dans les révisions).
- **Les liens internet** : une requête `HEAD` (repli : `GET` avec `Range: bytes=0-0` pour les sites
  qui refusent `HEAD`), sans cookies ni référent, 10 s au plus, quatre à la fois et une à la fois
  par site. Le résultat est gardé dans la base locale (`BaseCoffre`) avec sa date, et revérifié
  au plus une fois par semaine ; seuls les documents modifiés sont relus. Sur un appareil relié,
  c'est le Mac du coffre qui vérifie.
- **Les états** : bon ; déplacé pour de bon (301/308 : proposer la nouvelle adresse) ; disparu
  (404, 410) ; injoignable (nom de domaine, délai) ; incertain (401, 403, 429 — un mur payant ou un
  site qui refuse les robots n'est pas un lien cassé : ne pas crier au loup). Un lien « injoignable »
  n'est signalé qu'après deux vérifications ratées, à un jour d'écart.
- **Où le voir** : dans l'analyse du coffre, « Liens cassés », par document ; dans le lecteur, le
  lien cassé souligné autrement, avec son état au toucher ; une carte de lien (`LienWeb`) dont le
  site a disparu le dit sur la carte.
- **Les assistants (MCP)** : l'état de chaque lien internet dans `mdviewer_get_links` (`status`,
  `checked`) ; un `mdviewer_check_links` pour tout le coffre ou un dossier, qui rend les liens
  cassés par document.
- **Jamais** : vérifier les liens d'un dossier exclu des assistants pour un assistant ; suivre un
  lien `file:` ou d'un réseau local ; télécharger la page.
- **Les essais** : un petit serveur local dans `Tests/MCP/essais.py` (200, 301, 404, 403, délai
  dépassé) ; un document du coffre déplacé, puis son lien réparé.

## Sauvegarder le coffre

Patrick, 11/12/2026 : « prévoir un système de sauvegarde du coffre ». Aujourd'hui, md Viewer ne
sauvegarde rien lui-même : les révisions (1.6) défont une écriture, mais le coffre n'a pas d'autre
copie que celle de son support (iCloud Drive, un dossier local, le Mac relié) et de ce que
l'utilisateur a mis en place (Time Machine…). Or, depuis l'Atelier, des assistants écrivent dans
le coffre, et une suppression ou une erreur de synchronisation emporte tout.

À trancher :
- **Quoi** : les documents et leurs images (`data:` ou fichiers voisins), les annotations, les
  notes ; la base locale (`BaseCoffre`) se reconstruit, elle n'a pas besoin d'être copiée.
- **Où** : un autre dossier ou disque choisi par l'utilisateur, une archive `.zip` datée
  (ouvrable sans md Viewer), iCloud Drive quand le coffre n'y est pas ; jamais un serveur d'OK-ia
  sans accord explicite.
- **Quand** : une copie automatique par jour sur le Mac du coffre (comme une rotation : les 7
  derniers jours, puis une par semaine), plus « Sauvegarder maintenant » ; avant toute opération
  en masse (import d'un dossier, réécriture par un assistant).
- **Restaurer** : un document seul ou tout le coffre, avec un aperçu de ce qui change, et la
  restauration elle-même inscrite dans les révisions.
- **Le coffre pas forcément dans iCloud** : la sauvegarde suit l'identité du coffre (iCloud,
  partage, local, Mac relié), pas un emplacement fixe.

### En local et à distance, chiffrée, sur Google Drive

Patrick, 16/12/2026 : « Il faudra sauvegarde en local mais aussi sauvegarde à distance mais en
crypté sur Google drive par api ». Deux destinations, pas l'une ou l'autre :

- **En local** : l'archive `.zip` datée dans le dossier ou le disque choisi (ci-dessus).
- **À distance, sur le Google Drive de l'utilisateur, par l'API** (Google Drive API v3) : rien ne
  passe par un serveur d'OK-ia.
  - Connexion Google une fois (OAuth 2.0 avec PKCE, dans `ASWebAuthenticationSession`), jeton
    gardé dans le trousseau ; envoi par morceaux (« resumable upload »), repris après une coupure.
  - La portée la plus étroite, `drive.file` : md Viewer ne voit que les fichiers qu'il a créés,
    jamais le reste du Drive, et évite l'audit de sécurité imposé aux portées qui lisent tout le Drive.
  - **Chiffrée sur l'appareil, avant l'envoi** : Google ne reçoit qu'un fichier illisible.
    CryptoKit (AES-256-GCM), chiffrement par morceaux pour les grosses archives.

À trancher :
- **La clé** : une clé perdue, c'est une sauvegarde perdue (ni Google ni OK-ia ne peuvent rouvrir).
  Clé dans le trousseau iCloud avec une clé de secours à imprimer, ou phrase secrète choisie par
  l'utilisateur.
- **Rouvrir sans md Viewer** : un chiffrement maison le perd. Le garder avec un format standard
  (zip AES-256, qu'ouvrent 7-Zip, Keka, The Unarchiver), plus long à écrire.
- **Côté Google** : un projet Google Cloud au nom d'OK-ia, un identifiant OAuth pour l'app, un écran
  de consentement vérifié par Google avant l'ouverture à tous (vérification légère avec
  `drive.file`).
- **Côté Apple et site** : la politique de confidentialité nomme Google Drive comme destination
  choisie par l'utilisateur ; l'étiquette App Store reste « aucune donnée collectée ».
- **Quand** : copie quotidienne sur le Mac du coffre ; sur iPhone et iPad, iOS ne lance les tâches
  de fond qu'à son gré, donc surtout « Sauvegarder maintenant ».
- **Variante plus simple, sur Mac seulement** : poser l'archive chiffrée dans le dossier de Google
  Drive pour Mac, sans API ni connexion Google dans l'app ; dépend de cette installation.

#### Et le serveur MCP de Google Drive ?

Patrick, 18/12/2026 : « il paraît que Google Drive est accessible par MCP ». Vérifié le 18/12/2026
sur la documentation de Google : Google héberge un serveur MCP pour Drive
(`https://drivemcp.googleapis.com/mcp/v1`), disponible pour tous depuis le 24/11/2026, avec les
autres serveurs MCP de Workspace. Outils : chercher (`search_files`), lire (`read_file_content`,
les Google Docs rendus en texte), créer ou envoyer un fichier (`create_file`, texte ou base64) ;
modifier ou mettre à la corbeille demande l'accord de l'utilisateur. Gratuit jusqu'à 5 000
requêtes par jour et par projet ; payant dès la première requête au-delà du palier gratuit à
partir du 01/04/2027. Branché dans Claude (claude.ai, Claude Desktop) ; les autres clients par
la configuration générique.

Ce qui nous sert, et ce qui ne nous sert pas :
- **Pas pour la sauvegarde elle-même.** Le MCP est fait pour qu'un *assistant* agisse sur le
  Drive ; md Viewer n'appelle aucune IA. Une archive de plusieurs centaines de Mo passerait en
  base64 dans une conversation, compterait dans le quota, et la sauvegarde dépendrait d'un
  assistant ouvert. La sauvegarde reste du code de l'app, par l'API Drive v3 directe, portée
  `drive.file` (ci-dessus).
- **La règle du 01/02/2027 ne nous touche pas, à condition que ça reste ainsi** : Google impose
  aux *agents d'IA* externes de passer par ses serveurs MCP plutôt que par l'API REST. Une app de
  sauvegarde sans IA n'est pas visée par le texte cité — à relire au moment de créer le projet
  Google Cloud (case « client pour un agent d'IA » à ne pas cocher).
- **Utile côté Atelier, sans une ligne de code** : un assistant qui a les deux serveurs, md Viewer
  et Google Drive, fait déjà le pont — « mets ce Google Doc dans mon coffre » (lu par
  `read_file_content`, écrit par `mdviewer_create_document`), « dépose ce document du coffre sur
  mon Drive » (`create_file`). À écrire dans l'aide (page Atelier) et dans AGENTS.md comme
  recette, une fois essayé avec Claude.
- **Une vérification gratuite** : par le MCP de Drive, un assistant ne voit de nos sauvegardes que
  des fichiers chiffrés, illisibles. C'est la preuve à montrer que Google ne lit rien.

## Être prévenu d'un document nouveau ou modifié (notifications)

Idée de Patrick, 18/12/2026 : au moment où l'app contrôle le contenu du coffre, détecter qu'un
document a été créé ou modifié, et recevoir une notification de md Viewer.

**Ce qui existe déjà**
- La détection : `VaultWatcher` (app ouverte), la relève d'un appareil relié (le Mac interrogé
  toutes les 20 s), l'analyse du coffre.
- Les notifications locales : les noms suivis (`NomsSuivis.alerter`) font déjà presque cela — un
  document nouveau qui cite un nom suivi → notification avec sa phrase, la toucher ouvre le
  document. Le modèle à généraliser.
- La provenance : « par Codex », le bandeau « Repris récemment » avec origine et date.

**La voie retenue : CloudKit, sans serveur à nous**
- Le Mac du coffre voit le changement et écrit une petite fiche (document, auteur, heure) dans la
  base iCloud **privée** de l'utilisateur ; l'iPhone et l'iPad s'y abonnent une fois
  (`CKQuerySubscription`), et c'est Apple qui pousse la notification, même app fermée, en quelques
  secondes.
- CloudKit est déjà dans les droits (iOS et Mac, `iCloud.ch.ok-ia.markdownviewer`, utilisé par
  `SynchroICloud`). Il manque la capacité **Push Notifications** sur l'App ID (`aps-environment`),
  puis les profils à régénérer.
- ⛔ Pas de serveur à nous : il garderait la clé APNs, les jetons des appareils, et verrait passer
  les titres des documents — contraire à la promesse de confidentialité. Pas non plus de clé APNs
  dans l'app.
- Le texte de la notification passe par Apple : le titre du document, jamais son contenu.

**À trancher**
- Ce qui alerte : tout le coffre, des dossiers, des documents « suivis », ou seulement ce
  qu'écrivent un assistant ou un autre appareil — jamais ses propres frappes.
- L'anti-rafale : un document écrit section par section par Codex change chaque seconde → une
  seule notification par document, une fois le document calme (une à deux minutes sans écriture).
- Pour tous ou option Analytic.
- Un coffre sans Mac (iCloud seul) : l'appareil qui voit le changement écrit la fiche, ou rien.

**Limites**
- La détection se fait sur le Mac du coffre : allumé, md Viewer ouvert (déjà le cas de l'iMac pour
  le MCP).
- Sans la voie CloudKit, l'iPhone app fermée ne verrait les changements qu'au rafraîchissement en
  arrière-plan (comme le widget Document) : quelques fois par jour, quand iOS le décide.

## Les derniers documents sur l'Apple Watch

Patrick, 12/12/2026 : « pouvoir consulter les derniers articles sur l'Apple Watch ou recevoir des
notifications sur l'Apple Watch et visualiser une liste des derniers articles un peu comme les
widgets sur Mac ».

- **Une liste des derniers documents** au poignet : titre, date, et l'en-tête ou le résumé du
  document, comme les widgets « dernier document ajouté » et « documents récents » (TACHES-1.7.md,
  2 bis), mais lisible sur la montre.
- **Les notifications sur la montre** : l'alerte d'un nom suivi et le rappel du matin y arrivent
  déjà par l'iPhone, sans rien faire. Reste à les rendre lisibles et utiles au poignet : le titre
  du document et la phrase qui cite le nom, plutôt qu'un simple « Nouveau document ».
- **Une complication ou un widget de montre** (Smart Stack) : le dernier document ajouté, ou le
  nombre de nouveaux depuis la veille.

À trancher :
- ~~**App de montre ou seulement des widgets**~~ — **décidé : une vraie app de montre** (Patrick,
  12/12/2026 : « on fait une vrai app de montre ») : faire défiler la liste, lire un document court,
  ouvrir le document d'une notification ; les complications et le widget du Smart Stack viennent
  avec elle. fornews a déjà une app de montre (`montre.html` sur le site) : son patron peut servir.
- **D'où viennent les documents** : par l'iPhone (`WatchConnectivity`) ou par iCloud ; et si le
  coffre est sur le Mac (mode Coffre), par l'iPhone qui y est relié.
- **Quoi envoyer** : les titres et un extrait suffisent pour la liste ; le document entier
  seulement à la demande, la montre n'est pas faite pour un long rapport.
- **Une nouvelle extension** : comme le widget, elle demande le compte Xcode connecté pour être
  signée (voir les actions Siri et extensions).
- Lien avec **l'Apple Watch en télécommande** (TACHES-1.7.md, 11, prévue pour la 2.0) : une seule
  app de montre pour les deux.

## Une carte ou une vue d'un lieu dans un document

Patrick, 15/12/2026 : « peut-on insérer une vue map ou Street View depuis Google Maps ou Plans
d'Apple dans un document ? » — noté pour la 1.8. Le point de départ est le **lieu**, pas l'image :
md Viewer dessine déjà les blocs ```leaflet``` (syntaxe d'Obsidian, fond OpenFreeMap).

À faire, dans cet ordre :
- **Un lien Google Maps ou Plans collé devient une carte.** Les coordonnées se lisent dans
  l'adresse (`@lat,lng,zoomz` de Google, `ll=` / `q=` de Plans ; un lien court `maps.app.goo.gl`
  ou `maps.apple` se déplie d'abord) ; md Viewer pose un bloc ```leaflet``` centré, avec un repère,
  et garde dessous un lien « Ouvrir dans Plans / Google Maps ». Markdown pur, lisible dans
  Obsidian, dessiné hors ligne une fois les tuiles en cache, rien envoyé à Google.
- **Insérer › Carte…** : chercher un lieu (MKLocalSearch, sur l'appareil) et poser la même carte.
  Aussi par MCP (`mdviewer_insert_map`, un lieu ou des coordonnées).
- **Plans d'Apple en image, et Look Around** (l'équivalent de Street View) : MKMapSnapshotter et
  MKLookAroundSnapshotter donnent une image fixe, insérée comme une photo avec la mention
  « Plans ». À vérifier avant : la couverture de Look Around (en Suisse notamment) et ce que les
  conditions de MapKit permettent de garder dans un fichier.

Jamais : Google Street View ni une carte Google dans le document. Il faudrait une clé d'API
Google (facturable au-delà d'un quota), leurs conditions ne permettent pas, à notre connaissance,
de garder leurs images dans un fichier, et chaque affichage enverrait le lieu à Google.

## Étiquettes et collections

Prévues depuis la répartition des versions (TACHES-1.7.md, point 4, « 1.8 — Le coffre qui veille ») et
annoncées sur la feuille de route du site, en 1.8, « pour tous ». Reprises ici le 16/12/2026 (Patrick :
« Dans quelle version avons-nous prévu les tags », puis « Mets à jour les documents »).

- **Où elles vivent** : dans l'en-tête YAML (`tags: [veille, ia]`), le format d'Obsidian : tout
  éditeur les lit. Pas de base à part : le fichier reste la seule vérité.
- **Les poser** :
  - depuis l'éditeur (une feuille « Propriétés ») ;
  - sans éditeur, depuis le menu d'une carte du coffre (même écriture coordonnée) ;
  - par MCP : `mdviewer_add_tags`, prévu dans TACHES-1.6.md « pour préparer la 1.8 » et jamais
    écrit — il ajoute seulement, ne retire jamais (garde-fou des écritures d'assistants).
- **S'en servir** : le coffre filtre par étiquette. Une **collection** est une recherche enregistrée :
  étiquettes, mots, entité, période — et, avec la section suivante, le type de modèle (« toutes les
  factures »).
- **Ce qui existe déjà** : l'en-tête est lu, `tags` compris (`CoffreExplique`, `etiquettes` d'une
  fiche) ; les outils MCP rendent déjà les étiquettes d'un document (`OutilsMCPCoffre`, une liste
  YAML en blocs devient `[a, b]`). Il manque de les poser, de les montrer et de filtrer.
- **Les Pensées** en dépendent : le mur doit pouvoir trier et filtrer par étiquette (section « Les
  Pensées » plus haut).
- **Les voir en graphe** (Patrick, 19/12/2026, capture de Lacuna à l'appui : « Pour la prochaine
  version avec les tags on devra les présenter graphiquement ») : le coffre comme une carte de nœuds
  et de liens.
  - **Les nœuds** : les étiquettes, en gros et en couleur ; les documents, en petits points gris
    nommés, reliés à chacune de leurs étiquettes. Un document à deux étiquettes fait le pont entre
    elles : c'est là que le graphe dit quelque chose qu'une liste ne dit pas.
  - **Les gestes** : toucher une étiquette filtre le coffre sur elle (ou ouvre sa collection) ;
    toucher un document l'ouvre ; pincer pour zoomer, glisser pour déplacer. Les nœuds se placent
    d'eux-mêmes (forces), puis restent où l'utilisateur les pose.
  - **Ce qui existe déjà** : le graphe des entités d'un document (`entites-graphe.js`, option
    Analytic) — même moteur de page, mêmes gestes, à reprendre plutôt qu'à refaire. Les liens entre
    documents (`mdviewer://coffre/…`, « Cité par ») pourraient s'y ajouter, en trait plus fin.
  - **Où** : un bouton « Graphe » à côté du tri dans Fichiers du coffre et à l'accueil ; sur Mac,
    Présentation › Graphe des étiquettes. Sur le Duo replié, en plein écran.
  - **Pour tous** (décidé par Patrick le 19/12/2026 : « Le graphe sera pour tous »), comme les
    étiquettes ; le graphe des entités reste dans l'option Analytic.
  - **Par MCP** (avec les MCP Apps, plus haut) : le graphe des étiquettes rendu en image dans la
    conversation.

À trancher :
- **Proposer des étiquettes** : à partir des entités de l'analyse ou de l'IA de l'appareil, toujours
  proposées, jamais posées en silence (comme le classement par modèle).
- **Où les voir** : sur les cartes du coffre (une ou deux, la place est comptée sur le Duo replié),
  et dans le lecteur, sous le titre.
- **Renommer ou fusionner une étiquette** dans tout le coffre : une écriture par document, gardée
  dans les révisions.
- **Siri et les widgets** : « Montre mes documents “veille” » ; une collection comme source d'un
  widget.

## Classer les documents par modèle, et les retrouver (plus tard dans la 1.8)

Patrick, 15/12/2026 : « Plus tard dans la 1.8 on pourra classer les documents par type de modèle et
les rechercher : par ex. toutes les factures du mois d'octobre ».

Aujourd'hui, un document créé depuis un modèle du coffre (dossier « Modèles », 1.7) reçoit son titre
et sa date dans l'en-tête (`ModelesDocument.remplir`), mais rien ne dit de quel modèle il vient : une
facture n'est plus qu'un document parmi d'autres.

À faire :
- **Le type gardé dans l'en-tête** : un document créé depuis un modèle reçoit `modele: Facture` (le
  nom du modèle), comme `titre` et `date`. Lisible partout, sans format propre à md Viewer ; un
  modèle qui pose déjà sa clé (`type:`, ou `modele:` comme le modèle de prompt) la garde.
- **Les documents d'avant** : ceux qui n'ont pas la clé et ressemblent à un modèle (mêmes titres de
  sections, même en-tête) sont proposés, jamais classés en silence : « 12 documents ressemblent à
  Facture — les classer ? ». Le classement écrit la clé dans l'en-tête (une modification : les
  révisions la gardent).
- **Rechercher par type et par période** : « toutes les factures d'octobre » — dans la recherche (un
  filtre « Type » à côté des dates, et la phrase comprise telle quelle), dans la liste du coffre (un
  regroupement par type) et par Siri (« Montre les factures d'octobre dans md Viewer »). La date
  retenue est **la date de création** (Patrick, 15/12/2026) : celle de l'en-tête (`date`, que le
  modèle remplit au jour de la création), sinon la date de création du fichier — jamais une date lue
  dans le texte (date de la facture, échéance). Une facture créée le 2 novembre pour octobre compte
  donc en novembre ; corriger sa date dans l'en-tête la range ailleurs.
- **Par MCP** : `mdviewer_search` et `mdviewer_list_documents` acceptent un type (`template`) et une
  période (`from`, `to`) ; `mdviewer_vault_info` liste les types du coffre et leur nombre. Un
  assistant peut alors répondre à « combien de factures en octobre ? » à partir du coffre.
- **Avec l'option Analytic** (à voir) : les montants et dates lus dans des documents d'un même type,
  pour un total par mois — sans rien inventer : seulement ce qui est écrit.

## Ce que disent les lecteurs de Reddit (enseignements, 15/12/2026)

Patrick, 15/12/2026 : « Est-ce qu'on a des enseignements à tirer des messages reddit », puis
« Notes-les ». Une dizaine de personnes sur r/PKMS, r/Zettelkasten et r/secondbrain, en réponse à
ses questions sur l'IA et les notes permanentes (brouillons et réponses dans `store/reddit/`).
Pas une étude ; mais tous disent la même chose, et cela conforte la direction des Pensées.

1. **Ce qui compte, c'est la propriété de la pensée, pas l'outil.** Personne ne demande plus
   d'IA ; plusieurs la refusent (« Jamais de la vie je laisserais l'IA intervenir »). Ceux qui
   l'acceptent posent une limite nette : l'IA seulement pour les liens (py2gb), deux bibliothèques
   séparées (lysregn), un séparateur dans la note (stanlymt). Des textes d'IA « convaincants mais
   pas utiles » (Elfpainter).
   → **À faire** : mettre en avant « vos pensées restent à vous ; un assistant ne les réécrit
   jamais » (page des Pensées, annonce de la 1.7), plus que les fonctions. Piste aussi pour le nom
   de la 2.0 (mémoire, calme).
2. **La marque d'auteur doit se voir en lisant, pas après coup.** Un `ai-edited: true` ou un diff
   (`git blame`) disent qui a écrit, ils ne protègent rien (Few-Matter9796, stanlymt). Ils veulent
   la frontière sous les yeux : un séparateur, une note à part, un titre « AI suggestion ».
   → La tâche rendue dans un document à part, liée à la pensée et signée, va dans ce sens (1.7).
   **À faire** : dans un document, marquer à l'écran les passages écrits par un assistant —
   voir « Qui a écrit ce passage » plus haut ; les révisions le savent déjà.
3. **Reformuler soi-même, c'est le filtre.** « Si je n'ai pas la motivation de le reformuler, ce
   n'était pas ma réflexion » (stanlymt) ; Few-Matter réécrit avec ses propres mots.
   → **À faire** : pas de bouton « accepter tel quel » pour faire passer le texte d'un assistant
   dans une pensée ou une note. Plutôt « Reprendre en mes mots » : une feuille vide à côté de la
   réponse de l'assistant.
4. **Ne pas fusionner.** Deux notes qui « disent la même chose » ont souvent deux angles ; la
   fusion efface la nuance (stanlymt).
   → **À faire** : « les pensées rassemblées par le sens » (plus haut) les montre côte à côte,
   sans jamais proposer de les fusionner.
5. **Deux questions à ne pas mélanger** : « faut-il garder cette affirmation ? » (la
   vérification) et « qui a écrit cette phrase ? » (l'auteur) (Few-Matter9796).
   → Les liens vérifiés répondent à la première, les révisions et les tâches à la seconde : deux
   endroits distincts dans l'interface.

Pour les prochains posts : une vraie question, sans app ni lien, reçoit des réponses longues et
réfléchies ; leur vocabulaire est « fleeting / permanent notes », « above / below the line »,
« spark » ; le ton geek passe bien en réponse. Ne jamais laisser entendre que Patrick écrit une
app.
