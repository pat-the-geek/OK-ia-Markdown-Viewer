# md Viewer 1.6 — le coffre ouvert à vos assistants

La 1.5.1 est en vente depuis le 28 novembre 2026 sur iPhone, iPad et iPhone Duo, et depuis le
29 novembre sur Mac (build 193). Le projet est passé en **1.6** le 29 novembre 2026
(Patrick : « Prépare le projet pour la version 1.6 ») : `MARKETING_VERSION` 1.6, les numéros de
build continuent après 193, et le serveur MCP n'est plus caché dans les builds Release.

Ce fichier s'appelait « après la 1.5 » : la **1.6 — Présenter** et le **point de la semaine** et
les **imports iWork, Excel et CSV** de l'ancienne 1.7, retenus le 6 novembre, sont partis avec la
1.5 et la 1.5.1 (en bas, « Livré avec la 1.5 et la 1.5.1 »). Le 13 novembre, la 1.6 est devenue
**le coffre ouvert à vos assistants**, publiée ainsi sur la feuille de route d'ok-ia.ch
(OK-ia#599, mise à jour par OK-ia#720). Les dates ne sont pas des promesses.

Contraintes déjà publiques, à tenir pour chacune : pas de serveur distant, pas d'IA distante (pas
même Private Cloud Compute), pas de compte, pas de pistage. Rien n'est ouvert par défaut, et
md Viewer n'envoie rien lui-même : c'est l'utilisateur qui choisit l'assistant, et c'est lui qui lit.

## Ce que promet la feuille de route, et où on en est

| Point publié | Pour qui | État le 29/11/2026 | Détail |
|---|---|---|---|
| **Vos surlignages** : leur index rejoint `AGENTS.md` et l'index des documents | pour tous | fait le 29/11 (`.mdviewer/annotations.md` et `.json`, outil MCP `mdviewer_list_annotations`), vu au simulateur | A |
| **Un serveur MCP sur le Mac** : Claude, Codex ou Copilot interrogent le coffre en lecture seule ; coupé par défaut, réservé au Mac, protégé par un jeton | option Analytic, Mac | lot 1 fait (14 outils dont le suivi et le lancement de l'analyse, ressources et 4 invites ; portée Tailscale et barre des menus faites), visible en Release depuis la 1.6 ; essayé sur l'iMac par un assistant (trois passes de recette, builds 219 à 223) | B, B bis |
| **Envoyer à un assistant** : des documents, une recherche ou une entité réunis avec leurs sources, à partager | pour tous | fait le 29/11 (lecteur, coffre entier à cocher, recherche du coffre, fiche d’entité) ; jamais essayé sur Mac ni vers une vraie app d’assistant | C |
| **Interroger sur l'appareil** : une question à tout le coffre, une réponse calculée sur l'appareil qui cite ses documents | option Analytic | premier jet le 29/11 (étoile dans la recherche du coffre) ; jamais essayé avec le vrai modèle (le simulateur ne génère pas) | D |

**Prochaines étapes proposées**, dans l'ordre :
1. Un premier build TestFlight 1.6 (194) pour essayer le serveur MCP dans l'app Mac, avec Claude
   Code, Codex et VS Code, sur un coffre d'essai ; puis ouvrir le dossier du coffre expliqué
   (`AGENTS.md`) dans ces mêmes outils.
2. ~~`.mdviewer/annotations.md` (A), puis `mdviewer_list_annotations` (B bis)~~ : faits le 29/11.
3. Le reste du lot 1 : ~~`mdviewer_get_slides`, `mdviewer_list_places`, `mdviewer_week_review`,
   `mdviewer_vault_stats`, ressources et invites~~ (faits le 29/11) ; décider de la portée
   Tailscale et d'un mode dans la barre des menus.
4. ~~« Envoyer à un assistant » (C), sur tous les appareils~~ : fait le 29/11, choix dans le coffre
   compris.
5. ~~« Interroger sur l'appareil » (D)~~ : premier jet le 29/11, à essayer sur un appareil avec
   Apple Intelligence.
6. Les dix fonctions ajoutées le 29/11 (section « Dix fonctions de plus »), dans l'ordre proposé :
   l'exclusion et le masquage (8, premier jet le 29/11), la recherche par le sens (1, le 30/11), les liens et rétroliens (4, premier jet le 30/11), la
   révision des surlignages (5, premier jet le 30/11), le graphe (2) et la frise (3), premiers jets
   le 30/11, puis les autres.

**Suivi et déclenchement de l'analyse du coffre (spécification de Patrick du 29/11, build 198)** :
- Manifeste par document dans l'index (`DocumentIndexe` : `empreinte` SHA-256 du texte sans
  annotations ni définitions d'images, `analyseLe`, `version` = 3, `illisible`) ; à analyser si
  nouveau, empreinte changée (une date changée fait lire le fichier ; empreinte identique : la date
  seule est mise à jour) ou version plus ancienne ; à retirer s'il a disparu (un document encore
  dans iCloud n'est ni l'un ni l'autre). Suivi du coffre à part (`Analytic/coffre-suivi.json` :
  dernière analyse complète, partielle, durée, erreur, dernier `all` d'un assistant).
- États : `jamais`, `en_cours`, `à_jour`, `en_retard`, `en_erreur` ; travaux suivis par `job_id`
  (`terminée`, `annulée`, `en_erreur`), avec les entités ajoutées, modifiées, retirées. Une analyse
  est « complète » si elle a lu tout le périmètre (`all`, ou la première d'un coffre jamais analysé).
- Réglages : « Mise à jour de l'analyse » (manuelle, à l'ouverture, en continu ; trois minutes après
  le dernier changement, sur secteur sur iPhone et iPad) dans les réglages du coffre ; « Autoriser un
  assistant à lancer l'analyse » (coupé par défaut) dans Réglages › Assistants (MCP).
- App : bouton d'arrêt et mention « Analyse lancée par un assistant » dans l'analyse du coffre, et un
  bandeau sur l'accueil pendant une analyse lancée par un assistant ; « Relire tout le coffre » relit
  sans effacer l'index.
- MCP : bloc `analysis` dans `mdviewer_vault_info` (à la place de `entities_note`, avec
  `documents_in_scope` et `documents_outside_vault` : l'analyse couvre aussi les documents analysés
  hors du coffre), `writes: ["index d'analyse"]` ; `mdviewer_analysis_status` ; bloc court dans
  `list_entities`, `get_entity`, `list_places`, `week_review` ; `unanalyzed_mentions` dans
  `get_entity` (aussi pour un nom que l'analyse ne connaît pas encore) ; `mdviewer_run_analysis` avec
  les garde-fous de la section 3.3 (`readOnlyHint: false`) ; consigne de la section 4 ; messages de la
  section 2.4. Le bilan relit la liste du coffre au rythme du veilleur du Mac (5 s, 60 s en réseau).
- Essayé au simulateur par curl : les 10 scénarios de la section 5 (l'arrêt depuis le bandeau de
  l'accueil). Pas essayé : `en_erreur`, la batterie, les modes automatiques, l'app Mac.

**Les photos de la galerie de l'analyse du coffre (29/11, Patrick : « les images des entités
détectées ne s'affichent pas dans la galerie »)** : l'analyse du coffre ne lisait que les caches de
fiches (celui de md Viewer, rempli en ouvrant les documents, et celui de fornews) ; sur l'iMac, presque
aucune personne n'avait de photo. Elle cherche maintenant elle-même les fiches Wikidata qui manquent
(`FichesCoffre`), si l'accord Wikidata est donné : les entités les plus présentes d'abord, trois noms à
la fois, 400 au plus par passage, chaque réponse gardée trente jours dans le cache partagé entre les
appareils, arrêt net si Wikidata ne répond pas ; la galerie se complète par paquets et le bandeau dit
« Wikidata complète … sur … ». Si l'accord n'a jamais été demandé sur l'appareil, l'analyse du coffre
pose la question (la même carte que les entités d'un document). Vu au simulateur.

**La galerie figée pendant que Wikidata complète (Patrick, 30/11, sur l'iPhone : « L'affichage se
fige au chargement initial »)** : le compteur « Wikidata complète » était publié par l'analyse du
coffre ; chaque réponse faisait recalculer toute la vue (filtre, regroupement et tri localisé de plus
de mille entités), et tout se rassemblait toutes les douze réponses. Mesuré au simulateur avec 1 117
entités, par échantillonnage du fil principal : occupé 10,7 % du temps avant, 1,2 % après. Le
compteur a son propre objet (`ProgresFichesCoffre`), que seul le bandeau observe ; le rassemblement
se fait au plus toutes les cinq secondes, ne republie que si les entités changent et retient les
noms déjà cherchés ; les groupes de la galerie ne se recalculent qu'à un changement (entités,
genre, tri, recherche). Pas encore vu sur un iPhone.

**Les écrans qui collent un peu partout (Patrick, 30/11, après le build 203 ; 56 documents, 1 152
entités)** : après chaque analyse, et quelques secondes après chaque annotation posée ou effacée, la
mise à jour du coffre expliqué (`CoffreExplique`, l'index des entités pour les assistants) cherchait
les « souvent avec » de chaque entité contre toutes les autres, sur le fil principal — le carré du
nombre d'entités ; et la clé d'un nom (`EntiteDocument.cle`, chaque `id`) compilait une expression
régulière à chaque appel. Mesuré au simulateur avec un index de 83 documents et environ 920 entités :
fil principal libre 55,7 % du temps avant (2,8 s bloquées sur 8 s), 97,8 % après. Les voisins de
toutes les entités se comptent maintenant d'un seul passage, document par document
(`AnalyseCoffre.compagnonsDeTous`), hors du fil principal ; les clés se gardent une fois calculées.
L'index écrit est le même (voisins vérifiés). Pas encore vu sur un iPhone.

**Aussi le 29/11 (proposé par Patrick)** : la vignette d'une carte de l'accueil montre la
première illustration SVG du document (en base64 par référence, en ligne, ou `<svg>` en clair),
comme elle montrait déjà une photo. `UIImage` ne lit pas le SVG : une page WebKit invisible le
dessine sur un canevas (`RenduSVG`), au format 4:3 des cartes, l'illustration entière et les
bandes de sa couleur de fond (le recadrage des photos coupait le texte d'une infographie). Les
fiches de vignettes sans image sont relues une fois. Vu au simulateur ; pas encore sur Mac.

**Restes de la 1.5.1 à vérifier** : le PowerPoint au thème « à vos couleurs » ouvert dans
PowerPoint et Keynote ; le panneau d'enregistrement sur Mac. L'ePub dans Livres : vérifié par
Patrick le 1/12/2026 (« Le ePub en livre fonctionne »).

**À la sortie** :
- la politique de confidentialité (`public/mdviewer/confidentialite.html`) : un paragraphe sur le
  serveur local du Mac (127.0.0.1, jeton, coupé par défaut, rien ne sort de l'appareil) ;
- la page produit, la feuille de route et la base d'aide (`public/data/mdviewer-kb.md`) ;
- la fiche App Store : nouveautés, texte promotionnel, à soumettre d'abord à Patrick.

## Dix fonctions de plus (ajoutées le 29/11/2026)

Proposées le 29/11 après la recherche sur les logiciels voisins (MCP Notes, Theo Notes, Metis,
DEVONthink 4.3, Obsidian et ses modules, Readwise) ; Patrick : « Ajoute tous dans 1.6 ». Cinq
étaient prévues plus tard (TACHES-1.7.md, points 3, 5, 6, 7, 8) : elles avancent à la 1.6, et leur
conception détaillée reste là-bas. **Rien n'est annoncé sur le site** : la feuille de route publique
les range encore en 1.7 et 1.8 ; à mettre à jour avant la sortie, avec la page produit et la base
d'aide. Principes inchangés : tout sur l'appareil, pas de compte, pas d'abonnement, le plus possible
pour tous.

Ordre proposé : 8, 1, 4, 5, puis 2, 3, 9, 7, 10, 6.

- [x] **1. La recherche par le sens** (option Analytic, effort moyen). La recherche du coffre trouve
      des mots ; des vecteurs calculés sur l'appareil (`NaturalLanguage`, `NLEmbedding` par phrase,
      dans la langue du document) trouveraient aussi les mots voisins (« hausse des prix » →
      « inflation »). Un index de vecteurs par passage, tenu comme celui de l'analyse (empreinte,
      seuls les documents changés sont recalculés). Sert la recherche (un interrupteur « par le
      sens »), « Interroger le coffre » (le choix des passages) et le MCP (`mdviewer_search` avec
      `semantic: true`). À mesurer : la taille de l'index et le temps sur un coffre de 3 000 notes.
      **Fait le 30/11 (pas encore dans un build), sans index de vecteurs** : mesuré sur ce Mac, les
      vecteurs de passage que l'appareil calcule (`NLEmbedding` par phrase, `NLContextualEmbedding`
      moyenné, même centrés sur la moyenne du corpus) ne départagent pas les sujets (« vaccination
      contre la grippe » plus près de la météo que de tout le reste) et coûtent 14 à 26 ms par
      passage (plus de dix minutes et des dizaines de Mo pour 3 000 notes). À la place, la requête
      s'étend (`RechercheSens`) : chaque mot reçoit ses voisins (`NLEmbedding` des mots : français,
      anglais, allemand, espagnol, italien, portugais ; le lemme aussi, « rising » → « rise »), et,
      si l'appareil a Apple Intelligence, quelques expressions proches de la requête entière (jamais
      pour un assistant MCP). Notation BM25 sur le texte plié en octets : 0,7 s pour 3 000 documents
      (28 millions de caractères) ; un document n'a plus besoin de porter tous les mots. Rien n'est
      indexé ni écrit. Branché dans la recherche (« Par les mots / Par le sens », ligne « Aussi
      cherché »), « Interroger le coffre » (choix des passages) et `mdviewer_search`
      (`semantic: true`, `expanded_terms`, `matched`). Corrigé en route : la recherche MCP et
      « Interroger le coffre » relisent d'abord ce qui a changé (un document arrivé après la première
      lecture leur restait invisible tant que la feuille de recherche ne s'ouvrait pas). Essayé au
      simulateur (curl, écran, harnais `OKIA_FAKE_AI`) ; pas sur Mac à l'écran. Limites : les
      voisins viennent de vecteurs de mots, d'où des contraires (« hausse » → « baisse ») et un peu
      de bruit ; aucune extension pour les 9 autres langues ; la documentation MCP du site
      (tableau des outils) devra citer `semantic`.
      **« La recherche des passages est trop longue » (Patrick, 30/11, après le build 203 ;
      « Est-ce qu'on pourrait utiliser un index Spotlight ? Ou sur les entités »)** : la recherche
      elle-même prend une fraction de seconde (0,7 s pour 3 000 documents) ; l'attente venait
      d'avant elle. (1) Les expressions proches d'Apple Intelligence étaient demandées *après* la
      relecture du coffre, et leur délai de 4 s ne coupait rien : un groupe de tâches attend toutes
      les siennes, et le modèle ne s'arrête pas toujours à l'annulation. Elles sont maintenant
      demandées pendant la lecture, et 3 s au plus coupent vraiment (`UneSeuleFois`). (2) Les
      entités d'abord : une question qui nomme une entité de l'analyse (« Que fait Elon Musk »)
      s'en sert comme mot de poids double et se passe des expressions proches. (3) Le coffre déjà
      lu, on cherche tout de suite (1,5 s au plus pour ce qui a changé) ; jamais lu, la lecture
      commence dès l'ouverture de la feuille, pendant qu'on tape ; une lecture en cours n'est plus
      relancée (elle perdait jusqu'à vingt-quatre documents lus). Spotlight n'aurait rien gagné : il
      rend des documents, pas des passages, et la recherche n'était pas le goulot. Mesuré au
      simulateur (harnais `OKIA_INTERROGER`) : « Que fait Elon musk » 0,3 s avant la rédaction ;
      une question sans nom propre, 1,6 s d'expressions pendant la lecture. Pas vu sur un iPhone.
      **« L'écran se bloque au démarrage » de la recherche du coffre (Patrick, 30/11)** : à
      l'ouverture, la feuille relançait la lecture du coffre même en cours ; la date de chaque
      document se lisait dans son nom avec un `DateFormatter` neuf et une expression régulière, sur
      le fil principal ; la feuille demandait à chaque dessin si Apple Intelligence était là, et se
      redessinait à chaque document lu. Maintenant : la date lue chiffre par chiffre, la liste des
      fichiers préparée hors du fil principal, la question posée une fois, la progression publiée
      tous les dix documents, une lecture en cours poursuivie, la liste republiée seulement si un
      document a disparu. Mesuré au simulateur (56 rapports de 50 Ko, la feuille ouverte au
      lancement) : ces quatre postes ne paraissent plus. Reste, au lancement, la vue web des
      vignettes SVG de l'accueil (`RenduSVG`, d'avant la 1.6). Pas vu sur un iPhone.
      **« La recherche ne fonctionne plus » (Patrick, 30/11, build 206)** : pas reproduit au
      simulateur (mots, sens, ouverture d'un résultat). Point fragile du correctif précédent : une
      lecture tenue pour « en cours » n'était plus relancée ; bloquée (un fichier iCloud qui ne
      vient pas), elle laissait la recherche sans fin. Maintenant une vraie marque de lecture,
      posée au début et effacée à la fin de cette lecture-là ; au-delà de 30 s, la lecture est
      tenue pour bloquée et repart ; une lecture annulée garde ce qu'elle a lu.
      Puis la capture de Patrick : « Lecture des documents… 0 sur 56 ». Reproduit au simulateur
      (82 documents, 2,8 Mo) : 3,5 s à « 0 sur 82 », 8 s pour tout lire. Causes, mesurées :
      (1) chaque lancement relisait tout le coffre (rien n'était gardé) ; (2) la lecture, un
      document à la fois, ne publiait la progression que tous les dix documents et les textes
      que par paquets de vingt-cinq ; (3) la recherche « Par les mots » se refaisait à chaque
      fournée et comparait tous les textes sans casse ni accents ; (4) le cadrage des vignettes
      de l'accueil (Vision, `Cadrage`) se refaisait à chaque lancement, sur quatre cœurs, en même
      temps. Maintenant : les textes lus gardés dans les caches (`RechercheCoffre-textes.json`),
      seuls les documents modifiés relus ; quatre lectures à la fois ; publication au fil de
      l'eau, deux fois par seconde au plus ; un tri préalable sur le texte plié en octets
      (`memmem`) avant la comparaison complète ; la recherche refaite toutes les vingt fournées
      pendant la lecture ; les points de cadrage gardés d'un lancement à l'autre (avec la
      taille de l'image). Mesuré : 82 documents lus et trouvés en 3 s au lieu de 8. Pas vu sur
      un iPhone.
      Puis « Recherche qui rame » (build 206 : 10 documents sur 56 en cinq minutes, en 5G). La
      préparation du texte est rapide (1,5 Mo avec images : quelques centièmes de seconde) ; la
      lenteur est la lecture du fichier : l'iPhone libère les fichiers d'iCloud Drive, qui gardent
      leur nom sans leur contenu (le coffre ne reconnaît que l'ancienne étiquette « .nom.icloud ») ;
      les lire les rapatriait d'un bloc, un à la fois. Maintenant la recherche demande d'abord à
      iCloud si le document est là ; sinon elle en demande le téléchargement sans l'attendre, passe
      au suivant, et relit trente secondes plus tard ceux qui sont arrivés. Avec les textes gardés,
      un document libéré mais inchangé n'est plus retéléchargé. Spotlight suit la même règle.
      **Reste** : la liste du coffre (`VaultStore`) croit encore « téléchargés » ces fichiers ;
      l'analyse du coffre et les aperçus de l'accueil les rapatrient en les lisant. Pas vu sur un
      iPhone (le simulateur n'a pas iCloud).
      **« Lorsque depuis un document je presse sur le bouton home : ça colle » (Patrick, 30/11)** :
      fermer un document reconstruisait l'accueil en entier (toutes ses sections et ses cartes).
      L'accueil reste maintenant vivant sous le document (`RootView`, un `ZStack`), masqué,
      désactivé — ses raccourcis ⌘+ et ⌘− compris, qui doublaient ceux du lecteur sur Mac — et
      caché à VoiceOver ; au retour, il relit le coffre et les documents analysés comme à son
      apparition. Mesuré au simulateur : la construction de l'accueil ne paraît plus dans le
      retour ; reste la mise en page de SwiftUI et d'UIKit (environ 0,17 s sur 5 s). Vu : le
      lecteur sans rien de l'accueil dessous, le retour, une carte qui rouvre un document. Pas vu
      sur un iPhone, ni sur Mac à l'écran (les raccourcis).
- [x] **2. Le graphe du coffre** (option Analytic, effort moyen ; TACHES-1.7.md, point 8, « réseau
      des entités »). Une vue de plus dans l'analyse du coffre : personnes, organisations et lieux
      reliés par leurs documents communs (les « Souvent avec » déjà calculés), l'épaisseur du lien
      selon leur nombre ; toucher un nœud ouvre sa fiche. Les grappes de sujets d'un coup d'œil,
      sans lien à écrire.
      **Premier jet le 30/11 (pas encore dans un build)** : vue « Graphe » dans l'analyse du coffre,
      entre la galerie et la carte (`GrapheCoffre`, `GrapheCoffreView`). Les 40 entités les plus
      présentes (20, 40, 80 ou 120 au choix ; le filtre de genre s'applique), chacune gardant ses six
      liens les plus forts ; épaisseur selon les documents communs ; disposition par forces calculée
      hors du fil principal, la même à chaque fois, puis une passe qui écarte les nœuds qui se
      chevauchent ; les noms sans aucun lien restent hors du graphe (« n sans lien »). Photo et
      couleur du genre sur chaque nœud, taille selon le nombre de documents ; pincer pour zoomer,
      glisser pour se déplacer, « Recentrer » ; toucher un nom ouvre sa fiche. Vu au simulateur
      (28 entités, 46 liens ; les voisins d'un nœud sont ceux de « Souvent avec ») ; **pas essayé** :
      le zoom et le déplacement aux doigts, un grand coffre, le Mac à l'écran.
      **Build 201, puis deux retours de Patrick le 30/11** :
      - « On doit pouvoir zoomer dans le diagramme » : un zoom qui écarte les nœuds (photos et noms
        gardent leur taille, restent nets) ; pincer autour des doigts, boutons + et − (Mac, une
        main), jusqu'à ×6 ; défiler pour se déplacer ; un nom qui en recouvrirait un plus présent
        attend qu'on zoome pour s'afficher.
      - « L'interface colle au téléchargement » : la vue se redessinait à chaque document lu et
        chaque fiche Wikidata arrivée. Elle ne se redessine plus que si les entités changent
        (`Equatable`), la disposition ne se refait que si les noms ou la taille du cadre changent ;
        fil principal libre à 97 % graphe affiché.
      - « Il faut un système d'auto placement des entités pour avoir un diagramme agréable à lire » :
        chaque nom garde ses **trois** liens les plus *significatifs* (affinité : documents communs
        rapportés à la présence de chacun — « États-Unis », cité partout, ne noue plus la pelote) ;
        **grappes** par propagation d'étiquettes, une petite grappe plus liée à une autre la
        rejoint ; chaque grappe se dispose seule à sa taille naturelle, puis les grappes se rangent
        en rangées dans le cadre, à la même échelle sur les deux axes (l'ancien étirement poussait
        tout dans les coins) ; aucun nœud ni nom ne se recouvre ; la légende garde sa place en bas ;
        les traits d'une grappe à l'autre sont légers. Vu au simulateur avec 60 rapports d'essai en
        six sujets : six grappes nettes à 40 noms, lisible encore à 120. **Pas vu** : le Mac à
        l'écran, l'iPhone (petit cadre : la disposition se serre, les noms attendent le zoom).
      **Vivant, comme Obsidian (Patrick, 30/11 : « Il faut que le diagramme soit vivant », « qu'il
      bouge comme dans Obsidian. Il ne devrait pas être bloqué dans un rectangle mais
      s'étendre »)** : `SimulationGraphe`, une physique à la d3-force sans cadre — charge (les
      nœuds se repoussent), ressorts des liens, gravité douce vers le centre, collision des photos ;
      l'énergie décroît et la simulation s'arrête une fois posée. À l'ouverture tout part du centre
      et s'étend ; un nœud se prend du doigt, ses liens s'allument en orange et le réseau suit ;
      lâché, il y retourne librement. La toile n'a pas de bord : une caméra suit l'envol (tout en
      vue, échelle entre 0,55 et 1 : au-delà, le graphe déborde), puis on la mène — glisser le fond,
      pincer autour des doigts, + et −, « Recentrer » (cible). Dézoomé, les photos rapetissent
      (jusqu'à la moitié). Mouvement réduit : la physique tourne sans se montrer. Vu au simulateur
      (iPad) : l'envol filmé, un nœud tiré qui entraîne sa grappe, le fond glissé, Recentrer, le
      toucher qui ouvre la fiche. Pas vu : le Duo, l'iPhone, le Mac à la souris, 120 noms.
      **Le graphe retrouvé (Patrick, 1/12 : « si je choisis une entité pour l'afficher et que je
      reviens sur le graphe, le graphe se recalcule et je perds l'affichage que j'avais avant »)** :
      la vue relançait sa tâche à chaque retour (envol, caméra recadrée). Le graphe, sa simulation
      et la caméra sont gardés le temps de la session (`MemoireGraphe`) ; il ne se refait que si les
      noms changent (analyse, genre, nombre de noms). Vu au simulateur (iPad) : zoomé deux fois,
      fiche d'Elon Musk ouverte puis refermée, et passage par la liste : le graphe identique.
- [x] **3. La frise chronologique** (option Analytic, effort moyen ; TACHES-1.7.md, point 7). Les
      dates citées dans les documents (`NSDataDetector`, et les dates du nom des rapports) placées
      sur une frise, pour une entité ou pour tout le coffre ; chaque événement mène à sa phrase et à
      son document. Par MCP : `mdviewer_timeline` (entité, période).
      **Premier jet le 30/11 (pas encore dans un build)** : `FriseCoffre` relève les dates des textes
      que la recherche du coffre garde déjà (un document n'est relu que s'il a changé) : une date
      complète telle quelle (`NSDataDetector`), un jour sans année avec l'année du document, « hier »,
      « demain »… depuis la date du document (six langues), « en 2019 » pour l'année entière ;
      « lundi » ou une heure seule sont écartés ; la même phrase à la même date ne compte qu'une
      fois. Vue « Frise » dans l'analyse du coffre (À venir · n / Passé · n, groupés par mois, la
      date en gras dans sa phrase, le document et les entités de la phrase) ; « Frise
      chronologique » sur la fiche de chaque entité (les phrases qui la nomment) ; toucher un
      événement ouvre le document sur cette date, surlignée. `mdviewer_timeline` (entity, since,
      until, folder, limit ; dossiers exclus respectés). Essayé au simulateur : toutes les formes de
      dates par curl, la frise et l'ouverture d'un document à l'écran ; **pas essayé** : la frise
      d'une entité à l'écran (le même filtre que `entity`, vérifié par curl), un grand coffre, le
      Mac à l'écran.
      **Après le build 202 (Patrick, 30/11, iPhone, 56 documents : « Ne doit pas se recharger à
      chaque affichage »)** : la frise relisait le coffre et recalculait tout, roue comprise, à
      chaque fois qu'on y revenait. `MemoireFrise` garde la dernière frise de la session (tout le
      coffre, et chaque entité) : rouverte, elle s'affiche tout de suite et se met à jour sans roue ;
      le calcul continue si on la quitte, deux demandes n'en font qu'une ; celle du coffre se
      prépare en arrière-plan trois secondes après l'ouverture de l'analyse. Vu au simulateur :
      frise déjà là au premier affichage, et au retour depuis le graphe.
      **« Quand je presse sur passé ça colle » (Patrick, 30/11, 949 événements passés)** : la vue
      regroupait par mois, mettait en forme chaque date et cherchait les noms de chaque phrase à
      chaque affichage, et le passage d'un sens à l'autre comparait et animait deux listes d'un
      millier de lignes. Les lignes sont maintenant prêtes une fois, hors du fil principal (date
      écrite, phrase en gras, noms) ; changer de sens donne une liste neuve ; 150 événements, puis
      « Voir les n autres ». Mesuré au simulateur (296 à venir, 837 passés) : le code de la frise ne
      paraît plus dans l'échantillonnage du toucher sur « Passé ».
- [x] **4. Les liens entre documents et les rétroliens** (pour tous, effort faible à moyen ;
      TACHES-1.7.md, point 5, conception complète). Les liens `mdviewer://coffre/…` et
      `[[nom-du-fichier]]` deviennent cliquables dans le lecteur ; « Cité par » en bas de chaque
      document ; « Copier le lien md Viewer » ; `mdviewer_get_links` par MCP. Les synthèses de
      fornews en sont pleines et ne mènent nulle part aujourd'hui.
      **Premier jet le 30/11 (pas encore dans un build)** : `LiensCoffre` relève les liens de chaque
      document du coffre hors du fil principal (seuls les documents modifiés sont relus ; la section
      « Entités » d'un rapport fornews n'en est pas) et les résout : par le chemin, sinon par le seul
      fichier de même nom ; un `[[Titre]]` par le nom du fichier sans casse ni accents. Routes
      `mdviewer://coffre/<chemin>[#section]` (n'ouvre que dans le coffre) et
      `mdviewer://entite/<qid ou nom>` (la fiche dans l'analyse du coffre) ; les liens `mdviewer://`
      d'un document passent à l'app ; un `[[Titre]]` touché ouvre le document, sinon la fiche de
      l'entité ; l'ancre accepte « h-…», « chiffres-cles » ou le titre. « Cité par · n » au pied de
      chaque document du coffre ; « Copier le lien md Viewer » dans Partager du lecteur et le menu
      des documents du coffre à l'accueil ; `mdviewer_get_links` (liens sortants, rétroliens, liens
      cassés ; dossiers exclus respectés). Corrigé en route : « Cité par » d'un document suivi par un
      lien montrait celui du premier (le lecteur n'est pas recréé). Essayé au simulateur (curl,
      liens depuis le système, à l'écran) ; pas sur Mac à l'écran. **Pas encore fait** : l'empreinte
      `?id=` qui résiste aux déplacements, « Relier à un document… », « Lier un document… » dans
      l'éditeur et `[[` qui ouvre un sélecteur, `mdviewer_insert_link`, le lien d'une section ou
      d'une annotation, la vue « Liens » (graphe), ⌘-clic vers une nouvelle fenêtre.
- [x] **5. La révision des surlignages** (option Analytic, décidé le 30/11 ; effort faible). Chaque jour, quelques passages
      surlignés reviennent (tirés au sort, puis espacés : un passage revu revient plus tard), avec
      leur document et la date de l'annotation ; « Revoir » dans la liste des annotations, et une
      notification locale si on la demande. Comme la revue quotidienne de Readwise, sans nuage.
      **Premier jet le 30/11 (pas encore dans un build)** : `RevisionSurlignages` tire chaque jour
      cinq passages surlignés ou soulignés (d'abord ceux dont le tour est venu, puis des nouveaux
      tirés au sort, le même tirage toute la journée) ; « Revu » les espace (2, 5, 12, 30, 75, puis
      180 jours), « Ne plus revoir ce passage » les écarte ; tout reste dans les réglages de
      l'appareil. « Revoir » (avec le nombre du jour) dans la barre de la liste de toutes les
      annotations ; une carte par passage, son document, sa date, « Dans le document » s'il est
      retrouvé, « Introuvable sur cet appareil » sinon. « Me le rappeler chaque matin » : une
      notification locale à 9 h, qui ouvre « Revoir » (délégué des notifications ajouté à
      `AppDelegate`). Harnais `OKIA_REVISION`. Corrigé en route : la feuille ouverte par le rappel
      restait sur la liste (`sheet(isPresented:)` prenait l'ancienne valeur ; `sheet(item:)`).
      Essayé au simulateur : tirage, « Revu », « Ne plus revoir », fin du jour, refus des
      notifications ; **pas essayé** : une notification acceptée qui arrive et s'ouvre, le Mac à
      l'écran. **Décidé par Patrick le 30/11** : « Revoir reste avec l'option », comme la liste
      des annotations.
- [x] **6. L'écoute d'un document** (pour tous, effort moyen). La synthèse vocale de l'appareil
      (`AVSpeechSynthesizer`, voix de la langue du document) lit le rapport, la phrase lue
      surlignée ; blocs de code, tableaux et images sautés ou résumés en une phrase ; la position
      d'écoute gardée par document ; lecture continue en arrière-plan et commandes de l'écran
      verrouillé. Un gain d'accessibilité aussi (voir VoiceOver, TACHES-1.7.md, point 15).
      **Premier jet le 30/11 (pas encore dans un build)** : `LecteurVocal` ; « Écouter le document »
      dans le menu Aa (et le menu « … » de l'iPhone). La page donne ses blocs dans l'ordre
      (`render.js`, `blocsLecture` : titres, paragraphes, éléments de liste, citations ; ni
      formules, ni diagrammes, ni cartes, ni « Cité par ») ; chaque bloc se découpe en phrases ; la
      meilleure voix de l'appareil pour la langue du document (premium, puis améliorée, la région de
      l'appareil d'abord). La phrase dite surlignée (`CSS.highlights`), le bloc marqué d'un trait,
      la page qui suit. Code et tableaux annoncés en une phrase (« Un tableau de 5 lignes,
      passé. ») quand la voix parle la langue de l'app, sautés sinon ; images sautées. Un petit
      lecteur en verre en bas : paragraphe précédent, lecture/pause, suivant, « 3 / 24 », vitesse
      (0,8× à 2×, gardée), arrêt. Position gardée par document (on reprend où l'on s'était arrêté) ;
      un autre document arrête l'écoute. Écran verrouillé : `UIBackgroundModes` audio, session
      `.playback`/`.spokenAudio`, « À l'écoute » et ses commandes (lecture, pause, paragraphe
      suivant et précédent). 10 textes en 15 langues. Vu au simulateur : la lecture d'un article de
      bout en bout, phrase surlignée. **Pas vu** : l'écran verrouillé et ses commandes (iPhone), un
      long rapport, une voix d'une autre langue, le Mac.
      **Le moteur de fornews (Patrick, 30/11 : « Tu peux reprendre le lecteur de fornews qui est très
      performant »)** : `CalibrationVoix` copiée de fornews (le débit mesuré voix par voix hors écran,
      une fois, pour que « 1× » sonne pareil sur toutes les voix ; phrases témoins ajoutées en
      portugais et en néerlandais) ; ses vitesses (0,8 · 1 · 1,25 · 1,5 · 2) ; la phrase suivante au
      tour de boucle suivant ; la session audio activée une fois ; trois fins de phrase trop rapides
      de suite mettent en pause ; un appel ou une autre app qui prend le son met en pause ; les voix
      améliorées et premium d'abord. En plus de fornews : à chaque saut, un synthétiseur neuf (au
      simulateur, l'ancien, arrêté puis relancé, « finissait » les phrases suivantes en quelques
      millisecondes et la lecture filait de six phrases avant la pause de la garde) ; seuls les
      rappels du synthétiseur en service font avancer. Vu au simulateur : un document de 33
      phrases, sauts de paragraphe en pleine phrase, la lecture reprend juste et continue.
- [x] **7. Ce qui a changé entre deux versions** (option Analytic, effort moyen ; TACHES-1.7.md,
      point 3). Le manifeste d'analyse garde déjà une empreinte par document ; garder aussi le texte
      de la dernière version lue (compressé, dans les caches) et montrer, à l'ouverture d'un rapport
      réécrit, les passages ajoutés et retirés depuis (« 3 paragraphes nouveaux »), avec un bouton
      pour aller au premier. Par MCP : `mdviewer_get_changes`.
      **Premier jet le 30/11 (pas encore dans un build)** : `VersionsLues` garde le texte de chaque
      document ouvert (zlib, dans les caches de l'app, clé = empreinte du chemin) ; à l'ouverture
      d'un document dont le texte a changé, comparaison paragraphe par paragraphe
      (`CollectionDifference`, déplacements ignorés ; chaque titre et chaque élément de liste à part,
      un bloc de code entier). Bandeau du lecteur « Depuis votre lecture du … : n paragraphes
      nouveaux ou modifiés · m retirés » avec « Aller au premier », « Détails » (feuille « Ce qui a
      changé » : les nouveaux, à toucher pour y aller, et les retirés barrés) et une croix ; les
      paragraphes nouveaux marqués d'un trait orange dans la page (`render.js`,
      `marquerNouveaux`). `mdviewer_get_changes` (path, max_chars) compare sans rien changer à ce
      que l'utilisateur verra. 10 textes en 15 langues. Essayé au simulateur : première lecture,
      réécriture (titre et paragraphes ajoutés, élément de liste modifié, paragraphe retiré),
      réouverture, feuille, MCP par curl. **Pas vu** : un document traduit à l'affichage (les
      marques cherchent le texte d'origine), un très long rapport, le Mac à l'écran.
- [x] **8. Garder des documents à l'abri des assistants** (option Analytic, Mac ; effort faible à
      moyen ; comme DEVONthink 4.3, mai 2026). Dans Réglages › Assistants (MCP) : des dossiers exclus
      (ni lus, ni cherchés, ni listés par le serveur, ni proposés par « Envoyer à un assistant ») et
      des motifs à masquer avant toute lecture par un assistant (adresses courriel, numéros de
      téléphone, IBAN, mots choisis) : « [masqué] » dans les réponses et les ressources. Le bloc
      `vault_info` dit ce qui est exclu, jamais ce qui est masqué. Le coffre expliqué (`AGENTS.md`,
      index) suit les mêmes exclusions.
      **Fait le 29/11 (premier jet, pas encore dans un build)** : `ProtectionAssistants` (réglages de
      l'appareil) ; chaque outil, les ressources, le point de la semaine, les statistiques et les
      entités (une entité que seuls des documents exclus citent disparaît) suivent les exclusions ;
      masquage au moment où le serveur écrit sa réponse, et dans le dossier d'« Envoyer à un
      assistant » ; `vault_info.protection` (dossiers exclus, nombre de documents, masquage oui/non).
      Section « À l'abri des assistants » dans Réglages › Assistants (MCP), et dans les Réglages
      sur iPhone et iPad (pour « Envoyer à un assistant »), en 15 langues. Essayé au simulateur par
      curl et à l'écran. Le masquage se marque « [masqué] » dans toutes les langues.
- [x] **9. Les noms suivis et leurs alertes** (option Analytic, effort moyen ; TACHES-1.7.md, point
      6, « surveiller un nom »). « Suivre » sur la fiche d'une entité ; quand un nouveau document le
      cite, une notification locale avec la phrase ; une rubrique « Vos noms suivis » dans le point
      de la semaine ; par MCP, `mdviewer_list_followed`. S'appuie sur le suivi de l'analyse (build
      198) : les documents nouveaux sont connus, il suffit de les lire pour ces noms.
      **Premier jet le 30/11 (pas encore dans un build)** : `NomsSuivis` (réglages de l'appareil).
      Une cloche « Suivre » dans la barre de la fiche d'une entité ; les documents qui la citent
      déjà sont « vus » et ne disent rien. Pendant l'analyse, la phrase de chaque document lu qui
      nomme un nom suivi est relevée (hors du fil principal, sans Markdown, 200 caractères au plus) ;
      à la fin, chaque document nouveau pour ce nom donne une notification (le nom, le titre, la
      phrase ; trois au plus par nom, puis « Et n autres… ») ; la toucher ouvre le document par son
      lien md Viewer. Un document réécrit qui citait déjà le nom ne dit rien. Notifications
      refusées : le nom est suivi quand même, un message le dit. « Vos noms suivis » dans le point
      de la semaine (nouveaux documents de la période, leur phrase, les trois derniers à toucher).
      MCP `mdviewer_list_followed` (since, limit ; dossiers exclus et noms qu'eux seuls citent
      respectés). 11 textes en 15 langues. Essayé au simulateur : suivre, un rapport ajouté qui
      cite le nom, la rubrique du point de la semaine, `mdviewer_list_followed` par curl ; **pas
      vu** : la notification elle-même (refusée dans ce simulateur depuis l'essai de la révision)
      et son ouverture du document, le Mac à l'écran.
      **Sur un appareil relié, les noms suivis vivent sur le Mac (2/12/2026, build 223)** — Patrick :
      « antropic est déjà suivi », alors que le serveur MCP du Mac n'en voyait aucun : suivi sur le
      Duo client, le nom restait sur le Duo, et un client, qui ne lance pas d'analyse, ne relevait
      jamais rien. Désormais « Suivre » sur un client s'applique tout de suite et part au Mac à la
      relève (`mdviewer_app_followed`, réservé aux appareils) ; le Mac relève les arrivées à chaque
      analyse, l'appareil reprend sa liste et avertit des nouvelles. Les noms suivis sur l'appareil
      avant partent au Mac à la première relève. Vu au simulateur côté Mac (suivre, nom inconnu
      ignoré, vu par list_followed, ne plus suivre). Validé par Patrick le 1/12 sur les vrais appareils :
      les noms suivis sur l'iPhone arrivent sur l'iMac.
      **La vignette des documents d'une entité (1/12/2026, pas encore dans un build)** — Patrick :
      « on doit aussi afficher la vignette des fichiers dans la liste des documents des entités ».
      La fiche d'une entité dans l'analyse du coffre et sa fiche dans un document (« Dans le
      coffre ») montrent `VignetteDocumentLigne`, comme le point de la semaine. Vu au simulateur.
      **« Interroger » devient le troisième onglet de la recherche (1/12/2026, pas encore dans un
      build)** — Patrick : « je propose que l'option "interroger le coffre" soit une 3ème partie de
      "rechercher dans le coffre" dans un 3ème onglet après par le sens ». « Par les mots », « Par
      le sens », « Interroger » (là où Apple Intelligence l'est) : la question se tape dans le même
      champ et part au retour ou par « Demander » ; la réponse et ses sources restent en passant
      d'un onglet à l'autre. Le bouton ✨ de l'accueil est retiré ; Fichier ▸ Interroger le coffre…
      (⌘⇧J, Mac) ouvre la recherche sur cet onglet. Siri et `mdviewer_app_ask` ne changent pas.
      Vu au simulateur : les trois onglets, une question posée, sa source, le retour aux mots.
      Build 224 chez Patrick ; ensuite, avant la première question, la même page que les deux autres
      onglets (icône, titre, texte au milieu ; « Demander » dès qu'une question est tapée). Vu au simulateur.
      **Recette MCP sur l'iMac depuis le MacBook (1/12/2026, build 223)** — Claude Desktop et Claude
      Code du MacBook branchés par Tailscale (`mcp-remote --allow-http`) ; les 18 outils répondent,
      l'analyse lancée par un assistant (2 documents, 85 entités). Corrigé ensuite (pas encore dans un
      build) : **les homonymes Wikidata** — la fiche la plus ancienne n'est pas toujours la bonne
      (Redmond → Utah, Mountain View → Arkansas, San José → Costa Rica, Tesla → l'unité, Brendan
      Carr → un acteur). `ContexteWikidata` : entre fiches au nom exact, celle dont la description
      partage le plus de mots avec le texte des documents qui la citent (lu dans la base locale, rien
      de plus n'est envoyé) ; à égalité, la plus ancienne (NASA, Élysée, Washington D.C. inchangés).
      Une « personne » dont la fiche n'est pas un être humain prend le genre de la fiche (Amazon
      Leo). Cache des fiches en v3 (`entites-v3`), un cache v2 reçu d'iCloud n'y est plus fusionné :
      tout est redemandé une fois. Frise : les liens d'images retirés des phrases (version de calcul
      3). Vu au simulateur (Redmond, Mountain View, San José, Washington) et par un essai de la règle
      (Tesla, Brendan Carr). Reste : « Chine » (la RPC n'est qu'un alias, la recherche rend la région
      culturelle), « Jetson Orin » et « Autumn-27 » sans fiche restent des personnes ; get_changes
      pas essayé (il faut un document lu puis modifié).
      **Build 225 sur l'iMac (1/12/2026)** : Redmond (Washington) et Mountain View (Californie)
      justes, mais la règle était trop facile — Washington est devenu un village du Sussex
      (« village britannique », un seul mot en commun) et la Chine la république de 1912-1949.
      Durcie (pas encore dans un build) : un nom propre en commun vaut 2, un mot 1 ; la plus ancienne
      ne cède qu'à 2 points et plus qu'elle ; une fiche historique (« de 1912 à 1949 », « ancienne »)
      ne gagne pas par le contexte ; « village », « était »… ne comptent pas. Cache en v4. Essai de
      la règle sur les neuf cas (Washington, Redmond, Mountain View, San José, Tesla, Brendan Carr,
      Chine deux fois, NASA) : tous justes ; au simulateur, Redmond, Mountain View, San José et
      Washington justes. Tesla, rangé parmi les lieux par la détection, n'a plus aucune fiche (avant,
      l'unité de mesure).
      **Build 226 sur l'iMac (1/12/2026)** : vérifié par MCP depuis le MacBook — Washington (Q61),
      Redmond (Q223718), Mountain View (Q486860), Cupertino, Paris, Genève justes ; la Chine reste la
      région culturelle (Q29520, comme avant la 225) ; Tesla est devenu le constructeur (Q478214,
      org). Reste Brendan Carr, encore l'acteur britannique : les deux rapports de la FCC ne disent
      pas « avocat » — à corriger à la main (« Ce n'est pas la bonne fiche »).
      **Validé par Patrick le 1/12/2026 (build 226)** : l'onglet « Interroger » (une vraie question
      sur l'iPhone et sur l'iMac, ⌘⇧J) ; les vignettes du point de la semaine sur le Duo relié et
      celles des documents d'une entité ; le graphe des entités sur le Duo et le Mac (ouvrir une fiche,
      revenir au graphe) ; Siri (« Demande à md Viewer », « Envoie le document à un assistant »).
      **La frise en feuillets de calendrier (1/12/2026, pas encore dans un build)** — Patrick :
      « peut-on représenter la date comme un élément de calendrier ? comme sur l'exemple mais avec
      l'année ». `FeuilletCalendrier` (FriseView) : le mois abrégé sur une bande rouge, le jour en
      grand, l'année dessous ; une année seule, la bande vide et l'année au milieu ; VoiceOver lit la
      date en toutes lettres. Vu au simulateur, clair et sombre.
      **« Fichiers du coffre » (1/12/2026, build 228 ; validé par Patrick sur l'iMac et sur le Duo relié, envoi compris)**
      Sur le Duo plié, la barre de la sélection coupait « En-voye-r » : rien ne passe plus à la
      ligne, et faute de place « Tout sélectionner » devient une icône (`ViewThatFits`, pas encore
      dans un build).
      **La fiche suit la correction (1/12/2026, pas encore dans un build)** — Patrick : « lorsqu'on
      modifie une entité depuis sa fiche, les données ne sont pas réactualisées lorsqu'on revient
      sur la fiche (depuis une recherche wikipedia par exemple) ». La fiche d'une entité du document
      (`FicheEntiteView`) et celle du coffre (`DetailEntiteCoffre`) gardaient l'entité reçue à
      l'ouverture ; elles lisent désormais sa version courante dans l'analyse. Vu au simulateur :
      « Congrès » (« type d'assemblée… ») corrigé en « Congrès des États-Unis » par la recherche — la
      photo du Capitole et la description arrivent aussitôt sur la fiche.
      **Pour le build 230 (1/12/2026)** :
      - le genre suit la fiche : un complément de classes Wikidata côté md Viewer (`GenresWikidata` :
        parlements, gouvernements, ministères, agences, tribunaux, banques centrales, armées, police),
        consulté quand la table de fornews s'abstient — « Congrès des États-Unis » (parlement
        bicaméral) devient une organisation ;
      - un nom à chiffres n'est jamais une personne (`EntiteDocument.genreVraisemblable`) : Autumn-27
        passe en « autre », dans la détection, les rapports et l'analyse du coffre déjà faite ;
      - « Chine » : l'État souverain (Q3624078) dont le nom contient le nom cherché, s'il est seul,
        actuel et plus ancien que la fiche retenue (`ChoixWikidata.etatSouverain`) — Q148 plutôt que
        la région culturelle Q29520 ; « Corée », « Congo » (deux États) restent tels quels. Cache
        des fiches en v5 : tout se relit. San José se résout bien au simulateur ; sur l'iMac,
        probablement une réponse « aucune fiche » gardée en cache, que la v5 efface ;
      - Fichiers du coffre : Exporter (des copies, feuille de partage ; sur Mac, un dossier à choisir)
        et Supprimer (confirmation ; coffre de l'appareil seulement), dans la barre de la sélection
        et le menu d'un document. Vu au simulateur : 2 fichiers à la feuille de partage, la
        confirmation (non exécutée) ;
      - les corrections d'entités d'un appareil relié partent au Mac (`mdviewer_app_set_corrections`,
        file d'attente comme les annotations ; au premier envoi, toutes celles d'avant, pour les noms
        que le Mac n'a pas corrigés). Patrick : « j'ai fait un changement sur l'entité "chine" sur
        le iphone et cela n'a pas été reporté sur le imac » — iCloud ne suffisait pas, le Mac rangé
        en mode serveur ne le relève qu'au retour au premier plan. Vu sur le simulateur iPad en
        serveur : une correction reçue s'applique aussitôt, son oubli aussi.
      **Les blocages de l'iPhone (1/12/2026, pas encore dans un build)** — Patrick : « Vérifie les
      blocages sur iPhone ». App Store Connect n'a rien pour TestFlight (diagnostics absents,
      perfPowerMetrics vides, aucun retour de testeur). Les journaux de l'iPhone (devicectl,
      lecture seule) : trois arrêts par le chien de garde (0x8BADF00D), traduits en reconstruisant
      les builds depuis git (atos, chaîne d'appels cohérente) :
      - build 209 (30/11, 19 h 55) : `DocumentStore.ouvrirHorsFil` → `VaultStore.porteeHorsFil` →
        `VaultStore.dans` → `standardizedFileURL` → `stat`, sur le fil principal, plus de 10 s
        (un coffre sur un partage réseau qui tarde). **Encore présent** : `dans` compare désormais
        les chemins sans toucher au disque (`URL.cheminSansDisque`), comme `LiensCoffre`,
        `FenetreDocument` et `ClientMac.idDuCache` (une carte de l'accueil sur un appareil relié) ;
      - build 204 (30/11, 14 h 18) : `RechercheCoffre.fichiers()` → `appendingPathComponent` →
        `getattrlist` sur le fil principal, à la fermeture. Déjà corrigé (liste hors du fil
        principal) ; et désormais le chemin d'un rapport se construit partout sans le disque
        (`VaultReport.url(dans:)`, `isDirectory` précisé : onze endroits) ;
      - build 188 (26/11) : une scène figée en arrière-plan, fil principal au repos ; ancien.
      Les « stacks » du jour sont des sysdiagnose de tout le système, md Viewer au repos ; les
      fins Jetsam, md Viewer en arrière-plan (~38 Mo), normales. Vu au simulateur : ouverture
      d'un document du coffre (iPad), cartes et vignettes de l'iPhone relié.
      **Les photos des entités disparues (1/12/2026, pas encore dans un build)** — Patrick, capture
      de la galerie du Duo (build 231) : « Images disparues ». Le cache des fiches passé en v5 au
      build 230 repartait de zéro : 1 279 entités à relire, 400 au plus par passage, trois à la fois.
      Au lancement, les fiches de la v4 sont désormais reprises une fois (`CacheEntites.reprendreLaV4`),
      sauf les réponses « aucune fiche » et les lieux d'un seul mot dont les six premiers mots de la
      description disent une région, un territoire, un ensemble historique (« Chine », région
      culturelle) : ceux-là se relisent avec la règle nouvelle. Vu au simulateur : la reprise écrit
      la v5 au lancement ; sur la v4 du simulateur, seules les deux réponses vides se relisent,
      Rome, Berlin et la Californie gardent leur photo, la Chine se relit.
      **Le retour au document précédent (1/12/2026, pas encore dans un build)** — Patrick :
      « Lorsqu'on ouvre un document depuis un document on doit pouvoir revenir au document
      précédent en pressant le bouton de retour ». `DocumentStore.precedents` : un document quitté
      par un lien (`[[nom]]`, `mdviewer://coffre/…`) rejoint l'historique si l'autre s'ouvre ; le
      bouton ‹ du lecteur, à côté de la maison (⌘[ sur Mac), y revient, un pas à la fois (30 au
      plus). L'accueil, ou un document ouvert autrement que par un lien, efface l'historique.
      Vu au simulateur iPad : « Essai du retour » → [[voyage]] → ‹ → « Essai du retour », le
      bouton disparu.
      Puis « Idem si on ouvre un document depuis une entité ou un autre panel » : tout document qui
      en remplace un autre rejoint l'historique, quel que soit le chemin (lien, fiche d'une entité,
      recherche, analyse, frise, annotations, fichiers du coffre) ; le même fichier relu n'y entre
      pas, l'accueil l'efface. Vu au simulateur : « Voyage d'étude » → Entités → Emmanuel Macron →
      « note-008 » → ‹ → « Voyage d'étude ».
      Puis « Lorsque je viens d'un doc puis entité puis doc. Je dois pouvoir faire un retour sur
      entité » : l'historique garde la fiche d'entité d'où l'on est parti (`DocumentStore.Precedent`) ;
      le retour rouvre le document puis la fiche (`RouvrirFiche`). Vu au simulateur : « Voyage
      d'étude » → Entités → Emmanuel Macron → « note-008 » → ‹ → « Voyage d'étude » et la fiche de
      Macron rouverte.
      **Une personne rangée parmi les lieux (1/12/2026, vu au simulateur)** : Angela Merkel, sa
      propre fiche (Q567), classée « lieu ». La règle « une personne dont le nom désigne un lieu »
      prenait sa fiche pour un lieu quand Wikidata ne rendait pas les classes (P31 absentes, il
      freinait — la relecture massive du build 230). Désormais un « lieu » sans classe n'en est pas
      un, et la fiche même de la personne la garde personne ; les personnes et organisations
      rangées en lieu sont relues une fois (`CacheEntites.relireLesLieuxDouteux`). — Patrick : « comment choisir
      plusieurs fichiers à envoyer à un agent ??? », « je ne vois pas l'avion en papier » (sur un
      appareil relié, l'accueil montre le coffre du Mac, sans avion), puis une capture de l'app
      Fichiers : « on devrait ajouter un panel pour afficher tous les fichiers du coffre comme dans un
      format liste de fichier ». `FichiersCoffreView` : sur iPad et Mac, trois colonnes (les dossiers
      en arbre avec Récents et Documents analysés, les documents du dossier groupés par date ou triés
      par nom, l'aperçu : vignette, dossier, date, mots, début du texte, Ouvrir, Envoyer) ; sur
      iPhone, une pile de dossier en dossier. « Sélectionner », puis « Tout sélectionner » et
      « Envoyer à un assistant ». Bouton dans la barre de l'accueil (iPad, Mac), menu du dossier
      (partout), Fichier ▸ Fichiers du coffre… (⌘⇧O) sur Mac, et « Tous les fichiers du Mac (N) » en
      bas du coffre du Mac. Le correctif : sur un appareil relié, `DossierAssistant.source(id:)` et
      `sources(vault:)` cherchaient les rapports du coffre local (vide) — la recherche, la fiche
      d'une entité et ce panneau n'envoyaient rien ; une origine `.mac(id)` lit la copie reçue du Mac,
      sinon le texte de la base. Vu au simulateur : l'iPad en colonnes (dix documents d'un dossier
      envoyés, ~1 500 mots), l'iPhone relié à l'iPad (deux documents, ~46 mots, l'iPad injoignable).
- [x] **10. Le coffre dans Siri, les widgets et Raccourcis** (widget pour tous, actions avec l'option ;
      effort moyen). « Interroger le coffre » et « Envoyer à un assistant » en App Intents (Siri :
      « Demande à md Viewer ce que disent mes rapports sur l'IA ») ; un widget du point de la semaine
      ou des documents en attente d'analyse. Les commandes de Siri suivent la langue du système (voir
      la base d'aide).
      **Premier jet le 30/11 (pas encore dans un build)** : `InterrogerCoffreIntent` (« Demande à
      md Viewer », « Interroge le coffre de md Viewer », « Ask md Viewer ») répond sans ouvrir
      l'app : la même recherche des passages et la même réponse d'Apple Intelligence que la feuille,
      dite sans Markdown ni renvois, et rendue avec ses sources pour Raccourcis ; sans l'option, une
      erreur qui le dit. `EnvoyerAssistantIntent` ouvre l'app et prépare le dossier d'un document
      (donné, sinon celui qui est ouvert) comme le bouton du lecteur. Le widget « Point de la
      semaine » (nouvelle extension `WidgetCoffre`, petit et moyen, iPhone, iPad et Mac) : les
      documents entrés depuis la dernière visite, les noms qui ressortent, les noms suivis ; l'app
      écrit `InstantaneCoffre` dans le groupe partagé après chaque analyse et chaque visite du point
      de la semaine, le toucher ouvre l'analyse (`mdviewer://analyse`). Textes en 15 langues.
      Essayé au simulateur : le widget dans la galerie, petit et moyen, avec les vraies données.
      **Siri** : validé par Patrick le 1/12/2026 (build 226). Le widget sur Mac se met
      à jour tout seul (Patrick, 1/12/2026, build 223).
      **Embarqué au build 217 (1/12/2026)**, une fois le compte connecté dans Xcode : la signature
      automatique a enregistré l'extension (`ch.ok-ia.markdownviewer.widget`, groupe d'apps) ; elle
      est dans l'app iOS et dans l'app Mac, signée pour la distribution. À vérifier chez Patrick :
      l'ajouter sur l'écran d'accueil et sur le Mac, le voir changer après une analyse.
      **Vivant sans l'analyse (1/12/2026, build 219)** — Patrick : « est-ce que le widget se met à
      jour tout seul ? » Il ne changeait qu'après une analyse ou une visite du point de la semaine
      (analyse « Manuelle » par défaut). Désormais les documents arrivés se comptent sur la liste du
      coffre, analysés ou non, et le widget se met à jour à chaque changement de la liste (veille
      du Mac toutes les 20 s en mode serveur, fenêtre ouverte), au lancement et au passage en
      arrière-plan ; les noms qui ressortent restent ceux de l'analyse. Vu au simulateur : un
      document ajouté sans analyse compté et en tête des titres.

## La base locale du coffre (décidée le 30/11/2026)

Patrick, 30/11/2026 : « Est-ce intéressant d'avoir une base locale de référence des documents ? »,
puis « On fait ces travaux pour la 1.6 qui est dédiée à la lecture des documents. La 1.7 est dédiée
à la création de document. »

Chaque fonction relisait les fichiers de son côté et gardait sa copie (la recherche, « Interroger
le coffre », l'analyse des entités, la frise, les liens, les versions lues, Spotlight, le MCP) :
sur iPhone, chaque lecture rapatriait d'iCloud des fichiers libérés, et la recherche ramait. Une
seule base locale (`BaseCoffre`, SQLite), copie de travail : les fichiers Markdown restent la
référence, la base se refait depuis eux si elle manque ou s'abîme. Une par appareil, rien n'est
synchronisé, exclue des sauvegardes.

- [x] **1. La base** (`Models/Analytic/BaseCoffre.swift`) : table `documents` (id, source, titre,
      date, modifiée, texte prêt à chercher, titre et texte pliés sans casse ni accents, Markdown
      de l'analyse et son empreinte) ; journal WAL ; `user_version` = 3 (une autre forme refait
      `documents`, qui se remplit depuis les fichiers, jamais `analyse`). À l'ouverture, une
      vérification légère (`quick_check` parcourait tout le fichier au lancement) ; une base qui
      se révèle abîmée est notée et refaite au lancement suivant.
- [x] **2. La recherche y garde ses textes** : au lancement, les fiches viennent de la base ; seuls
      les documents modifiés sont relus et y sont écrits au fil de la lecture ; un document
      disparu en est retiré. Remplace la copie JSON du matin.
- [x] **3. « Par les mots » interroge la base**, puis note ses seuls candidats.
- [x] **4. Les textes hors de la mémoire** : en mémoire, une fiche par document (id, source,
      titre, dates). La base choisit les candidats en SQLite et seuls leurs textes se chargent :
      « par les mots » (`portantTous` : tous les termes, n'importe où dans un mot, les 300 plus
      riches), « par le sens » et « Interroger le coffre » (`presences` : en un passage, quelles
      formes chaque document porte ; la rareté de chaque mot se compte sur tout le coffre, puis les
      300 — ou 40 pour Interroger — meilleurs candidats sont notés comme avant). La frise charge
      les textes des seuls documents changés, cinquante à la fois ; le MCP passe par les mêmes
      fonctions. Un document lu attend en mémoire d'être écrit ; la base absente, tout y reste
      (la recherche d'avant). Abandonné : l'index FTS5 de l'étape 3 — il ne trouve qu'au début
      des mots et coupe mal le chinois et le japonais ; `instr` sur le texte plié garde les
      résultats d'avant, dans les quinze langues.
      Vu au simulateur (30/11) : 600 documents de 40 Ko (24 Mo) — recherche par les mots en
      0,1 à 0,2 s (« photovoltaique » sans accent, « voltaï » en milieu de mot, « 东京 »), par le
      sens 0,3 s, passages d'Interroger 0,6 s ; plus aucun texte dans le tas (109 Mo en tout) ;
      un document modifié est relu et remplacé dans la base au lancement suivant.
- [x] **5. L'analyse des entités lit la base.** La lecture de la recherche y range aussi le
      Markdown que lit l'analyse (sans annotations ni définitions d'images) et son empreinte :
      l'analyse attend cette lecture (deux minutes au plus) puis prend ses textes dans la base,
      et ne lit elle-même que ce qui manque. Un document touché sans changer se reconnaît à
      l'empreinte de la base, sans relire son fichier. Son index (`DocumentIndexe` par document)
      est dans la table `analyse`, une ligne par document : seuls les documents changés s'écrivent
      (il se réécrivait en entier, en JSON, tous les dix documents). `coffre-v3.json` passe dans la
      base au premier lancement, puis s'efface ; il reste pour les captures et si la base manque.
      Vu au simulateur (30/11) : les 66 documents de l'index repris ; 200 documents nouveaux
      lus une seule fois, analysés depuis la base (environ 5 s par document au simulateur, la
      détection des entités ; 11 s au dernier passage noté), entités justes ; l'app arrêtée en
      pleine analyse, rien de perdu au-delà des dix derniers documents.
- [x] **5 bis. Les aperçus de l'accueil dans la base** (Patrick, 30/11/2026 : « stocker un
      thumbnail de la vignette de chaque fichier dans la base au moment de la détection d'un
      fichier modifié afin d'accélérer l'affichage de la liste de document. La base de donnée doit
      néanmoins rester légère. Il faut prévoir dans les réglages une option pour régénérer la base
      de donnée depuis le coffre de fichier »). Table `apercus` : titre, premières lignes, origine,
      clés des annotations, point fort du cadrage et vignette — 600 pixels de large au plus, HEIC
      de qualité 0,4 (une photo très détaillée, 51 Ko ; la plupart, quelques Ko), dimensions
      paires. Rangés après chaque lecture, un document à la fois, en arrière-plan ; la lecture se
      lance aussi au lancement et à chaque changement de la liste du coffre, sans rapatrier
      d'iCloud ce que l'iPhone a libéré. La carte prend l'aperçu de la base s'il est à jour, sinon
      le calcule comme avant (le cache `Vignettes-2` reste pour les documents hors du coffre et
      sans l'option). Un chemin qui change (le conteneur de l'app à une mise à jour) est suivi sans
      rien refaire. La base se compacte quand plus d'un tiers est libre (plus de 8 Mo).
      Réglages ▸ « Base locale du coffre » : taille, documents, vignettes, « Régénérer la base »
      (textes et aperçus relus depuis les fichiers ; l'analyse des entités est gardée). Quinze
      langues. Vu au simulateur (30/11) : 26 aperçus dont 8 vignettes (79 Ko) rangés sans ouvrir
      la recherche ; régénérée, la base passe de 52,8 Mo à moins de 1 Mo ; réinstallée, les 26
      aperçus suivent le nouveau chemin.
- [x] **6. La frise, les liens, les versions lues, les noms suivis** : leurs dates, liens et
      phrases dans la base, calculés une fois par modification (1/12/2026, Patrick : « Avance sur
      la base locale »). Trois tables de plus, ajoutées sans refaire la base : `frise` (les
      événements de chaque document en JSON, à sa date de modification), `liens` (les cibles
      relevées dans chaque rapport) et `versions` (la dernière version lue, compressée ; avant,
      dans les caches, que le système peut vider — l'ancienne copie est encore lue, puis effacée
      quand la base prend le relais). Les noms suivis n'en ont pas besoin : leurs phrases se
      relèvent déjà pendant l'analyse, une fois par document lu, et leur état tient dans les
      réglages. « Régénérer la base » vide aussi la frise et les liens. Vu au simulateur : la
      frise calcule et range 26 documents au premier lancement, les reprend tous au suivant
      (0 à calculer) ; les liens relevés dans 19 rapports, repris au lancement suivant, seul le
      document modifié relu, et « Cité par · 1 » sous le document cité ; deux versions lues dans
      la base.
- [x] **7. La liste du coffre** reconnaît les fichiers restés dans iCloud (statut de
      téléchargement, plus seulement l'étiquette « .nom.icloud ») ; l'aperçu de l'accueil et
      l'analyse lisent la base au lieu de les rapatrier. Depuis iOS 18, un fichier libéré garde
      son nom : `VaultReport.enNuage` le dit (le statut lu avec la liste), `libere` réunit les
      deux cas. La carte de l'accueil prend l'aperçu de la base même d'une version précédente,
      sinon le nom seul ; le rangement des aperçus attend son retour ; l'analyse le prend dans la
      base si elle l'a lu à cette date, sinon il attend comme l'étiquette ; les liens gardent son
      relevé ; la liste montre l'icône du téléchargement. Il reste lisible à l'ouverture (la
      lecture le rapatrie), et le serveur MCP comme « Envoyer à un assistant » le lisent comme
      avant. **Pas essayé** : le simulateur ne libère pas de fichier ; à voir sur l'iPhone, coffre
      dans iCloud Drive avec « Optimiser le stockage ».
- [x] **8. Spotlight** s'alimente depuis la base : les documents de la base, leurs textes chargés
      par paquets de 50, aucun fichier relu ni rapatrié ; rien ne part avant la fin de la lecture
      du coffre (une liste encore vide aurait tout effacé), et sa fin rappelle Spotlight. Un
      appareil client a désormais son Spotlight (la base reçue du Mac ; le toucher ouvre par le
      Mac). Vu au simulateur : 26 documents de la base, un document modifié renvoyé seul.
      **Pas essayé** : Spotlight sur un appareil client.

**Build 207** (30/11/2026, TestFlight iOS et Mac : étapes 4, 5 et 5 bis, « Régénérer la base »,
les corrections de la recherche) : Patrick, sur l'appareil, « la version 207 est hyper rapide ».

**La recherche du coffre, du plus récent au plus ancien** (Patrick, 30/11/2026 : « dans le panel
de recherche par mots-clés ou par le sens, on doit afficher les documents du plus récent au plus
ancien, donc par l'ordre chronologique inverse ») : à égalité de date, le plus pertinent d'abord ;
« Envoyer à un assistant » coche toujours les plus pertinents. Vu au simulateur (30/11).

**Le plein écran d'une image ou d'un diagramme la fait remplir l'écran** (Patrick, 30/11/2026,
captures d'une frise Nvidia : « il faut zoomer en hauteur et on peut scroller dans l'image ») :
plus large que l'écran, elle en prend la hauteur et défile de gauche à droite ; plus haute, elle en
prend la largeur et défile de haut en bas. « Ajuster » bascule vers l'image entière, et retour.
La hauteur se recalcule une fois connues les marges de l'écran (l'image passait sous la barre du
zoom). Vu au simulateur, iPhone en portrait (30/11).

**Les panneaux du coffre en plein écran sur iPad** (Patrick, 30/11/2026, captures d'« Interroger le
coffre » et de l'analyse en feuille au milieu de l'écran : « Il faut ouvrir ces panels en plein
écran ») : l'analyse du coffre, « Interroger le coffre », la recherche et la liste des annotations
couvrent tout l'écran sur iPad, comme sur Mac ; l'iPhone garde sa feuille, qui se ferme d'un glissé.
Vu au simulateur iPad (30/11).

## Un Mac fournisseur, des appareils clients (décidé le 30/11/2026)

Patrick, 30/11/2026 : trois modes (autonome, fournisseur, client), le Mac fournisseur joint par
Tailscale, « MCP pour ne pas ouvrir un autre port sur le Mac », « Dans la 1.6 », et « le client
dispose aussi de sa base de données mais n'accède jamais directement à une lecture de disque. Il
passe par le serveur MCP », puis, pour les annotations faites sur un client : « Envoyées au
Mac ». Le plan détaillé : PLAN-FOURNISSEUR-CLIENT.md.

- [x] **1. Les modes** dans Réglages ▸ « Base locale du coffre » (`ModeCoffre`) : Autonome ;
      Fournisseur là où le serveur MCP existe (le Mac) ; Client en développement seulement, tant
      qu'il ne fait rien.
- [x] **2. Le serveur ouvert aux appareils** (`ServeurMCPCoffre`, `AppareilsRelies`,
      `AppareilsReliesView`) : en fournisseur, le port 5287 écoute aussi sur chaque adresse
      Tailscale du Mac (suivies quand le réseau change) ; une connexion qui ne vient ni du Mac ni
      de Tailscale est fermée avant d'être lue ; le jeton d'assistant n'est admis que du Mac ; un
      jeton par appareil (« mdva_… », trousseau, révocable) ; « Relier un appareil » montre un
      code QR `mdviewer://relier?h=…&p=…&j=…`. Quinze langues.
      Vu au simulateur sur le réseau Tailscale de ce Mac (30/11) : écoute sur 127.0.0.1 et les
      deux adresses Tailscale, rien sur le réseau local ; le jeton d'assistant refusé par
      Tailscale ; le jeton lu dans le code QR ouvre le coffre par Tailscale ; un faux jeton
      refusé ; en autonome, plus rien sur Tailscale.
- [x] **3. Les outils réservés aux appareils** (`OutilsAppareils`) : `mdviewer_app_info`,
      `_changes` (un état, l'empreinte des dates de modification et d'analyse ; la liste seulement
      s'il a changé), `_texts`, `_previews` (vignette HEIC en base64), `_analysis`, `_file` (le
      fichier et les images voisines qu'il cite, sans sortir du coffre ; 25 Mo d'images au plus),
      `_ask` (« Interroger le coffre » sur le Mac). Invisibles et refusés pour un assistant ;
      réponses non masquées. La liste du coffre est relue quand un appareil la demande.
      `mdviewer_app_set_annotations` (Patrick, 30/11 : les annotations d'un client « envoyées au
      Mac ») vient avec l'étape 5.
      Vu par Tailscale au simulateur (30/11) : chaque outil répond ; l'état inchangé ne renvoie pas
      la liste ; `../../etc/passwd` refusé ; un fichier tout juste posé est trouvé, avec son image
      voisine (647 Ko), l'image `../` écartée ; un assistant ne voit ni n'appelle ces outils.
- [x] **4. Le client MCP et la synchronisation** (`ClientMac`) : appairage par le code QR
      (`mdviewer://relier`, confirmé par l'utilisateur, même au démarrage à froid) ou par
      l'adresse et le code tapés ; jeton dans le trousseau. HTTP par Network.framework
      (`HTTPBrut`) : `URLSession` refusait `http://100.x` (App Transport Security), et l'app n'a
      pas à demander d'exception. Au lancement, au retour au premier plan, toutes les 30 s : le Mac
      rend la date et l'heure de sa dernière mise à jour (`updated_at`) et seulement ce qui a
      changé depuis (Patrick, 30/11 : « renseigner le client de la dernière date et heure de mise à
      jour dans le serveur pour aller prendre les dernières modifications ») ; une empreinte de la
      liste repère les disparus et les fichiers à date ancienne. Fiches et textes, aperçus et
      analyse rangés dans la base du client. En client : ni lecture du coffre, ni analyse, ni
      aperçu calculé, ni Spotlight. Réglages : le Mac relié, « Mis à jour sur le Mac », l'état,
      « Synchroniser maintenant », « Se délier ». Réservé à l'option Analytic (Patrick, 30/11 :
      « le mode client serveur n'est possible qu'avec l'option payante »). Quinze langues.
      Vu avec deux simulateurs, l'iPad fournisseur et l'iPhone client par Tailscale (30/11) :
      26 documents, 26 aperçus (8 vignettes), 26 analyses reçus ; la recherche du client trouve
      « Merkel » dans les documents du Mac ; une modification arrive en moins de 45 s (un seul
      document envoyé) ; un fichier daté de 2020 arrive, puis disparaît quand il est retiré.
- [x] **5. Ouvrir un document par le Mac**, gardé en cache (`ClientMac.ouvrir`) : la recherche,
      Interroger, les entités, la frise et les liens `mdviewer://coffre` ouvrent, en client, le
      fichier et ses images voisines reçus du Mac (`mdviewer_app_file`), rangés dans les caches
      comme dans le coffre ; la copie sert tant qu'elle est de la version que la base connaît, et
      quand le Mac ne répond pas ; 500 Mo au plus, les moins récemment ouverts partent d'abord.
      **Les annotations faites ici partent au Mac** (Patrick, 30/11 : « Envoyées au Mac ») :
      `mdviewer_app_set_annotations`, le seul outil qui écrit, réservé aux appareils — le Mac relit
      le bloc et le réécrit lui-même, seulement si le texte est celui que l'appareil a annoté ; le
      Mac injoignable, elles attendent la prochaine synchronisation. Harnais `OKIA_ANNOTER=<mot>`.
      Vu avec deux simulateurs par Tailscale (30/11) : le document et son image voisine reçus ; un
      surlignage fait sur l'iPhone écrit par l'iPad dans son fichier, et visible en l'y ouvrant.
      Limite qui n'est pas propre au client : une image posée à côté d'un fichier (et non intégrée
      au texte) ne s'affiche pas dans le lecteur, en client comme en autonome.
- [x] **6. L'app en client** (`CoffreDuMacSection`, `ClientMac.precharger`) : l'accueil montre
      « Coffre de <Mac> » à la place du coffre de l'appareil (ni dossier à choisir, ni documents
      analysés locaux) : les 30 documents les plus récents du Mac, avec les aperçus et vignettes
      reçus, et dans l'en-tête l'état de la liaison (« Mac injoignable depuis 19:24 » en orange,
      la synchronisation en cours). « Interroger le coffre » est demandé au Mac (son modèle, tout
      son coffre) ; sans réponse, l'appareil répond seul, d'après sa base. **Le client travaille
      seul** (Patrick, 30/11 : « si le Mac n'est pas disponible, le client doit pouvoir travailler
      seul et plus tard se synchroniser avec le Mac ») : à chaque synchronisation réussie, les
      documents qui manquent se téléchargent en arrière-plan, du plus récent au plus ancien,
      jusqu'à 400 Mo ; recherche, Interroger, entités, carte et frise viennent de la base ; les
      annotations attendent le retour du Mac. Quinze langues.
      Vu avec deux simulateurs (30/11) : 26 documents téléchargés en avance ; l'iPad éteint, un
      document jamais ouvert s'ouvre sur l'iPhone et s'y surligne ; l'iPad rallumé, le surlignage
      arrive dans son fichier à la synchronisation suivante, et la file de l'iPhone se vide.
- [x] **7. Essais** : deux simulateurs, puis l'iMac et l'iPhone par Tailscale. Validé par l'usage :
      Patrick, le 6/12/2026 : « cela fait plusieurs jours que j'utilise uniquement le mode client /
      serveur ».
      Build 209 chez Patrick (30/11) : l'appairage marche, le fichier « se charge rapidement ».
      Corrigé ensuite : « Coffre de iPad » (sur Mac, `UIDevice.current.name` ne rend que
      « iPad » ; le nom réseau local du Mac le redonne, et le client le reprend à la
      synchronisation) ; plus de vignette sur les récents (une copie du Mac, cherchée par son
      chemin au lieu de son identifiant) ; l'app « s'est bloquée » en coupant le Wi-Fi (une
      ouverture attendait le Mac jusqu'à 90 s : la copie sert tout de suite s'il est injoignable,
      10 s sinon ; une connexion sans chemin échoue aussitôt) ; « je ne sais pas où en est la
      synchronisation » : une barre de progression pour la synchronisation et le téléchargement
      pour lire sans le Mac, puis « À jour » et combien de documents se lisent sans lui.
      Build 210 (30/11) : « j'ai perdu les vignettes pour les documents de l'ancien mode » — les
      récents ouverts en autonome. Un récent qui est un document du Mac (même nom de fichier,
      seul à le porter) prend l'aperçu reçu du Mac et s'ouvre par le Mac ; sinon, l'aperçu que le
      cache de l'app avait gardé, sans relire le document. Vu au simulateur.
      Build 211 (30/11) : « je ne vois plus les fichiers du serveur » — l'iPhone affichait « Coffre
      de iMac de Patrick », « Synchronisation… » et plus aucun document. Cause : un Mac dont le
      coffre ne se lit pas (il vient de se lancer, son disque est absent) rendait une liste VIDE,
      et l'appareil effaçait tout ce qu'il avait. Désormais le Mac répond `unavailable`, et
      l'appareil n'efface jamais sur une liste vide (même face à un Mac d'avant le correctif) ;
      l'accueil le dit (« Le coffre du Mac ne se lit pas pour l'instant… »), et « Demande au
      Mac… » pendant l'attente au lieu d'un silence. La liste de la base s'affiche aussi avant que
      l'option soit vérifiée. Vu au simulateur : coffre écarté → 26 documents gardés et le message ;
      remis → « À jour ».
      **La relève régulière (Patrick, 30/11 : « Le client doit régulièrement voir si le serveur a
      du contenu nouveau. Et le serveur doit régulièrement voir si le coffre a été modifié »)** :
      le Mac relit son coffre de lui-même tant que le serveur tourne (`VeilleCoffreMac`, toutes
      les 20 s ; la liste relue si elle date de 15 s, 60 s sur un partage réseau) et, s'il a
      changé, lit les nouveaux documents dans la base (textes, vignettes) et l'analyse suit son
      réglage — sans dépendre de la fenêtre, rangée en mode serveur. Le client relève le Mac toutes
      les 20 s, au retour au premier plan et quand le réseau revient ; sa boucle ne meurt plus si
      l'option n'est pas encore vérifiée au lancement (elle sortait pour de bon). Vu au
      simulateur : un document ajouté au coffre du Mac arrive sur l'iPhone en 10 s, retiré il en
      part en 10 s.
- [x] **8. Le site et l'aide.** Le site, fait le 6/12/2026 : la page « Partager le coffre de votre
      Mac » (`mdviewer/partage-mac.html`, FR/EN, OK-ia#746), reliée depuis la page MCP, la
      confidentialité, `mdviewer-kb.md` et le plan du site ; la confidentialité disait déjà que rien
      ne passe par OK-ia. L'app, le même jour : sous le choix du mode (Réglages ▸ Base locale du
      coffre), « Fournisseur et Client passent par Tailscale : installez-le sur le Mac et sur chaque
      appareil, connecté au même compte. » et un lien vers la page (en anglais hors du français),
      quinze langues ; vu au simulateur, Mac compilé. À la mise en vente, le 7/12/2026 (Patrick :
      « Fusionne », OK-ia#748) : la page produit et la feuille de route passent la 1.6 « en vente »
      et renvoient vers la page, en français et en anglais.

## Le mode serveur du Mac (demandé le 30/11/2026)

Patrick : « que md Viewer dispose d'un mode serveur comme pour la version agence de fornews.
L'application masque son interface et laisse juste un logo dans la barre de menu. Ainsi l'app ne
se ferme jamais. » Le serveur MCP et les appareils reliés vivent tant que l'app vit : la fermer
par mégarde coupait l'iPhone de son coffre.

- [x] **Réglages ▸ Mode serveur** (Mac, option Analytic), `ModeServeurMac.swift`. Clé
      `okia.modeServeur`.
- [x] **L'icône** : `ServicesMac/BarreDeMenus.swift` (`BarreDeMenusMd`, dans le module AppKit déjà
      chargé pour les Services). `NSStatusItem` (pas `MenuBarExtra`, leçon de fornews), logo
      « md » dessiné en gabarit. Menu reconstruit à chaque ouverture : l'état (serveur, port,
      appareils reliés, Tailscale, assistants), Ouvrir md Viewer, Ranger dans la barre des menus,
      Ouvrir à la connexion (`SMAppService.mainApp`), Quitter md Viewer — arrête le serveur. Les
      libellés viennent de l'app (`okia.barre.etat`), en quinze langues.
- [x] **Ranger** : `orderOut` des fenêtres (jamais `close`), sortie du plein écran d'abord,
      politique accessoire (ni Dock ni menus). L'état rangé survit au redémarrage
      (`okia.modeServeur.masquee`). Au lancement, la fenêtre qu'UIKit crée en retard est re-rangée
      pendant 6 s ; ensuite, une fenêtre qui devient clé (un fichier ouvert du Finder, un Service)
      rend l'interface.
- [x] **Ne jamais se fermer** (mode actif seulement) : `performClose:` sur la dernière fenêtre (bouton
      rouge, ⌘W) range au lieu de fermer ; `applicationShouldTerminate:` (⌘Q, Quitter du Dock) range
      et annule ; `applicationShouldTerminateAfterLastWindowClosed:` rend `false`. Seul « Quitter »
      du menu de l'icône arrête l'app ; fermeture de session et extinction ne sont jamais retenues.
      Sans fenêtre à remonter, « Ouvrir md Viewer » en demande une (`requestSceneSessionActivation`).
- [x] **Vérifié sur le Mac (TestFlight)** : Patrick, 1/12/2026 : « le mode serveur sur le mac
      fonctionne ». Compilé sans app de développement sur le Mac. Les remplacements de méthodes visent les classes d'UIKit sur Mac (`UINSWindow`, le
      délégué de `NSApplication`) : à essayer — bouton rouge, ⌘W, ⌘Q, Quitter du Dock, relance
      rangée, ouverture d'un .md depuis le Finder pendant que l'app est rangée.

## Le coffre ouvert à vos assistants — le détail

- [ ] **Le coffre ouvert à vos assistants** — revu le 13/11/2026 (Patrick : « le point interroger
      le coffre, on devrait le revoir : comment faciliter la lecture du coffre par claude, chatgpt,
      codex, copilot, etc. », puis « on pourrait faire un serveur mcp adapté à cela »). Devient la
      **1.6** sur la feuille de route. Le coffre est déjà ce que ces assistants lisent le mieux : un
      dossier de fichiers Markdown. md Viewer le leur rend lisible, sans rien envoyer lui-même.
      C'est vous qui ouvrez le coffre à l'assistant de votre choix, et rien n'est ouvert par défaut.

      **A. Un coffre qui s'explique (pour tous, réglage coupé par défaut).** md Viewer écrit dans le
      coffre ce qu'un assistant doit savoir :
      - `AGENTS.md` à la racine : la convention que lisent Codex, Copilot, Cursor, Gemini CLI, etc.
        Il décrit le rangement (année/mois, `coffre md viewer`, documents analysés), les champs
        YAML, les diapositives `---`, les notes de l'orateur en commentaire, le bloc
        `md-viewer-annotations` à ne pas toucher, la section « Entités » des rapports fornews, et
        comment citer un document (chemin et titre).
      - `CLAUDE.md` en une ligne qui renvoie à `AGENTS.md`, pour Claude Code.
      - Dans `.mdviewer/` (caché, donc ignoré par la lecture du coffre) :
        - `index.md` : un document par ligne, avec son titre, sa date, ses étiquettes, sa source et
          ses entités principales ;
        - `entites.md` et `entites.json` : chaque entité, ses documents et ses voisins ;
        - `annotations.md` : tous les surlignages et notes, avec leur document et leur citation.
      - Mis à jour après chaque relecture du coffre, par une écriture coordonnée, hors du fil
        principal.
      - Ouvrir ce dossier dans Claude Code, Codex, VS Code (Copilot) ou Cursor suffit alors.

      **Avancement de A** (commencé le 26/11/2026, Patrick : « Continue le code ») :
      - [x] `CoffreExplique` : réglage « Expliquer le coffre aux assistants » (réglages du coffre,
            pour tous, coupé par défaut). Écrit `AGENTS.md` (français si l'app est en français,
            sinon anglais), `CLAUDE.md` (`@AGENTS.md`), `.mdviewer/index.md` et `index.json`
            (chemin, titre, date, source, étiquettes, lien relatif), et `.mdviewer/entites.md` et
            `.json` quand l'analyse du coffre a été faite, réduites aux documents de ce coffre.
            Un `AGENTS.md` ou `CLAUDE.md` sans la marque `<!-- md-viewer:agents -->` (celui de
            l'utilisateur) n'est jamais remplacé. Seuls les documents modifiés sont relus (16 Ko
            chacun, 90 s au plus), un fichier n'est réécrit que s'il change, par écriture
            coordonnée. Mis à jour quand la liste du coffre change, après une analyse, et à
            l'activation. Les deux fichiers de la racine ne sont pas montrés comme documents.
            Harnais `OKIA_COFFRE_EXPLIQUE`. Vu au simulateur sur un coffre d'essai.
      - [x] `annotations.md` et `annotations.json` (29/11/2026, `AnnotationsDuCoffre`) : les
            surlignages, soulignements et notes manuscrites des documents du coffre, document par
            document (le plus récent d'abord), avec le texte annoté, la couleur et la date ; une
            note manuscrite par l'endroit où elle est posée (près de quel texte, sur quel
            diagramme, image ou carte), jamais son image. Lues dans le stockage de l'app, reliées
            aux documents par le nom puis par la clé calculée sur le fichier (celle de la marque
            « annoté »), gardée tant que le fichier ne change pas ; seuls les documents dont le nom
            est celui d'un document annoté sont lus. Mis à jour aussi quelques secondes après un
            changement d'annotations (posées, effacées, arrivées d'iCloud). Textes en 15 langues ;
            une ligne de plus dans `AGENTS.md`. Vu au simulateur iPad sur un coffre d'essai
            (4 annotations, 2 documents, un document annoté hors du coffre écarté, un diaporama à
            notes de l'orateur reconnu). Pas vu : la mise à jour après une annotation posée à
            l'écran.
      - [→] Essayer le dossier ouvert dans Claude Code, Codex et VS Code ; le réglage n'a pas été vu
            à l'écran (popover des réglages du coffre). **Reporté à la 1.7 le 7/12/2026** (Patrick :
            « Reporter à la 1.7 ») : TACHES-1.7.md, point 2 ter.

      **B. Le serveur MCP du coffre (Mac, option Analytic).**
      - **Le modèle** : celui de fornews.ai, en reprenant le cœur MCP de l'édition Agence
        (`FornewsServeurAgence/…/ProtocoleMCP.swift`, `ServeurMCPAgence`, ses tests). Il comprend :
        - coupé par défaut ;
        - HTTP sur `http://127.0.0.1:<port>/mcp` ;
        - un **jeton** obligatoire ;
        - une portée « ce Mac » par défaut, « mon réseau privé (Tailscale) » sur demande.

        Pas le modèle de fornews 1.7.3, qui écoute toutes les interfaces sans authentification.
        Le droit `network.server` est déjà dans `macOS.entitlements` (ajouté pour la télécommande).
      - **Outils en lecture seule d'abord :**
        - `chercher` : le moteur de `RechercheCoffre` (mots, expression entre guillemets, sans
          casse ni accents) ; il rend des passages, avec leur document ;
        - `lister_documents` : par dates, dossier, étiquettes, origine (web, PDF, Word…) ;
        - `lire_document` : le Markdown, par section si le document est long, sans les images
          `data:`, notes de l'orateur comprises ;
        - `entites`, `fiche_entite` : où elle apparaît, avec qui, depuis quand ;
        - `annotations` : par document ou toutes ;
        - `point_de_la_semaine` ;
        - `lieux` : la carte du coffre en liste.
      - **Ressources** : chaque document en `coffre://chemin`.
      - **Invites** : « Note de synthèse sur… », « Qui est… dans mes documents », « Ce qui a changé
        cette semaine ».
      - **Écrire, plus tard et sur réglage à part** :
        - `creer_document`, rangé par année et mois, marqué « rédigé par un assistant » dans son
          en-tête ;
        - `ajouter_etiquette`.

        Jamais d'effacement.
      - **Ce que l'utilisateur voit** : le journal « Ce que les assistants ont lu » (outil, document,
        heure), et un bouton pour couper le serveur.
      - **Les clients à essayer** :
        - Claude Desktop et Claude Code ;
        - Codex CLI ;
        - VS Code (Copilot en mode agent) ;
        - ChatGPT : ses connecteurs MCP passent par une adresse publique en HTTPS. Pas de tunnel
          fourni par nous : pour ChatGPT, la voie C.
      - **À vérifier** :
        - le serveur ne vit que tant que md Viewer est ouvert sur le Mac ; faut-il un mode dans la
          barre des menus ?
        - l'accès au coffre (signet à portée de sécurité) depuis le serveur, dans le bac à sable.
      - iPhone et iPad : pas de serveur (iOS ne garde pas une app à l'écoute). À la place, des
        intentions (App Intents) — chercher, lire, entités — pour Raccourcis et Siri.

      **Avancement de B** (26/11/2026, Patrick : « Oui enchaîne ») :
      - [x] **Caché dans la 1.5.1** (26/11/2026, Patrick : « Ok on fait 1.5.1 sans mcp ») :
            `ServeurMCPCoffre.publie = false` ; les builds Release n'en montraient rien. Le coffre
            expliqué (partie A) est parti, lui, avec la 1.5.1. **`publie` passé à `true` le
            29/11/2026**, avec la version 1.6 : le réglage paraît dans les builds TestFlight du
            Mac, toujours coupé par défaut (le remettre à `false` pour un éventuel correctif 1.5.x).
      - [x] `ServeurMCPCoffre` (`Models/MCP/`) : repris de fornews Agence (`ProtocoleMCP`,
            `RequeteHTTP`, même transport « Streamable HTTP »), sans rôles. Coupé par défaut ;
            `127.0.0.1:5287` seulement (fornews : 5174, Agence : 5275) ; jeton `mdv_…` dans le
            trousseau (cet appareil, jamais synchronisé), comparé à temps constant, renouvelable ;
            `initialize` sans jeton, `tools/list` sans jeton = liste vide, jeton faux refusé ;
            en-tête `Origin` refusé (403). Suit le réglage et l'achat de l'option (`brancher`).
      - [x] `OutilsMCPCoffre`, lot 1 en lecture seule : `mdviewer_vault_info`,
            `mdviewer_list_documents`, `mdviewer_search` (index de `RechercheCoffre`, attendu au
            premier appel), `mdviewer_get_outline`, `mdviewer_get_document` (section, notes,
            `max_chars`, `cursor`, images `data:` remplacées, bloc des annotations retiré),
            `mdviewer_list_entities`, `mdviewer_get_entity`. Annotations MCP `readOnlyHint`.
            Seuls les documents de la liste du coffre se lisent (`..`, `AGENTS.md`, `.mdviewer/`
            refusés).
      - [x] Réglages › Assistants (MCP), Mac et option : interrupteur, état, adresse, jeton
            (masqué, copiable, renouvelable), commandes pour Claude Code, Codex
            (`--bearer-token-env-var`, vérifié dans son aide) et JSON pour Claude Desktop et
            VS Code ; journal « Ce que les assistants ont lu » (outil et document, jamais la
            recherche ; documents refusés exclus ; effacé à la fermeture).
      - [x] Essayé au simulateur (même boucle locale que le Mac ; harnais `OKIA_MCP`,
            `OKIA_MCP_JETON`) avec curl et le **client MCP officiel** (SDK Python) : initialize,
            7 outils en lecture seule, recherche, fiche d'entité, refus hors du coffre.
      - [x] Essayé dans l'app Mac (TestFlight, builds 219 à 223) par un assistant, trois passes
            de recette. Pas encore dans Claude Code (session du terminal expirée, et
            le serveur de projet demande une approbation) ni dans Codex.
      - [x] `mdviewer_list_annotations` (29/11/2026) : filtres `path`, `folder`, `kind`, `color`,
            `query`, `since`, pagination ; titre de chaque document ; chemin hors du coffre refusé.
            Essayé au simulateur par curl (OKIA_MCP).
      - [x] Les quatre derniers outils du lot 1 (29/11/2026), essayés au simulateur par curl :
            - `mdviewer_get_slides` : le découpage même de `presentation.js`
              (`OKIA_PRESENT.decoupage`, chargé dans JavaScriptCore par `DecoupageDiaporama`, sans
              page) ; titre, texte, notes, masquée, durée estimée de chaque diapositive, durée
              totale sans les masquées ; `include_text`, pagination ;
            - `mdviewer_list_places` : les lieux situés de l'analyse (ceux de la carte du coffre,
              coordonnées des fiches Wikidata déjà gardées : aucune requête), avec leurs documents
              et leurs dates dans ce coffre seulement ;
            - `mdviewer_week_review` : 7d, 30d ou since_last_visit (sans changer la dernière
              visite) ; documents arrivés d'après le coffre, noms nouveaux et en hausse d'après
              l'analyse ; aucune IA ;
            - `mdviewer_vault_stats` : documents par mois, dossier et extension, entités les plus
              citées et par genre, documents annotés.
            Et `mdviewer_get_document` remplace aussi les images citées par référence
            (`![texte][img3]` + `[img3]: data:…`, celles d'un PowerPoint importé).
      - [x] Ressources et invites (29/11, `RessourcesMCPCoffre`, `InvitesMCPCoffre`) :
            - `resources/list` : les documents téléchargés, du plus récent au plus ancien, par
              pages de cent ; `resources/templates/list` : `mdviewer://coffre/{+path}` et
              `mdviewer://entite/{name}` (qid ou nom) ; `resources/read` : le document nettoyé
              comme `mdviewer_get_document` (en-tête YAML gardé, coupé à 400 000 caractères), ou
              la fiche de l'entité en JSON. Chaque lecture de document entre au journal
              (`read_resource`). Chaque segment de chemin est encodé ; un nom accentué décomposé
              (NFD) se retrouve.
            - Les réponses des outils portent un `uri` (documents, résultats, fiches d'entité).
            - Quatre invites : `topic_brief(topic)`, `who_is(name)`, `whats_new(period?)`,
              `slide_outline(topic, slides?)` — noms anglais courts, sans `mdviewer_` (le client
              les range déjà sous le serveur). Titre et message en français si l'app est en
              français, sinon en anglais avec « Write the answer in <langue> » : pas quinze
              traductions de consignes. `slide_outline` rend du Markdown que le diaporama lit
              tel quel (`---`, `##`, notes en `<!-- … -->`) ; l'écrire dans le coffre attend le
              lot 2.
            - Sans jeton, les trois listes sont vides ; un jeton faux est refusé.
            - Pas encore : ouvrir `mdviewer://coffre/…` depuis un lien dans l'app (TACHES-1.7.md,
              point 5).
      - [x] Lot 1, reste : la portée Tailscale (2/12/2026, Patrick : « Fais la portée Tailscale du
            serveur MCP ») — Réglages › Assistants (MCP) › « Aussi par Tailscale », coupé par
            défaut : les écoutes Tailscale des appareils reliés servent aussi les assistants, avec
            le même jeton ; l'adresse Tailscale à copier, et les lignes de Claude Code, Codex,
            Claude Desktop (`--allow-http` pour mcp-remote) et VS Code pour « Autre machine ».
            Vu au simulateur : réglage coupé, jeton d'assistant refusé par Tailscale ; ouvert, lu ;
            mauvais jeton, refusé. Le mode dans la barre des menus : fait (mode serveur).

      **B bis. Les outils MCP du coffre** (proposition du 13/11/2026 ; Patrick : « tu peux déjà
      réfléchir à la liste des commandes disponibles par MCP »).

      **Les conventions sont celles de fornews Agence** (`MCP.Outil`, `ExecutionOutilsMCP.swift`) :
      - les noms en anglais, préfixés `mdviewer_`, jamais un nom qu'un autre serveur pourrait
        porter. Un assistant branché sur fornews et md Viewer à la fois les distingue ;
      - les descriptions en français ; les paramètres en anglais (`query`, `path`, `since`,
        `limit`, `cursor`) ;
      - chaque outil porte les annotations MCP : `readOnlyHint: true` pour la lecture,
        `destructiveHint: false` partout. Aucun outil n'efface, ne déplace ni ne renomme.

      **Chaque réponse cite** le `path` (chemin dans le coffre), le `title` et le `link`
      (`mdviewer://coffre/…?id=…`) de chaque document,
      pour qu'un assistant puisse citer ses sources et les rouvrir. Les entités portent leur
      identifiant Wikidata (`qid`) quand il est connu : celui que rend `agence_get_entity` de
      fornews. Un assistant peut ainsi croiser la presse (fornews) et les documents (md Viewer).

      **Les longues réponses sont paginées** (`cursor`). Les documents se lisent par section, avec
      `max_chars` (8 000 par défaut) ; les images `data:` sont remplacées par `[image : texte de
      remplacement]` ; le bloc `md-viewer-annotations` n'est jamais rendu brut.

      *Lot 1 — lecture (1.6), option Analytic :*

      | Outil | Ce qu'il fait | Paramètres | Brique existante |
      |---|---|---|---|
      | `mdviewer_vault_info` | Le coffre : nom, emplacement (iCloud, dossier, partage), nombre de documents, dernière relecture, motif, ce que le serveur permet | — | `VaultStore` |
      | `mdviewer_list_documents` | Les documents, du plus récent au plus ancien | `folder`, `since`, `until`, `origin` (web, pdf, word, powerpoint, excel, pages, analyse, fornews), `annotated`, `limit`, `cursor` | `VaultStore.reports`, `ApercusDocuments` (titre, origine) |
      | `mdviewer_search` | Recherche plein texte : plusieurs mots, ou une expression entre guillemets, sans casse ni accents ; rend des passages | `query`*, `folder`, `since`, `limit` | `RechercheCoffre` |
      | `mdviewer_get_outline` | Le plan d'un document : titres, niveaux, taille de chaque section | `path`* | `render.js` (sommaire) ou un découpage Swift des titres |
      | `mdviewer_get_document` | Le document en Markdown, en-tête YAML à part ; entier ou une section | `path`*, `section`, `include_notes` (oui), `include_annotations` (non), `max_chars`, `cursor` | `MarkdownLoader`, `AnnotationsIntegrees` (retrait du bloc) |
      | `mdviewer_get_slides` | Un diaporama diapositive par diapositive : titre, texte, notes de l'orateur, masquée ou non | `path`* | le découpage de `presentation.js` (`splitSlides`), lu par JavaScriptCore : jamais un second découpage |
      | `mdviewer_list_entities` | Les entités du coffre, les plus présentes d'abord | `kind` (person, organization, place, product, event), `query`, `since`, `min_documents`, `limit`, `cursor` | `AnalyseCoffre` |
      | `mdviewer_get_entity` | La fiche d'une entité : genre, description, `qid`, première et dernière apparition, ses documents avec la phrase où elle paraît, ses voisins les plus fréquents | `name` ou `qid`* | `AnalyseCoffre`, `FicheEntite`, corrections de l'utilisateur appliquées |
      | `mdviewer_list_places` | Les lieux du coffre, avec coordonnées et documents | `since`, `limit` | la carte du coffre |
      | `mdviewer_list_annotations` | Surlignages, soulignements et notes : texte cité, couleur, document, date ; une note manuscrite par son texte reconnu, sinon « note manuscrite » | `path`, `kind`, `query`, `since`, `limit` | `ListeAnnotationsView`, `AnnotationsStore` |
      | `mdviewer_week_review` | Le point de la semaine : documents arrivés, noms nouveaux, noms en hausse, résumé | `period` (since_last_visit, 7d, 30d) | `PointSemaine` |
      | `mdviewer_vault_stats` | Documents par mois et par origine, entités les plus citées, documents annotés | `since` | `AnalyseCoffre` |

      `*` : obligatoire.

      **Ressources** : `mdviewer://coffre/{path}` (text/markdown, le même contenu que
      `mdviewer_get_document`), `mdviewer://entite/{qid ou nom}` — les mêmes adresses que les liens
      entre documents (TACHES-1.7.md, point 5) ; un modèle de ressource pour que
      l'assistant parcoure le coffre comme des fichiers.

      **Invites (prompts)**, prêtes à choisir dans Claude Desktop :
      - `synthese_sujet(sujet)` : une note de synthèse qui cite ses documents ;
      - `qui_est(nom)` : la personne ou l'organisation, d'après le coffre seul ;
      - `quoi_de_neuf(periode)` : le point de la semaine, commenté ;
      - `preparer_diaporama(sujet)` : un plan de diapositives tiré du coffre (avec le lot 2 : écrit
        dans le coffre).

      *Lot 2 — écrire (1.6 ou 1.7), réglage à part « Permettre aux assistants d'écrire », coupé par
      défaut :*

      | Outil | Ce qu'il fait | Garde-fous |
      |---|---|---|
      | `mdviewer_create_document` | Crée un document Markdown | rangé dans `AAAA/MM` sauf `folder` donné ; en-tête `created_by: assistant`, date, titre ; refuse d'écraser un fichier existant |
      | `mdviewer_append_to_document` | Ajoute une section à la fin d'un document | avant le bloc des annotations ; écriture coordonnée ; seulement si le fichier n'a pas changé depuis la lecture (`etag` rendu par `get_document`) ; refuse les documents non Markdown |
      | `mdviewer_add_tags` | Ajoute des étiquettes à l'en-tête YAML (prépare la 1.8) | ajoute seulement, ne retire jamais |
      | `mdviewer_set_speaker_notes` | Écrit la note de l'orateur d'une diapositive | le chemin de `NotesOrateur.enregistrer` et le découpage de `presentation.js` |

      Chaque écriture est inscrite au journal « Ce que les assistants ont lu et écrit », avec
      l'outil, le document et l'heure, et se défait depuis l'app (version précédente gardée avec
      `NSFileVersion`).

      *Lot 4 — piloter l'éditeur (1.7)* : les commandes qui agissent sur le document ouvert, pour
      Claude ou Codex à la voix ; voir TACHES-1.7.md, point 1 sexies.

      *Lot 3 — avec la 1.8 (le coffre qui veille) :*
      - `mdviewer_get_links` : les liens sortants et les rétroliens d'un document ;
      - `mdviewer_related_entities` : le réseau d'une entité, avec ses voisins et les documents
        partagés ;
      - `mdviewer_timeline` : la frise, pour tout le coffre ou une entité ;
      - `mdviewer_list_watches`, `mdviewer_add_watch` : les noms surveillés ;
      - `mdviewer_list_tags`, `mdviewer_list_collections`.

      **Jamais** :
      - effacer, déplacer ou renommer ;
      - écrire hors du coffre ;
      - faire une requête réseau sortante (pas de fiche de page web lancée par un assistant, pas de
        Wikidata) ;
      - lancer un calcul d'Apple Intelligence pour le compte d'un assistant : il a déjà son modèle ;
      - rendre des données d'achat, des réglages ou des chemins hors du coffre.

      **Les essais** :
      - Claude Desktop, Claude Code, Codex CLI et VS Code (Copilot) branchés sur le même coffre de
        test : « Qui est Jensen Huang dans mes documents ? » doit citer les bons fichiers ;
      - « Fais une synthèse de ce que j'ai sur Tailscale » ;
      - un document de 300 pages, lu par sections sans dépasser `max_chars` ;
      - un coffre de 3 000 documents, `mdviewer_search` en moins d'une seconde ;
      - le jeton faux ou absent est refusé ;
      - la portée « ce Mac » refuse une autre machine du réseau.

      **C. « Envoyer à un assistant » (tous les appareils, pour tous).**
      - Des documents choisis, un résultat de recherche, une collection ou une entité deviennent un
        seul dossier Markdown : les sources, leurs dates et leurs chemins, sans les images `data:`,
        avec la taille estimée en mots.
      - Il part par la feuille de partage (ChatGPT, Claude, Copilot…) ou se copie. C'est un geste de
        l'utilisateur, jamais un envoi de md Viewer.
      - [x] Fait le 29/11 (`DossierAssistant`, `DossierAssistantTextes`, `EnvoyerAssistantView`) :
        - trois entrées : le menu Partager du lecteur (le document ouvert, pour tous), la barre de
          la recherche du coffre (les documents trouvés, cinquante au plus, les vingt premiers
          cochés) et la fiche d'une entité (« Envoyer ces documents à un assistant », le plus
          cité d'abord) — ces deux-là avec l'option Analytic, comme la recherche et la fiche ;
        - une feuille : les documents à cocher, « Ajouter une consigne pour l’assistant »
          (« réponds à partir de ce dossier seulement… », oui par défaut), la taille en mots
          (« Long » au-delà de 100 000), Copier et Partager (un fichier `.md`) ;
        - le dossier : en-tête YAML (title, created, generator, documents, words), une phrase
          d'introduction, la consigne, le sommaire (titre, chemin, date), puis chaque document
          sous `## n. Titre` avec sa source et ses mots ; ses titres descendus de deux niveaux,
          son premier titre retiré s'il répète celui de la section. Un document seul reste tel
          quel, sous sa ligne de source. Sans bloc d'annotations, images `data:` remplacées,
          notes de l'orateur gardées, marques internes (`okia:`, `fornews:`, `consigne:`)
          retirées ;
        - textes du dossier en 15 langues, chaînes de la feuille en 15 langues.
        - Le choix dans le coffre (29/11, pour tous) : un bouton ✈︎ dans l'en-tête du coffre de
          l'accueil ouvre la feuille avec tout le coffre téléchargé à cocher, filtrable par nom
          ou dossier (« Tout choisir » vaut pour la liste filtrée) ; « Envoyer à un assistant »
          dans le menu d'une carte ou d'une ligne du coffre l'ouvre avec ce document coché. La
          feuille vit à la racine de l'accueil : posée sur la section du coffre, dans la pile
          paresseuse, elle se fermait d'elle-même. Le titre d'une section du dossier est celui de
          l'en-tête, sinon le premier titre `#` du document, sinon le nom du fichier ; un dossier
          d'un seul document porte son titre.
        - Pas encore : une collection (1.7) ; le filtre n'a pas été essayé au simulateur (la
          saisie y est refusée).

      **D. Interroger sur l'appareil**, l'idée d'origine : la discussion d'un document étendue à
      tout le coffre, répondue par le modèle de l'appareil, qui cite ses documents, jamais un
      chiffre absent des sources. Gardée pour qui ne veut aucune IA extérieure, après A, B et C.

      - [x] Premier jet le 29/11 (`InterrogerCoffre`, `InterrogerCoffreView`) : l'étoile de la barre
        de la recherche du coffre (visible quand Apple Intelligence l'est) ouvre « Interroger le
        coffre », la recherche posée en question. md Viewer cherche les mots qui portent le sens
        (NLTagger : noms propres, noms communs, nombres ; expressions entre guillemets ; ni les
        mots interrogatifs ni « document »), classe les documents par la rareté des mots trouvés,
        garde au plus six documents et, dans chacun, les quatre lignes qui en portent le plus
        (5 000 caractères en tout). Le modèle répond à partir de ces extraits numérotés, en citant
        [n] ; trop long pour sa fenêtre, il réessaie avec moins d'extraits. Les sources restent à
        l'écran, chacune s'ouvre sur son mot. Consignes en français pour une app en français,
        sinon en anglais en nommant la langue. Textes en 15 langues.
        Entrées (29/11) : l'étoile de la barre de l'accueil et Fichier ▸ Interroger le coffre… (⇧⌘J)
        sur Mac, en plus de la recherche du coffre.
        Pas encore : essayé avec le vrai modèle (build 196) ; une suite de questions (chaque
        question repart de zéro).
      - [x] Recherche (29/11) : un lien interne sans libellé en forme de nom de fichier
        (`[[hebdo-en-correze-…]]`) ne passe plus dans la prose indexée ni dans ce que lit la
        détection des noms ; `[[Angela Merkel]]` reste. Cause probable des noms de fichiers dans
        les extraits de la recette, à confirmer sur le coffre de Patrick.

      **La promesse publique** « pas d'IA distante » reste vraie pour md Viewer lui-même. La page
      doit dire que l'ouverture à un assistant est un choix de l'utilisateur, coupé par défaut, et
      que c'est l'assistant qui lit.

## Livré avec la 1.5 et la 1.5.1

L'ancienne « 1.6 — Présenter » (option Analytic), retenue le 6 novembre 2026 :

- [x] **Répéter son diaporama** (fait le 12/11/2026, `RepetitionDiaporama`, `OutilsDiaporama.swift`) :
      menu du diaporama › Présenter › « Répéter… » ; une durée visée (retenue) ; un bandeau en bas
      compte le temps total et celui de la diapositive, en rouge au-delà de la part de chacune ;
      « Terminer » ouvre le bilan : le temps de chaque diapositive, les dépassements, celles non
      vues (« Arrêtée avant la fin »). Vu au simulateur iPad.
- [x] **L'iPhone pour télécommande** (fait le 12/11/2026, `Telecommande.swift`,
      `TelecommandeView`) : MultipeerConnectivity, chiffré, sans serveur ; le diaporama s'annonce
      (`_okia-telecom._tcp`), l'iPhone le trouve (menu du dossier › « Télécommande d'un
      diaporama… »), le présentateur autorise chaque appareil. L'iPhone reçoit l'image de la
      diapositive, son rang et ses notes ; il envoie suivante/précédente, **crayon, cercle,
      surligneur et pointeur** (Patrick : « faire des cercles, des traits, etc. montrer un
      pointeur »), affichés sur le diaporama et sur l'écran du public ; l'iPhone voit ce qu'il
      dessine. Mac : droit `network.server` ajouté au bac à sable.
      **Essayée par Patrick sur ses appareils le 13/11/2026 (builds 170 à 174)** ; ses retours :
      bouton Télécommande en vue sur l'accueil de l'iPhone (170) ; la diapositive bord à bord, en
      largeur plein écran avec fermer, chronomètre, outils, notes et flèches en verre par-dessus
      (172–173, harnais `OKIA_TELECOMMANDE=pilote`) ; la photo rognée à la diapositive, sans les
      boutons du diaporama, dessins recalés sur ce cadre (173) ; zone sûre, même marge des deux
      côtés (174) ; **annotations gardées par diapositive tout le diaporama** (174, « Les
      annotations restent bien, merci c'est parfait »).
- [x] **Polycopié PDF** (fait le 12/11/2026, `Polycopie`) : menu › « Polycopié PDF… » ; une, deux
      ou trois diapositives par page, avec ou sans les notes (trois par page : les notes, ou des
      lignes pour en prendre, à côté) ; A4, titre et numéro de page ; les diapositives toujours en
      16:9, même sur un iPad tenu droit. Vu au simulateur (PDF à 2 et 3 par page).
- [x] **Thèmes à vos couleurs** (fait le 12/11/2026, `ThemeMarque`, `MarqueView`) : menu ›
      « Thème à vos couleurs… » ; un logo (Photos ou fichier), fond, accent, police ; « Pour tous
      les diaporamas », sinon le thème « Ma marque » dans le menu des thèmes ; l'export PowerPoint
      reprend fond, couleurs, police et logo (masque, thème, et couleur et police sur chaque passage
      de texte : sans elles, Aperçu et Keynote écrivaient les zones de texte en noir) ; l'en-tête
      et les filets des tableaux prennent des nuances du fond. Vu au simulateur et dans Aperçu ;
      **pas encore ouvert dans PowerPoint ni Keynote**.


Pris de l'ancienne « 1.7 — Le coffre » le 12 novembre 2026 :

- [x] **Le point de la semaine** (fait le 12/11/2026, `PointSemaine`, `PointSemaineView`) : un
      quatrième segment « Semaine » dans l'analyse du coffre, ouvert d'office quand il y a du
      nouveau. Depuis la dernière visite (retenue à la fermeture, si le point a été regardé), ou
      les 7 ou 30 derniers jours : les documents arrivés (date de modification), les noms nouveaux,
      ceux qui reviennent plus souvent que sur la période précédente de même durée. Résumé par le
      modèle de l'appareil (`MoteurRedaction`, titres et noms seulement, contrôle des inventions),
      une phrase composée ici sans Apple Intelligence. Vu au simulateur iPad.
- [x] **Importer Pages, Keynote, Numbers, Excel et CSV** (fait le 12/11/2026, option Analytic,
      mêmes entrées et même contrôle d'achat que Word, PDF et PowerPoint) :
      - Excel (`.xlsx`) et CSV/TSV deviennent des tableaux Markdown, une section par feuille
        (`ImportTableur`) : textes partagés, dates en AAAA-MM-JJ, formules par leur résultat,
        séparateur du CSV deviné (`;` `,` tabulation), 2 000 lignes par feuille au plus ;
      - **vérifié** : les documents d'iWork récents ne portent PAS d'aperçu PDF, seulement
        `preview.jpg` (la première page) ; seuls ceux d'iWork '09 ont `QuickLook/Preview.pdf`
        (l'import PDF les prend) ; WebKit ne les affiche pas sur iPhone et iPad ;
      - Pages : le texte du document, lu dans ses `.iwa` (Snappy + protobuf, `LecteurIWA`,
        `TSWP.StorageArchive`), paragraphes compris, puis l'image de la première page ;
      - Keynote et Numbers : l'image de la première diapositive ou feuille, avec une note qui
        conseille l'export PDF (l'ordre des diapositives et les cellules de Numbers ne se lisent
        pas sans le format complet) ;
      - vu au simulateur iPad avec de vrais documents créés par Pages, Keynote et Numbers.

## Pour tous, sans l'option, au fil des versions

- [x] **Un tableau devient un graphique** — fait le 2/12/2026, et réservé à l'**option Analytic**
      (Patrick : « avec des options... cela doit être spectaculaire », puis « cette fonction est
      bien entendu dans la version analytique »). `Web/graphiques.js`, à part de render.js :
      - une seconde pastille à côté de ⤢ sur tout tableau qui porte des nombres ; sept formes
        (barres, barres couchées, empilées, courbes, aires, anneau, radar), la forme qui sied
        choisie d'abord (trimestres → courbes, parts à 100 % → anneau, noms longs → couchées) ;
      - options : séries à montrer (puces), valeurs écrites, tri, lisser, 100 %, inverser lignes
        et colonnes ; la ligne « Total » écartée et dite ; un rang ou une autre unité masqués
        d'abord ;
      - entrée en mouvement quand le graphique arrive dans l'écran ; bulle des valeurs au
        toucher ; ⤢ ouvre le graphique en plein écran ; couleurs du thème, clair et sombre ;
      - choix gardé par tableau sur l'appareil (localStorage, empreinte du contenu) ; le tableau
        reste caché dans la page (traduction, recherche, annotations, écoute) ;
      - Word, PowerPoint, EPUB : l'image du graphique sur fond clair, avec sa légende ;
      - vu au simulateur iPad (courbes, anneau, bulle, export Word : 3 images) et au navigateur
        (iPhone : noms au-dessus des barres couchées). Pas vu : le diaporama, le Mac, le Duo.
- [x] **Lu, non lu** — fait le 4/12/2026 (Patrick : « peut-on gérer quand un document a été lu,
      affiché avec un signe s'il n'a pas été lu, pouvoir filtrer les non lus et afficher ces
      informations dans le panel du fichier »). `Models/LecturesCoffre.swift` :
      - un document du coffre (ou analysé) ouvert dans le lecteur est lu ; une marque par document,
        rangée sous l'**espace de son coffre** (Patrick : « Attention. Le coffre n'est pas forcément
        dans iCloud ») : `icloud:` + chemin dans iCloud Drive, `reseau:` + nom du partage,
        `appareil:` + cet appareil pour un dossier local, et sur un appareil relié l'espace que
        donne son Mac (`reading_spaces` de `mdviewer_app_changes`). Les marques passent par le
        stockage clé-valeur d'iCloud, mais chaque appareil ne lit que l'espace de son coffre :
        lu sur l'iPhone, lu sur le Mac seulement s'il s'agit du même coffre ;
      - un document jamais ouvert est non lu s'il est arrivé ou a changé depuis le début du suivi :
        le jour de la mise à jour, le coffre existant compte pour lu ;
      - pastille orange et titre en gras dans « Fichiers du coffre », pastille sur les cartes de
        l'accueil (coffre et coffre du Mac) ; filtre « Non lus seulement » (compteurs en orange),
        « Tout marquer comme lu », menu « Marquer comme lu / non lu » sur chaque ligne ;
      - l'aperçu du fichier dit « Non lu » ou « Lu le … », « Modifié depuis votre dernière
        lecture » s'il a changé depuis, et porte le bouton pour changer la marque ;
      - vu au simulateur iPad (pastilles, lecture qui l'efface, aperçu, filtre). Pas vu : l'iPhone,
        le Mac, le mode relié, le passage d'un appareil à l'autre (vu : un dossier local range ses
        marques sous `appareil:`). Un coffre Dropbox ou OneDrive n'a pas le même chemin sur le Mac
        et sur l'iPhone : ses marques restent par appareil.
- [x] **Les versions du Mac et de l'appareil relié** — fait le 4/12/2026 (Patrick : « Est-ce que
      depuis l'app en mode client on peut voir la version de l'app serveur ? », puis « Oui et
      afficher aussi la version du client ») :
      - à chaque synchronisation, l'appareil dit sa version (`app_version` dans
        `mdviewer_app_changes`) et le Mac rend la sienne, « 1.6 (238) » ;
      - l'appareil relié : « Version du Mac » et « Version de cet appareil » dans Réglages ▸ Base
        locale du coffre, et un avertissement orange si elles diffèrent (ou si le Mac, d'un build
        plus ancien, ne dit pas la sienne) ;
      - le Mac : la version de chaque appareil sous son nom dans « Appareils reliés », en orange si
        ce n'est pas la sienne ;
      - vu au simulateur : iPad fournisseur d'essai, iPhone relié (1.6 (237) des deux côtés), et une
        version 1.5.1 (193) annoncée en orange dans la liste de l'iPad.
      - les appareils **connectés** (Patrick : « Et dans le serveur voir les clients connectés avec
        les versions ») : point vert et « Connecté » pour un appareil venu dans la minute et demie
        (un appareil ouvert se synchronise toutes les vingt secondes), en tête de liste ;
        « Connectés : N » dans l'en-tête et sur la ligne « Appareils reliés » des réglages. En
        mémoire seulement (`AppareilsRelies.activite`). Vu au simulateur : connecté, puis « Venu il
        y a 2 minutes » une fois l'app du client fermée.
      - **selon le jeton** (Patrick : « Selon les tocken ») : sous chaque appareil, la fin de son
        jeton (« Jeton …f6e5 ») ; et une section « Jeton des assistants » (dans « Appareils
        reliés » et dans « Assistants (MCP) ») : chaque assistant branché par le jeton MCP, avec le
        nom et la version qu'il donne à l'`initialize` (`clientInfo`), connecté s'il a parlé dans
        les cinq minutes. En mémoire seulement (`ServeurMCPCoffre.clientsAssistants`, douze au
        plus), vidé quand le jeton est renouvelé. Vu au simulateur : Codex 0.62.0 et claude-code
        2.1.4 branchés par curl.
      - **validé par Patrick sur le Mac et l'iPhone au build 238** (4/12/2026 : « Ça marche sur le
        Mac et l'iPhone »).
- [x] **L'analyse du coffre se trouve** — fait le 4/12/2026 (Patrick : « Je ne trouve pas l'option
      analyse du coffre », puis « Ajoute un libellé visible au bouton d'analyse ») :
      - sur iPad et Mac, le bouton de la barre de l'accueil dit « Analyse du coffre » à côté de son
        icône (un `Label` n'y garde que l'icône : icône et texte côte à côte) ;
      - sur iPhone, « Analyse » : la télécommande quitte la barre pour lui faire place (Patrick :
        « Oui, retire-la »), elle reste dans le menu du bouton dossier — avec elle, « Analyse »
        poussait le dossier dans un menu « ••• » (vu sur l'iPhone 18 Pro Max) ;
      - la télécommande s'ouvre aussi du menu de la roue dentée, d'un simple appui (Patrick :
        « comment appeler la télécommande maintenant ») — l'appui long sur le dossier ne se devinait
        pas ; iPhone et iPad, pas sur Mac ;
      - **corrigé** : sur un appareil relié, la recherche, l'analyse et les annotations manquaient à
        la barre (la condition ne regardait que le coffre de l'appareil, vide en mode client) ;
      - vu au simulateur (iPad, iPhone relié). Pas vu : la barre du Mac.
- [x] **Les entités d'un document en diagramme** — fait le 6/12/2026 (Patrick : « présenter les
      entités sous la forme de diagramme plutôt que d'une liste », « une option à activer dans le
      document », « comme pour les graphiques… produits depuis les tableaux », « actif que avec
      l'option analytique », « utiliser le llm local ») :
      - une pastille à côté du titre « Entités » bascule la liste en diagramme et retour ; le choix
        est gardé par document (`localStorage`, empreinte des noms), comme les graphiques des
        tableaux ; sans l'option Analytic, ni pastille ni diagramme (la liste revient) ;
      - les liens : deux noms cités dans un même paragraphe, une même ligne de liste ou une même
        cellule ; la force = paragraphes communs rapportés à la fréquence de chacun (comme le
        graphe du coffre), trois liens au plus par nom ;
      - le modèle de l'appareil lit le texte (sans la section Entités, trois morceaux au plus) et
        nomme les relations dites par le document, une étiquette de un à trois mots (« a jugé »,
        « diffuse images ») ; une relation nommée renforce le lien et reste toujours ; le résultat
        est gardé par document (`Caches/RelationsEntites`) ; sans modèle, les liens des paragraphes
        seuls ;
      - placement grappe par grappe, noms jamais couverts, bien écartés (Patrick : « il faut
        suffisamment écarter les entités pour donner une excellente visibilité ») ; une grappe trop
        large pour l'iPhone se resserre en largeur et s'allonge, les noms gardent leur taille ;
        les mots de relation se posent là où ils ne couvrent rien, sinon au toucher ;
      - toucher un nom montre ses liens et leurs relations, le toucher encore ouvre sa fiche ;
      - `Web/entites-graphe.js`, `Models/Analytic/RelationsEntites.swift` ; l'export Word garde la
        liste ;
      - vu au simulateur (iPhone 18 Pro Max, le modèle y a répondu) ; Mac compilé, pas regardé.
- [x] **Les ponts entre les constellations du diagramme** — fait le 6/12/2026 (Patrick : « pourquoi
      est-ce qu'il n'y a pas de lien entre les "constellations", je pense qu'on peut les
      rechercher », « Oui, les deux », puis « cette fonction met en évidence l'importance du
      coffre ») :
      - **Wikidata** : la description d'une fiche qui cite un autre nom du diagramme, en mot entier
        (« ville de Suisse » relie Genève à la Suisse) ; l'étiquette est la description ;
      - **le coffre** : deux noms cités ensemble dans d'autres documents du coffre (« 2 documents
        en commun ») ; le document ouvert ne compte pas (celui dont les entités portent 80 % des
        noms) ; force = documents communs rapportés à la présence de chacun ;
      - seuls les ponts qui relient deux grappes encore séparées, les sûrs (Wikidata) d'abord, puis
        les plus forts — juste de quoi tout relier ; un nom « sans lien » qu'un pont rattache
        rejoint le diagramme ;
      - chaque constellation garde son placement ; celles qu'un pont relie se rangent côte à côte,
        et le pont prend, entre deux grappes, le plus court parmi ceux de force voisine ;
      - pointillés gris, le pied dit « ce que votre coffre relie au-delà de ce document » ;
      - rien ne part de l'appareil : l'index du coffre et les fiches déjà en cache
        (`PontsEntites.swift`) ;
      - vu au simulateur avec deux rapports d'essai (ponts du coffre) ; les ponts Wikidata ne s'y
        voient pas (le coffre d'essai n'a pas de fiches pour ces noms) : la recherche dans les
        descriptions est vérifiée à part (accents, apostrophes, mots entiers).
- [x] **Le diagramme selon l'orientation, et des entités vivantes** — fait le 6/12/2026 (Patrick :
      « si je choisis une orientation du device en paysage ou portrait on peut refaire une
      présentation adaptée », « vivre les entités en les faisant bouger légèrement », puis « il
      faut aussi laisser vivantes les entités de la partie analytique du coffre ») :
      - chaque grappe vise la forme de l'écran : le diagramme essaie trois proportions et garde
        celle qui va le mieux à la largeur et à la hauteur visibles ; en paysage les grappes se
        rangent côte à côte, en portrait l'une sous l'autre ; refait à chaque rotation ;
      - chaque nom flotte doucement (2 à 3 pt, une ellipse de 7 à 11 s, une phase propre à chaque
        nom), les traits et les mots de relation suivent ; arrêté si « Réduire les animations »,
        en mode livre, hors de l'écran ou application en arrière-plan ;
      - le graphe de l'analyse du coffre flotte de même (`TimelineView`, 30 i/s), sauf le nom
        qu'on tient du doigt ;
      - vu au simulateur (iPhone 18 Pro Max : paysage, retour en portrait, graphe du coffre qui
        bouge) ; Mac compilé, pas regardé.
- [x] **Le diagramme des entités dans les exports et le diaporama** — fait le 6/12/2026 (Patrick :
      « comment est prévu l'exportation du graphique », « dans un pdf, powerpoint, etc. », « dans
      une présentation générée », puis « le diagramme pourra rester vivant sur la présentation md
      viewer ») :
      - Word, ePub et PowerPoint : l'image du diagramme sur fond clair (SVG écrit avec ses couleurs,
        rastérisé ×2,5), sa légende dessous, à la place de la liste ; plus large sur une
        diapositive ; sans image, les noms en une ligne ; le PDF imprime le diagramme tel quel ;
      - le diaporama le montre vivant sur sa diapositive, plus grand, sans le mode d'emploi du
        toucher : le lecteur garde par document les noms et leurs liens, relations et ponts compris
        (`okia.entites.modele.<clé>`), qu'une diapositive seule ne saurait recalculer ;
      - la présentation générée ne confie plus la section Entités au modèle : elle lui donne sa
        diapositive, la liste telle quelle, après le contenu (les mêmes noms font la même clé : le
        diagramme y paraît s'il est choisi pour le document) ;
      - plusieurs diagrammes par page (diapositives, rendu hors écran de l'export), une seule
        boucle d'animation ;
      - les grappes se rangent depuis un bout de la chaîne des ponts : celle qui en relie deux se
        met entre elles, un pont ne traverse plus une constellation ;
      - vu au navigateur (modèle d'export Word : l'image et sa légende à la place de la liste ;
        diaporama : diagramme vivant, export PowerPoint en image) et au simulateur (lecteur) ;
        découpage Swift vérifié sur le rapport d'essai ; pas vu : un fichier Word ou PowerPoint
        ouvert, la conversion complète au simulateur ; Mac compilé.
      - le diagramme n'était pas écrit dans le fichier .md (question de Patrick) : fait, voir
        l'entrée suivante.
- [x] **Le diagramme des entités gardé dans le fichier .md** — fait le 6/12/2026 (Patrick : « est-ce
      que le diagramme "calculé" est mémorisé dans le fichier md avec des tags adaptés à md
      viewer ? », « Oui, dans le .md », puis « il ne faudra pas oublier de sauvegarder le document
      aussi depuis le client en mode client serveur ») :
      - une balise `<!-- okia:entites {json} -->` sous le titre de la section des entités
        (`BaliseEntites`, dans NotesOrateur.swift) : le choix (`vue` : diagramme ou liste), la clé
        des noms, les paragraphes où paraît chaque nom, les relations du modèle, les ponts. Pas le
        placement : il se refait à chaque écran (largeur, orientation) ;
      - commentaire HTML : invisible dans tout éditeur, hors de l'empreinte des annotations, de
        l'analyse du coffre, du MCP et des notes de l'orateur (`okia:`) ; le JSON sans `[[` (pas de
        lien wiki parasite), ses `--` écrits `--` ;
      - écrite par la page (`garder`, message `baliseEntites`) quand le diagramme a été montré, une
        fois les relations et les ponts reçus, et au retour à la liste ; l'app n'écrit que si la
        balise change (rouvrir ne réécrit pas le fichier, vérifié) ; une note de l'orateur écrite
        ensuite repart du texte avec la balise (`NotesOrateur.retenir`) ;
      - relue à l'ouverture (lecteur, diaporama, présentation générée, tout appareil) : le document
        s'ouvre sur son diagramme, relations et ponts repris sans redemander le modèle ; sur une
        diapositive, les paragraphes de la balise remplacent le modèle gardé en localStorage ;
      - la liste reste dans le fichier : elle est la source des noms, des liens du coffre et de ce
        que lisent les autres éditeurs ; à l'écran, le diagramme la remplace déjà ;
      - appareil relié au Mac : la copie d'ici prend la balise, et elle part au Mac
        (`ClientMac.envoyerBalise`, outil `mdviewer_app_set_entities_tag`), qui l'écrit dans son
        fichier ; Mac injoignable : elle attend la synchronisation suivante, comme les annotations ;
      - vu au navigateur (une seule balise écrite après les réponses ; relue : diagramme d'emblée,
        rien redemandé ; diaporama localStorage vidé : 16 noms, 27 liens) et au simulateur
        (écriture, réouverture sans réécriture, retour à la liste) ; insertion Swift essayée à
        part (même balise → rien, une seule balise, sans section → rien) ; Mac compilé.
        Pas vu : le chemin client → Mac de bout en bout (il faut un Mac fournisseur de ce build).
- [x] **Le diagramme des entités : photos, couleurs par type, plein écran, place mieux utilisée** —
      fait le 6/12/2026 (Patrick : « peut-on zoomer dans le diagramme. agrandir le cercle des
      entités et y mettre leur image ? », « utiliser des couleurs par type d'entités », puis, capture
      d'un iPad à l'appui, « il y a beaucoup de place perdue sur le diagramme », « essaie de bien
      utiliser l'espace d'affichage ») :
      - la couleur du TYPE que l'analyse connaît (personnes, organisations, entités géopolitiques,
        lieux…), celle du graphe du coffre et des fiches, avec sa légende sous le diagramme ; un nom
        inconnu de l'analyse prend le type des noms de son genre dans la liste, sinon la couleur de
        la liste. La capture de Patrick : tout en orange, la liste n'avait qu'un genre ;
      - la photo de la fiche dans un cercle agrandi (×1,45, 20 au moins), rognée sur son point fort
        (`Cadrage`), 160 px en JPEG, depuis le cache des photos (`FichesDiagramme`, message
        `fichesEntites`, au lecteur et au diaporama) ; les types d'abord, les photos ensuite, posées
        à leur place sans redessiner ; aussi dans l'image des exports et le plein écran ;
      - ⤢ dans le coin de la carte : le diagramme en plein écran, où il se pince et s'agrandit
        (la vue des diagrammes Mermaid) ; caché sur les diapositives ;
      - la place : chaque grappe est TOURNÉE dans le sens de l'écran (axe long couché en paysage,
        debout en portrait) au lieu d'être étirée — une chaîne de noms s'allongeait sur toute la
        hauteur ; puis les grappes se rangent comme des pièces, chacune au plus haut qu'elle peut,
        contre le bord ou contre une autre, au lieu de lignes qui prenaient la hauteur de leur plus
        grande grappe ; deux ordres essayés, le plus court gardé. Au banc, sur le cas de la capture
        (chaîne de cinq noms, noms seuls reliés par des ponts) : 745 → 507 points de haut ;
      - vu au navigateur (couleurs, six photos, légende, ⤢, rangement) et au simulateur (couleurs,
        légende, plein écran avec pincement et +/−) ; Mac compilé ;
      - les photos manquaient dans le build 242 (Patrick : « Je ne vous pas les images des
        entités ») : la réponse de l'app ne disait pas qu'un nom AVAIT une photo (`Fiche.photo`),
        donc la page ne lui réservait ni grand cercle ni image — le banc, lui, le disait. Corrigé :
        `photo` envoyé d'emblée, puis, une fois les photos chargées, retiré aux noms dont la photo
        n'a pas pu venir (un cercle ordinaire plutôt qu'un grand rond vide). Vu au simulateur : dix
        photos sur le document Climat du 6/12 ; Mac compilé.
      - les photos tout de suite (Patrick : « Dès que les photos sont traitées on doit pouvoir
        visualiser les albums à jour immédiatement ») : un document tout neuf n'avait ses photos
        qu'après l'analyse du coffre et sa recherche des fiches, puis en le rouvrant. Désormais la page
        envoie aussi le genre de chaque nom (le titre de sa liste) et son texte ; les noms que personne
        ne connaît se cherchent aussitôt dans Wikidata (si accepté ; trois à la fois, trente au plus,
        dans la langue du document, le texte départageant les homonymes), et la page reste abonnée :
        elle se redessine au fil des réponses et chaque fois que l'analyse du coffre change ses
        entités. Ce qui est appris profite aussi à la galerie. Vu au simulateur : un document anglais
        jamais vu, huit photos en une quinzaine de secondes, sans le rouvrir ; Mac compilé.
      - moins de liens qui se croisent (Patrick, sur le diagramme chargé de « Dix minutes de vol,
        quarante satellites perdus » : « Met en place un système de auto arrange pour éviter trop de
        croisement de lien ») : chaque grappe est d'abord dessinée plusieurs fois (jusqu'à seize
        départs pour les petites, dont certains en anneau), la moins emmêlée est gardée, puis chaque
        nom essaie d'autres places (au milieu de ses voisins, autour, au centre de la grappe) tant
        que cela défait des croisements, sans poser un lien sur un nom ni serrer deux liens l'un
        contre l'autre. Une grappe plus large que la page est réduite des deux côtés au lieu d'être
        écrasée en largeur (d'où les fuseaux), puis démêlée une dernière fois. Le résultat est gardé
        en mémoire : les trois essais de forme et les redessins ne recalculent rien. Au banc (54
        noms, 103 liens) : 19 croisements au lieu de 28, 1 381 px de haut au lieu de 1 799, ~0,24 s
        au premier dessin au lieu de 0,03 s. Vu au simulateur sur le document Climat du 6/12 ; Mac
        compilé. Reste : une petite grappe peut garder un croisement qu'un seul déplacement ne défait
        pas.
- [x] **Lecture à voix haute** par les voix de l'appareil (`AVSpeechSynthesizer`), dans les quinze
      langues, le passage lu surligné. Fait (`LecteurVocal`) ; Patrick, le 6/12/2026 : « lecture à
      voix haute et widget fonctionnent ».
- [x] **Widgets et contrôles** : le dernier rapport fornews et les documents récents sur l'écran
      d'accueil ; la recherche dans le coffre dans le Centre de contrôle. Livré sous la forme du
      widget « Point de la semaine » (`Widget/PointSemaineWidget.swift`, point 10), validé par
      Patrick le 6/12/2026. Pas fait : un widget du dernier rapport fornews ou des documents récents,
      et la commande du Centre de contrôle — à reprendre dans une version suivante si on les veut.
