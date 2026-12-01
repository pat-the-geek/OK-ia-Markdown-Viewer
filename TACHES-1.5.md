# md Viewer 1.5

Le 6 novembre 2026, une fois la 1.4 en vente partout, Patrick a affecté à la 1.5 tous les points
restants : ceux qu'il avait gardés pour plus tard pendant la 1.4, et les défauts vus pendant la 1.4.

Les travaux côté fornews.ai relevés pendant la 1.4 (filtre des entités à majuscule, genres en
cinq langues, reprise des diffs de `render.js`) n'en font pas partie : ils restent pour fornews 2.0,
comme décidé le 29 octobre 2026.

## Notes de l'orateur (demande du 1er novembre 2026)

Patrick : « Je ne trouve pas comment ajouter les notes de l'orateur », puis « Prend note pour une
prochaine version ».

**Aujourd'hui (1.4).** md Viewer n'écrit pas de notes : il lit celles du fichier, les commentaires
HTML d'une diapositive (`<!-- … -->`, avant le `---` suivant). `presentation.js` les extrait
(`notes(index)`), et seul le mode présentateur les montre (`ModePresentateur.swift`, option Analytic
et second écran). L'import PowerPoint les y range (« Notes de l'orateur : »). La syntaxe n'est
documentée nulle part pour l'utilisateur.

**Fait le 6 novembre 2026 (non poussé, à essayer sur appareil) :** bouton « Notes » du diaporama
et crayon de la colonne du présentateur, avec l'option ; la note s'écrit dans le fichier par
`presentation.js` (`ecrireNote`, banc `tools/render-tests/notes.html`, 21 vérifications) et
`NotesOrateur.enregistrer` ; l'empreinte du document ne compte plus les commentaires
(`IdentiteDocument.sansMarques`, reprise des annotations rangées sous l'ancienne clé) ; pages de
notes dans l'export PowerPoint ; guide `docs/GUIDE-PRESENTATION.md`. Vu au simulateur iPad : éditeur,
écriture du fichier, colonne du présentateur, export. Pas vu : l'ouverture du PowerPoint exporté dans
PowerPoint ou Keynote, le Mac, un fichier du coffre dans iCloud.

**À faire :**
- [x] Écrire et modifier les notes de chaque diapositive dans l'app : depuis le mode présentateur,
      la grille des vignettes de la présentation générée, ou les deux. Elles s'écrivent dans le
      `.md` en commentaire HTML sous la diapositive (`--` interdit dans un commentaire : le
      remplacer, comme l'import). ⚠️ Écrire dans le fichier change son empreinte : les annotations
      du document y sont liées (`IdentiteDocument`) — exclure les notes de l'identité, comme les
      marques des diapositives masquées, ou faire suivre les annotations.
- [x] Reprendre les notes dans l'**export PowerPoint** (`OOXMLExport` n'écrit pas de
      `notesSlide`) : aller-retour complet avec l'import.
- [x] La **conversion en présentation** par Apple Intelligence propose des notes tirées du rapport
      (décidé par Patrick le 6 novembre 2026 : « Oui »). Interrupteur « Proposer des notes de
      l'orateur », option Analytic, jamais coché d'avance ; les notes viennent du même appel que les
      puces (propriété `notes` du schéma), chaque phrase est vérifiée contre les nombres de la
      section (`noteVerifiee`). Au banc sur ce Mac, vrai modèle : rapport français (8 diapositives,
      3 notes, 10,6 s) et allemand (9 diapositives, 3 notes, 10,1 s), aucune phrase écartée, langue
      tenue. Le banc ne compilait plus depuis la 1.4 (`DiapositivesMasquees` vivait dans une vue) :
      l'enum est passé dans `PresentationConverter.swift`. Vu au simulateur : le réglage. Pas vu :
      une conversion dans l'app (le simulateur ne génère pas).
- [ ] Documenter la syntaxe : page `mdviewer/import-et-annotations.html` (ou une page du
      diaporama), base du Terminal IA (`public/data/mdviewer-kb.md`), `docs/GUIDE-PRESENTATION.md`.
      `docs/GUIDE-PRESENTATION.md` fait le 6 novembre ; la page du site et la base du Terminal IA
      attendent la sortie de la 1.5.

## Images embarquées perdues à l'export Word et PowerPoint (demande du 1er novembre 2026)

Vu en écrivant `docs/PROMPT-PRESENTATION-SVG.md` ; lu dans le code, pas essayé dans l'app.
`exportModel` (render.js) passe une image comme `{ t: 'image', src }`, mais `OOXMLExport` ne
télécharge que les `src` en `http` (`imageURLs`) : une image en `data:` n'est jamais résolue et
disparaît de l'export. Cela touche les images des documents importés (Word, PDF, PowerPoint, 1.4)
comme les SVG embarqués en base64 du prompt de présentation.

**Fait le 6 novembre 2026 (build 153 à venir) :** `OOXMLExportBridge.imageDeDonnees` décode les
`data:` (PNG et JPEG tels quels, le reste converti en PNG) ; `render.js` dessine en PNG les images
SVG (`imgToPng`) et les `<svg>` écrits en clair (`svgToPng`), à la taille d'affichage × 2. Défaut
trouvé en route : les images paresseuses (`loading="lazy"`) hors de l'écran ne se chargeaient
jamais, et le SVG d'une diapositive manquait au PowerPoint ; `imgToPng` force leur chargement.
Banc `tools/render-tests/export-images.html` (7 vérifications, navigateur et Safari du
simulateur). Vu au simulateur iPad : un PowerPoint avec un PNG en `data:`, un SVG en base64 et un
`<svg>` en clair porte ses trois images.

- [x] Essayer dans l'app : export PowerPoint au simulateur (le Word passe par le même code, pas
      essayé).
- [x] Décoder les `data:image/…;base64` côté Swift (JPEG et PNG tels quels).
- [x] SVG : rastérisé en PNG côté JavaScript avant l'export, comme les diagrammes Mermaid.
- [x] Vérifier l'export PDF avec les mêmes documents. **Fait le 12 novembre 2026 (build 157) :**
      au simulateur iPad, par le harnais `OKIA_RACCOURCI=pdf`, un document de 40 paragraphes suivis
      d'un PNG en `data:`, d'un SVG en base64 et d'un `<svg>` en clair : les trois images sont dans
      le PDF (le chargement forcé des images paresseuses existait déjà). Deux défauts corrigés :
      - une page à moitié vide avant le PNG, puis six passes de rendu pour rien. La recherche des
        titres isolés en bas de page lisait le seul texte ; une image n'en a pas, si bien qu'un
        titre suivi de son image passait pour isolé, et un titre en haut de page suivi d'une image
        était retrouvé à chaque passe. Désormais un titre par passe, jamais celui qui ouvre sa
        page, ni celui sous lequel quelque chose est dessiné (pixels de la page rendue à
        demi-échelle). Résultat : 7 pages au lieu de 8, deux rendus au lieu de sept ;
      - le `<svg>` en clair collé à gauche, les images centrées. Écrit sur une ligne, il arrive
        dans un `<p>` (CommonMark) : `svgSeuls` (render.js) le marque `okia-svg-bloc` quand il
        est seul dans son paragraphe, et il se centre, à l'écran comme dans le PDF.
      Bancs `svg.html` 7/7 et `export-images.html` 7/7.

## Défauts vus pendant la 1.4

- [x] Anglais : « Search the Store », « Search the Store… » et « Neither the Store nor Analyzed
      Documents contain any documents. » disent « Store » ; l'anglais garde « vault » (seuls
      l'allemand, l'espagnol et l'italien disent « Store »).
      Fait le 6 novembre 2026, avec un quatrième trouvé en route (« Search your whole Store… »).
- [x] Un `<svg>` en clair dans le document (réponse d'IA) garde sa largeur : avec
      `width="1600"`, il déborde de la page en lecture et du cadre en diaporama (vu dans le lecteur
      en ligne le 2 novembre 2026 ; même CSS dans l'app, pas essayé dans l'app). Borner
      `svg[width]` hors Mermaid dans `style.css` et `presentation.css` (max-width 100 %, height
      auto), dans l'app et dans le lecteur en ligne. Les prompts contournent déjà avec
      `width="100%"`.
      Fait le 6 novembre 2026 dans l'app (`svg[width][viewBox]`, hors Mermaid, cartes et icônes ;
      banc `tools/render-tests/svg.html`, 7 vérifications). Lecteur en ligne : même règle,
      committée sur la branche `claude/svg-bornes` du site, pas encore envoyée.

## Régression du Duo dans les builds 152 et 153 (signalée par Patrick le 11 novembre 2026)

Patrick : « sur le duo, la charnière n'est plus respectée ». Cause : Xcode est passé en 27.2, et
`DUO_SDK` n'était défini que pour les SDK 27.1 (`project.yml`) ; tout le code du Duo — charnière,
livre, seconde partie, colonne du système — est sorti des builds 152 et 153 sans erreur. Le build 151
en vente (1.4, SDK 27.1) n'est pas touché. Vérifié : aucune trace de `UIHingeInteraction` dans le
binaire du 153.

- [x] `DUO_SDK` défini pour tous les SDK iOS (`[sdk=iphoneos*]`, `[sdk=iphonesimulator*]`).
- [x] `scripts/deploy-testflight.sh` refuse un binaire iOS sans `UIHingeInteraction`.
- [x] Compilé iOS (SDK 27.2) et Mac ; au simulateur Duo plié, les commandes reviennent dans la
      colonne du système.
- [ ] Build 154 à essayer sur le vrai Duo : déplié, mi-replié (livre), « mini-ordinateur ».

## Un dossier partagé d'un iMac comme coffre (demandé par Patrick le 11 novembre 2026)

Patrick : « Je désire utiliser comme coffre un répertoire partagé de mon iMac et cela ne fonctionne
pas », puis « Oui » à la lecture en profondeur. Le coffre ne lisait que les sous-dossiers de premier
niveau nommés `rapports-*` (la forme du coffre de fornews), et deux échecs restaient muets.

- [x] Lecture des `.md` et `.markdown` de la racine et de tous les niveaux des sous-dossiers que
      retient le motif, `*` par défaut (`VaultStore.lire`) ; dossiers cachés (`.obsidian`, `.git`)
      et paquets ignorés ; bornes : 8 niveaux, 3 000 fichiers, 4 secondes, avec une mention à
      l'accueil quand une borne arrête la lecture.
- [x] La relecture périodique du Mac et celle de l'accueil se font hors du fil principal : un
      partage réseau lent ne gèle plus l'app.
- [x] Un dossier que le système refuse de retenir le dit (alerte) ; un coffre injoignable (partage
      déconnecté) le dit à l'accueil, avec le nom du dossier gardé.
- [x] Vu au simulateur iPad : coffre d'essai à trois niveaux (racine, `Projets/2026/Novembre`,
      `.markdown`, `rapports-veille` ; `.obsidian` et `.txt` ignorés), ouverture du fichier le plus
      profond, coffre illisible signalé. Compilé iOS et Mac.
- [ ] À essayer avec le vrai partage de l'iMac : sur Mac (volume monté dans le Finder) et sur
      iPhone ou iPad (serveur ajouté dans Fichiers), y compris après un redémarrage de l'iMac.
- [ ] À la sortie : la base du Terminal IA décrit encore le coffre en `rapports-*`.

## Entités mal détectées dans les documents à carte (signalé par Patrick le 11 novembre 2026)

Captures du Duo : l'analyse du coffre donnait « 12 entités », toutes géopolitiques, nommées
« Berlin · sommet Invest in Germany du 19 octobre · d… », « Santa Clara · Nvidia et AM… » et
« Santa Clara · siège de Nvid… ». Deux causes :

- [x] L'étiquette entière d'une épingle de la carte devenait le nom du lieu : il est maintenant pris
      avant le premier séparateur (`·`, `—`, `–`, `|`, ` - `) — `LecteurRapportFornews.nomDuLieu`.
      Les deux formes de ligne sont lues : `type, lat, lon, étiquette` (fornews) et
      `lat, lon, étiquette` (cartes écrites à la main, que l'analyse ignorait).
- [x] Un document à carte sans section « Entités » passait pour un rapport fornews : la détection
      n'était pas lancée, d'où ni personne ni organisation. Seule la section fait un rapport
      (`aUneSectionEntites`).
- [x] Index du coffre en « v3 » : tout est relu une fois.
- [x] Vu au simulateur iPad : Berlin, Miami Beach, Santa Clara (une seule), Lisa Su, Olaf Scholz,
      Nvidia, AMD, Creative Cloud.
- [x] Le fichier de Patrick (« entité du jour » de fornews, Jensen Huang) : la section est en
      `### Entités`, ses genres en `####`, et toutes les entités d'un genre sur une ligne
      (`[[Microsoft]] (1674) · [[OpenAI]] (1060) · …`) — elle était ignorée, par l'analyse comme
      par le lecteur (`render.js`, `extractEntities`). Désormais : titre à tout niveau, genres au
      niveau suivant, plusieurs liens par ligne ; « Thèmes » écartés, « Modèles » en produits. Les
      épingles sont des liens qui portent leur légende (`[[Santa Clara · siège de Nvidia · …]]`) :
      le lieu en est tiré aussi. Vu au simulateur avec ce fichier : 8 personnes, 6 organisations,
      11 lieux à leur seul nom, 3 produits ; au lecteur, la légende et les couleurs des entités.

## Un coffre à travers Tailscale : la latence (demandé par Patrick le 11 novembre 2026)

Patrick : « Est-ce que tu tiens compte d'une latence pour ouvrir le coffre à travers un
tailscale ? », puis « Oui change et b155 ».

- [x] Les dossiers d'un même niveau se lisent ensemble (8 à la fois) : une structure année / mois
      se lit en trois vagues.
- [x] Volume réseau reconnu (`volumeIsLocal`, serveurs de Fichiers sous `/LiveFiles/`) : lecture
      jamais sur le fil principal, borne de 20 s au lieu de 4, relecture du Mac toutes les 60 s au
      lieu de 5 ; le signet se résout sans monter le volume (un partage absent ne fige plus l'app).
- [x] La dernière liste est gardée (`coffre-liste.json`) et montrée dès le lancement ; « Lecture du
      coffre… » pendant la première lecture ; un partage qui ne répond pas un instant ne vide plus
      l'accueil.
- [x] Harnais `OKIA_LATENCE_COFFRE=<ms>` (Debug, refusé par le script dans un binaire livré). Au
      simulateur, 48 dossiers à 200 ms : liste complète en 1 à 2 s au lieu d'une dizaine ; à 3 s par
      dossier, la liste gardée s'affiche à l'ouverture.
- [ ] À essayer sur le vrai partage de l'iMac à travers Tailscale (build 155).


## Un bouton pour recharger le coffre (demandé par Patrick le 12 novembre 2026)

Patrick : « il faut ajouter un bouton pour forcer le rechargement du coffre. »

- [x] ↻ dans l'en-tête du coffre (une roue pendant la lecture) ; sur Mac, Fichier › Recharger le
      coffre (⌘R). La relecture part tout de suite, hors du fil principal, même pour un dossier
      réseau relu il y a moins de 60 s ; demandée pendant une lecture, elle la suit.
- [x] Un partage déconnecté est remonté par ce bouton seulement (signet résolu sans
      `.withoutMounting`) ; la mention « ne répond pas » dit désormais de recharger le coffre (↻).
- [x] Au simulateur (iPad, 300 ms par dossier) : un fichier ajouté au coffre de test apparaît sous
      « Aujourd'hui » après ↻ ; à 2 s par dossier, la roue remplace ↻ pendant la lecture.
- [ ] À essayer : le remontage d'un partage de l'iMac déconnecté (Mac, puis iPad).
- [x] Repli (Patrick, 17/11/2026 : « Ajouter le repli ») : sous « ne répond pas », « Reconnecter »
      et, sur iPhone et iPad, « Ouvrir Fichiers » (on y touche le serveur pour le reconnecter) ; au
      retour au premier plan, un coffre injoignable est relu en laissant le système le remonter.
      Au simulateur : coffre rendu illisible → message et boutons ; Fichiers s'ouvre ; coffre
      rétabli → au retour, la liste revient sans toucher ↻.

## Un graphique Mermaid en erreur de syntaxe (signalé par Patrick le 12 novembre 2026)

Patrick, avec la fiche fornews `entite-gemini.md` : « Il y a un diagramme mermaid qui fait une
erreur de syntaxe. Je pense le 1er. »

- [x] Cause : un `xychart-beta` dont l'axe x porte des dates sans guillemets
      (`x-axis [29/10, 30/10, …]`). Mermaid 11.15 refuse la barre oblique hors guillemets
      (« Lexical error … Unrecognized text ») ; la ligne `%%{init}%%` n'y est pour rien.
- [x] `reparerXychart` (render.js) met entre guillemets, avant le rendu, les étiquettes de
      `x-axis [ … ]` qui n'en ont pas ; une étiquette déjà entre guillemets reste telle quelle,
      virgule comprise ; un axe numérique (`0 --> 10`) et les autres diagrammes ne sont pas
      touchés. Le fichier n'est pas modifié.
- [x] Vu dans le lecteur (navigateur, six cas) et au simulateur iPad avec la fiche entière : le
      graphique et ses quatorze dates.
- [x] Les fiches viennent des routines Claude « Rapport de veille fornews — IA quotidien » et
      « Veille hebdomadaire espace et environnement » : leur section Mermaid exige la palette, pas
      les guillemets des étiquettes. Prompts laissés tels quels (Patrick, 12/11/2026 : « Laissons
      tomber. Md viewer prendra l'erreur en compte ») : l'API ne modifie une routine Cowork qu'en
      renvoyant toute sa configuration, et Cowork la régénère à chaque modification.
- [ ] `reparerXychart` à reprendre dans `MoteurMdViewer` de fornews (fornews 2.0, voir le sens de
      copie de render.js).

## L'accueil qui se fige (signalé par Patrick le 12 novembre 2026)

Patrick, capture de l'accueil sur iPhone à l'appui : « À certain moment l'écran principal de md
Viewer colle ». Son coffre est le partage de l'iMac, à travers Tailscale.

- [x] Cause probable, lue dans le code (pas reproduite : le simulateur n'a pas de partage lent) :
      l'accueil résolvait des signets sur le fil principal. Chaque carte du coffre résolvait deux
      fois celui du dossier ; chaque carte des récents le sien, en autorisant le montage du
      volume ; le coffre aussi au lancement, pour son nom. Résoudre un signet touche au disque :
      sur un partage réseau, c'est un aller-retour, et une longue attente si le partage dort.
- [x] Le coffre garde sa racine résolue (`racine`), la résout hors du fil principal pour l'accueil
      (`racineHorsFil`) et pour ses relectures, et montre au lancement le nom gardé.
- [x] Les récents gardent leurs signets résolus et leurs chemins ; l'accueil les résout hors du fil
      principal, sans monter de volume (`resoudreHorsFil`). Les cartes demandent leur document
      de façon asynchrone (`CarteDocument.resoudre`).
- [x] Vu au simulateur iPad (coffre de test, 300 ms par dossier) : cartes et vignettes du coffre et
      des récents, ouverture d'une fiche du coffre, retour à l'accueil.
- [ ] À essayer sur l'iPhone, avec le partage de l'iMac (build 159).

## La liste des entités du coffre qui saute au défilement (signalé par Patrick le 12 novembre 2026)

Patrick, capture du Duo à l'appui : « Lorsque je scrolle dans la liste des entités il me semble que
la liste se rafraîchit et je ne peux pas bien naviguer. »

- [x] Cause : le défaut du lecteur corrigé au build 120. iOS 27 réduit la barre de navigation au
      défilement ; le résumé du haut (« 6 documents · 135 entités ») et la grille suivaient la zone
      sûre, le système y voyait un défilement inverse et rétablissait la barre, sans fin. Sur la
      capture, la barre est réduite (ni titre ni « Fermer »).
- [x] `barreSansReduction()` posé sur l'analyse du coffre (`AnalyseCoffreView`), la seule autre vue
      à bandeau en haut.
- [x] Vu au simulateur du Duo (coffre de test, 42 documents) : après défilement, la barre reste
      entière, le résumé ne bouge plus.
- [ ] À essayer sur le vrai Duo.

## La liste des documents qui colle à l'ouverture (signalé par Patrick le 12 novembre 2026)

Patrick, après le build 160 : « La liste des documents colle encore un peu. Lors du changement d'un
document, peut-on avoir une information qui dise que le chargement est en cours ? »

- [x] Cause : toucher un document de l'accueil (coffre, récents, documents analysés) ou de la fiche
      d'une entité lisait le fichier sur le fil principal, puis en faisait le signet des récents.
      Sur le partage de l'iMac ou un fichier iCloud encore dans le nuage, des secondes d'écran figé.
- [x] `DocumentStore.ouvrirHorsFil` : le fichier est trouvé, lu et son signet fait hors du fil
      principal ; le dernier document choisi l'emporte. Les Raccourcis, Spotlight et les fenêtres
      restaurées gardent `openVaultReport` / `open(url:)`, qui rendent la main avec le document.
- [x] Un bandeau « Ouverture de « … »… » en bas de l'écran (accueil comme lecteur), après 0,15 s
      pour ne pas clignoter sur un fichier local ; traduit dans les 15 langues.
- [x] Vu au simulateur iPad (`OKIA_LATENCE_COFFRE`, qui ralentit aussi la lecture d'un document,
      en Debug) : le bandeau s'affiche, l'écran répond pendant le chargement, un second document
      touché remplace le premier. Compilation Mac réussie.
- [ ] À essayer sur l'iPhone et le Duo, avec le partage de l'iMac.

## La liste de toutes les annotations (demandé par Patrick le 12 novembre 2026)

Patrick : « Peut-on avoir une liste de toutes les annotations prises qui permet d'ouvrir le document
concerné ? »

- [x] `ListeAnnotationsView` : les annotations document par document, le document annoté le plus
      récemment d'abord. Pour chacune : sa couleur, le texte surligné ou souligné (rendu comme dans
      le document), ou la note manuscrite elle-même ; son genre et sa date. Une recherche filtre
      par texte annoté ou par nom de document.
- [x] Ouvrir : toucher le nom d'un document l'ouvre ; toucher une annotation l'ouvre aussi, et la
      page défile jusqu'à elle (au tiers de l'écran) et l'entoure d'un halo orange un instant
      (`OKIA_ANNOT.montrer`, `ReaderWebController.montrerAnnotation`). La demande attend que
      l'annotation soit posée, et une note manuscrite que son image soit décodée.
- [x] Retrouver le document : une annotation connaît son nom et l'empreinte de son contenu, pas un
      chemin valable partout (elles arrivent aussi d'autres appareils par iCloud). Il est cherché
      dans le coffre, les documents analysés, les récents et là où il a été annoté, par le nom puis
      par la clé de ses annotations (`ApercusDocuments`, hors du fil principal). Introuvable : le
      document reste dans la liste, grisé, « Introuvable sur cet appareil ».
- [x] Accès : le surligneur de la barre de l'accueil (à côté de la recherche et de l'analyse du
      coffre), Fichier ▸ Toutes les annotations… (⇧⌘A) sur Mac. Réservé à l'option Analytic, comme
      les annotations. Traduit dans les 15 langues.
- [x] Vu au simulateur iPad (annotations d'essai : un long document du coffre avec surlignage,
      soulignement et note manuscrite, « Compte rendu », un document absent ; `OKIA_ANNOTATIONS`
      ouvre la liste au lancement, en Debug) : liste, document introuvable grisé, ouverture au
      paragraphe 34 avec le halo, ouverture à la note manuscrite. Compilation Mac réussie.
- [ ] À essayer sur l'iPhone, l'iPad et le Mac, avec de vraies annotations (et celles venues d'un
      autre appareil par iCloud).

## Les imports dans le coffre (demandé par Patrick le 12 novembre 2026)

Patrick : « Quelles sont les options pour enregistrer les nouveaux documents importés dans le
coffre ? » ; choix : « un répertoire "coffre md viewer" au même niveau que les rapports et sur le
même lecteur » (option A : dans le coffre, sans autorisation de plus) ; « sur les documents il faut
prévoir l'option mettre dans le coffre ».

- [x] `RangementDocuments.ecrire` : un document de l'option (import Word, PDF, PowerPoint, fiche de
      page web) va dans `coffre md viewer/AAAA/MM/` du coffre, sous le même nom lisible. Le signet
      du coffre est résolu sans monter de volume, hors du fil principal ; le coffre est relu après.
- [x] Repli : coffre absent, racine introuvable (partage démonté : jamais de dossier créé sous
      /Volumes) ou écriture refusée → « Documents analysés », et l'import le dit (« Le coffre n'est
      pas joignable : … Vous pourrez le mettre dans le coffre depuis l'accueil. ») ; pour un lot,
      le bilan donne le nombre.
- [x] Le coffre lit toujours `coffre md viewer`, quel que soit son motif (`VaultStore.lire`).
- [x] Un document du coffre s'ouvre avec l'accès du coffre (`VaultStore.portee(de:)`) : à la fin
      d'un import, depuis les récents.
- [x] Réglage « Ranger les imports dans le coffre » (actif par défaut) dans le popover des réglages
      du coffre, avec l'option. Le popover a désormais une largeur fixe : ses textes étaient coupés.
- [x] « Mettre dans le coffre » : menu de la carte, menu contextuel et balayage de la ligne d'un
      document analysé, quand un coffre est choisi. Le document va au dossier du mois de sa
      création, même nom et même contenu (ses annotations le suivent) ; un document identique déjà
      là : celui de « Documents analysés » est seulement retiré. Il quitte les récents (son signet
      ne mène plus nulle part).
- [x] Vu au simulateur iPad (coffre de test, `OKIA_LOT`) : un PDF importé va dans
      `coffre md viewer/2026/11/12/` et apparaît dans le coffre ; dossier du jour en lecture seule →
      repli dans « Documents analysés » avec le message ; « Mettre dans le coffre » le déplace ; le
      réglage s'affiche entier. Compilation Mac réussie. 15 langues (« Store » en allemand,
      espagnol et italien, comme le reste de l'app).
- [x] Par année et par mois, comme les rapports (Patrick, 12/11 : « on prévoit aussi une structure
      année mois ») : `coffre md viewer/AAAA/MM/` ; vu au simulateur (`coffre md viewer/2026/11/`).
      « Documents analysés » garde AAAA/MM/JJ.
- [ ] À essayer avec le vrai coffre sur le partage de l'iMac (iPhone à travers Tailscale, Mac),
      partage endormi compris.
- [ ] Pas fait : « Mettre dans le coffre » depuis le lecteur (seulement depuis l'accueil) ; la
      description de l'action Raccourcis « Importer » parle encore de « Documents analysés ».

## L'annotation touchée qui ne se montrait pas (signalé par Patrick le 12 novembre 2026)

Patrick, sur l'appareil (build 161) : « Lorsque j'ouvre un fichier depuis l'annotation, l'app ne se
positionne pas sur l'annotation. »

- [x] Causes probables (pas reproduites au simulateur iPad, où la vue ne change pas de taille) :
      à l'ouverture, la vue du lecteur change de taille (la feuille qui se ferme, les barres) et
      `VueWebLecteur` remet une page lue « en haut » tout en haut, à 0,15 et 0,6 s — par-dessus
      notre défilement ; et les cartes et diagrammes, dessinés après, repoussent le texte.
- [x] `annotations.js` : la page se recale sur l'annotation (et le halo la suit) à 0,3, 0,7, 1,2,
      2 et 3 s, tant qu'on n'a pas touché la page (toucher, molette, clavier).
- [x] Vu au simulateur du Duo, un diagramme Mermaid en tête du document : surlignage du paragraphe
      34 et note manuscrite au tiers de l'écran.
- [ ] À revoir sur l'appareil de Patrick. Pas couvert : le livre du Duo (deux pages) ne défile pas
      jusqu'à l'annotation.

## Les annotations sans document (demandé par Patrick le 12 novembre 2026)

Patrick : « Que faire avec les annotations qui n'ont plus de document ? » ; choix : relier et effacer.

- [x] Prudence : « introuvable » veut dire introuvable sur cet appareil (un document du Mac
      seulement, ses annotations venues par iCloud) ; effacer efface partout. Rien d'automatique.
- [x] Menu (…) sur l'en-tête d'un document introuvable : « Relier à un document… » et « Effacer ces
      annotations » ; en bas de la liste, « Effacer les annotations introuvables (N) » dès qu'il y en
      a plusieurs, la recherche des documents finie. Chaque effacement demande confirmation, qui
      dit « sur tous vos appareils » et invite à vérifier d'abord.
- [x] `AnnotationsStore.relier(cle:a:)` : les annotations passent au document choisi, ajoutées aux
      siennes (sans doublon), puis l'ancienne clé est effacée ; le document s'ouvre, celles dont le
      texte ne s'y retrouve pas y sont signalées comme non retrouvées. `effacer(cle:)` : la
      synchro efface aussi la copie iCloud.
- [x] Le choix du fichier passe par le sélecteur d'UIKit (`SelecteurDocument`) dans sa feuille :
      un second `.fileImporter` (l'accueil a le sien) ne s'ouvrait pas.
- [x] Vu au simulateur iPad : le document d'essai modifié (diagramme ajouté) rend ses 3 annotations
      introuvables ; reliées (`OKIA_RELIER`, Debug : le sélecteur ne se manie pas au simulateur),
      elles retrouvent le document du coffre ; « Ancien document » effacé après confirmation, les
      autres intacts. Compilation Mac réussie. 15 langues.
- [ ] À essayer sur l'appareil : relier par le sélecteur de fichiers.

## Les annotations dans le document (demandé par Patrick le 12 novembre 2026)

Patrick : « Penses-tu qu'il est possible de stocker les annotations dans le document ? Sur le
modèle des images ? » ; choix : « Partout si possible ».

- [x] Le bloc : `<!-- md-viewer-annotations` + JSON + `-->` à la fin du fichier, après une ligne
      vide (`AnnotationsIntegrees`). Les « -- » du JSON s'écrivent « -\u002d ». Sans le tracé
      PencilKit (rien ne le relit ; l'image de la note suffit). Hors de l'empreinte, comme tout
      commentaire : l'écrire ne change pas la clé des annotations.
- [x] Retiré du texte dès la lecture (`MarkdownLoader`, rapport distant, `OKIA_RENDER_FILE`) : ni
      le rendu, ni le diaporama, ni les notes de l'orateur ne le voient ; retiré aussi de l'analyse
      et de la recherche du coffre.
- [x] Écrit à chaque ajout ou effacement, et au « Relier », hors du fil principal, coordonné, une
      écriture à la fois — seulement dans un fichier Markdown hors de l'app, lisible en UTF-8, et
      qui n'a pas changé depuis l'ouverture. Ailleurs (pièce jointe, Word/PDF converti), le
      stockage local seul.
- [x] À l'ouverture, le plus récent l'emporte : le bloc (`ecrit`) ou le stockage local (`ecrit`,
      nouveau ; absent = ancien). Un bloc plus récent devient le stockage local (liste, marque
      « annoté », iCloud), en gardant les tracés d'ici.
- [x] Les réécritures du fichier par l'app (note de l'orateur, diapositive masquée) gardent le
      bloc ; « Partager le Markdown » l'inclut.
- [x] Vu au simulateur iPad : un fichier annoté « ailleurs » (bloc seul, « -- » et « --> » dans la
      citation) montre ses deux annotations, et le stockage local les reprend ; « Relier » inscrit
      le bloc dans un fichier, qui, rouvert sans stockage local, retrouve son surlignage.
      Compilation Mac réussie.
- [ ] À essayer sur l'appareil : annoter un document du coffre sur l'iPad, l'ouvrir sur le Mac
      (coffre sur le partage de l'iMac) ; un fichier d'iCloud Drive ; une pièce jointe (rien
      d'écrit).
- [ ] Limite : la marque « annoté » de l'accueil n'apparaît qu'une fois le document ouvert sur
      cet appareil.

## La galerie des entités du coffre qui remonte (signalé par Patrick le 12 novembre 2026)

Patrick, sur le Duo : « La liste des entités ne permet pas de scroller : elle change chaque fois et
remonte ».

- [x] Cause probable : une grille paresseuse par genre dans une pile paresseuse, aux cartes d'une ou
      deux lignes de nom et aux photos qui arrivent au défilement ; SwiftUI corrigeait ses hauteurs
      estimées et ramenait la page vers le haut. Le bandeau du haut grandissait aussi pendant la
      lecture des documents (barre de progression), puis rapetissait.
- [x] Une seule `LazyVGrid`, un genre par `Section` ; le nom réserve toujours deux lignes (toutes
      les cartes ont la même hauteur) ; le bandeau garde sa hauteur : la lecture prend la ligne des
      chiffres, sa progression un filet au pied du bandeau.
- [x] Vu au simulateur du Duo (coffre d'essai, 47 documents) : défilement stable, pendant la lecture
      comme après. Compilation Mac réussie.
- [ ] Pas reproduit tel quel : le coffre d'essai n'a pas de photos Wikidata. À revoir sur le vrai
      Duo avec le coffre de l'iMac.

## Toucher une entité ; corriger depuis l'analyse du coffre (demandé par Patrick le 12 novembre 2026)

Patrick : « En cliquant sur les entités on devrait afficher le détail de l'entité », puis « on
devrait pouvoir corriger les entités aussi depuis la galerie analytique ».

- [x] Une entité colorée touchée dans la page (`mark.ner-tag`, `render.js`) envoie son nom
      (`entiteTapped`) ; le lecteur ouvre sa fiche (`FicheEntiteView`) dans une feuille, l'analyse
      du document lancée au besoin. Aussi dans la page de droite du livre. Pas en mode Annoter ;
      sans l'option, le panneau des entités ; un nom que l'analyse n'a pas retenu, le panneau aussi.
- [x] Les corrections communes aux deux analyses (`CorrecteurEntites`) : `MenuSignalerErreur`,
      `ChoixFicheView`, `ChoixMemeEntiteView` génériques. `AnalyseCoffre` les applique (fiche
      choisie, aucune fiche, fiche refusée, photo) et se rassemble aussitôt.
- [x] Dans l'analyse du coffre : menu contextuel des cartes de la galerie et des lignes de la
      liste ; bouton « Signaler une erreur » sur la fiche d'une entité du coffre.
- [x] Vu au simulateur iPad : « Nvidia » touché dans un rapport ouvre sa fiche ; les menus
      s'ouvrent dans la galerie et la fiche du coffre. Compilation Mac réussie.
- [ ] Pas confirmé au simulateur : le choix final d'un sous-menu (les touchers n'y prennent pas).
      À essayer sur l'appareil : « Mauvais genre », « Ce n'est pas une entité » depuis la galerie.
- [ ] Pendant la lecture des documents, la galerie se met à jour tous les dix documents et
      referme un menu contextuel ouvert.

## Le coffre partagé entre les appareils (demandé par Patrick le 12 novembre 2026)

Patrick : « est-ce qu'on peut partager l'emplacement du coffre entre les appareils par icloud ? »,
puis « on laisse ainsi le choix : mettre le coffre dans icloud ou mettre le coffre dans un partage
réseau ».

- [x] Deux places pour le coffre, dans l'accueil (sans coffre) et sous « Changer » : **dans iCloud
      Drive** (le dossier « Coffre » de md Viewer, `VaultStore.mettreDansICloud`) ou **un dossier**
      (partage réseau, disque), comme avant.
- [x] L'emplacement voyage par le stockage clé-valeur d'iCloud (`CoffrePartage`, droit
      `ubiquity-kvstore-identifier` ajouté, iOS et Mac) : genre, nom, chemin lisible, appareil.
      Un coffre iCloud est pris aussitôt par un appareil qui n'en a pas ; un dossier est proposé
      (« Sur votre iPhone, le coffre est « X » (chemin). Choisir ce dossier… · Ignorer »).
- [x] Vu au simulateur iPad (harnais Debug `OKIA_SUGGESTION=dossier|icloud`) : la suggestion et les
      deux choix ; sans compte iCloud, « iCloud Drive n'est pas disponible ». 15 langues.
      Compilation Mac réussie, signée avec le nouveau droit.
- [ ] À essayer sur les appareils : coffre iCloud choisi sur l'iPhone, retrouvé seul sur l'iPad et
      le Mac ; partage de l'iMac choisi sur le Mac, proposé sur l'iPhone. Le build TestFlight dira
      si le profil de distribution accepte le nouveau droit.

## Les partages chiffrés d'ok-ia.ch par QR code (demandé par Patrick le 15 novembre 2026, 1.5.1)

Consigne : `docs/md-viewer/instructions-partage-qr.md` du dépôt fornews (contrat avec le site), transmise
par la session « fornews.ai 1.8 ». Le service du site (`/api/partage/…`, `/p/<id>/document.okia`) est
préparé par la session « Gestion de OK-ia.ch » ; il n'est pas encore en ligne (POST de la clé : 404).

- [x] `PartageOKia.swift` : lien `mdviewer://partage?id=<22>&j=<22>` contrôlé (base64url, 22 caractères,
      tout autre paramètre ignoré, jamais une URL suivie) ; échange du jeton d'abord, puis
      téléchargement, puis déchiffrement AES-256-GCM (en-tête « OKIA » v1, AAD `ok-ia.ch/p/<id>`).
- [x] `TransportOKia` : adresses bâties ici, toujours `https://ok-ia.ch` ; session éphémère (ni cache ni
      cookie), 20 s, 20 Mo lus au plus, redirection hors d'ok-ia.ch refusée. Derrière le protocole
      `TransportPartage`.
- [x] Route `partage` dans `handleScheme` : bandeau « Ouverture de « Partage d'ok-ia.ch » … », document
      sans fichier titré par son premier `#` ; ni récents, ni signet, ni journal (l'app n'a pas d'état
      restauré). Messages 410 / 404 / 429 / réseau / version / illisible / trop gros en 15 langues.
- [x] Banc `tools/BancPartage/banc.sh` : le vecteur redonne exactement `texte_clair` ; mauvaise clé, autre
      identifiant (AAD), octet modifié, version 2, autre en-tête, fichier tronqué ; liens piégés ;
      faux transport (200, 410, 404, 429, 500 : le document n'est jamais demandé après un refus).
      27/27.
- [x] Harnais Debug `OKIA_PARTAGE_VECTEUR=<dossier>` (refusé par le script d'envoi) : au simulateur du Duo,
      le lien d'exemple ouvre « Partage de démonstration » (é ü ß ✓) ; sans harnais, ok-ia.ch répond 404 et
      l'alerte dit « Ce partage a expiré ou a été retiré. ». Mac Catalyst compilé.
- [ ] Essai de bout en bout avec le partage d'essai que publiera la session « Gestion de OK-ia.ch ».
- [ ] Plus tard (consigne § 7) : lien universel `applinks:ok-ia.ch`, scanner intégré (VisionKit).

## Les vignettes gardées (Patrick, 18 novembre 2026)

Patrick : « Est-ce que on conserve les vignettes en cache », puis « Corrige ».

- [x] Une fiche et une vignette par chemin (`Caches/Vignettes-2`), la date de modification du
      document dans la fiche : un document modifié remplace sa vignette au lieu d'en ajouter une.
- [x] Un document qui ne répond pas (partage déconnecté) garde sa dernière vignette ; une carte du
      coffre ou un récent qu'on ne peut résoudre prend le chemin noté dans son signet.
- [x] Ménage au lancement : l'ancien dossier `Vignettes` retiré (recalcul une fois), les vignettes
      qu'aucune carte n'a montrées depuis 60 jours effacées.
- [x] Au simulateur : coffre illisible au lancement → vignette et titre gardés ; document modifié →
      nouvelle vignette, même fichier ; vieille fiche et ancien dossier effacés.
- [ ] À essayer : l'iPad avec le partage de l'iMac déconnecté au lancement.

## Export ePub et PDF des dossiers fornews (Patrick, 19 novembre 2026, par la session fornews)

fornews compose le Markdown du « dossier » (histoire, frise en tableau, carte, articles) ; md Viewer
produit les fichiers. Cahier des charges : `fornews.ai/docs/md-viewer/DEMANDE-EXPORT-EPUB-PDF.md`.

- [x] « Exporter en ePub » dans le menu Partager : ePub 3 tiré des blocs de l'export Word
      (`EPUBExport.swift`), images téléchargées et embarquées, diagrammes en PNG, cartes en JPEG ;
      une image introuvable laisse son texte alternatif. Table des matières des # et ##.
      Métadonnées : l'en-tête YAML (`titre`, `langue`, `date`, `auteur`), sinon le titre, la langue
      détectée et le jour. Libellé en 15 langues.
- [x] `exportModel` (render.js) porte l'adresse des liens (`lien`) et le texte alternatif des
      images (`alt`) ; Word et PowerPoint les ignorent.
- [x] PDF : liens cliquables reposés après l'impression (`LiensPDF`, y compris les liens coupés
      sur deux lignes ou deux pages) ; titre isolé repéré par sa position (un titre sous un tableau
      n'était pas vu).
- [x] Sur Mac, PDF, Word et ePub s'enregistrent par un panneau ; sur iPhone et iPad, la feuille
      de partage.
- [x] Au simulateur, dossier d'essai de 30 lignes de frise : ePub bien formé (xmllint), 64 liens
      dans le PDF A4 de 6 pages, carte et diagramme entiers.
- [ ] Limite connue : le moteur d'impression d'iOS peut couper une ligne de tableau entre deux
      pages (il ignore `break-inside: avoid`).
- [x] Trois vrais dossiers de fornews (rapport de veille, revue de presse, présentation ; hors
      dépôts, dans `~/fornews-bancs/exemples-md-viewer/`), passés au simulateur :
  - ePub : les cartes HTML de fornews (bandeau, sources, coupures, échéances, déroulé)
    perdaient le texte qui court entre deux blocs, dont le titre et le lien de chaque
    article d'une revue de presse ; leurs morceaux se collaient (« 36 articles6 sources »)
    ou partaient en un paragraphe par `<div>` (« DÉC. » / « 15 » / « mar. »). Désormais une
    carte qui ne porte que du texte fait un paragraphe, ses blocs séparés par « · » dans une
    rangée flex ou grid et par un retour à la ligne ailleurs ; les pastilles d'initiales et
    ce qui porte `aria-hidden="true"` sont ignorés ; une barre de graphique sans texte dit
    son infobulle ; l'image « à la une », un fond CSS, est embarquée. Vaut aussi pour Word.
  - Word : les retours à la ligne s'écrivaient tels quels dans le texte (une espace pour
    Word) ; ce sont maintenant des sauts de ligne `<w:br/>`.
  - PDF : les sections repliées (`<details>`, « Autres articles (13) ») ne s'imprimaient
    pas ; elles sont dépliées le temps de l'export. Deux liens au même début (« Nicole
    Kidman et Sandra Bullock se… » / « … : leur film… ») : le premier se posait sur le
    second ; un début n'est retenu que si la suite du lien est juste en dessous. Revue de
    presse : 15 adresses sur 15 posées.
  - La carte `leaflet` passe en image dans l'ePub et le PDF, comme les diagrammes ; elle
    suit le thème de l'écran (sombre si l'appareil l'est).
- [ ] À essayer : le panneau d'enregistrement sur Mac. (L'ePub dans Livres : vérifié par Patrick le
      1/12/2026.)

## Blocages sur iPhone au build 185 (Patrick, 23 novembre 2026)

Deux retours TestFlight « Bloque » / « Blocage » (iPhone, iOS 27.2.1) ; les journaux, sans
journal dans TestFlight, lus sur l'iPhone (`devicectl … systemCrashLogs`) et symbolisés avec
l'archive du build 185 : deux fois `0x8BADF00D`, le fil principal arrêté dans
`URL(resolvingBookmarkData:)` ← `VaultStore.resolveFolder` ← `VaultStore.portee(de:)` ←
`DocumentStore.open(url:)` ← `onOpenURL`. Un fichier confié à md Viewer faisait résoudre le
signet du coffre, sur un partage réseau ; même `.withoutMounting`, la résolution attend le service
Fichiers, et iOS tuait l'app (10 s).

- [x] `portee(de:)` reconnaît un fichier hors du coffre au chemin noté dans le signet, sans le
      résoudre ; `porteeHorsFil(de:)` résout hors du fil principal.
- [x] Un fichier confié à l'app (`handleIncoming`) s'ouvre par `ouvrirHorsFil`, comme un récent.
- [x] Une seconde fenêtre (`FenetreDocument.ouvrir`) passe par `portee(de:)`.
- [ ] À essayer sur l'iPhone : coffre sur le partage de l'iMac déconnecté, « Ouvrir dans md Viewer »
      depuis Fichiers et depuis fornews.
