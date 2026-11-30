# md Viewer : un Mac qui fournit, des appareils clients

Le 30/11/2026, Patrick : « Est-ce qu'on peut imaginer un choix d'architecture : standalone, data
provider, client ? Un Mac serait data provider et les autres appareils client seulement :
communication par MCP ? Le mode standalone comme actuellement. » Puis : « Je pense à un réseau
Tailscale. Actuellement mon iPhone lit le disque externe de l'iMac », et « Je pense à MCP pour ne
pas ouvrir un autre port sur le Mac ». Enfin : « dans le mode client / serveur : le client dispose
aussi de sa base de données mais n'accède jamais directement à une lecture de disque. Il passe par
le serveur MCP. »

**Version : la 1.6** (Patrick, 30/11/2026 : « Dans la 1.6 »). Ce plan s'appuie sur la
base locale du coffre (`BaseCoffre`, TACHES-1.6.md, « La base locale du coffre »), qui en est la
fondation : le client remplit la même base, depuis le Mac au lieu des fichiers.

## Pourquoi

- **Le calcul lourd une seule fois.** L'analyse des entités prend 5 à 11 s par document au
  simulateur ; sur iPhone, elle coûte en batterie. Un Mac branché la fait pour tous les appareils.
- **Un grand coffre loin du Mac.** Aujourd'hui l'iPhone de Patrick ouvre le disque externe de
  l'iMac par Tailscale et lit chaque fichier à travers le réseau (textes, images, analyse) : lent en
  4G. En client, il reçoit le travail fait : fiches, vignettes, entités, réponses de recherche.
- **Le modèle du Mac.** « Interroger le coffre » peut répondre depuis l'iPhone avec le modèle
  d'Apple Intelligence du Mac, sur tout le coffre.

## Les trois modes (Réglages ▸ « Base locale du coffre »)

| Mode | Où | Ce qu'il fait |
|---|---|---|
| **Autonome** | tous, par défaut | comme aujourd'hui : l'appareil lit les fichiers et calcule tout lui-même |
| **Fournisseur** | Mac seulement | l'autonome, plus : il répond aux appareils reliés, par son serveur MCP |
| **Client** | iPhone, iPad (et un autre Mac) | il a sa propre base locale, remplie par le Mac relié ; il ne lit **jamais** un fichier du disque lui-même — liste, textes, vignettes, analyse et documents à ouvrir viennent tous du serveur MCP du Mac ; il ne lance pas l'analyse des entités |

Un client sans réponse du Mac (éteint, endormi, hors réseau) ne s'arrête pas : il montre ce que sa
base a reçu (accueil, recherche, entités, carte, frise) et les documents déjà ouverts, gardés en
cache, avec un bandeau « Mac injoignable depuis 10:42 ». Un document jamais reçu attend le Mac. Il
ne redevient pas autonome tout seul : il ne lit pas le disque et l'analyse ne se lance pas dans son
dos. Repasser en autonome est un choix, dans les réglages.

## Le transport : le serveur MCP du Mac, un seul port

Le serveur MCP du coffre existe (1.6, `ServeurMCPCoffre`) : port 5287, jeton obligatoire, lecture
seule, coupé par défaut, lié à `127.0.0.1`. Le mode fournisseur l'ouvre aussi aux appareils reliés,
**sur le même port** — aucun autre port à ouvrir sur le Mac (demande de Patrick).

- **Les adresses admises** : la boucle locale (les assistants, comme aujourd'hui) et les adresses
  Tailscale seulement (`100.64.0.0/10`, `fd7a:115c:a1e0::/48`). Toute autre adresse est refusée
  à la connexion, avant toute lecture. Une option « réseau local aussi » pourra venir plus tard.
- **Le chiffrement** : celui de Tailscale (WireGuard) ; HTTP à l'intérieur, comme en local.
- **Un jeton par appareil**, distinct de celui des assistants, nommé (« iPhone de Patrick »),
  révocable un à un, gardé dans le trousseau des deux côtés. Comparé à temps constant, comme
  aujourd'hui.
- **L'appairage** : sur le Mac, « Relier un appareil » montre un code QR (adresse Tailscale du Mac
  et jeton) ; l'iPhone le lit avec l'appareil photo, ou on tape l'adresse et le code. Le jeton
  n'est jamais affiché en clair hors de cet écran.
- **Le nom à donner** : « Se relier à un Mac », pas « Tailscale ». Toute adresse joignable
  convient ; Tailscale est la façon simple de joindre le Mac de partout, sans rien ouvrir sur
  internet.
- **Le pare-feu de macOS** peut demander une fois d'accepter les connexions entrantes : le dire
  dans l'écran du fournisseur.

### Les outils du client

Les outils actuels servent tels quels (chercher, lister, frise, entités, lieux, point de la
semaine…). S'ajoutent des outils réservés aux jetons d'appareil — un assistant ne les voit pas dans
`tools/list` et un jeton d'assistant est refusé :

| Outil | Rôle |
|---|---|
| `mdviewer_app_info` | version du protocole, de l'analyseur, nom du Mac, taille du coffre |
| `mdviewer_app_changes` | ce qui a changé depuis un curseur : documents ajoutés, modifiés, retirés (fiches) |
| `mdviewer_app_previews` | les aperçus de l'accueil de ces documents (titre, extrait, origine, cadrage) et leurs vignettes, en contenu `image` de MCP (HEIC, celles de la base, déjà légères) |
| `mdviewer_app_analysis` | l'analyse de ces documents (`DocumentIndexe`, la ligne de la table `analyse`) |
| `mdviewer_app_texts` | leurs textes prêts à chercher, si le client garde de quoi chercher hors connexion |
| `mdviewer_app_file` | le fichier Markdown d'un document et ses images (les images à côté du fichier, ou embarquées), pour l'ouvrir : le client n'a pas d'autre accès au coffre |
| `mdviewer_app_ask` | « Interroger le coffre » sur le Mac : la réponse de son modèle et ses sources |
| `mdviewer_app_set_annotations` | écrire les annotations faites sur le client dans le fichier du Mac (le seul outil qui écrit ; jamais pour un assistant) |

Pas de notification poussée : le client demande `mdviewer_app_changes` à l'ouverture, au retour au
premier plan, puis toutes les trente secondes tant qu'il est à l'écran. Les réponses sont paginées
(curseur), pour qu'un premier remplissage de milliers de documents ne bloque rien.

### Ce que le Mac doit garder ouvert

Le serveur vit dans l'app : le Mac fournisseur doit avoir md Viewer ouvert (fenêtre fermée
possible) et ne pas dormir. L'écran du fournisseur le dit, propose « Ouvrir à la connexion », et
signale si le Mac s'endort sur batterie. Un petit assistant dans la barre des menus, qui tiendrait
le serveur sans l'app, est une option pour plus tard.

## Étapes

1. **Les modes** : le réglage (Autonome par défaut ; Fournisseur sur Mac ; Client ailleurs), sans
   effet encore. L'écran du fournisseur : état, adresse, appareils reliés.
2. **Le serveur ouvert aux appareils** : l'écoute sur la boucle locale et les adresses Tailscale,
   le filtre des adresses, les jetons d'appareil, l'appairage par code QR, le journal des appareils
   (à part de « Ce que les assistants ont lu »).
3. **Les outils du client** (`mdviewer_app_*`), réservés aux jetons d'appareil.
4. **Le client MCP** dans l'app (JSON-RPC sur HTTP, `URLSession`) et la synchronisation : fiches,
   textes, aperçus et analyse rangés dans la base locale du client, au fil des changements. En
   client, la lecture des fichiers (`RechercheCoffre.actualiser`, l'analyse, les aperçus calculés)
   est coupée : la base ne se remplit que par le Mac.
5. **Ouvrir un document par le Mac** : le fichier et ses images par `mdviewer_app_file`, gardés en
   cache sur l'appareil (les derniers ouverts, une taille plafonnée) ; le lecteur les ouvre comme un
   fichier local. Les annotations faites sur le client : à décider (voir « À décider »).
6. **L'app en client** : l'accueil et la liste du coffre depuis la base ; la recherche et
   « Interroger le coffre » demandés au Mac (hors connexion, la base) ; entités, carte, frise et
   graphe depuis l'analyse reçue ; le bandeau « Mac injoignable ». Le choix d'un dossier de coffre
   disparaît en client : le coffre est celui du Mac.
7. **Essais** : deux simulateurs (l'un fournisseur avec `OKIA_MCP`, l'autre client), puis chez
   Patrick par TestFlight : l'iMac fournisseur, l'iPhone client en 4G par Tailscale.
8. **Le site et l'aide** : expliquer les modes, et que rien ne passe par un serveur d'OK-ia — le
   Mac de l'utilisateur sert ses propres appareils (la règle publique « pas de serveur » tient).

## Risques

- **iOS et le réseau local** : une adresse Tailscale (`100.x`) déclenche-t-elle la demande
  d'autorisation « réseau local » ? À vérifier dès l'étape 4 ; prévoir la phrase d'usage.
- **Deux Mac fournisseurs** : un client n'est relié qu'à un Mac à la fois.
- **Versions différentes** : un client plus récent que le Mac (ou l'inverse) se fie à
  `mdviewer_app_info` ; une analyse d'une autre version est montrée mais pas mélangée.
- **Volume au premier remplissage** : des milliers de vignettes ; paginer, et ne demander que ce
  que l'accueil montre d'abord.
- **L'option Analytic** : requise sur les deux appareils (le même achat se restaure).
- **Revue de l'App Store** : une app qui joint un Mac choisi par l'utilisateur ne pose pas de
  problème connu ; à décrire dans les notes de revue.

## À décider par Patrick

1. **La version** : 1.6 (la lecture), une 1.6.x, ou plus tard (1.7 est l'écriture).
2. **Les dossiers « À l'abri des assistants »** : s'appliquent-ils aux appareils reliés ?
   Proposition : non — ce sont les appareils de l'utilisateur, pas des assistants.
3. ~~Chercher hors connexion~~ : oui — le client a sa propre base, textes compris (Patrick,
   30/11/2026).
4. **« Interroger le coffre » depuis l'iPhone** : la réponse du modèle du Mac quand il est
   joignable, celui de l'iPhone sinon ? Proposition : oui.
5. **Le réseau local sans Tailscale** : à proposer aussi, ou Tailscale (et toute adresse `100.x`)
   seulement au début ? Proposition : Tailscale seulement au début.
6. ~~Les annotations faites sur un client~~ : **envoyées au Mac**, qui les écrit dans le fichier
   (Patrick, 30/11/2026). Un outil qui écrit, réservé aux jetons d'appareil — jamais aux
   assistants, pour qui le serveur reste en lecture seule : `mdviewer_app_set_annotations` remplace
   le seul bloc des annotations d'un document, si le texte n'a pas changé depuis que le client l'a
   reçu (son empreinte) ; sinon le client reçoit la nouvelle version et refait ses annotations
   dessus. Hors connexion, elles attendent sur le client et partent au retour du Mac.
