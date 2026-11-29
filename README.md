# OK-ia Markdown Viewer (iOS)

> Ce que les algorithmes ignorent encore. — [ok-ia.ch](https://ok-ia.ch)

**md Viewer est fait pour lire ce que génèrent les IA.** Les assistants d'IA écrivent en
Markdown — rapports, synthèses, veilles, comptes rendus, avec leurs tableaux, leurs diagrammes
Mermaid et leurs cartes. md Viewer en fait de vrais documents à lire, à présenter, à résumer et
à traduire, plutôt qu'un texte brut constellé d'astérisques.

Application iOS native (SwiftUI) qui ouvre des fichiers **Markdown contenant des diagrammes
Mermaid** et les affiche **exactement selon le principe du viewer de ok-ia.ch** : même charte,
même pipeline (frontmatter, callouts Obsidian, wiki-links, coloration NER), même thème Mermaid
normalisé. Les documents peuvent aussi être **présentés en diaporama plein écran** (mode Keynote/
PowerPoint). Tout fonctionne **100 % hors-ligne** — `marked`, `mermaid` et `leaflet` sont embarqués
dans l'app.

Distribution : **App Store** (en vente : la **1.4** sur iPhone, iPad et Mac) ; les préversions
passent par **TestFlight** (`scripts/deploy-testflight.sh`) — la **1.5** y est en test depuis le
6 novembre 2026 (builds 156 à 164 sous le numéro 1.5.1, demandé par erreur, puis de nouveau 1.5
dès le build 165).

---

## Fonctionnalités

- **Ouverture d'un `.md` de 3 façons** : depuis une autre app / un navigateur (« Ouvrir dans… »),
  depuis Fichiers.app (« Partager → Envoyer vers… »), et via un bouton **Ouvrir un fichier** intégré.
- **Rendu fidèle ok-ia.ch** : charte noir/gris/blanc/orange, titre Nunito 900, barre de méta
  (source · date fr-CH · temps de lecture · « Lire l'article ↗ »).
- **Pipeline Markdown** (ordre identique à ok-ia.ch) : frontmatter YAML → blocs Mermaid → callouts
  Obsidian → wiki-links → coloration NER → `marked.parse` → normalisation/recoloration du thème
  Mermaid.
- **Les images ne bloquent jamais l'affichage** : elles portent `loading="lazy"` et se chargent
  quand on scrolle jusqu'à elles ; une image morte se retire elle-même (avec sa légende) sur son
  événement `error`. Le pipeline sondait auparavant **chaque** image distante avant de peindre le
  moindre pixel, en la téléchargeant entièrement — mesuré sur un briefing de 858 articles et
  815 images : **2 427 ms → 336 ms**, et l'écran restait blanc bien plus longtemps sur réseau réel.
- **Document volumineux** : au-delà de 2 M de caractères, un message « rendu en cours » est peint
  avant le parsing, qui monopolise ensuite le thread. La cession se fait par `setTimeout`, jamais
  par `requestAnimationFrame` — celui-ci ne se déclenche pas quand la vue est masquée, et le
  document ne se rendrait alors jamais.
- **Zoom diagramme plein écran** : tap → overlay ; pincer (0.5×–6×), glisser, double-tap
  (ajuster ↔ zoom), bouton « ajuster à l'écran », fermer ✕ + swipe-down. SVG **vectoriel**, net à fort zoom.
- **Image en plein écran** : un tap sur une image du document l'ouvre en plein écran — même
  visionneuse zoomable que les diagrammes (pincer, glisser, double-tap, swipe-down pour fermer).
- **Mode Diaporama (présentation)** : affiche le document en plein écran, une diapositive par bloc
  séparé par `---`, façon Keynote/PowerPoint (mise à l'échelle adaptative, 5 transitions, navigateur
  de vignettes). Voir la section dédiée plus bas.
- **Cartes géographiques Leaflet** (à la façon du plugin Obsidian Leaflet) : bloc <code>```leaflet</code>
  avec `marker: lat, long, [[Lien]]`, fonds de carte OpenFreeMap clair/sombre + OpenStreetMap, popups,
  cadrage auto sur les points. Bouton **plein écran ⛶** pour panner/zoomer en portrait ou paysage.
  Leaflet et MapLibre sont **bundlés offline** (`Web/vendor/leaflet.{js,css}`, `images/`,
  `maplibre-gl.{js,css}`, `leaflet-maplibre-gl.js`) ; seules les tuiles nécessitent le réseau.
  Les fonds clair/sombre sont les styles vectoriels `positron` et `dark` d'OpenFreeMap — ni clé,
  ni quota, ni compte — dessinés par MapLibre dans un calque Leaflet. Sans connexion, la carte affiche **« Carte indisponible hors connexion »**
  et la **liste des marqueurs** plutôt qu'un rectangle gris muet — déclenché par `navigator.onLine`
  et, parce que celui-ci ne signale qu'un lien et non une joignabilité (portail captif, CDN mort),
  aussi par les erreurs de tuiles.
- **Apple Intelligence** : quand le modèle on-device est disponible (iOS 26 / macOS 26+), un
  menu ✦ apparaît dans la barre du lecteur, avec **deux entrées**. Gardé par `@available` +
  `#if canImport(FoundationModels)` et par `DocumentSummarizer.isAvailable` → le menu entier
  **disparaît** sur les appareils sans Apple Intelligence, plutôt que d'afficher des options
  qui échoueraient.
  - **Résumé du document** : le framework *Foundation Models* génère un résumé **structuré en
    Markdown** (chapitres, **gras**, listes), rendu avec la charte de l'app.
    Voir `DocumentSummarizer` dans `ReaderView.swift`.
  - **Discuter avec le document** : questions/réponses multi-tours **ancrées sur le document
    seul**. Les réponses suivent la même mise en forme (phrase de réponse en gras, chapitres
    `##`, puces), et toute la conversation est rendue par le **moteur Markdown de l'app** —
    un seul WebView pour le fil, les questions devenant des callouts `question`. Le prompt
    traite le document comme une **donnée, jamais une consigne**, et interdit de répondre
    hors document. La **langue de réponse est celle des Réglages**, pas celle du document :
    la règle est répétée après le document dans les instructions *et* à chaque tour, et
    changer de langue reconstruit la session. Le dépassement de fenêtre de contexte efface
    l'historique et rejoue la question plutôt que de bloquer la conversation.
    L'écran d'accueil propose **cinq amorces**, dont trois **tirées du document** (entités
    wiki-liées, sinon titres de niveau 2, hors sections structurelles) — calculées sur
    l'appareil, sans appel au modèle. Voir `DocumentChatView.swift`.
  - **Document trop long pour la fenêtre de contexte** (6 000 car. pour le chat, 8 000 pour le
    résumé) : le modèle ne reçoit pas un simple préfixe — sur un briefing de 858 articles, ce
    serait les quatre premiers. Il reçoit **le début du document plus un plan tiré des titres**,
    échantillonné à pas régulier pour couvrir tout le document (858 articles → 58 titres au chat,
    couvrant 99 % du texte). Le modèle est prévenu de ce qu'il lit, et le lecteur voit la mention
    « seul son début a été analysé ». Voir `DocumentSummarizer.condensed(from:limit:)`.
- **Siri / Spotlight / Raccourcis (App Intents)** : actions exposées au système — **Ouvrir un
  rapport** (paramètre = rapport du coffre), **Ouvrir le dernier rapport**, **Résumer un rapport**
  (réutilise Apple Intelligence). Phrases FR auto-enregistrées via `AppShortcutsProvider`. Le store
  est partagé avec les intents par `AppDependencyManager`. Dispo iOS 17 / macOS 14+ (le résumé
  nécessite Apple Intelligence). Voir les types `…Intent` dans `OKiaMarkdownViewerApp.swift`.
- **Portrait + paysage** : relayout fluide, colonne de lecture élargie en paysage.
- **Mode sombre iOS** : la page passe en sombre, les diagrammes restent sur un cadre clair pour
  préserver la palette OK-ia.
- **Interface en 15 langues** depuis la 1.4 (français, anglais, allemand, espagnol, italien,
  japonais, coréen, chinois simplifié, portugais du Brésil, néerlandais, russe, ukrainien, turc,
  vietnamien, hindi) : la langue de l'appareil si elle est prise en charge, anglais sinon ; choix
  manuel dans **Réglages** sur l'écran d'accueil. Couvre les vues
  natives, les messages d'erreur, la couche web (`window.OKIA_LANG` : « Lire l'article », menus du
  diaporama) et la langue du résumé Apple Intelligence. Les App Intents (Siri/Raccourcis) sont
  traduits eux aussi, mais suivent la langue **système** — c'est le système qui les résout, hors
  de portée du réglage in-app. Les chaînes vivent dans `Localizable.xcstrings` (langue source : **français**, la clé *est* le
  texte français) ; `tr("clé")` les résout — voir `Models/Localization.swift`. Comme le choix des
  Réglages doit primer sur la langue de l'appareil, `tr` lit le bundle `.lproj` de la langue
  courante au lieu de `Bundle.main`. Le prompt de résumé Apple Intelligence est écrit nativement
  dans chaque langue (`ReaderView.instructions`), pas traduit mot à mot.
- **Fichiers récents** : les derniers `.md` ouverts sont mémorisés (bookmarks security-scoped) et
  proposés sur l'écran d'accueil.
- **Le coffre** : un dossier choisi une fois (signet security-scoped), dont les documents
  s'affichent sur l'accueil (`Models/VaultStore.swift`). Depuis la 1.5 :
  - **ce qu'il lit** : les `.md` et `.markdown` **de la racine**, et ceux de **tous les niveaux**
    des sous-dossiers de premier niveau que retient le **motif** des réglages (`*` par défaut,
    `rapports-*` jusqu'à la 1.5 — la forme du coffre de fornews). Une structure année / mois est
    donc lue entière. Dossiers cachés (`.obsidian`, `.git`) et paquets ignorés ; les fichiers
    encore dans iCloud (`.nom.md.icloud`) comptés. Le dossier `coffre md viewer` est toujours lu,
    quel que soit le motif ;
  - **les imports de l'option** (Word, PDF, PowerPoint, pages web) y vont, dans
    `coffre md viewer/AAAA/MM/` (réglage « Ranger les imports dans le coffre », actif par
    défaut, dans les réglages du coffre) ; le coffre injoignable, dans « Documents analysés », et
    l'import le dit. Un document analysé passe dans le coffre par **« Mettre dans le coffre »**
    (menu de sa carte ou de sa ligne) : même nom, même contenu, ses annotations le suivent
    (`RangementDocuments.mettreDansCoffre`) ;
  - **ses bornes** : 8 niveaux, 3 000 fichiers, 4 s de lecture (20 s sur un volume réseau) ;
    l'accueil le dit quand une borne arrête la lecture ;
  - **un dossier réseau** (partage d'un autre Mac, y compris à travers Tailscale ; serveur ajouté
    dans Fichiers) : les dossiers d'un même niveau se lisent ensemble (8 à la fois), jamais sur le
    fil principal ; la dernière liste est gardée (`coffre-liste.json`) et montrée dès l'ouverture,
    « Lecture du coffre… » la première fois ; le Mac le relit toutes les 60 s au lieu de 5 ; le
    signet se résout sans monter le volume ;
  - **les échecs sont dits** : un dossier que le système refuse de retenir (alerte), un partage
    injoignable (mention à l'accueil, la dernière liste reste affichée) ;
  - **le bouton ↻ « Recharger le coffre »** (en-tête du coffre ; sur Mac aussi Fichier › Recharger
    le coffre, ⌘R) : relit tout de suite, hors du fil principal, sans attendre la relecture
    suivante ; demandé pendant une lecture, il la suit ; seul lui remonte un partage déconnecté
    (le signet est résolu une seconde fois en laissant le système monter le volume). Pendant une
    lecture, une roue tourne à sa place.
  Harnais de test : `OKIA_COFFRE=<dossier>`, `OKIA_LATENCE_COFFRE=<ms>` (Debug).
- **Listes groupées par date** : les récents et les rapports du coffre sont découpés en tranches —
  aujourd'hui, hier, les 7 puis les 30 derniers jours, ensuite un groupe par mois. Le découpage est
  commun aux deux listes (`Models/DateGrouping.swift`) pour qu'un même fichier tombe sous le même
  intitulé où qu'on le voie ; chaque ligne porte l'heure quand le jour est déjà dit par l'intitulé,
  la date courte sinon. Les noms de mois suivent la langue **de l'app**, pas celle de l'appareil.
- **Ouverture depuis fornews.ai** : sur iPhone comme sur Mac, un rapport s'ouvre directement dans
  md Viewer par une boîte aux lettres partagée entre les deux applications — voir la section sur le
  schéma `mdviewer://`.
- **Sommaire (TOC)** : liste des titres du document avec saut direct à une section.
- **Recherche dans le document** : surlignage des occurrences + navigation précédent/suivant.
- **Partage / export** : export du rendu en **PDF** ou partage du fichier `.md` via la share sheet iOS.
  Le PDF est paginé (A4 ou Letter) ; un titre resté seul en bas de page passe à la suivante, une
  passe par titre (le premier saut décale la suite), sauf s'il ouvre sa page ou si quelque chose
  est dessiné sous lui — une image n'a pas de texte, les pixels de la page le disent
  (`ReaderWebController.strandedHeadingIDs`). Images `data:`, SVG en base64 et `<svg>` en clair y
  sont, centrés. Depuis la 1.5.1 (build 185), les **liens restent cliquables** dans le PDF
  (`LiensPDF`) et les sections repliées (`<details>`) sont dépliées le temps de l'impression.
- **Export ePub** (1.5.1, pour tous) : menu **Partager → « Exporter en ePub »**, un livre ePub 3
  à lire dans Livres — voir « Export Word, PowerPoint et ePub ».
- **Export Office (Word / PowerPoint)** : le **Rapport** s'exporte en **`.docx`** (titres, gras/italique,
  citations, listes, **tableaux éditables**, images + diagrammes) ; le **Diaporama** s'exporte en
  **`.pptx` mixte** (texte éditable + **tableaux éditables** + images/diagrammes rasterisés). Générateur
  OOXML **maison, sans dépendance** ; `.docx` ouvre Word **et** Pages, `.pptx` ouvre PowerPoint **et**
  Keynote. Voir la section dédiée.

---

## Mode Diaporama (présentation)

Le bouton **▶︎ Diaporama** (barre du lecteur, visible dès qu'un document contient **≥ 2 diapositives**)
affiche le document en **plein écran**, façon Keynote/PowerPoint.

- **Découpage** : une diapositive par bloc séparé par une ligne `---` (le frontmatter YAML et les
  lignes `---` à l'intérieur des blocs de code <code>```</code> sont ignorés).
- **Mise à l'échelle adaptative** : chaque diapo est composée dans une **toile au ratio de l'écran**,
  puis mise à l'échelle pour **occuper tout l'espace** — sans bandes vides sur iPhone (large), iPad
  (4:3) ou Mac (16:10). Images, diagrammes Mermaid et cartes sont affichés **le plus grand possible** ;
  une image seule est agrandie pour remplir la diapo.
- **Thèmes** : **Clair** (défaut), **Sombre**, **Console** (vert monospace sur noir), **Sépia**
  (papier), **Océan** (bleu nuit). Choisis via le menu **⚙** ; choix mémorisé (`localStorage`).
- **Transitions** : les 5 classiques de Keynote — **Fondu**, **Poussée**, **Entrée**, **Échelle**,
  **Retournement 3D** — et six de plus depuis la 1.3. Dans le menu **⚙** (haut-gauche) ; le choix
  est mémorisé (`localStorage`).
- **Notes de l'orateur** : un commentaire HTML `<!-- … -->` à la fin de la diapositive, montré par
  le **mode présentateur** (option Analytic, second écran). Depuis la 1.5, elles **s'écrivent dans
  l'app** (bouton **Notes** du diaporama, crayon de la colonne du présentateur ; fichiers Markdown
  modifiables seulement) — `ecrireNote` dans `presentation.js`, `Models/NotesOrateur.swift` ; la
  **conversion en présentation** peut les **proposer** ; l'**export PowerPoint** les reprend.
  L'empreinte du document ne compte pas les commentaires : écrire une note ne détache pas ses
  annotations. Détail : [guide de rédaction](docs/GUIDE-PRESENTATION.md).
- **Navigateur de diapositives** : le bouton **▦** ouvre une **grille de vignettes** (mini-rendu du
  contenu + numéro + titre) ; cliquer une vignette saute directement à la diapo, la diapo courante est
  surlignée.
- **Navigation** : flèches **←/→** (clavier matériel via `UIKeyCommand`), **balayage** tactile,
  **flèches** semi-transparentes à l'écran, bouton **fin ✕**. **Échap** ferme d'abord la grille / le
  menu, puis quitte le diaporama (retour au lecteur Markdown habituel).
- **Repère de progression** : fine ligne orange (**2 mm**) en bas de l'écran + compteur « n / total ».
- **Cartes** : affichées en **plein cadre** sous le titre, sans recouvrir les contrôles du haut ; les
  diagrammes et images restent **zoomables** par tap pendant le diaporama.
- **Plein écran** : barre d'état masquée ; sur iPhone, passage automatique en **paysage**.

Implémentation : `Web/presentation.{html,js,css}` (moteur autonome qui réutilise le pipeline de rendu
via `window.OKIA.renderFragment`) + `PresentationView` / `PresentationWebView` / `KeyCapturingWebView`
dans `ReaderView.swift`.

> 📝 **Rédiger une présentation** : voir le [guide de rédaction](docs/GUIDE-PRESENTATION.md) (format
> Markdown attendu, découpage des diapos, conseils images inline, modèles, commandes). Il sert aussi
> d'instructions à coller dans une config d'assistant pour générer des présentations exploitables.

---

## Export Word (.docx), PowerPoint (.pptx) et ePub

Deux exports « bureautique », via un **générateur OOXML maison sans dépendance**
([`Models/OOXMLExport.swift`](OKiaMarkdownViewer/Models/OOXMLExport.swift) — écriture ZIP + builders
DOCX/PPTX, Foundation pur donc validable hors-app).

- **Rapport → Word (`.docx`)** : menu **Partager → « Exporter en Word (.docx) »**. Produit un
  document éditable : titres, paragraphes, **gras/italique/code**, citations, listes à puces/numérotées,
  **tableaux éditables** bordurés, images + diagrammes.
- **Diaporama → PowerPoint (`.pptx`, mixte)** : menu **⚙ → Export → « PowerPoint (.pptx) »**. Une
  diapo par bloc, en **texte éditable** (titre + puces) + **tableaux éditables** (`a:tbl`) + **images**
  (diagrammes Mermaid rasterisés, photos intégrées) positionnées, et, depuis la 1.5, les **notes de
  l'orateur** dans la page de notes de chaque diapositive (`notesSlideN.xml`, `notesMaster1.xml`).

**Pipeline** : le JS `window.OKIA.exportModel(container)` parcourt le DOM rendu → blocs ordonnés et
**rasterise en PNG** les diagrammes Mermaid, les **images SVG** (`imgToPng`) et les **`<svg>` écrits
en clair** (1.5), à leur taille d'affichage × 2 — Word, PowerPoint et `UIImage` ne lisent pas le
SVG ; les images paresseuses hors de l'écran sont chargées avant. Côté Swift, `OOXMLExportBridge`
télécharge les images distantes (natif, sans souci CORS), **décode les images `data:`** des
documents importés (1.5 : elles disparaissaient de l'export), les dimensionne, puis appelle
`DocxBuilder` / `PptxBuilder` ; le fichier part dans la share sheet. Bancs :
`tools/render-tests/export-images.html`, `notes.html`.

- **Rapport → ePub 3 (`.epub`)** (1.5.1, build 185, pour tous) : menu **Partager → « Exporter en
  ePub »**. Tiré des mêmes blocs que l'export Word ([`Models/EPUBExport.swift`](OKiaMarkdownViewer/Models/EPUBExport.swift)) :
  table des matières des titres `#` et `##`, images téléchargées et embarquées, diagrammes en PNG,
  cartes `leaflet` en JPEG avec leur légende, liens gardés ; une image introuvable laisse son texte
  alternatif. Métadonnées : l'en-tête YAML (`titre`, `langue`, `date`, `auteur`), sinon le titre, la
  langue détectée et le jour. Le livre s'ouvre dans Livres sur iPhone, iPad et Mac.
- **Les cartes HTML des dossiers fornews** (bandeau, sources, coupures, échéances, déroulé) passent
  dans l'ePub et le Word : une carte qui ne porte que du texte devient un paragraphe, ses morceaux
  séparés par « · » dans une rangée et par un retour à la ligne ailleurs ; les pastilles d'initiales
  et ce qui porte `aria-hidden="true"` sont ignorés ; l'image d'un fond CSS est embarquée.
- **Où le fichier arrive** : sur Mac, PDF, Word et ePub s'enregistrent par un panneau ; sur iPhone
  et iPad, par la feuille de partage.

> **Couverture des 4 cibles** : `.docx` s'ouvre dans **Word et Pages** ; `.pptx` s'ouvre dans
> **PowerPoint et Keynote** (import OOXML d'Apple). Les formats Apple natifs `.key`/`.pages` (fermés)
> ne sont pas générés directement. Les **cartes** sont exportées en **image** (JPEG, avec la liste
> des lieux en légende) ; si la rastérisation échoue, en **liste de marqueurs** (texte). Validé hors-app : `.docx` via `textutil`,
> `.pptx` via QuickLook (moteur Office/iWork de macOS).

---

## Prérequis

- **Xcode 27.1+** — c'est le **SDK** qui décide de ce que l'on peut appeler : la charnière de
  l'iPhone Duo (`UIHingeInteraction`, `ArrangementView`) n'existe qu'au SDK 27.1. Livré aujourd'hui
  avec **Xcode 27.2**. ⛔ Le code du Duo est derrière `#if DUO_SDK`, défini dans `project.yml` pour
  tous les SDK iOS : la condition ne visait d'abord que le SDK 27.1, et le passage à Xcode 27.2 a
  fait partir les builds 152 et 153 **sans le Duo**, sans la moindre erreur (11/11/2026). Le script
  de livraison le vérifie désormais (voir « Livraison TestFlight »).
- **iOS/iPadOS 26.4+ et macOS 26.4+** (cibles de déploiement depuis la 1.2).
- **XcodeGen** — le `.xcodeproj` est généré à partir de [`project.yml`](project.yml) (non commité).

```bash
brew install xcodegen
```

## Build & exécution

```bash
# 1. Générer le projet Xcode depuis project.yml
xcodegen generate

# 2. Ouvrir dans Xcode
open OKiaMarkdownViewer.xcodeproj
```

Dans Xcode : sélectionnez un simulateur ou un appareil, puis **Run** (⌘R).
Au premier lancement, l'écran d'accueil propose **Ouvrir un fichier** ou **Voir un exemple**
(le fichier [`Samples/Demo.md`](OKiaMarkdownViewer/Samples/Demo.md) couvre flowchart, séquence,
gantt, pie, mindmap, callouts, wiki-links et NER).

### Vérification ligne de commande

```bash
xcodebuild -project OKiaMarkdownViewer.xcodeproj -scheme OKiaMarkdownViewer \
  -destination 'platform=iOS Simulator,name=iPhone 17' build
```

> **Statut build** : `** BUILD SUCCEEDED **` sur simulateur iOS 26.5 (iPhone 17). L'app a été
> installée et lancée sur simulateur, et le rendu natif (WKWebView) a été vérifié de bout en bout :
> ouverture via `onOpenURL`, titre + barre de méta, légende NER, wiki-links, callouts, et les
> diagrammes Mermaid (flowchart, séquence, gantt, pie, mindmap) à la charte OK-ia.
>
> **Pré-requis plateforme** : il faut la **plateforme iOS installée** (SDK + runtime simulateur
> assorti). Si `xcodebuild` répond *« iOS XX.X is not installed »*, lancez :
> ```bash
> xcodebuild -downloadPlatform iOS
> ```
> (ou *Xcode → Settings → Components*). C'est requis pour tout build iOS, y compris l'archive TestFlight.

---

## Structure du projet

```
OKiaMarkdownViewer/
├── OKiaMarkdownViewerApp.swift     # @main, DocumentStore, .onOpenURL (cold + warm)
├── Info.plist                      # Document Types + UTI + orientations + export compliance
├── Assets.xcassets/                # AppIcon (1024, sans alpha) + AccentColor (#E8972E)
├── Models/
│   ├── MarkdownDocument.swift      # chargement UTF-8 → Latin-1, security-scoped, sans UIKit
│   ├── OOXMLExport.swift           # ZIP + builders DOCX/PPTX + bridge (export Word/PowerPoint)
│   ├── Analytic/                   # 1.4 : entités, Wikidata, cache, corrections signalées
│   └── Import/                     # 1.4 : import Word, PDF (OCR), PowerPoint ; rédaction IA
├── Fornews/                        # 1.4 : code de fornews.ai copié mot pour mot (copier-fornews.sh)
├── PageWeb/                        # 1.4 : extraction d'une page, fiche de lecture, traduction
├── Views/
│   ├── RootView.swift              # routage + .fileImporter + alertes
│   ├── EmptyStateView.swift        # accueil (ouvrir / exemple)
│   ├── ReaderView.swift            # barre titre + overlay zoom + Diaporama (PresentationView)
│   ├── MarkdownWebView.swift       # WKWebView + message handlers + injection JSON sûre
│   └── DiagramZoomView.swift       # overlay pinch/pan/double-tap (SVG) + ImageZoomView
├── Web/                            # (référence de dossier — copiée verbatim dans le bundle)
│   ├── renderer.html               # gabarit lecteur ; charge vendor + thème + render.js
│   ├── presentation.html           # gabarit diaporama ; vendor + render.js + presentation.js
│   ├── render.js                   # pipeline complet OK-ia (+ renderFragment, zoom image)
│   ├── presentation.js             # moteur diaporama (découpe ---, fit, transitions, navigateur)
│   ├── presentation.css            # styles diaporama (toile, progression, vignettes)
│   ├── mermaid-okia-theme.js       # thème + normalizeMermaidPalette + applyMermaidTextColors
│   ├── style.css                   # charte, callouts, wiki-links, NER, mermaid, dark mode
│   ├── fonts/Nunito-{Black,Regular}.woff2
│   └── vendor/marked.min.js, mermaid.min.js, leaflet.{js,css}   # bundlés offline (aucun CDN)
└── Samples/Demo.md                 # document de démonstration
Partage/                            # 1.4 : extension de partage (Safari → fiche de lecture)
```

## Bundling des assets (offline, aucun CDN)

Les bibliothèques sont téléchargées une fois puis **commitées** dans `Web/vendor/` ; l'app ne fait
aucun appel réseau pour le rendu.

| Lib | Version | Fichier | Source |
|-----|---------|---------|--------|
| marked | **18.0.5** | `Web/vendor/marked.min.js` (UMD `lib/marked.umd.js`) | jsDelivr |
| mermaid | **11.15.0** | `Web/vendor/mermaid.min.js` (UMD `dist/mermaid.min.js`, expose `globalThis.mermaid`) | jsDelivr |
| leaflet | **1.9.4** | `Web/vendor/leaflet.{js,css}` + `Web/vendor/images/` (marqueurs) | unpkg |
| Nunito | 5.x | `Web/fonts/Nunito-{Black,Regular}.woff2` | Fontsource |

> Le build **UMD** de Mermaid est requis : le build ESM (`.mjs`) ne se charge pas sous `file://`
> dans une `WKWebView` (CORS de module). Pour mettre à jour :
> ```bash
> curl -fsSL https://cdn.jsdelivr.net/npm/marked@<v>/lib/marked.umd.js  -o OKiaMarkdownViewer/Web/vendor/marked.min.js
> curl -fsSL https://cdn.jsdelivr.net/npm/mermaid@<v>/dist/mermaid.min.js -o OKiaMarkdownViewer/Web/vendor/mermaid.min.js
> ```

## Ouverture de fichiers — détails techniques

- `Info.plist` déclare `CFBundleDocumentTypes` (`net.daringfireball.markdown` + `public.plain-text`,
  `LSHandlerRank = Alternate`) et `UTImportedTypeDeclarations` pour `md`/`markdown`/`mdown`/`mkd`/`markdn`.
- `LSSupportsOpeningDocumentsInPlace` + `UIFileSharingEnabled` → visible dans Fichiers et le partage.
- `OKiaMarkdownViewerApp` gère `.onOpenURL` (lancement à froid **et** à chaud).
- Le bouton **« Ouvrir un fichier »** (et **⌘O** sur Mac) ouvre le sélecteur via **un seul**
  `.fileImporter` dans `RootView`, dont les types autorisés basculent fichier ↔ dossier-coffre
  selon un drapeau `importFolder`. (SwiftUI ne supporte pas deux `.fileImporter` sur la même vue :
  empilés, le sélecteur ne s'affiche pas — d'où ce pilotage unique.)
- `MarkdownLoader` gère `startAccessingSecurityScopedResource`, une copie coordonnée en repli,
  et le décodage UTF-8 → ISO Latin-1.
- Le Markdown est passé à la WKWebView via `evaluateJavaScript` avec une **chaîne JSON encodée**
  (jamais concaténée dans du HTML) → aucune injection possible.

### Ouvrir un fichier depuis un site web — schéma `mdviewer://`

L'app enregistre le schéma d'URL `mdviewer://` (`CFBundleURLTypes` dans `Info.plist`, géré par
`DocumentStore.handleScheme`). Un site web peut donc ouvrir un rapport **directement dans l'app**
(si elle est installée) :

- **Fichier `.md` hébergé** — l'app le télécharge (https) et l'affiche :
  ```
  mdviewer://open?url=<URL https du .md, encodée>
  ```
  ```html
  <a href="mdviewer://open?url=https%3A%2F%2Fok-ia.ch%2Frapports%2Fmon-rapport.md">
    Ouvrir dans md Viewer
  </a>
  ```
  ```js
  location.href = 'mdviewer://open?url=' + encodeURIComponent(urlDuMd);
  ```
- **Contenu inline** (petits documents ; une URL reste limitée à quelques Ko) :
  ```js
  location.href = 'mdviewer://render?name=' + encodeURIComponent('Rapport.md')
               + '&content=' + encodeURIComponent(markdown);
  ```
- **Dépôt dans la boîte aux lettres partagée** — pour les documents qui ne tiennent pas dans une
  URL, et c'est le cas courant : le plus gros rapport mesuré fait 180 560 caractères, soit 272 037
  une fois encodés. Une URL de cette taille n'est pas ouverte, et **l'échec est silencieux**.
  L'application qui envoie écrit donc le Markdown dans le conteneur du groupe d'applications et
  n'envoie que le **nom** — jamais un chemin, dont le préfixe diffère d'une application à l'autre :
  ```
  mdviewer://fichier?nom=<nom du dépôt>
  ```
- **Une page web à mettre en fiche** (1.4, option Analytic) — l'extension de partage dépose la
  page extraite dans la boîte `BoitePages` (dossier `mdviewer-pages` du même groupe) et ouvre
  `mdviewer://pages` ; l'app relève aussi la boîte à chaque passage au premier plan. Une adresse
  seule est chargée dans une vue web hors écran, qui exécute le même script d'extraction
  (`PageWeb/ExtrairePage.js`) :
  ```
  mdviewer://pages
  mdviewer://page?url=<URL https de la page, encodée>
  ```

#### La boîte aux lettres partagée avec fornews.ai

**Ajoutée le 2026-09-11** — [`BoiteAuxLettres.swift`](OKiaMarkdownViewer/BoiteAuxLettres.swift).
Elle existe parce que **iOS n'a aucun moyen de remettre un fichier à une
application désignée par son nom** — sur macOS, `NSWorkspace` le fait ; sur iPhone, le bouton
« ouvrir dans md Viewer » n'existait donc pas là où il sert le plus.

- **Le groupe s'appelle `group.ai.fornews.native`**, du nom de fornews.ai : c'est lui qui l'a créé
  et qui le livre déjà. En forger un neutre obligerait à modifier les deux applications et à
  republier deux profils ; celui-ci ne demande qu'une déclaration côté md Viewer. Elle vit dans
  [`iOS.entitlements`](OKiaMarkdownViewer/iOS.entitlements) et
  [`macOS.entitlements`](OKiaMarkdownViewer/macOS.entitlements) — iOS n'avait aucun fichier
  d'entitlements avant celui-ci. ⚠️ Un groupe ne se partage qu'entre applications **de la même
  équipe de signature** ; hors de `PU9BSXN2V5`, la boîte reste vide sans rien dire.
- **Les dépôts sont jetables.** Le document de référence reste celui de Fichiers ; la boîte ne
  garde que les **dix** derniers et efface les plus anciens, sans quoi le conteneur partagé
  enflerait à chaque lecture, invisible dans Réglages comme dans Fichiers.
- **Le nom reçu est réduit à son dernier segment** avant toute lecture : il vient d'une URL, donc
  de l'extérieur, et `?nom=../../Documents/quelque-chose` lirait hors de la boîte.
- **Un dépôt manquant le dit** — « Document introuvable dans le dossier partagé » — au lieu du
  « lien invalide » générique : les deux causes possibles, un dépôt effacé par le plafond ou un
  groupe mal signé, sont invisibles autrement.

> Limite : un schéma personnalisé ne fonctionne **que si l'app est installée** (pas de repli web
> automatique). Pour des liens `https` normaux qui retombent sur le site quand l'app est absente,
> il faudrait des **Universal Links** (entitlement *Associated Domains* + fichier
> `apple-app-site-association` hébergé sur le domaine) — non implémenté.

#### md Viewer et fornews.ai : tout ce qui passe entre les deux applications

Les deux apps sont signées par la même équipe (`PU9BSXN2V5`) et partagent le groupe
`group.ai.fornews.native`, déclaré dans les quatre fichiers d'entitlements : l'app iOS, l'app Mac,
et l'extension de partage sur chacune (`Partage/Partage-iOS.entitlements`,
`Partage/Partage-macOS.entitlements`). Rien ne passe par le réseau : uniquement des fichiers dans le
conteneur du groupe, des URL entre apps et un signal Darwin.

| Sens | Quoi | Comment | Code |
|---|---|---|---|
| fornews → md Viewer | Un rapport à lire | fornews écrit le `.md` dans la boîte du groupe, puis ouvre `mdviewer://fichier?nom=<nom>` (le nom seul, jamais un chemin). Détails dans la section précédente. | `BoiteAuxLettres.swift` (le même fichier des deux côtés : ne pas le modifier ici) |
| fornews → md Viewer | Les entités déjà résolues (option Analytic, fornews 1.7.4) | fornews réécrit `Entites/cache.json` d'un bloc (écriture atomique) dans le conteneur du groupe. md Viewer le relit au lancement et au retour au premier plan s'il a changé, hors du fil principal, et seulement avec l'option. Ce que fornews connaît n'est pas redemandé à Wikidata. | `Fornews/CacheEntitesFornews.swift` (format), `Models/Analytic/EntitesDeFornews.swift` (index) |
| md Viewer → fornews | Ouvrir une entité dans fornews | Bouton « Ouvrir dans fornews » sur la fiche d'une entité qui a un QID : `fornews://entite?qid=Q…`. Le schéma `fornews` est déclaré dans `LSApplicationQueriesSchemes` (Info.plist) : le bouton n'apparaît que si fornews est installé. | `Views/FicheEntiteView.swift` |
| Safari → md Viewer | Une page web à mettre en fiche (option Analytic) | L'extension de partage dépose la page extraite dans `mdviewer-pages/` (même groupe), puis émet la notification Darwin `ch.ok-ia.markdownviewer.page-deposee`. L'app l'écoute dès son lancement et relève aussi la boîte au lancement et à chaque retour au premier plan : une page déposée app fermée n'est pas perdue. | `PageWeb/PageWeb.swift` (`BoitePages` : `deposer`, `signaler`, `ecouter`, `relever`), `Partage/ShareViewController.swift` |

**Le code de fornews dans md Viewer.** La détection d'entités, la résolution Wikidata, la fiche de
lecture et le format du cache sont **copiés mot pour mot** dans `OKiaMarkdownViewer/Fornews/` par
`scripts/copier-fornews.sh`. Chaque fichier indique en tête sa source et le commit de fornews. On ne
les corrige jamais ici : on corrige fornews, puis on relance le script.

**Le code de md Viewer dans fornews.** Le moteur de rendu (`Web/render.js`, `Web/style.css`) est
l'**original** de md Viewer. `MoteurMdViewer` de fornews en est une copie du 4/10/2026 : fornews ne
reprend que les différences, et md Viewer **signale** à fornews ce qui change, sans jamais modifier
le dépôt fornews.ai depuis ici. Différences à signaler pour la 1.4 :
- les images embarquées posées après le rendu (`imagesEmbarquees`) ;
- le nom des entités sur les cartes (`cfg.etiquettes`) ;
- les tableaux trop larges qui défilent seuls (`tableauxDefilants`).

⚠️ **Pièges.** Un groupe ne se partage qu'entre apps de la même équipe de signature : signée par une
autre équipe, une app voit des dossiers vides, sans aucune erreur. Le conteneur
`~/Library/Group Containers/group.ai.fornews.native` est protégé par macOS : on ne force pas son
accès depuis un terminal.

---

## Livraison TestFlight

### En une commande

```bash
scripts/deploy-testflight.sh --bump --both
```

Enchaîne incrément du build → `xcodegen` → archive Release → export App Store → **contrôles** →
envoi via `xcrun altool`, pour chaque plateforme demandée. Sans `--bump`, réutilise le numéro
courant ; avec `--no-upload`, s'arrête après les contrôles et laisse l'artefact.

| Option | Livre |
|---|---|
| *(aucune)* | iOS seul — iPhone et iPad partagent le même binaire universel |
| `--mac` | Mac Catalyst seul (`.pkg`) |
| `--both` | iOS puis Mac, à partir d'un **seul** numéro de build |

`--both` n'est pas un confort. Oublier le Mac ne fait aucun bruit : l'app a livré trois semaines
de builds iOS pendant que le Mac restait sur un plus ancien, filigrane sur les cartes compris.
Un seul drapeau couvre désormais les deux.

Les identifiants viennent de `scripts/deploy.env` (non commité — voir `deploy.env.example`) :
`ASC_KEY_ID` et `ASC_ISSUER_ID`. La clé privée reste dans
`~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8`.

Cinq contrôles bloquent l'envoi, chacun pour une panne silencieuse au build et coûteuse plus tard :
signature **Apple Distribution** (une IPA signée en développement est refusée par App Store Connect),
**absence du harnais de debug** dans les binaires, **quinze localisations** présentes, **code du
Duo présent** dans le binaire iOS (il doit référencer `UIHingeInteraction` — les builds 152 et 153
sont partis sans, après le passage à Xcode 27.2), et **version conforme** à `project.yml`. Le script
refuse aussi d'envoyer un binaire compilé par un Xcode bêta. Le test du harnais est précédé d'un **canari** (`OKIA_LANG`, présent dans
tout build) : si le canari manque, c'est que `strings` ne lit pas les littéraux du binaire et le
contrôle serait vide — le script s'arrête plutôt que d'afficher un feu vert sans valeur.

> L'envoi se fait en distribution **App Store standard**. C'est ce qui distingue ce script d'un
> envoi depuis Xcode Organizer en « TestFlight Internal Only », qui produit des builds
> **inéligibles à l'App Store** — le piège qui a bloqué les builds 9 à 18.

### Métadonnées de la fiche

`altool` envoie le binaire et s'arrête là : il ne sait rien dire de la fiche App Store.
`scripts/asc.py` couvre l'autre moitié — créer une version, écrire les notes de version,
rattacher un build :

```bash
scripts/asc.py GET  "/v1/apps/6781039895/appStoreVersions?filter[platform]=IOS"
scripts/asc.py POST /v1/appStoreVersions '{"data": {…}}'
```

Mêmes identifiants que le script de livraison (`scripts/deploy.env`), même clé privée dans
`~/.appstoreconnect/private_keys/` — lue seulement pour signer le jeton, jamais affichée.
Un rappel qui a coûté un envoi : **une version marketing déjà approuvée ferme son train**.
Réutiliser sa `MARKETING_VERSION` fait rejeter le binaire (erreurs 90062 et 90186) ; il faut
monter la version marketing, pas seulement le numéro de build.

### À la main

1. **Signature** : la **Team** payante (`72NVM63N83`) et le **Bundle Identifier**
   `ch.ok-ia.markdownviewer` sont déjà configurés (signature **automatique**). Vérifiez dans Xcode →
   cible *OKiaMarkdownViewer* → **Signing & Capabilities** que **Automatically manage signing** est
   coché, la Team sélectionnée, et qu'aucune erreur de provisioning ne s'affiche (Xcode crée au besoin
   le certificat *Apple Distribution* et le profil App Store à la première archive).
2. **Versions** : `MARKETING_VERSION` = 1.1.1, `CURRENT_PROJECT_VERSION` incrémenté à chaque archive
   (build **28** au moment de la rédaction ; 1.1.0 est la version publiée sur l'App Store). Un train
   déjà approuvé est fermé : réutiliser sa `MARKETING_VERSION` fait rejeter l'envoi (90062/90186), il
   faut monter la version marketing et pas seulement le build.
   App Store Connect refuse aussi un build dont le numéro existe
   déjà : si l'upload signale « build already exists », **incrémentez `CURRENT_PROJECT_VERSION`** dans
   [`project.yml`](project.yml) (source de vérité ; le `.xcodeproj` est généré et non commité) — ou
   directement via *Xcode → General → Build*.
3. **Archive** : sélectionnez la destination **Any iOS Device (arm64)** →
   **Product → Archive**.
4. **Upload** : dans l'Organizer → **Distribute App → App Store Connect → Upload**.
   `ITSAppUsesNonExemptEncryption = NO` évite le questionnaire d'export.
5. **TestFlight** : dans App Store Connect → onglet **TestFlight** → activez le build →
   invitez les **testeurs internes** (jusqu'à 100, sans revue) ou créez un **groupe externe**
   (revue TestFlight légère requise).
6. **Aucune** soumission à la revue App Store, **aucun** déploiement store.

---

## macOS (Mac Catalyst) — livré ✅

L'app tourne aussi sur **macOS via Mac Catalyst** (même base de code) :

- `SUPPORTS_MACCATALYST: YES` dans `project.yml` (bundle id identique, `MACOSX_DEPLOYMENT_TARGET 14.0`).
- Exécution locale signée « Sign to Run Locally » (compte personnel) — aucune config supplémentaire.
- Menu **Fichier ▸ Ouvrir…** (**⌘O**), **glisser-déposer** d'un `.md` sur la fenêtre, **taille de fenêtre minimale** (480×600), fenêtre redimensionnable.
- Liens externes : ouverts dans le **navigateur par défaut** du Mac (SFSafariViewController étant indisponible sur Catalyst — voir le `#if targetEnvironment(macCatalyst)` dans `ReaderView` / `SafariView`).
- Zoom diagramme, recherche, sommaire, export PDF, fichiers récents : identiques à iOS.

### Builder / lancer sur Mac

```bash
xcodegen generate
xcodebuild -project OKiaMarkdownViewer.xcodeproj -scheme OKiaMarkdownViewer \
  -destination 'platform=macOS,variant=Mac Catalyst' build
# puis : open ~/Library/Developer/Xcode/DerivedData/OKiaMarkdownViewer-*/Build/Products/Debug-maccatalyst/OKiaMarkdownViewer.app
```
ou, dans Xcode, choisir la destination **« Mac (Mac Catalyst) »** puis **Run** (⌘R).

> Distribution macOS : possible via **TestFlight pour Mac** (mêmes étapes Archive → App Store Connect, une fois le compte payant actif) ou un export *Developer ID* notarisé pour diffusion directe.

---

## Critères d'acceptation — état

| # | Critère | État |
|---|---------|------|
| 1 | Ouverture `.md` depuis Safari/Files/autre app | ✅ (UTI + onOpenURL + fileImporter) |
| 2 | Rendu visuellement identique à ok-ia.ch | ✅ (validé en natif : 5 diagrammes, callouts, wiki, NER, palette) |
| 3 | Zoom diagramme (pinch/pan/double-tap, SVG net) | ✅ (DiagramZoomView, SVG vectoriel) |
| 4 | Rotation portrait↔paysage fluide | ✅ (CSS `@media orientation` + WKWebView) |
| 5 | Fonctionne hors-ligne (aucun CDN) | ✅ (marked/mermaid/fonts bundlés) |
| 6 | Archive/upload TestFlight sans erreur de signature | ✅ build OK ; signature à finaliser dans Xcode (Team à définir) |
| 7 | README (build, assets, TestFlight, macOS) | ✅ (ce document) |
| 8 | macOS (Mac Catalyst) | ✅ build + lancement OK ; menu ⌘O, drag&drop, fenêtre redimensionnable |
| 9 | Mode Diaporama (plein écran, transitions, navigateur de vignettes, image plein écran) | ✅ découpe `---`, toile adaptative, 5 transitions Keynote, grille de vignettes, clavier/balayage/Échap |
| 10 | Export Word (.docx) & PowerPoint (.pptx mixte, tableaux éditables) | ✅ OOXML maison ; validé `textutil`/QuickLook ; ouverture Word/Pages & PowerPoint/Keynote (test final sur appareil) |

---

## Feuille de route

Les décisions de fond et leur état. La version publique, allégée de ce qui ne regarde que nous,
vit sur [ok-ia.ch/mdviewer/roadmap.html](https://ok-ia.ch/mdviewer/roadmap.html).

### Windows : le lecteur en ligne tient le rôle — livré

**Décidé le 2026-09-03, livré le 2026-09-03.** Pas d'application Windows native : le lecteur web
en fait office, et les trois pièces qui manquaient sont en place sur `ok-ia.ch/rapport.html`.

**Pourquoi ce choix.** Tout le rendu était déjà portable — `Web/render.js` et ses 3 500 lignes
(Markdown, Mermaid, callouts, wiki-links, entités, cartes, diaporama, modèle d'export) tournent
dans n'importe quel navigateur. Ce qui ne se porte pas, c'est le Swift : Apple Intelligence, Siri,
Spotlight, les signets du coffre, et les 731 lignes de `OOXMLExport.swift`. Or le résumé et le chat
**sur l'appareil** sont la promesse qui distingue md Viewer ; sans eux, il resterait un bon lecteur
Markdown sur un terrain déjà occupé par Obsidian, VS Code et Typora, gratuits. Le marché visé (PME
et administrations romandes) est bien sous Windows, mais son besoin est d'**ouvrir un rapport
reçu** — un lien, pas une installation.

**Ce qui a été fait**, dans le dépôt du site (`pat-the-geek/OK-ia`, `public/rapport.html`) :

1. ouverture d'un `.md` local — `showOpenFilePicker` et `launchQueue`, donc aussi par
   double-clic une fois la page installée ; `?doc=` et `?f=` restent pour les documents du site ;
2. installation comme application — manifeste, `file_handlers` et service worker, lancement
   depuis le menu Démarrer et lecture hors connexion ;
3. impression PDF par le navigateur, feuille de style dédiée, cartes et diagrammes entiers.

**Escalade, si l'usage montre une vraie demande** : Tauri autour du même `render.js` — bon marché
précisément parce que le moteur est partagé. Il faudra alors rebâtir l'export Word/PowerPoint en
JS, trancher la question de l'IA (modèle local à installer, ou API distante — et la promesse « rien
ne sort de l'appareil » tombe), et affronter la signature de code Windows. Rien ne l'indique
aujourd'hui.

### 1.2 — Traduction automatique des documents

**Décidé le 2026-09-06.** Une option `auto-traduction` (vrai/faux) dans les Réglages, à côté du
choix de langue. Activée, un document ouvert dans une autre langue que celle de l'app est traduit
avant d'être rendu ; désactivée — la valeur par défaut — rien ne change.

**Chaîne de compilation : le SDK 26.4 au minimum.** Ce n'est pas un détail d'intendance : le
framework `Translation` n'expose ses pièces les plus utiles ici qu'à partir de macOS/iOS 26.4 —
l'attribut `skipsTranslation`, les variantes `AttributedString` et le choix de stratégie — et
c'est le SDK, pas seulement l'appareil, qui décide de ce que l'on peut appeler.

*Rectification du 2026-09-11 :* cette section annonçait une compilation sous Xcode 27. Elle n'a
pas eu lieu — la 1.2 est partie sous **Xcode 26.6, SDK 26.5**, ce qui suffit puisque le seuil est
le SDK 26.4. Le passage à Xcode 27 reste à faire, il a sa propre entrée plus bas.

**Les cibles passent à 26.4, iOS compris.** `Translation` n'existe sur Mac Catalyst qu'à
partir de `macCatalyst 26.0`, et ses deux pièces décisives — `skipsTranslation` et la
traduction d'un `AttributedString` — qu'à partir de 26.4. En deçà subsistait un chemin de repli
qui traduisait moins bien : chaque morceau partant seul, le modèle rendait « Validiert hat » et
traduisait « Appeler » par « Anrufen », téléphoner. Il avait fallu le restreindre aux blocs d'un
seul tenant pour qu'il ne mente pas. Viser 26.4 le rend inutile et ne laisse qu'un comportement,
celui qui a été éprouvé.

Le prix est assumé : les Mac sous macOS 26.3 ou antérieur, et les iPhone et iPad sous iOS 26.3
ou antérieur, gardent la 1.1.1, qui ne cesse pas de fonctionner. C'est une coupure bien plus
large côté iPhone que côté Mac, et c'est le seul choix irréversible de cette version : une fois
1.2 en vente, un appareil trop ancien ne verra plus de mise à jour.

Le réglage lui-même est un piège, et il a coûté un aller-retour : `MACOSX_DEPLOYMENT_TARGET`
ne suffit pas. Sur Catalyst, Xcode dérive `LSMinimumSystemVersion` — et la disponibilité que
voit le compilateur — de la cible **iOS**. Il faut donc aussi
`IPHONEOS_DEPLOYMENT_TARGET[sdk=macosx*]: "26.0"` ; sans elle, l'app se déclare encore macOS
14.0 et le framework reste hors d'atteinte alors que tout semble configuré. La vérification
qui ne ment pas est le binaire produit : `vtool -show-build-version` doit annoncer
`platform MACCATALYST` et `minos 26.0`.

**Vérifié sur appareil réel le 2026-09-08**, build 1.2 (35), sur iPhone et sur MacBook : la
traduction, le bouton et son menu, la bascule vers l'original après une recherche. Toutes les
traductions ont abouti. Le simulateur ne traduisant pas, tout le développement s'était fait en
Mac Catalyst ; cet essai lève cet angle mort.

**L'invite de téléchargement, elle, n'a toujours pas été vue** — et c'est une information en
soi : les cinq langues de l'app étaient déjà installées sur les deux appareils, comme elles
l'étaient sur la machine de développement. Le chemin `.aTelecharger` et son bandeau restent
donc du code jamais exécuté en conditions réelles. Cela relativise le risque — un appareil
suisse a vraisemblablement fr/de/it/en d'emblée — sans le supprimer : il suffit d'un lecteur
qui ait retiré une langue dans les réglages système. Reste non éprouvé également : le
diaporama traduit sur iPhone et l'export PowerPoint qui en découle.

**Livrée.** Soumise en revue le 2026-09-16, build 39. **iOS approuvée et en vente le 2026-09-17**
à 16 h 33 UTC, **macOS approuvée ensuite** — en vente partout le 2026-09-18 au matin, cible 26.4
confirmée sur la fiche publique.

**Le site.** La page produit a été retenue jusqu'à ce que **les deux** plateformes soient en vente :
publiée plus tôt, elle aurait annoncé macOS 26.4 et la traduction à un visiteur Mac qui téléchargeait
encore la 1.1.1. Publiée le 2026-09-18 (pat-the-geek/OK-ia#273) avec la feuille de route, où la 1.2
passe « en vente » et la 1.1.1 devient la version précédente.

**Le banc d'essai est conservé** dans `tools/TranslationBench/` — une app à part, hors de la
cible livrée, qui interroge le framework et écrit ce qu'elle trouve. Elle a servi à trancher
les trois questions ci-dessus avant d'écrire une ligne dans le lecteur, et elle sert à
revérifier à chaque changement de SDK : la couverture des langues, la diffusion des résultats,
le débit, la survie de la syntaxe Markdown. Ses conclusions sont dans son propre `README.md`.

**Pourquoi.** L'app parle déjà cinq langues et le résumé comme la discussion répondent dans celle
que le lecteur a choisie, quelle que soit la langue du rapport. Le document, lui, reste dans la
sienne : un lecteur germanophone à qui l'on transmet un rapport français lit l'interface en
allemand et le contenu en français. La traduction ferme cet écart.

**Ce qu'il faut trancher avant d'écrire une ligne :**

1. **Le moteur.** Le framework `Translation` d'Apple est fait pour cela — modèles téléchargeables,
   hors ligne, sans coût par appel — là où `FoundationModels`, déjà en place pour le résumé,
   traduirait au prix d'une génération complète et d'une dérive possible du texte. À vérifier :
   la couverture des cinq langues de l'app et la disponibilité sur Mac Catalyst.
2. **Ce qui ne doit pas être traduit.** C'est le vrai travail, et il n'a rien de linguistique :
   blocs de code, syntaxe Mermaid (les libellés se traduisent, `flowchart TD` non), blocs
   `leaflet` (les coordonnées et les identifiants restent, les libellés de marqueurs suivent),
   cibles des wiki-liens `[[Entité]]` — les traduire casserait le coffre et la coloration
   d'entités — URL, et clés du frontmatter YAML dont seules les valeurs textuelles se traduisent.
   Il faut donc traduire l'**arbre** du document, pas sa chaîne de caractères.
3. **La longueur.** Le résumé travaille sur 8 000 caractères condensés ; un rapport entier en fait
   dix fois plus. Découpage par blocs, ce qui est à l'écran d'abord et le reste ensuite — tout le
   document y passe, l'ordre seul change — et cache par document, sans quoi l'ouverture d'un long
   rapport se paierait en secondes.
4. **Ce qui sort de l'app.** Un export PDF, Word ou PowerPoint d'un document traduit doit-il
   porter la traduction ou l'original ? Et le titre affiché dans le coffre et les Récents ?
5. **Le dire.** Une traduction automatique se signale, comme le résumé le fait déjà, et l'original
   reste à un geste. La forme que prend cette annonce est traitée plus bas, avec l'effet.

**Réponse aux points 4 et 5, tranchée le 2026-09-07 à l'écriture.**

*Ce qui sort de l'app.* Un export PDF ou Word porte **ce que le lecteur voit**. C'est la
règle la moins surprenante, et la bascule « Voir l'original » la rend explicite : ce qui est
à l'écran est ce qui sortira. Mais un document exporté circule sans le bandeau qui l'annonce,
donc la mention voyage avec lui — une ligne sous le titre, posée le temps de l'export
seulement, comme les cartes gelées pour l'impression — et le nom du fichier porte la langue,
pour que deux versions du même rapport ne se recouvrent pas dans un dossier de
téléchargements. Le **Markdown partagé reste la source**, toujours : c'est le fichier
lui-même, et il n'a pas changé de langue ; un `.md` traduit se ferait passer pour un original.
Le diaporama **est traduit** depuis le 2026-09-08, et son export PowerPoint aussi. Il rend
ses diapositives paresseusement : la traduction l'est donc également — on ne traduit pas six
diapositives que personne ne regarde encore. Ce qui circule entre le lecteur et lui n'est pas
une liste de blocs numérotés mais une table « texte d'origine → traduction » : une diapositive
qu'on rouvre, et l'export qui les rend toutes une seconde fois hors écran, s'y resservent sans
repasser par le modèle, qui coûte 171 caractères par seconde. Le prix est qu'un morceau déplacé
par la syntaxe d'arrivée reste à sa place — une diapositive est courte, la gêne est moindre que
l'attente. L'export, lui, traduit d'abord **toutes** les diapositives, y compris celles jamais
ouvertes : un fichier à moitié traduit serait pire que pas traduit du tout, puisque rien n'y
dirait au destinataire où la traduction s'arrête. Le diaporama n'a pas de bascule vers
l'original : il est en plein écran, sans chrome ; on en sort pour retrouver le document.

*Le téléchargement du dictionnaire, tranché le 2026-09-08.* `status(from:to:)` rend trois
états et non deux, et la nuance décide de l'expérience : « pris en charge » n'est pas
« prêt ». Quand le dictionnaire manque, l'app ne lance rien — elle propose, par un bandeau
qui dit le prix : « Ce document est en français. Sa traduction demande un téléchargement. »
L'invite système tombe alors après un geste, jamais au milieu d'une page. Le geste relance
une collecte fraîche plutôt que de rejouer la première : entre la proposition et le clic, une
recherche dans le document remplace des nœuds de texte par des `<mark>`, et les références
mémorisées seraient périmées.

*Le titre.* La barre du lecteur **suit la traduction** : elle montre le titre du document, et
laisser « Rapport annuel 2026 » au-dessus d'un « Jahresbericht 2026 » serait incohérent. Le
coffre et les Récents, eux, **ne bougent pas** : ils indexent des fichiers par leur nom, et un
titre traduit y ferait apparaître le même document sous deux noms selon un réglage — et
introuvable sous celui qu'il porte vraiment.

**Ce qui ne change pas** : tout se passe sur l'appareil, rien ne sort. Une traduction par API
distante contredirait la promesse qui distingue l'app, et ne se justifierait pas ici.

#### Traduction par morceaux, et l'effet visuel qui va avec

**Demandé le 2026-09-06.** Traduire bloc par bloc, et montrer le document se traduire au fur et
à mesure plutôt que d'afficher un sablier.

**Le découpage n'est pas un ornement, c'est la bonne architecture.** Un rapport fait dix fois la
taille de ce que le résumé avale ; le traduire d'un bloc serait long et sans retour visible. Le
découper en nœuds de texte — un paragraphe, une puce, une cellule, un titre — permet de traduire
d'abord ce qui est à l'écran, de garder l'original à côté, et d'annuler sans rien recalculer.

**Ce qui est réellement progressif, et ce qui ne l'est pas.** Le framework `Translation` rend une
chaîne entière par requête ; il ne diffuse pas mot à mot. Deux niveaux d'effet, donc, et ils ne se
valent pas :

- **par bloc** — chaque paragraphe bascule quand sa traduction arrive, en fondu court. C'est
  honnête : l'animation *est* l'avancement. Le document se traduit visiblement du haut vers le
  bas, et le lecteur voit où en est le travail ;
- **mot à mot dans un bloc** — révéler les mots traduits avec un décalage de quelques
  millisecondes. C'est une décoration : le texte est déjà là, on le cache pour faire joli. À ne
  faire, si on le fait, que sur le premier bloc visible, et brièvement.

Recommandation : le fondu par bloc, ordonné par position dans le document. L'effet mot à mot ne
s'ajoute qu'après, s'il manque quelque chose.

**Les trois pièges, dans l'ordre où ils feront mal :**

1. **Le texte saute.** Une traduction n'a pas la longueur de l'original — de l'ordre de +20 % vers
   l'allemand. Chaque bloc qui bascule change de hauteur et pousse la suite : le lecteur perd sa
   ligne. C'est le calque de transition qui répond à cela, plus bas.
2. **Le pont Swift ↔ JS.** La traduction se calcule côté Swift, l'affichage vit dans le WebView.
   Il faut donc numéroter les nœuds de texte au rendu et que Swift réponde « nœud 42 → ce texte ».
   Sans identifiant stable, rien de tout cela ne tient.
3. **Ce qui se rend après coup.** Mermaid et les cartes se dessinent en différé : leurs libellés
   doivent être traduits avant le rendu, sinon il faut les redessiner — et une carte qui se
   redessine, cela se voit.

**À vérifier avant de s'engager** : la diffusion des résultats par le framework (une réponse par
requête, ou une séquence asynchrone qui rend les résultats au fil de l'eau), sa disponibilité sur
Mac Catalyst, et le téléchargement du dictionnaire de langue à la première utilisation — c'est une
invite système, elle doit tomber au bon moment, pas au milieu d'une lecture.

##### Le calque de transition : oui, mais par bloc

**Proposé le 2026-09-06.** Faire l'effet sur une copie du texte affichée par-dessus la page, et
n'écrire la traduction dans le document réel qu'à la fin.

L'idée est juste, et elle règle de vrais problèmes : le document réel n'est pas touché pendant
l'animation, donc pas de recalcul de mise en page à chaque mot, pas de sélection perdue, pas de
surlignage de recherche cassé, pas de diagramme redessiné. Un seul remplacement, à la fin.

**Mais pas à l'échelle de la page.** Une copie ne peut montrer qu'une chose : la mise en page de
l'original. Or la traduction n'a pas la même longueur — de l'ordre de +20 % vers l'allemand. Les
mots traduits animés dans la mise en page d'origine ne tiendraient pas dans leurs lignes, et le
calque se remettrait à couler tout seul : on aurait déplacé le problème, pas résolu. S'ajoutent le
coût de cloner un document de plusieurs dizaines de milliers de pixels — SVG Mermaid et toiles
Leaflet comprises — et un calque à faire suivre si le lecteur défile pendant l'effet.

**La bonne échelle est le bloc.** Pour chaque paragraphe dont la traduction arrive :

1. cloner le bloc et poser le clone exactement par-dessus, en position absolue ;
2. écrire la traduction dans le bloc réel, sous le clone — le lecteur ne voit rien, le clone le
   masque ;
3. animer la hauteur du bloc réel vers sa nouvelle hauteur, et faire disparaître le clone en
   fondu.

Le changement de longueur est alors absorbé par une transition de hauteur au lieu d'un saut, et
chaque bloc coûte un clone éphémère au lieu d'une copie de la page. Un `aria-hidden` sur le clone,
sans quoi un lecteur d'écran lirait tout en double.

**Cela ne suffit pas pour ce qui se passe au-dessus.** La transition adoucit le bloc qui bascule ;
elle n'empêche pas la page de remonter sous les yeux du lecteur quand un bloc situé plus haut
change de hauteur. Or c'est exactement ce que produit la reprise silencieuse de ce qui précède
l'écran. Il faut donc **ancrer le défilement sur le premier bloc visible** tant que la vague
tourne — et c'est là, pas dans le clone, que se joue le confort de lecture.

##### La vague : de haut en bas, mais à partir de l'écran

**Précisé le 2026-09-06.** Une passe descendante traduit le document, bloc après bloc.

C'est la bonne mise en scène, et pour une raison qui n'est pas décorative : une direction se lit.
Le lecteur comprend en une seconde ce qui se passe, où en est le travail et qu'il aura une fin.
Un ordre optimisé — les blocs les plus courts d'abord, ou ceux dont la traduction revient le plus
vite — irait plus vite et ressemblerait à du désordre.

**Deux réglages à trancher, et le second est un piège :**

1. **D'où part la vague.** De haut en bas, oui, mais depuis le **premier bloc visible**, pas depuis
   le début du fichier. Un rapport rouvert à la page 7 ne doit pas faire attendre six pages qu'on
   ne regarde pas. Ce qui reste au-dessus se traduit ensuite, en silence et sans animation — le
   lecteur n'y est pas.
2. **La cadence.** Le modèle rendra souvent plus vite que l'œil ne suit : la vague deviendrait un
   éclair, et l'effet ne dirait plus rien. Un intervalle minimal entre blocs — quelques dizaines
   de millisecondes — la rend lisible. Mais il ne freine que l'**animation**, jamais la
   disponibilité du texte : un lecteur qui défile plus vite que la vague doit trouver ses
   paragraphes déjà traduits, pas en attente d'un décompte cosmétique.

##### Le marqueur d'avancement

**Demandé le 2026-09-06.** Un repère visuel disant où en est la traduction.

**Une barre fine en haut du lecteur**, du même trait que celle du diaporama
(`.present-progress-bar`, déjà à la charte), qui se remplit et disparaît à la fin. C'est le
repère qui ne ment pas : il reste visible où que soit le lecteur, alors qu'un trait posé à la
frontière de la vague ne se voit que si l'on regarde précisément cet endroit — et il ne se voit
plus du tout dès qu'on défile ailleurs.

**Le trait de frontière** — une lisière en dégradé entre le traduit et le reste — peut s'ajouter,
mais seulement quand la frontière est à l'écran, et à une condition : qu'il n'y en ait qu'une. Si
la vague part du premier bloc visible et remonte ensuite ce qui est au-dessus, il y a **deux
zones**, et un trait unique raconterait une histoire fausse.

**Mesurer en caractères, pas en blocs.** Un titre et un paragraphe de trente lignes comptent
pareil dans un décompte de blocs : la barre avancerait par à-coups, vite sur les titres et lente
sur les paragraphes, sans rapport avec le temps restant. Le poids en caractères donne une
progression régulière et honnête.

**Prévoir la fin qui n'arrive pas.** Une langue non prise en charge, un dictionnaire interrompu,
un bloc qui échoue : la barre ne doit pas rester bloquée à 98 % pour l'éternité. Il faut un état
terminal — « traduit, sauf trois paragraphes » — et le moyen de voir lesquels.

### 1.3, première étape — compiler avec la dernière version d'Xcode 27 — faite

**Demandé le 2026-09-11.** Passer la chaîne de compilation à Xcode 27 dès que possible. C'est le
premier chantier de la **1.3** (entrée suivante), et son premier build ne changera rien d'autre.

**Faite le 2026-09-29 avec le build 41** (1.2.2 Mac) : premier binaire compilé sous Xcode 27.0,
SDK 27.0, sans aucun autre changement — exactement le build « qui ne change que de chaîne » que
prévoyait l'ordre de marche ci-dessous. Vérifié avant l'envoi : il rend et traduit sous macOS 27,
et porte toujours `minos 26.4`. Approuvé par Apple et en vente le 2026-10-01.

**Installé le 2026-09-16 : Xcode 27.0** (`27A266a`), à la place d'Xcode 26.6 — la machine n'a plus
qu'un Xcode. La 1.2, soumise ce jour-là, est donc le dernier binaire compilé sous 26.6 ; tout build
suivant sort de la nouvelle chaîne. ⚠️ Xcode 27.0 n'est pas la fin de l'histoire : Apple annonce
**Xcode 27.1 et son SDK pour plus tard en septembre**, et c'est le SDK **27.1** qui apporte les
barres verticales et le bord d'écran de l'iPhone Duo. La 1.3 se compilera donc avec la 27.1.

**Pourquoi.** C'est le SDK qui décide de ce que le compilateur accepte d'appeler, l'épisode
`skipsTranslation` l'a montré : l'appareil peut savoir faire quelque chose que le SDK ne laisse pas
écrire. Rester une version de SDK en arrière, c'est s'interdire sans le voir les nouveautés du
prochain cycle — et découvrir le problème le jour où l'on en a besoin, au milieu d'une
fonctionnalité, comme cela s'est produit pour la 1.2. Une chaîne à jour, c'est aussi la même que
celle qui compile ce qu'Apple examine en revue.

**Où l'on en est.** Les builds 32 à 36 sont partis sous **Xcode 26.6, SDK iOS/macOS 26.5**, pour
des cibles 26.4 — `vtool -show-build-version` sur le binaire du build 36 affiche `minos 26.4,
sdk 26.5`. Rien n'est cassé : le seuil de `Translation` est le SDK 26.4, il est franchi.

**Ce que le passage demande**, dans cet ordre :

1. installer Xcode 27, garder l'ancien à côté le temps de la bascule, et rendre le choix
   explicite (`xcode-select` ou `DEVELOPER_DIR` dans `scripts/deploy-testflight.sh`) — un doute
   sur la version qui a compilé est un doute sur tout le reste ;
2. reconstruire et faire tourner les deux pages de test du moteur (`tools/render-tests/`), qui ne
   dépendent pas du SDK mais valident que rien n'a bougé au rendu ;
3. relire les avertissements neufs du compilateur avant de les taire : un changement de SDK en
   révèle, et ce sont souvent de vrais problèmes que l'ancienne version taisait ;
4. vérifier la cible réellement inscrite dans le binaire avec `vtool -show-build-version`, sur
   iOS **et** sur Mac Catalyst — c'est là que la dérivation `IPHONEOS_DEPLOYMENT_TARGET[sdk=macosx*]`
   s'est déjà fait oublier une fois ;
5. livrer un build TestFlight et l'éprouver sur appareil réel avant d'y ajouter quoi que ce soit
   d'autre. Un build qui ne change que de chaîne de compilation est le seul où une régression se
   diagnostique sans ambiguïté.

**Le risque à surveiller.** Un SDK plus récent peut relever la version d'OS minimale exigée par
Apple à l'envoi, ou changer un comportement par défaut. La 1.2 coupe déjà les appareils sous 26.4 ;
une coupure supplémentaire ne se décide pas en passant.

### 1.3 — Systèmes 27, iPhone Duo, et thèmes de lecture

#### Démarrage — état des lieux du 2026-10-01

**La 1.3 démarre le 2026-10-01**, comme convenu avec Patrick, dès l'approbation de la 1.2.2 sur
Mac. `MARKETING_VERSION` passe à `1.3`.

**Deux Xcode, deux rôles.** `Xcode.app` (27.0, stable) livre ; `Xcode-27.1.0-Beta.app` sert à
développer pour l'iPhone Duo. Apple refuse tout binaire compilé par une bêta : le script de
livraison affiche désormais l'Xcode employé et **refuse d'envoyer depuis une bêta** (`--no-upload`
reste permis). La garde se place avant l'incrément du numéro de build, pour qu'un refus ne
laisse rien derrière lui.

**Depuis le 2026-10-08, la version candidate remplace la bêta** : `Xcode-27.1-RC.app` (27A9275),
installé à côté de `Xcode.app`, qui livre toujours tant que 27.1 n'est pas sorti. Son SDK iOS
est le 27.1 et l'appareil « iPhone Duo » existe dans le simulateur. Pour compiler avec elle :

```bash
DEVELOPER_DIR=/Applications/Xcode-27.1-RC.app/Contents/Developer xcodebuild …
```

**Les interfaces du Duo, vérifiées dans le SDK 27.1 bêta** — plus seulement dans les présentations
d'Apple. Elles vivent dans `SwiftUICore`, que SwiftUI réexporte, et sont toutes marquées
`@available(anyAppleOS 27.1, *)` : `ArrangementView<Primary, Secondary>`,
`arrangementViewStyle(_:)`, `overlayArrangementZIndex`, `reservedRegions(kind:options:…)`,
`onHingeChange(isEnabled:_:)` avec un `DeviceHingeContext`, `toolbarVerticalEdge`,
`ToolbarOverflowMenu`, `axisBehavior`. Côté UIKit : `UIArrangementViewController`,
`UIHingeInteraction`, `UIVerticalBarEdge`.

**Deux conséquences qui décident de la structure du code :**

- ⚠️ **Mac Catalyst ne les voit pas.** La bêta n'apporte qu'un SDK macOS 27.0, dont l'interface
  Catalyst de `SwiftUICore` ne contient aucun de ces symboles. Un simple `if #available` ne suffit
  donc pas : le Mac ne compilerait plus. Tout code propre au Duo s'écrit sous
  `#if !targetEnvironment(macCatalyst)`, **et** derrière `if #available(iOS 27.1, *)`.
- ✅ **La cible minimale peut rester 26.4.** Rien ne force à la relever : le Duo passe par des tests
  de disponibilité, les thèmes ne dépendent d'aucun SDK. La question ouverte se ferme d'elle-même,
  sauf décision contraire.

**Le simulateur iPhone Duo existe** (runtime iOS 27.1) et l'app actuelle s'y installe et s'y lance.
Mais ses captures d'écran sans fenêtre (`simctl io screenshot`) reviennent noires, et la capture
par écran se bloque ; `Simulator.app` n'est pas à son emplacement habituel dans la bêta. À
résoudre au début du chantier Duo : sans capture, on ne vérifie rien.

**Une compilation sans avertissement**, sur iPhone comme sur Mac, avec la bêta comme avec la
stable. Trois avertissements de Swift 27 ont été levés avant de commencer, sans changer de
comportement : une variable inutilisée dans `DocumentTranslator`, la capture du contrôleur web
désormais explicite dans la tâche de `ReaderView`, et la teinte des commandes de Safari, dépréciée
depuis iOS 26 et retirée. Ainsi, tout avertissement que la 1.3 fera naître se verra.

**Ordre proposé.** Les **thèmes de lecture** d'abord : ils ne dépendent d'aucun SDK, se compilent
avec l'Xcode stable, et pourraient sortir seuls. Le **Duo** ensuite, développé sous la bêta mais
livrable seulement quand Xcode 27.1 sera publié.


**Décidé le 2026-09-17, complété le 2026-09-20.** La 1.3 a trois objets : tirer parti des systèmes
de la génération **27** — iOS 27, iPadOS 27, macOS 27 —, **adapter l'app à l'iPhone Duo**, et donner
au lecteur le **choix d'un thème** (dernière section de cette entrée). Les deux se
tiennent : c'est le SDK 27.1 qui donne à l'app le bord de l'écran et les barres du pliable. La 1.2,
elle, est partie en revue telle qu'elle est : un appareil qui vient de sortir ne retarde pas une
version éprouvée. Annoncée sur la feuille de route publique le même jour.

**Question ouverte, à trancher avant le premier build de la 1.3 : la cible minimale.** « Optimisée
pour 27 » ne veut pas dire « réservée à 27 » ; relever la cible couperait à nouveau des appareils,
et la 1.2 en a déjà coupé. Rien de ce qui est listé ci-dessous n'impose de la relever tant que les
nouvelles interfaces restent derrière `if #available`.

**Déplié à la verticale, le Duo fait un lecteur remarquable** (Patrick, 2026-10-01) : un écran
presque carré, régulier dans les deux dimensions, tenu comme un livre. C'est l'usage à soigner en
premier — la colonne de lecture, l'interligne et les thèmes y comptent plus qu'ailleurs, et le
sommaire peut y vivre à côté du texte sans le serrer.

**Sur le Duo déplié, la présentation se construit sous les yeux, sans bloquer la lecture**
(Patrick, 2026-10-01) : lancée depuis le rapport, la conversion remplit **l'autre partie de
l'écran** — en bas en portrait, à droite en paysage —, diapositive après diapositive, pendant qu'on
continue à lire le rapport ou qu'on regarde la présentation se former. Le moteur s'y prête : il
travaille déjà section par section. Il faudra qu'il livre chaque diapositive dès qu'elle est
prête, et que la conversion cesse d'être une feuille modale pour devenir la vue secondaire de
l'arrangement.

**Déplié, une ou deux parties, au choix** (Patrick, 2026-10-01) : le lecteur choisit simplement entre
**une seule partie** — le document sur tout l'écran — et **deux parties**, l'une au-dessus de
l'autre ou côte à côte. Pas de réglage plus fin que cela. C'est exactement ce que dessine
`ArrangementView` : un style `split` dont on contraint l'axe (`.split.axes(…)`), ou l'arrangement
retiré pour laisser le document seul.

**Une orientation par usage** (décidé par Patrick le 2026-10-01) : **les rapports se lisent à la
verticale**, plié ou déplié ; **les présentations se donnent à l'horizontale**, plié ou déplié.
C'est déjà ce que fait le diaporama sur iPhone, mais il le décide d'après l'idiome « téléphone »
(`requestLandscapeIfPhone`), ce qu'Apple déconseille et que le Duo déplié rend faux : la règle
devra s'appuyer sur l'usage — le diaporama demande le paysage — et non sur le type d'appareil. Les
captures et les essais du Duo suivront le même partage : lecteur en portrait, diaporama en paysage.

**L'appareil se plie et porte deux écrans** (confirmé par Patrick le 2026-09-11) : un écran
extérieur, replié, et un écran intérieur, déplié. Restent à établir leurs dimensions et leurs
rapports, et la façon dont le système passe l'app de l'un à l'autre — au simulateur, avec Xcode 27.
Le travail est suspendu à cette bascule : sans le SDK, ni le simulateur de l'appareil ni ses
interfaces ne sont là.

**Ce que le code suppose aujourd'hui**, et qu'un format inédit met à l'épreuve :

- l'écran d'accueil plafonne ses deux listes à `maxWidth: 480` et ses boutons à `280`
  (`EmptyStateView`, `VaultSectionView`). Ce sont des plafonds, pas des largeurs fixes : ils ne
  casseront pas, mais sur un écran beaucoup plus large ils laisseraient une colonne étroite au
  milieu du vide ;
- le lecteur est une vue web, et la longueur de ligne vient de `--reading-max` avec une règle
  `@media (orientation: landscape)` dans `Web/style.css`. C'est exactement la pièce prévue pour
  un rapport d'écran nouveau — à régler, pas à réécrire ;
- le diaporama calcule l'échelle d'une diapositive à partir du conteneur. Un format inhabituel
  est le cas où cette arithmétique se voit ;
- `TARGETED_DEVICE_FAMILY` vaut `"1,2"` (iPhone + iPad) : vérifier si le nouvel appareil relève
  d'une famille déjà couverte.

**Le cœur du sujet : on plie pendant qu'on lit.** Le lecteur doit garder sa position de
défilement, sa recherche, son sommaire — et surtout **l'état de la traduction**, dont la mémoire
est indexée par bloc : un rendu relancé repartirait d'un document neuf, en langue d'origine. Trois
constats, tirés du code tel qu'il est :

- **le lecteur ne se redessine pas sur un simple redimensionnement.** `renderCurrentDocument`
  (`MarkdownWebView`) est gardé par l'identifiant du document : tant que c'est le même, il ne
  rappelle pas `OKIA.render`. Le DOM, donc la traduction, survit. Ce qu'il faut éprouver, c'est
  que le pliage ne **recrée** pas la `WKWebView` elle-même — si SwiftUI reconstruit la vue, tout
  repart à zéro, et cela ne se verra qu'à l'essai ;
- **les cartes suivent leur cadre — fait le 2026-10-04.** Rectification : Leaflet suivait déjà la
  fenêtre (`trackResize`). Ce qu'il ne voyait pas, c'est un cadre qui change sans elle : avec le
  thème Éditorial, colonne plus étroite, la carte se croyait large de 978 px dans un cadre de 674.
  Un `ResizeObserver` par carte (`suivreLeCadre`, `render.js`) la remesure à la fin du mouvement ;
  vérifié sur iPad, 790 puis 690 px, carte entière. Le pliage du Duo, qui change le cadre, est
  couvert du même coup ;
- **la règle paysage de `style.css` raisonne en orientation.** Sur un écran intérieur presque
  carré, l'orientation ne dit plus grand-chose ; une règle fondée sur la largeur dirait mieux ce
  qu'elle veut dire.

**Les concepts à reprendre** (notes de Patrick, 2026-09-11, vérifiées dans la documentation
d'Apple : Tech Talks *Prepare your app for iPhone Duo*, *Strike a pose with adaptive layouts on
iPhone Duo*, *Raise the bar with iPhone Duo*). Ce qui suit dit ce que chaque notion coûte **ici**.

- **Les régions réservées.** Deux sortes : *division* — la charnière, qui coupe l'espace — et
  *occlusion* — la caméra, qui masque. En SwiftUI, `GeometryReader { proxy in
  proxy.reservedRegions(kind: .division) }`, l'option `.includeInactive` donnant aussi celles qui
  dorment. Chez nous, le lecteur est une `WKWebView` plein cadre : la charnière traversera le
  texte. Il faudra porter ces régions jusqu'au calque web, par le chemin qui lui passe déjà
  `topInset` (`MarkdownWebView`).
- **Les conteneurs de disposition.** `NavigationStack`, `NavigationSplitView`, `TabView`, `List`
  et `ScrollView` s'adaptent seuls. L'accueil est un `ScrollView`, il est du bon côté. Le lecteur
  est un `ZStack` maison, il n'aura rien gratuitement.
- **L'arrangement.** `ArrangementView` (iOS **27.1**) prend une vue primaire et une secondaire :
  `.arrangementViewStyle(.split)` partage l'espace — `.split.axes(.horizontal)` contraint l'axe —
  et `.overlay` pose l'une sur l'autre, `@Environment(\.overlayArrangementZIndex)` disant alors si
  la secondaire est repliée. Deux interdits nous visent directement : pas de `NavigationSplitView`
  à l'intérieur, et **pas d'`ArrangementView` dans un `ScrollView` ou une `List`** — or l'accueil
  est précisément un `ScrollView`.
- **Vue primaire et vue secondaire.** La primaire est le document. La secondaire est tout ce qui
  le recouvre aujourd'hui : **sommaire**, **résumé**, **discussion**, **recherche** — cinq
  `.sheet` et deux `.fullScreenCover` dans `ReaderView`, autant d'occasions où l'on cache le texte
  pour parler du texte. Sur l'écran déplié, le sommaire à côté du document vaut mieux que
  par-dessus. Sur l'accueil, la même question se pose pour les récents et le coffre, mais
  l'interdit ci-dessus oblige d'abord à sortir l'arrangement du `ScrollView`. Restent à trancher
  le **diaporama** et le **zoom de diagramme**, qui prennent tout l'écran par nature.
- **L'emplacement des barres et des boutons**, le point le plus coûteux, et la documentation est
  nette : à partir du **SDK 27.1**, les boutons de navigation et de barre d'outils **standards**
  se posent verticalement sur le côté de l'écran intérieur, et **le contenu des barres
  personnalisées n'est pas pris en compte**. Le lecteur dessine `titleBar`, un `HStack` maison :
  il ne recevra rien. En profiter, c'est rendre la barre au système — `NavigationStack` +
  `.toolbar` — avec les placements `.cancellationAction` et `.topBarPinnedTrailing`,
  `axisBehavior(.verticalPreferred)` ou `.horizontalOnly`, `@Environment(\.toolbarVerticalEdge)`
  pour les vues sur mesure, `visibilityPriority`, `ToolbarOverflowMenu` pour le débordement, et
  `.toolbarVerticalBehavior(.disabled)` pour s'en exempter. C'est une reprise du lecteur, pas un
  réglage.
- **Le SDK décide du degré d'adaptation**, et il y a donc un mode de compatibilité : l'app
  tournera sans être recompilée, simplement sans occuper tout l'écran — les comptes rendus de
  presse parlent d'une fenêtre d'iPhone centrée entre deux bandes noires, Apple se bornant à dire
  que l'usage de l'écran s'améliore avec chaque SDK. Le SDK 27 l'étend à gauche de la barre
  d'état sur l'écran intérieur ; le SDK **27.1** lui donne le bord de l'écran et les barres
  verticales. Conséquence pour nous : la 1.2 n'est pas en danger sur un Duo, elle y sera
  seulement à l'étroit. Et l'entrée « compiler avec Xcode 27 » n'est pas de la seule hygiène,
  elle conditionne celle-ci — sachant qu'Apple annonce la bêta d'Xcode 27.1 et le guide
  *Preparing your app for iPhone Duo* pour « plus tard ce mois-ci ».
- **Ce qu'Apple interdit et que le code fait déjà.** `requestLandscapeIfPhone()` (`ReaderView`)
  force le paysage avant le diaporama quand l'idiome est « téléphone ». Apple demande exactement
  l'inverse : ne rien déduire de l'idiome, raisonner en classes de taille. Déplié, le Duo restera
  un « téléphone » dont l'écran n'aura rien d'un téléphone. Même vigilance pour `UIScreen.main`,
  qu'on n'emploie nulle part — c'est à vérifier à chaque ajout, pas une fois.

#### Duo — état des lieux avec Xcode 27.1 RC, le 2026-10-08

**Les captures noires du simulateur sont expliquées.** Le Duo a deux écrans : l'intérieur
(2853 × 2007 déplié) et l'extérieur (1398 × 2034). `simctl io … screenshot` vise par défaut
l'intérieur, éteint quand l'appareil est plié : d'où le noir. Plié, il faut
`screenshot --display=1` ; déplié, la capture par défaut suffit. `--display=2` se bloque encore —
on ne s'en sert pas. Plier et déplier se fait dans **Device Hub**
(`Xcode-27.1-RC.app/Contents/Applications/DeviceHub.app`, qui remplace l'app Simulator) : les
trois icônes de posture à droite de la barre du bas ; aucune commande `simctl` n'a été trouvée.

**md Viewer compilé avec le SDK 27.1, sans une ligne de Duo :**
- **déplié (paysage)** : l'app occupe tout l'écran, sans mode de compatibilité. Mais le texte et
  la barre de titre traversent la pliure, au milieu, et une bande à droite reste au système
  (heure, réseau) ;
- **plié** : le lecteur s'adapte à l'écran extérieur, à côté de la bande réservée à la caméra.
  La barre de titre y est trop chargée : huit icônes, et le titre réduit à « Ukr… ».

C'est le point de départ des travaux : deux parties de part et d'autre de la pliure
(`ArrangementView`), la barre d'outils du système à la place de la nôtre, et la conversion qui
remplit l'autre partie au lieu d'une feuille.

#### Deux parties en paysage sur grand écran — le 2026-10-08

**Demandé par Patrick** (« fais le mode paysage », comme fornews a fait servir son paysage du Max
de base au Duo). Un iPhone Pro Max ou un iPad en paysage — au moins 800 points de large, plus
large que haut, mesurés sur tout l'écran — ouvre le sommaire, le résumé et la discussion à droite
du document, sur 40 % de la largeur ; en portrait, ce sont des feuilles. Le Mac garde ses feuilles.

**iOS 27.1 n'existe que pour le Duo** : son runtime de simulateur, bêta comme RC, ne prend en
charge que l'iPhone Duo. `ArrangementView` n'y est donc d'aucun secours ailleurs : hors Duo, les
deux parties sont une simple pile horizontale (`coteACote`), où le document reste le premier
enfant — l'ouvrir ou la fermer ne recrée pas sa vue web. Vérifié sur l'iPhone 17 Pro Max (paysage :
deux parties ; portrait : une feuille). L'iPad ne se laisse pas tourner par l'app : son paysage reste
à voir sur l'appareil. `OKIA_ORIENTATION=paysage`, harnais Debug, tourne l'iPhone au lancement.

#### La présentation qui se construit sous les yeux — le 2026-10-08

**Demandé par Patrick** : sur écran large, voir chaque diapositive au fur et à mesure de sa
création. La conversion en présentation s'ouvre désormais **dans la seconde partie** (Duo déplié,
grand écran en paysage) — le rapport reste lisible à côté — et dans une feuille ailleurs. Dans les
deux cas, la liste des titres a laissé place aux **vignettes** : chaque diapositive prête est rendue
par le moteur du diaporama lui-même (`OKIA_PRESENT.chantier`, `presentation.js`) — thème, images,
cartes, diagrammes —, la suivante est annoncée par une case en pointillés, et la vue suit la
dernière tant qu'on ne remonte pas en voir une plus ancienne. À la fin, les vignettes restent ; le
diaporama s'ouvre par-dessus. La conversion est tenue par le lecteur (`ConversionEnCours`) : elle
survit à la feuille refermée et à la partie qui s'efface quand on tourne l'appareil. Seule une
diapositive dont le texte change repasse au rendu. Vérifié sur l'iPhone 17 Pro Max (paysage) et
l'iPhone 17 Pro (feuille), avec `OKIA_FAKE_AI`, qui rejoue désormais une conversion (et un résumé)
au simulateur. Le Duo déplié reste à voir : même vue que le Pro Max.

**Le Mac aussi, même jour** : une fenêtre d'au moins 900 points de large ouvre la conversion, le
résumé et la discussion à côté du document ; plus étroite, elle garde ses feuilles. Tourné pour la
feuille de route (OK-ia#483) : le film a montré que la vue ne suivait pas les nouvelles vignettes —
le test « le lecteur est en bas » échouait pendant le défilement animé. Elle suit désormais tant
que le lecteur ne fait pas défiler lui-même.

**Correctif, même jour** : le résumé et la discussion ne défilaient pas dans la seconde partie. Ils
fabriquaient leur document dans `body` — un nouvel identifiant à chaque passage —, et le lecteur
voisin relance ce `body` sans arrêt (traduction, défilement) : 8 841 rendus en 40 secondes, la page
ramenée en haut à chaque fois. `MarkdownWebView` ne rend plus un document au même nom et au même
texte.

#### Duo — deux parties de part et d'autre de la pliure — le 2026-10-08

- **Le sommaire, le résumé et la discussion s'ouvrent dans la seconde partie** quand le Duo est
  déplié (`ArrangementView`, style `.split` : le document d'un côté de la pliure, eux de l'autre),
  et dans une feuille partout ailleurs — Duo plié compris. Leur bouton « Fermer » / « OK » ferme
  alors la partie (`\.fermerPanneau`, l'environnement), et choisir un titre du sommaire fait
  défiler le document sans le refermer : on va d'un titre à l'autre.
- **L'`ArrangementView` est toujours là, même seule** : changer la structure au moment d'ouvrir la
  seconde partie recréerait la vue web, et le document repartirait de zéro. Mais une seconde
  partie vide gardait sa moitié d'écran : seul, le document prend tout
  (`splitArrangementLayoutRatio(1)`).
- **La charnière dit aussi si l'appareil est ouvert** (`UIHinge.status`) : plié, pas de seconde
  partie.
- **La colonne réservée change de côté** : tenu en paysage, l'écran extérieur la met à gauche. Le
  coin contourné suit (`setBordsLibres(…, 'gauche')`).
- **Une page lue en haut reste en haut après un pliage ou une rotation** (`VueWebLecteur`). Relevé
  au pliage : la marge du haut restait juste (51,7 points), mais WebKit recalait le défilement à 0
  au lieu de −51,7, le titre sous la barre. `window.scrollTo(0, 0)` n'y peut rien : il ignore la
  marge native. La vue suit l'état « en haut » au fil du défilement, en ignorant la seconde qui
  suit un changement de taille, et recale la page derrière WebKit. Vaut pour tous les iPhone.

#### Duo — la page jusqu'au bord, et la barre en Liquid Glass — le 2026-10-08

**Demandé par Patrick** : « utilise au maximum la place d'affichage, évite les marges et utilise
au max les effets mirror glass. La marge de droite est inutile et pas esthétique » — déplié comme
plié.

- **La colonne de droite rendue au texte.** Le système du Duo garde à droite 84 points de marge
  sur toute la hauteur (relevé : écran 951 × 669 déplié, marges 0 / 84 / 34 en haut, à droite, en
  bas), alors que seuls la caméra, l'heure et le réseau en occupent le haut. Sur le Duo, la page
  passe désormais dessous et ne contourne que ce coin, par un flottant de 84 × (140 − hauteur de
  la barre) points (`OKIA.setBordsLibres`, `html.okia-bords-libres`). Deux causes à lever : la vue
  web ne débordait pas sur les côtés (`.ignoresSafeArea(edges: [.bottom, .horizontal])` sur le Duo
  seulement), et son défilement ajoutait la marge sur les côtés (`contentInsetAdjustmentBehavior`
  passé de `.always` à `.scrollableAxes`).
- **Le Duo est reconnu à sa charnière**, pas à ses marges — un iPhone en paysage en a aussi, pour
  son encoche, et la garde : `UIHingeInteraction` reçoit l'état de la charnière dès son arrivée
  dans la hiérarchie, `hinge` est nil sans charnière (`DetecteurCharniere`).
- **La barre de titre en Liquid Glass**, sur tous les appareils : deux capsules de verre qui
  flottent sur la page (`GlassEffectContainer`, `.glassEffect(.regular.interactive())`), le titre
  d'un côté, les commandes de l'autre ; la recherche aussi. Le titre ne s'affiche que s'il tient
  entier (`ViewThatFits`) : la capsule réduite à « … » de l'écran plié n'apprenait rien.
- **Un document s'ouvre tout en haut** : la barre de verre se mesure en deux temps et le Duo change
  la largeur en cours de route — la page partait décalée, le titre à moitié sous la barre.
- **`DUO_SDK`** : la charnière n'existe que dans le SDK 27.1, et l'Xcode stable 27.0, qui livre
  encore, a la même version de Swift — `#if compiler` ne les distingue pas. La condition est posée
  par SDK dans `project.yml` ; ⚠️ à retirer quand 27.1 sera l'Xcode minimal (un SDK 27.2 la ferait
  tomber).

Vérifié au simulateur (Duo plié et déplié, iPhone 17 Pro en portrait) ; compilé avec l'Xcode
stable (iOS et Mac) et avec la RC.

#### Thèmes de lecture — réalisés le 2026-10-01

**Ce qui est en place.** Les cinq thèmes ci-dessous, chacun en clair et en sombre, se choisissent
dans le menu « Aa » du lecteur, au-dessus de la taille du texte — décidé avec Patrick, pour ne pas
ajouter de neuvième bouton. Le choix est retenu (`okia.readerTheme`) et posé **avant** chaque
rendu, sans quoi la page clignoterait un instant aux couleurs OK-ia.

- `style.css` : tout ce qu'un thème change passe par des jetons (`--accent`, `--font-body`,
  `--font-heading`, `--heading-weight`, `--line-height`, `--text-size`, `--th-bg`, `--zebra`,
  `--quote-*`…), et chaque thème les redéfinit sous `html[data-okia-theme="…"]`. Vérifié dans
  le navigateur, page témoin contre page modifiée : sans thème choisi, **aucune différence** de
  style calculé, en clair (144 comparaisons) comme en sombre (52).
- Toutes les règles de thème vivent dans `@media screen` — vérifié règle par règle : le PDF, qui
  s'imprime depuis la même page, garde la charte OK-ia. Word et PowerPoint ne lisent pas la
  feuille. Le diaporama garde ses propres thèmes.
- `render.js` : `OKIA.setTheme(clé)` ; une clé inconnue retombe sur OK-ia.
- `Models/ReaderTheme.swift` : les clés, les noms dans les cinq langues, et les couleurs des
  vignettes du menu — ⚠️ à garder en accord avec `style.css`.

**Demandé le 2026-09-20.** Le lecteur doit offrir **cinq thèmes adaptés aux rapports**, dont le
**thème OK-ia** — la charte du site, aujourd'hui seul habillage possible.

**Adaptés aux rapports, et c'est la contrainte principale.** Les cinq thèmes du diaporama —
`light`, `dark`, `console`, `sepia`, `ocean` — sont faits pour une salle : contraste franc, fond
coloré, texte vu de loin pendant quelques secondes. Un rapport se lit vingt minutes, de près, et
souvent s'imprime. Ses thèmes se jugent donc sur la fatigue à la lecture et sur la tenue des
tableaux, pas sur l'effet. Ce qu'on reprend du diaporama, c'est le **mécanisme** — une classe
`theme-<clé>` sur le `body`, le choix retenu dans `localStorage` — pas la palette.

**Un thème de rapport, c'est plus qu'une couleur.** Il porte la police et sa taille, l'interligne,
la largeur de la colonne (`--reading-max`), le rendu des titres, et la façon dont respirent les
tableaux — le poste le plus sensible dans un rapport, et celui qu'un thème mal réglé abîme en
premier.

**Cinq pistes, à valider avec Patrick avant tout code :**

| Thème | Pour qui, et ce qui change |
|---|---|
| **OK-ia** | La charte actuelle : Nunito pour les titres, accent orange, entités colorées. Le défaut, celui qu'on connaît. |
| **Administratif** | Rapport communal, juridique, procès-verbal : titres sobres, empattements, interligne large, tableaux à filets nets. Ce qui ressemble au document qu'on imprimera. |
| **Éditorial** | Note de synthèse, veille, dossier de presse : colonne plus étroite, titres contrastés, citations mises en avant. |
| **Lecture longue** | Fond crème, contraste adouci, texte un cran plus grand : pour un rapport de trente pages, le soir. |
| **Contraste élevé** | Accessibilité : noir franc sur blanc, graisses appuyées, aucune couleur porteuse de sens à elle seule. |

**Les points à trancher :**

- **Où se choisit-il.** Dans les Réglages, à côté de la langue et de la taille de texte, ou dans la
  barre du lecteur comme au diaporama ? Le second est plus direct, mais la barre compte déjà huit
  boutons — c'est justement ce que l'iPhone Duo va obliger à revoir.
- **Un thème ou deux.** Un réglage unique, ou un thème clair et un thème sombre entre lesquels le
  système bascule ? Aujourd'hui l'app suit l'appareil ; un thème fixe le contredirait. Chaque thème
  de rapport doit donc probablement exister en clair **et** en sombre.
- **Ce que le thème touche.** Le texte et le fond, certainement ; mais aussi les callouts, la
  coloration des entités, le cadre des diagrammes et le fond de carte clair ou sombre. Un thème qui
  ne descendrait pas jusque-là se verrait comme un habit mal ajusté.
**Tranché le 2026-09-20 — les exports ne suivent pas le thème.** Le PDF, le Word et le PowerPoint
gardent la charte OK-ia quel que soit le thème de lecture : ce qui sort de l'app est un document
transmis, pas l'écran de son auteur. Le thème regarde celui qui lit ; le destinataire, lui, reçoit
un document qui ne dépend pas d'un réglage qu'il n'a pas choisi. C'est aussi ce qui garde une
identité constante aux rapports produits avec md Viewer.

#### Les rapports de veille de fornews.ai : notes de bas de page et le reste — le 2026-10-04

**Demandé par Patrick, via la session fornews.ai** : md Viewer est le lecteur privilégié des
rapports de veille, et leurs notes `[^n]` s'affichaient en brut. Spécification et rapports réels
dans le dépôt fornews : `docs/md-viewer/instructions-rapports-de-veille.md`,
`rapport-veille-reel-2026-10-04.md` (nouveau look, appels dans les cadres HTML) et
`rapport-veille-reel-753.md` (59 appels, 28 notes).

- **Notes de bas de page** (`transformFootnotes`, `render.js`). Un pré-traitement plutôt que
  l'extension `marked-footnote` : les callouts sont parsés à part, et l'extension y aurait ouvert
  une section Notes par callout. Chaque appel devient un exposant cliquable, un même numéro
  appelé plusieurs fois garde des retours distincts (`fnref-3-1`, `fnref-3-2`), deux appels collés
  se lisent « 6,3 ». Les définitions forment une section **Notes** (Notes, Anmerkungen, Notas,
  Note selon la langue de la section d'entités ou du frontmatter), **là où elles étaient** : dans
  les deux rapports, après les sources et avant le contrôle qualité ou l'avertissement final, qui
  reste le dernier élément. Rien n'est touché dans le code, en bloc ou inline.
- **Aller-retour et aperçu.** Un appel descend à sa note, ↩ remonte, en défilement doux rattrapé à
  l'arrivée (les images chargées en route décalaient la cible). Survol d'un appel sur Mac : la note
  en aperçu. Au toucher sur iPhone et iPad : l'aperçu, avec « Aller à la note ↓ ».
- **Export Word : de vraies notes de fin**, une par appel (Word ne connaît pas la note appelée
  deux fois), avec l'adresse de l'article. La section Notes n'est pas répétée. Au passage, l'export
  descend désormais dans les blocs HTML : la synthèse des rapports, logée dans un cadre
  `fornews-cadre`, en disparaissait entièrement.
- **Dates et montants** balisés par fornews : trois pastilles dans la légende (« Dates passées »,
  « Dates à venir », « Montants », en cinq langues) et le gras à l'export.
- **`<mark>` sans classe et `==surligné==`** (Obsidian) : un fond tiré du thème. En sombre, le thème
  OK-ia gardait le fond pâle du clair sous un texte clair, illisible : il a désormais le sien, ce qui
  assombrit aussi la pastille des liens wiki, comme dans les autres thèmes.

Vérifié dans le navigateur (structure, liens, aller-retour) et sur les simulateurs iPhone 17 Pro et
iPad Pro 13", en clair et en sombre. Le .docx est bien formé et porte ses notes de fin ; son
ouverture par Word reste à confirmer, comme l'aperçu au survol dans l'app Mac.

#### Six nouvelles transitions pour le diaporama — réalisées le 2026-10-01

**Demandé le 2026-10-01** : cinq transitions classiques de plus, validées par Patrick, puis une
sixième, le **damier**. Le diaporama en compte désormais **onze** (`TRANSITIONS` dans
`presentation.js`) :

| Transition | Ce qu'on voit | Comment |
|---|---|---|
| Fondu, Poussée, Entrée, Échelle, Retournement 3D | Les cinq de départ. | Position et opacité. |
| **Balayage** | La suivante se dévoile par un bord, du côté d'où elle arrive. | Découpe `inset()` animée. |
| **Découverte** | L'inverse d'« Entrée » : la diapositive courante s'écarte, dessus, et révèle la suivante. | L'ancienne passe au premier plan (`outgoingOnTop`). |
| **Cube** | Deux faces qui pivotent autour de leur arête commune. | Chaque face tourne autour du bord partagé (`origin`), avec perspective. |
| **Iris** | La suivante s'ouvre en cercle depuis le centre. | Découpe `circle()` animée. |
| **Fondu au noir** | La diapositive s'efface vers le noir, la suivante en émerge. | Un voile noir monte puis redescend (`.deck-noir`) ; les diapositives s'échangent à mi-course, dessous. Les fondre elles-mêmes ne marchait pas : transparentes sur le fond du thème, celui-ci aurait basculé d'un coup au noir. |
| **Damier** | La diapositive se découpe en cases, en lignes et en colonnes ; chacune pivote à son tour, dans un ordre tiré au hasard, et montre au dos sa part de la suivante. | Une grille de cartes à deux faces posée le temps de la transition (`.damier`) ; chaque face porte une copie de la diapositive, décalée sur sa case. Quatre cases sur le petit côté, carrées : 4 × 7 en 16:9. Axe (horizontal ou vertical) et sens tirés au hasard pour chaque case ; du noir entre les cases quand elles sont de chant. |

Le moteur (`runTransition`) a été étendu pour cela, sans changer les cinq transitions existantes :
découpe (`c` / `clipEnd`), origine de rotation, premier plan pour la diapositive sortante, voile,
grille de cases.

**Le damier refait le 2026-10-01, à la demande de Patrick** : la première version balayait une
case sur deux puis les autres, sans rien faire tourner. Il doit découper la diapositive en lignes
et en colonnes et faire pivoter les cases au hasard pour découvrir la suivante — c'est ce qu'il
fait désormais. Vérifié dans le navigateur, saisi à mi-course : cases retournées, cases de chant et
cases encore intactes se côtoient, et la diapositive suivante est seule à l'écran à la fin.

**Nouveau aussi : le réglage « Réduire les animations » est respecté.** Toute transition devient
alors un simple fondu — le cube et le damier sont précisément ce que ce réglage veut éviter.
Rectification : la version précédente de cette entrée disait qu'il était déjà respecté ; il ne
l'était pas.

**Vérifié dans le navigateur, sur le diaporama réel** : les onze transitions, saisies à mi-course,
montrent l'effet attendu, puis ne laissent qu'une diapositive active et aucun style résiduel ; les
18 vérifications du diaporama passent toujours.

**L'export PowerPoint reprend la transition — réalisé le 2026-10-01.** Une première version de
cette entrée le présumait à tort ; c'est désormais fait (`OOXMLExport.transitionXML`). Chaque
diapositive porte un `<p:transition>` natif : fondu, poussée, couverture, balayage, découverte,
cercle, fondu au noir. Échelle, Retournement, Cube et Damier n'existent qu'à partir de PowerPoint
2010 (`p14` : Fly Through, Flip, Prism, Scintillement) et passent par `mc:AlternateContent`, avec
un repli pour les lecteurs qui ne les connaissent pas. Le Damier n'a pas d'équivalent exact —
PowerPoint n'a pas de cases carrées qui pivotent — : il devient le Scintillement en losanges, les
plus proches, avec le damier classique en repli. Chaque fichier a été relu par PowerPoint lui-même
(`entry effect` de la transition), qui y reconnaît bien l'effet voulu. Keynote reste à essayer.

#### Convertir un rapport en présentation, avec Apple Intelligence — première version le 2026-10-01

**Dans l'app** : menu Apple Intelligence du lecteur → « Convertir en présentation ». On choisit 5,
10, 15, 20 ou 25 diapositives, ou un nombre libre (borné par ce que le rapport peut donner) ;
l'avancement se suit section par section ; le résultat s'ouvre au diaporama, s'enregistre en
`.md`, et dit ce qui a été laissé de côté. Le moteur, `Models/PresentationConverter.swift`, ne
dépend que de Foundation, `NaturalLanguage` et `FoundationModels` : le banc le compile tel quel,
et ce qu'il mesure est ce que l'app livre. L'écran est `Views/PresentationConverterView.swift`.

**La présentation se forme sous les yeux — le 2026-10-01.** La conversion livre chaque
diapositive dès qu'elle est prête (`Avancement.diapositives`) : le titre et le plan d'emblée, puis
chaque section à mesure qu'elle est écrite ; la phrase d'ouverture vient en dernier, et le titre
l'attend sans retarder le reste. L'écran de conversion en montre la liste qui s'allonge
(« Diapositives prêtes : 5 sur 10 »). C'est le premier pas de ce que Patrick veut sur le Duo
déplié : la présentation qui se constitue dans l'autre partie de l'écran pendant qu'on continue à
lire le rapport. Au banc, sur 10 diapositives : 2, puis 5, 7, 9 et 10 prêtes.

**Les images du rapport passent dans la présentation — le 2026-10-01**, à la demande de Patrick
(« utilise plus les images »). Jusque-là, la conversion les jetait toutes, rangées avec les
métadonnées. Désormais :

- la diapositive de titre prend l'image du chapeau, ou à défaut la première image du rapport
  qu'aucune diapositive n'a reprise ;
- chaque diapositive de texte d'une section reçoit l'une de ses images, sous les puces : le
  diaporama agrandit une image seule dans la place qui reste ;
- une section presque sans prose (moins de 150 caractères) et sans carte ni diagramme montre sa
  photo, sa phrase recopiée en légende. Le seuil est plus bas que pour un diagramme : au premier
  essai, 250 caractères de vrai contenu (un budget, une consultation) s'étaient effacés derrière
  une photo.

Seules les images que le diaporama sait afficher sont reprises : adresse web ou image embarquée
(`data:`). Un chemin relatif ne s'afficherait pas — la présentation s'écrit dans un dossier
temporaire, loin du rapport. Éprouvé sur `tools/documents-test/Rapport illustré 2026 (fr).md` :
six images sur huit diapositives, rendues dans le navigateur.

**Tous les visuels, et les images des documents importés — le 2026-10-27**, à la demande de
Patrick (« attention, vérifie si les images sont bien prises en compte lors de la génération de
présentation » ; « il faut le plus possible prendre les images, les tableaux et les graphiques » ;
« et les diagrammes mermaid »). Trois défauts, et une règle nouvelle :

- **Les images d'un document importé (1.4) étaient toutes perdues.** L'import les écrit en
  référence (`![Figure 2][img3]`, la définition `[img3]: data:image/…` à la fin) ; la conversion
  ne connaissait que la forme en ligne et jetait les autres avec les métadonnées. Pire : la
  définition, des centaines de kilo-octets de base64, partait dans la prose envoyée au modèle, et
  ses chiffres au hasard servaient de caution aux nombres des puces. Les références sont
  désormais résolues en images en ligne, les définitions écartées de la prose et des nombres.
- **Les titres que l'app écrit sortaient en anglais** (« Outline », « Key takeaways ») pour des
  rapports français : la langue se jugeait sur une prose enveloppée de HTML et de CSS. Elle se juge
  maintenant sur la voix du rapport seule — sans balises, liens, citations d'articles, noms
  d'entités ni notes. Sur les six rapports du coffre d'essai, les cinq français, l'anglais, et les
  documents allemands et italiens de `tools/documents-test` : tous justes.
- **Les graphiques de fornews**, écrits en HTML — la grille des chiffres clés, la frise, le
  déroulé, l'agenda, l'horizon — passaient pour de la prose. Ce sont des visuels.
- **La règle** : chaque visuel a sa diapositive — toutes les cartes, tous les diagrammes Mermaid,
  tous les tableaux (en tranches de dix lignes, l'en-tête repris), tous les graphiques —, avant le
  texte dans la répartition ; chaque image illustre une diapositive de texte, celles qui restent
  ont la leur. Une section privée de texte garde ses visuels (« son texte, faute de place ; ses
  visuels sont repris »). Moins de diapositives, c'est trier le texte, jamais les visuels : s'ils
  dépassent la demande, la présentation en compte plus — « Veille réelle » donne 13 diapositives
  pour 10 demandées, avec ses six visuels.

**L'essai dans l'app a trouvé ce que le banc n'avait pas vu**, sur le rapport allemand de test :
la consigne de langue, écrite en allemand, fuyait en puce (« Schreibe ausschließlich auf
Deutsch ») puis en conclusion — elle est désormais une consigne marquée hors du texte, et les
puces qui la recopient sont écartées ; une section presque sans prose se remplissait de puces
creuses — elle montre maintenant son diagramme ; les titres que l'app écrit (« À retenir »)
restaient en français — ils suivent la langue du rapport ; et la conclusion mélangeait les chiffres
de deux diapositives — elle reçoit les diapositives comme des diapositives, avec la consigne de
n'en combiner aucune, et ses constats qui recopient sont écartés.

**Demandé le 2026-10-01.** Un geste qui transforme le rapport ouvert en diaporama md Viewer,
calculé **sur l'appareil** par le modèle d'Apple Intelligence (`FoundationModels`, déjà employé
par le résumé et la discussion). Rien ne part sur le réseau, comme le reste de l'app.

**Le prompt de Patrick**, écrit pour un assistant en ligne, est la référence de ce qu'on attend :

```
Transforme le document ci-joint en présentation pour md Viewer, en Markdown :

- Première diapositive : le titre (#) et une phrase qui dit l'essentiel.
- Sépare les diapositives par une ligne --- seule, avec une ligne vide avant et après.
- Chaque diapositive suivante a un titre (##) et porte une seule idée.
- Deuxième diapositive : le plan, en liste numérotée.
- Au plus 5 puces par diapositive, de 12 mots au plus ; pas de longs paragraphes.
- Quand une idée s'y prête, montre-la plutôt que de l'écrire : un diagramme dans un bloc
  ```mermaid (8 éléments au plus), un tableau de 5 lignes au plus, ou un encadré > [!tip] ou
  > [!warning].
- Pour des lieux, une diapositive avec une carte dans un bloc ```leaflet : une ligne
  id: nom-de-la-carte, puis une ligne par lieu au format marker: latitude, longitude, [[Nom du lieu]].
- Garde exacts les chiffres, les noms et les citations du document ; n'invente rien.
- Termine par une diapositive « À retenir » (3 points), puis « Sources » si le document en cite.
- Vise 10 à 15 diapositives pour un document d'une dizaine de pages.
- Donne toute la présentation dans un seul bloc Markdown, que je puisse enregistrer en fichier .md.
  Après le bloc, dis en une phrase ce que tu as laissé de côté.
```

**Le nombre de diapositives se choisit** (Patrick, 2026-10-01) : 5, 10, 15, 20 ou 25, ou un
nombre libre. La conversion tient ce nombre exactement, en répartissant intelligemment le
contenu — c'est la consigne « Vise 10 à 15 diapositives » du prompt, rendue au lecteur.

Comment le tenir, puisque l'app assemble elle-même la présentation :

- **Les diapositives fixes d'abord.** Le titre, le plan, « À retenir » et « Sources » sont
  décomptés du total ; le reste forme le budget du contenu. À 5 diapositives, il n'en reste que
  deux ou trois : le plan disparaît (il serait aussi long que la présentation) et « Sources » se
  replie en une ligne sous « À retenir ».
- **Un budget par section, au prorata de son poids** — sa longueur, et ce qu'elle porte de chiffres,
  de tableaux, de diagrammes. Une section trop légère pour sa propre diapositive fusionne avec sa
  voisine ; une section lourde en reçoit plusieurs. Chaque appel au modèle reçoit son nombre exact.
- **Moins de diapositives, c'est trier, pas tasser.** À 5, on garde l'essentiel et on le dit ; à 25,
  on déplie les détails et l'on montre davantage — tableaux, diagrammes repris du rapport. La
  limite de cinq puces par diapositive vaut à toutes les tailles : c'est le contenu qui s'adapte,
  jamais la densité.
- **Un nombre libre a des bornes.** Au-dessous de 5, ce n'est plus une présentation ; au-dessus du
  nombre de sections utiles, on délaierait. Si le rapport est trop court pour le nombre demandé,
  l'app le dit et propose le maximum qui a du sens, plutôt que de remplir.
- **La phrase « ce que j'ai laissé de côté »** devient plus précieuse à mesure que le nombre baisse :
  l'app la montre à côté du résultat, section par section.

**Banc d'essai fait le 2026-10-01** — [`tools/ConversionBench`](tools/ConversionBench/README.md),
sur un rapport fornews réel de 37 000 caractères et sur les rapports de test allemand et italien.
Résultat : fenêtre de contexte de **8 192 jetons** sous macOS 27, nombre de diapositives **toujours
exact** grâce au schéma, **12 s pour 5 diapositives, 25 s pour 10, 42 à 50 s pour 20**, **aucun
nombre inventé**, langue du rapport tenue. Le détail, et les neuf corrections que l'app devra
reprendre, sont dans le README du banc. La présentation garde **la langue du rapport** : la
traduire relève de la traduction de la 1.2, qui fonctionne aussi au diaporama.

**Ce que l'appareil change à ce prompt**, et qu'il faudra éprouver avant de promettre quoi que ce
soit :

- **La longueur.** Le modèle de l'appareil a une fenêtre de contexte courte ; un rapport d'une
  dizaine de pages n'y tient pas d'un bloc. Il faudra procéder par sections — un plan d'abord, puis
  une ou deux diapositives par section — et assembler.
- **La forme, garantie par l'app plutôt que demandée au modèle.** La génération guidée de
  `FoundationModels` (`@Generable`) peut rendre des diapositives structurées — titre, puces,
  tableau — que l'app écrit ensuite en Markdown. Les séparateurs `---`, les niveaux de titre et la
  limite de cinq puces deviennent alors des certitudes, pas des consignes.
- **« N'invente rien » vaut d'abord pour les cartes.** Un petit modèle qui écrit des latitudes les
  invente. Les cartes et les diagrammes déjà présents dans le rapport doivent être **repris tels
  quels** ; en créer de nouveaux reste à éprouver, et sans doute à exclure pour les cartes.
- **Les chiffres, les noms et les citations** se vérifient : chaque nombre de la présentation doit
  se retrouver dans le rapport, ce que l'app peut contrôler avant d'afficher le résultat.

**Côté magasin** : deux écrans, c'est probablement deux gabarits de capture à fournir dans App
Store Connect. Les tailles connues sont listées dans [`store/screenshots.md`](store/screenshots.md)
et régénérées par `scripts/screenshots.sh` ; il faudra y ajouter le format le jour où Apple le
demande.

### 1.4 — l'option Analytic : vos documents prennent vie

**Demandé par Patrick le 2026-10-08.** Une option payante, **Analytic**, qui fait d'un document lu
un document exploité : on détecte ses entités, on les rassemble, on les situe sur une carte, et
l'on importe des PDF, des Word et des PowerPoint mis en forme pour md Viewer. **On valorise au maximum le
document.** La 1.4 est nécessaire : achat intégré, nouveaux écrans, cache partagé.

**Slogan** — proposés : « **md Viewer — vos documents prennent vie.** » / « **md Viewer — your
documents come alive.** » ; variantes : « Lisez plus loin que le texte » / « Read beyond the
text ». La devise interne de Patrick, à garder pour nous : *md Viewer will be great!*

#### Ce que comprend l'option

1. **La détection d'entités**, avec **le même algorithme que fornews** (`FornewsCore` : `NLTagger`,
   `FiltreEntitesNER`, vérificateurs ; même équipe de signature, le paquet peut être partagé).
   - **Un rapport fornews est exploité d'abord** : sa section `## Entités`, ses balises de dates et
     de montants, ses cartes `leaflet`, ses sources. On ne va chercher sur **Wikidata** que ce que
     le document ne donne pas.
   - *Depuis la 1.5* (`LecteurRapportFornews`, et `extractEntities` dans `render.js`) : la section
     se reconnaît à **tout niveau de titre**, ses genres au niveau suivant — une fiche
     « personnalité du jour » l'écrit en `### Entités` / `####` — et une ligne peut porter **toutes
     les entités d'un genre** (`[[Microsoft]] (1674) · [[OpenAI]] (1060)`). Les « Thèmes » ne sont
     pas des entités ; les « Modèles » sont des produits. Une épingle de carte ne garde que le
     **lieu**, avant le premier séparateur de sa légende (`Berlin · sommet…` → Berlin), lien wiki ou
     non, en forme longue (`type, lat, lon, étiquette`) comme courte (`lat, lon, étiquette`). Une
     carte seule ne fait pas un rapport : sans section « Entités », la détection est lancée.
   - **Si fornews est installé**, on interroge d'abord sa base, puis Wikidata ; et une entité
     s'ouvre dans fornews par son **QID**.
   - **Un petit cache local** des entités déjà résolues, **partagé entre les appareils par
     iCloud**.
2. **Une galerie d'entités par genre** (personnes, organisations, lieux, produits…) et **une carte**
   des entités localisées — **en plein écran sur demande**. Quand l'écran le permet (Duo déplié,
   grand écran en paysage, Mac), elles s'ouvrent **dans la partie de droite**, à côté du document,
   comme le sommaire aujourd'hui.
3. **L'import de documents Word, PDF et PowerPoint** — sur Mac d'abord, **ouvert à l'iPhone et à
   l'iPad le 2026-10-26** (Patrick : « Oui ouvre »), même option et même code. Un Word ou un PDF
   devient un **rapport au format md Viewer**, comme fornews génère un rapport d'article : on
   reprend au maximum le code de fornews. **Un PowerPoint devient une présentation md Viewer**
   (ajouté par Patrick le 2026-10-08) : une diapositive par bloc séparé par `---`, titres, puces,
   tableaux, images, et les notes de l'orateur. C'est le chemin inverse de l'export PowerPoint,
   que `OOXMLExport.swift` écrit déjà : un `.pptx` est un zip de XML, lisible sans bibliothèque —
   les diapositives (`ppt/slides/slideN.xml`) dans l'ordre de `presentation.xml`, leurs images dans
   `ppt/media/`, leurs notes dans `ppt/notesSlides/`. Pendant l'import, **un compte à rebours inspiré de celui de fornews**
   (`CompteReboursDemandeView`), qui montre les éléments au fur et à mesure qu'ils sont détectés.
4. **Annoter un document à l'Apple Pencil** (ajouté par Patrick le 2026-10-25). PencilKit sur le
   lecteur, au crayon sur iPad, au doigt sur iPhone, à la souris ou au trackpad sur Mac, une fois le
   mode « Annoter » ouvert. Sa palette : **Surligner, Souligner, Écrire, Gomme**, quatre couleurs.
   Le texte d'un document se recompose (taille du texte, thème, rotation, livre, Duo) : un trait posé
   sur l'écran ne retomberait plus au bon endroit. D'où **chaque annotation ancrée au contenu,
   jamais à l'écran** :
   - un surlignage ou un soulignement est une plage de texte, qui survit à la recomposition ;
   - une note manuscrite s'accroche à son paragraphe ;
   - sur un **diagramme**, une **image** ou une **carte**, qui n'ont pas de texte, le stylo comme le
     stabilo laissent une note ancrée au dessin (B131, B135) ;
   - sur une carte, la note tient à la **géographie** : elle suit la carte qu'on déplace ou qu'on
     zoome (B135).

   **Le fichier `.md` n'est jamais modifié** : les annotations vivent à côté, liées au document (son
   nom et l'empreinte de son contenu), et passent d'un appareil à l'autre par l'iCloud privé
   (CloudKit). On annote dans le lecteur, **le livre** et **le diaporama** ; les annotations partent
   dans l'**export PDF** et dans l'**export Word** (surlignages de Word, notes en commentaires).
   Sur l'accueil, **un stabilo orange marque les documents annotés** (B135). Depuis la 1.5, **la
   liste de toutes les annotations** (le surligneur de la barre de l'accueil, ⇧⌘A sur Mac), document
   par document : toucher une annotation ouvre son document, qui défile jusqu'à elle et la signale
   d'un halo (`Views/ListeAnnotationsView.swift`). Les annotations d'un document introuvable se
   **relient** à un autre document (modifié, renommé) ou s'**effacent**, une à une ou toutes,
   avec confirmation : elles disparaissent sur tous les appareils. Détail et vérifications : `TACHES-1.4.md`, lot ④
   bis, et `TACHES-1.5.md`.
5. ~~**Des modèles plus poussés** (Private Cloud Compute)~~ — **écarté le 2026-10-25**, voir les
   décisions ci-dessous.
6. **Le lien avec fornews** (base d'entités, ouverture par QID).
7. **Une page web, de Safari à md Viewer** (ajouté par Patrick le 2026-10-26, « option payante ») :
   on partage une page depuis Safari, md Viewer en fait **la fiche de lecture de fornews** — grande
   image, en bref, en chiffres, qui est cité, carte des lieux, schéma —, **traduite dans la langue
   de l'interface**. Sans l'option, le texte de la page s'ouvre, puis l'option se présente.

#### Prix

**5 francs sur Mac, 3 francs sur iPhone et iPad** (décidé le 2026-10-25 ; annoncé d'abord à 2 + 2,
l'option a gagné l'annotation). ⚠️ md Viewer est un achat universel (une seule fiche pour iOS et
Mac) : un achat intégré fait sur iPhone est rendu sur Mac. Facturer deux fois suppose **deux
produits distincts** — « Analytic » (`ch.okia.markdownviewer.analytic`, iPhone et iPad) et
« Analytic pour Mac » (`….analytic.mac`, avec l'import) —, le Mac ne regardant que le sien. Paliers
vérifiés dans App Store Connect (CHF 3.00 → 1.94 net, 5.00 → 3.24 au taux standard). Le paywall de
fornews (`FornewsAchat`) sert de base — ⚠️ il distingue le Mac par `os(macOS)`, faux sous Catalyst :
ici `targetEnvironment(macCatalyst)`. Pas d'essai de 7 jours, un aperçu ; partage familial.

#### Réponses aux questions de Patrick

- **Utiliser la base de fornews quand il est installé ?** Oui, c'est possible : les deux apps sont
  signées par la même équipe (PU9BSXN2V5), et fornews partage déjà le groupe d'apps
  `group.ai.fornews.native`. md Viewer peut le rejoindre et **lire** le cache d'entités que fornews
  y déposerait — il faut que fornews l'y publie (aujourd'hui, le groupe sert à ses widgets). L'ordre
  voulu tient : fornews d'abord, Wikidata ensuite.
- **Ouvrir une entité dans fornews par son QID ?** Pas encore : ses liens ouvrent une entité par
  son identifiant interne (`fornews://entite/<UUID>`). Il faut une route `fornews://entite?qid=Q…`
  côté fornews.
- **Stocker les images d'un document dans le Markdown ?** Oui, sans format maison : une image
  embarquée en `data:image/…;base64,…` est déjà affichée par md Viewer (et reprise par la
  conversion en présentation). Le prix : un tiers de poids en plus, et un fichier lourd à ouvrir
  pour un document très illustré. Pour l'import Word et PDF, le format établi **TextBundle /
  TextPack** (le `.md` et un dossier `assets/`, zippés en `.textpack`, lus par Bear, Ulysses, iA
  Writer) ferait mieux : md Viewer apprendrait à l'ouvrir. Proposition : `data:` pour quelques
  petites images, TextPack au-delà.

#### Décisions de Patrick (2026-10-25)

- **Pas de Private Cloud Compute.** Il contredirait deux engagements publiés (*pas d'IA distante —
  pas même sur les serveurs d'Apple* ; *le contenu de vos documents n'est envoyé à aucun serveur*).
  Uniquement `SystemLanguageModel.default` ; l'import Mac demande donc Apple Intelligence.
- **Wikidata proposée, jamais imposée** : coupée tant que l'utilisateur ne l'a pas acceptée, une
  requête par nom, sans contexte. Paragraphe à ajouter à la politique de confidentialité.
- **Prix** : ci-dessus. **Slogan** : « vos documents prennent vie » / « your documents come alive ».
- **Code de fornews copié mot pour mot** (`OKiaMarkdownViewer/Fornews/`, source en tête), comme
  `BoiteAuxLettres.swift`, plutôt qu'une dépendance au dépôt fornews.
- ~~Reste à éprouver : lire un `.docx` dans une app Catalyst~~ — réglé sans AppKit ni
  bibliothèque : le zip est lu par `LecteurZip`, le XML par `NoeudXML`.

#### Décisions de Patrick depuis (2026-10-25 → 2026-10-27)

- **Calendrier** : la 1.4 sort **après fornews 1.7.4**, qui lui apporte le cache d'entités partagé,
  la route `fornews://entite?qid=…` et la fin des entités réduites à un nombre (`[[7]]`). D'ici là,
  **la 1.4 reste en bêta TestFlight** : aucune soumission à Apple.
- **Signaler une erreur** : un menu de six types sur la fiche, la liste et la galerie (pas la bonne
  fiche, mauvais genre, source ou non, même entité que…, mauvaise photo, pas une entité). La
  correction porte sur le nom et vaut pour tous les documents ; elle prime sur la détection, le
  cache et Wikidata.
- **Import ouvert à l'iPhone et à l'iPad** (26/10), par le menu, l'appui long sur le bouton
  dossier, « Ouvrir avec » et le partage.
- **PDF scannés** (26/10) : une page sans texte est lue par la reconnaissance de texte de
  l'appareil (Vision) et signalée « à vérifier » ; une page dont on ne tire presque rien est gardée
  en image.
- **Deux options d'Apple Intelligence à l'import, jamais cochées d'avance** (25/10) : rédiger ce
  que demandent les commentaires (le texte de l'auteur n'est jamais remplacé), et un rapport
  d'analyse à la manière de fornews (consignes de fornews copiées mot pour mot).
- **La fiche de lecture d'une page web**, depuis Safari, réservée à l'option (26/10) : extension de
  partage `Partage`, boîte `BoitePages` dans `group.ai.fornews.native`, composition
  `RapportObsidian` et `FicheArticle` de fornews copiées mot pour mot ; signée md Viewer.
- **Traduite dans la langue de l'interface** (26/10 : « le texte doit être traduit dans la langue
  choisie ») : titre, chapeau et texte, par le framework Translation sur l'appareil, comme le
  lecteur ; la fiche dit « Traduit de… » et garde le titre original. Les entités sont détectées sur
  le texte d'origine.
- **Annoter dans le livre et dans le diaporama** (27/10) ; le PDF exporté garde les annotations.
- **Une annotation, un seul document** (27/10) : identifié par son nom, sa taille, sa date et
  l'empreinte de son contenu (`IdentiteDocument`) ; un document modifié est un autre document.
- **Partage entre appareils par CloudKit** (27/10), base privée de l'utilisateur : annotations,
  corrections, cache des fiches. Les `.md` ouverts depuis Fichiers n'y vont pas ; ceux que md Viewer
  crée (imports, fiches web) vont dans iCloud Drive, `md Viewer/Documents analysés/AAAA/MM/JJ/`,
  sous un nom lisible normalisé (`RangementDocuments`) — **à part du coffre** de la 1.3 et **réservé
  à l'option** (27/10 : « il faut avoir payé l'extension analytique pour utiliser ce nouveau
  répertoire »). Le schéma se prépare par le seed du
  Mac, comme fornews (`docs/cloudkit/deploiement-synchro.md`).
- **Les sept fonctions Mac** (27/10 : « on fera toutes tes idées de 1 à 7 », TACHES ⑦), réservées
  à l'option, toutes livrées en **B97** le 27/10 :
  1. **Mode présentateur sur deux écrans** — le public voit la diapositive ; le présentateur, le
     chronomètre, la suivante et les notes. Mac : une seconde fenêtre ; iPad et iPhone : un écran
     branché ou AirPlay.
  2. **L'analyse de tout le coffre** — qui apparaît où, depuis quand, avec qui, et une carte ; la
     fiche d'une entité montre ses documents du coffre.
  3. **Import par lot et dossier d'import surveillé** (Mac).
  4. **Export Word avec les annotations** — surlignages et soulignements de Word, notes en
     commentaires.
  5. **La recherche dans tout le coffre**, et **Spotlight** (entités en mots-clés).
  6. **Raccourcis et Services macOS** — quatre actions (importer, fiche d'une page, analyser,
     PDF annoté) ; « Ouvrir dans md Viewer » et « Fiche de cette page » dans le menu Services, par
     un module AppKit (`ServicesMac`), Catalyst ne sachant pas les fournir.
  7. **Plusieurs fenêtres, pour comparer** — chaque fenêtre a son document (`FenetreDocument`).
- **Les photos des entités gardées sur l'appareil** (27/10 : « est-ce que tu as mis en œuvre un
  cache pour les images d'entité ? ») — `CacheImagesEntites`, 60 Mo au plus ; elles s'affichent
  hors ligne.
- **La demande de note** (27/10, pour tous, avec ou sans l'option) — `DemandeAvis` : la fenêtre
  d'Apple (`requestReview`) après cinq documents ouverts sur trois jours différents, trois
  secondes après l'ouverture, jamais par-dessus une feuille ou le diaporama ; une fois par
  version. Le classement de l'App Store tient compte des notes ; jusque-là, l'app n'en demandait
  aucune. TestFlight ne l'affiche jamais.
- **Quinze langues** (27/10, d'après les pays qui téléchargent sans traduction) : en plus du
  français, de l'anglais, de l'allemand, de l'espagnol et de l'italien, le japonais, le coréen, le
  chinois simplifié, le portugais du Brésil, le néerlandais, le russe, l'ukrainien, le turc, le
  vietnamien et le hindi. Traduites sans relecteur natif. Le rendu des documents (`render.js`,
  de fornews) et la fiche d'une page web restent en anglais pour ces dix langues, en attendant
  fornews. Apple Intelligence n'en parle que douze (ni le russe, ni l'ukrainien, ni le hindi) :
  pour celles-là, ses réponses viennent dans une langue proposée dans les Réglages (`LangueIA`),
  l'anglais à défaut. Détail dans `TACHES-1.4.md`.
- **Politique de confidentialité** : à mettre à jour à la sortie, pas avant — elle décrit ce que
  l'on télécharge sur l'App Store (Wikidata, la page chargée pour une adresse seule, iCloud une
  fois le partage fait). Texte proposé dans `TACHES-1.4.md`, section ⑥.

Liste des tâches : `TACHES-1.4.md`.

### 1.5 — les notes de l'orateur

**Décidé par Patrick le 2026-11-06** : tous les points restants de la 1.4 vont à la 1.5. En test
sur TestFlight depuis le 6 novembre (builds 152 à 155) ; numérotée **1.5.1** du 11 au 12 novembre
(builds 156 à 164, par erreur, Patrick : « j'ai demandé avec erreur le 1.5.1 »), puis de nouveau
**1.5**.

- **Notes de l'orateur** (option Analytic) : écrites dans l'app, proposées par la conversion en
  présentation (jamais un chiffre absent du rapport), reprises dans l'export PowerPoint.
- **Export Word et PowerPoint** : les images `data:` des documents importés et les SVG suivent.
- **Un `<svg>` écrit en clair** est borné à la page et au cadre du diaporama (app et lecteur en
  ligne, OK-ia#584).
- **Anglais** : « vault » au lieu de « Store ».
- **Le coffre** : lu en profondeur, prêt pour un dossier réseau (Tailscale) — voir
  « Fonctionnalités ».
- **Les entités** des fiches « personnalité du jour » et des cartes légendées — voir la 1.4,
  point 1.
- **Le Duo de retour** après les builds 152 et 153, partis sans lui — voir « Prérequis ».
- **Export PDF avec images** vérifié (12/11) : les trois formes d'image y sont ; une page à moitié
  vide avant une image et un `<svg>` collé à gauche corrigés.
- **Recharger le coffre** : bouton ↻, ⌘R sur Mac (build 156).
- **Ouvrir un document sans figer l'écran** : lu hors du fil principal, avec un bandeau
  « Ouverture de … » (12/11).
- **La liste de toutes les annotations**, qui ouvre chaque document à son annotation (12/11).
- **Les imports dans le coffre** : dossier `coffre md viewer`, repli sur « Documents analysés »,
  « Mettre dans le coffre » pour les documents déjà analysés (12/11).
- **Les annotations dans le document** : un commentaire `<!-- md-viewer-annotations … -->` à la
  fin du fichier, partout où l'app peut écrire ; le stockage local reste, et le plus récent des
  deux l'emporte (`AnnotationsIntegrees`, 12/11).
- **Pris de la 1.7** (12/11) : le **point de la semaine** (segment « Semaine » de l'analyse du
  coffre) et l'**import Excel, CSV, Pages, Keynote et Numbers** (option Analytic) — détails dans
  `TACHES-1.6.md`.
- **Export ePub et liens cliquables du PDF** (19/11, build 185, pour tous) : demandés par la
  session fornews pour ses dossiers ; essayés sur trois vrais dossiers (rapport de veille, revue de
  presse, présentation) — voir « Export Word, PowerPoint et ePub ». Reste à essayer : l'ePub dans
  Livres et le panneau d'enregistrement sur Mac.
- **Repris d'iA Presenter** (25/11, Patrick : « Ok on fait les 7 », puis « commence les travaux ») :
  - **les diapositives en images** (pour tous) : diaporama › ⚙ › Export › « Images (PNG)… », en
    16:9, carré ou portrait 4:5, la diapositive recomposée au format, pas rognée ;
  - **la durée estimée** d'après les notes de l'orateur : au lancement et dans la vue d'ensemble
    (pour tous), sur chaque vignette (option Analytic) ;
  - **le polycopié** : notes dessous, à côté, lignes pour prendre des notes, ou diapositives
    seules (option Analytic).
  Le reste (couleur du temps, pied de page, formules) et le détail : `TACHES-1.7.md`, point 1 bis.
- **Reste** : la page du site et la base du Terminal IA à la sortie (la base décrit encore le
  coffre en `rapports-*`).

Liste des tâches : `TACHES-1.5.md`.

### Après la 1.5 — 1.6, 1.7 et les fonctions pour tous

**Retenu par Patrick le 2026-11-06** (« Ajoute les toutes ») et publié sur la feuille de route du
site (OK-ia#585) : **1.6 — Présenter** (répétition chronométrée, l'iPhone pour télécommande,
polycopié PDF, thèmes à vos couleurs), **1.7 — Le coffre** (interroger tout le coffre, le point de
la semaine, import Pages, Keynote, Numbers, Excel et CSV), et **pour tous** (un tableau devient un
graphique, lecture à voix haute, widgets). Liste des tâches : `TACHES-1.6.md`.

**1.6 faite le 2026-11-12 (option Analytic seulement)** : répétition chronométrée et son bilan,
l'iPhone pour télécommande (avancer, lire ses notes, crayon, cercle, surligneur, pointeur ; Multipeer,
sans serveur), polycopié PDF (1 à 3 diapositives par page, en 16:9), thème à vos couleurs (logo,
fond, accent, police, repris dans l'export PowerPoint). Tout cela est parti avec la 1.5 et
la 1.5.1 ; le 13 novembre, la 1.6 est devenue « le coffre ouvert à vos assistants » (ci-dessous).

### 1.6 — le coffre ouvert à vos assistants

**Ouverte le 2026-11-29**, une fois la 1.5.1 en vente partout (build 193) : `MARKETING_VERSION`
1.6, les builds continuent après 193. Publiée sur la feuille de route d'ok-ia.ch (OK-ia#599,
OK-ia#720). Rien n'est ouvert par défaut ; md Viewer n'envoie rien, c'est l'assistant choisi par
l'utilisateur qui lit le coffre.

- **Vos surlignages** (pour tous) : un index des annotations dans `.mdviewer/`, à côté
  d'`AGENTS.md` et de l'index des documents, déjà écrits par la 1.5.1 (`CoffreExplique`).
- **Un serveur MCP sur le Mac** (option Analytic) : `ServeurMCPCoffre`, `127.0.0.1:5287/mcp`,
  jeton dans le trousseau, coupé par défaut, outils en lecture seule (`OutilsMCPCoffre`).
  Caché dans la 1.5.1, visible dans les builds Release depuis le passage en 1.6
  (`ServeurMCPCoffre.publie`).
- **Envoyer à un assistant** (pour tous) : des documents, une recherche ou une entité réunis
  avec leurs sources, partagés par la feuille de partage.
- **Interroger sur l'appareil** (option Analytic) : une question à tout le coffre, répondue par le
  modèle de l'appareil, qui cite ses documents.

Liste des tâches et état : `TACHES-1.6.md`.
