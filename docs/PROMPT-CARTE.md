# Prompt carte — une carte pour md Viewer, avec Siri

Un prompt court (moins de 1 500 caractères, bien sous la limite de Siri, environ 3 650) qui fait
écrire à Siri, ou à tout assistant, un document Markdown avec une carte que md Viewer affiche : un
bloc ` ```leaflet `, le format du module Leaflet d'Obsidian, que les deux applications lisent.

Siri donne les coordonnées de mémoire : justes pour une ville ou un monument connu, à vérifier pour
un lieu-dit ou une adresse. Pour des coordonnées sûres, une autre voie : écrire la liste des lieux
dans l'éditeur de md Viewer, la sélectionner et toucher **Carte** (Plans les cherche).

Le prompt ne demande ni centre ni zoom : sans eux, md Viewer cadre la carte sur tous les lieux.

Le bouton **Copier** de Siri ne copie que l'intérieur d'un bloc de code, sans ses lignes ` ``` `.
Pas grave : collées dans l'éditeur de md Viewer, des lignes `id:` et `marker:` seules sont
remises dans un bloc ` ```leaflet ` (depuis la 1.7).

---

`````text
Prépare une carte pour l'app md Viewer, au format Markdown.

Lieux : (vos lieux, un par ligne : une ville, un monument, un sommet)

Règles :
- Commence par :
---
title: (un titre court)
---
- Puis une phrase qui dit ce que montre la carte.
- Puis la carte : un bloc de code qui commence par la ligne ```leaflet et finit par la ligne ```
- Dans ce bloc, la première ligne est : id: carte
- Puis une ligne par lieu, exactement sous cette forme :
marker: default, latitude, longitude, Nom du lieu
  en degrés décimaux, 4 chiffres après le point (exemple : marker: default, 46.2044, 6.1432, Genève). Nord et est positifs, sud et ouest négatifs.
- Aucune autre ligne dans le bloc : pas de lat, long ni zoom, md Viewer cadre la carte sur tous les lieux.
- Après la carte, la liste des lieux, une ligne de description pour chacun.
- Si tu n'es pas sûr des coordonnées d'un lieu, ne les invente pas : laisse-le hors de la carte et dis-le dans la liste.
- Livre tout le fichier dans un bloc de code qui s'ouvre et se ferme par quatre accents graves (````), parce qu'il contient le bloc ```leaflet.
`````

## Exemple rempli

`````text
Prépare une carte pour l'app md Viewer, au format Markdown.

Lieux :
Genève
Lausanne
Fribourg
Berne
Neuchâtel
Sion

Règles :
(les mêmes)
`````
