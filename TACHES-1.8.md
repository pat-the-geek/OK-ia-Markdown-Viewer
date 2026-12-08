# md Viewer 1.8 — idées notées

Rien n'est décidé ni commencé : ce fichier garde les idées de Patrick pour la 1.8, avec ce qu'il
faudra trancher.

## Un relais pour partager le coffre sur un réseau maillé

Patrick, 8/12/2026 : « pour la 1.8, on pourra faire un relai pour partager le coffre sur un réel
réseau mesh » ; « chaque poste connecté pourrait disposer de sa propre copie du coffre mais qui
pourrait être partagé avec un grand nombre de personnes ».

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
