# md Viewer 1.8 — idées notées

Rien n'est décidé ni commencé : ce fichier garde les idées de Patrick pour la 1.8, avec ce qu'il
faudra trancher.

## Ce que Telescopo fait et md Viewer pas encore

Patrick, 8/12/2026 (analyse de telescopo.app, le concurrent le plus proche : lecteur et éditeur
Markdown pour Mac, iPhone et iPad, Mermaid et ZenUML, LaTeX, IA sur l'appareil, abonnement pour
écrire) : « Ajoute-les. On fait Quick Look ».

1. **L'aperçu Quick Look** dans le Finder et dans Fichiers : le document rendu, diagrammes et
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

1.7 : `mdviewer_get_image` relit une illustration (code SVG, diagnostic, rendu) ; l'assistant qui
veut la corriger doit encore en insérer une nouvelle. À faire : `replace: "illustration-3"` dans
`mdviewer_insert_image`, qui réécrit la définition `data:` sous le même nom, sans toucher au texte
ni à la légende (une écriture : mêmes autorisations, inscrite dans les révisions).
