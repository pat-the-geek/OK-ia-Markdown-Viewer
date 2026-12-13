---
titre: Bienvenue dans md Viewer
source: ok-ia.ch
auteur: OK-ia
date: 2026-12-13
temps_lecture: 6 min
url: https://ok-ia.ch/mdviewer
---

# Bienvenue dans md Viewer

![Un fichier Markdown devient un document illustré : table des matières, diagramme, formulaire, graphique et carte][illustration-1]

Ce document est un simple fichier `.md`, du texte brut. md Viewer en fait une page soignée :
**diagrammes Mermaid**, *encadrés*, formulaires à remplir, cases à cocher, cartes, formules,
graphiques et entités colorées. Touchez « Modifier » pour voir le texte qui se cache derrière.

[TOC]

## Un formulaire à remplir

Une ligne `Libellé:: valeur` devient un champ. Remplissez-le ici même : la réponse s'écrit
dans le fichier[^1].

- Nom:: ___
- Date de l'atelier:: AAAA-MM-JJ
- Heure d'arrivée:: HH:MM
- Participants:: 2
- Formule:: ( ) Atelier (x) Conférence ( ) Les deux
- Ville:: {Genève, (Lausanne), Neuchâtel, Fribourg}
- Repas végétarien:: [ ]

> [!tip] Un modèle de formulaire
> Rangez un document comme celui-ci dans le dossier **Modèles** : « Nouveau document » le
> propose, prêt à remplir. Siri peut même en préparer un : « Prépare un modèle dans md Viewer ».

## Une liste de tâches

- [x] Ouvrir l'exemple
- [ ] Toucher une case pour la cocher
- [ ] Ouvrir un diagramme en plein écran
- [ ] Insérer une table des matières : « … » › Insérer › Table des matières

## Des encadrés

> [!note] Note
> Les encadrés s'écrivent comme dans Obsidian ou sur GitHub : `> [!note]`, `> [!tip]`,
> `> [!warning]`…

> [!warning] À savoir
> md Viewer fonctionne **hors ligne**. Mermaid, KaTeX et le rendu Markdown sont dans l'app.

## Des diagrammes

Touchez un diagramme pour l'ouvrir en plein écran : pincez pour zoomer, glissez pour vous
déplacer.

### Un organigramme

```mermaid
flowchart LR
    A[Fichier .md] --> B{En-tete ?}
    B -->|oui| C[Titre et infos]
    B -->|non| D[Premier titre]
    C --> E[Page md Viewer]
    D --> E
    style A fill:#E8972E,color:#111111
    style E fill:#111111,color:#FAFAF8
```

### Une séquence

```mermaid
sequenceDiagram
    participant V as Vous
    participant A as Assistant
    participant M as md Viewer
    V->>A: Fais-moi un compte rendu
    A->>M: Ecrit le document dans le coffre
    M-->>V: Le document s'affiche
    Note over M: Diagrammes, cartes et formules
```

### Un planning

```mermaid
gantt
    title Lancement d'un projet
    dateFormat YYYY-MM-DD
    axisFormat %d.%m
    section Preparation
    Cahier des charges :done,   p1, 2027-01-04, 5d
    Maquettes          :active, p2, after p1, 7d
    section Realisation
    Developpement      :        p3, after p2, 14d
    Essais             :        p4, after p3, 5d
```

### Une carte mentale

```mermaid
mindmap
  root((md Viewer))
    Lire
      Markdown
      Diagrammes
      Cartes
    Ecrire
      Editeur
      Modeles
      Formulaires
    Partager
      PDF
      Word
      PowerPoint
```

## Un tableau qui devient graphique

Avec l'option Analytic, un tableau de nombres reçoit une pastille : il se change en
graphique, en barres, en courbes ou en anneau.

| Mois     | Lecteurs | Documents |
|----------|---------:|----------:|
| Janvier  |      120 |        34 |
| Février  |      180 |        41 |
| Mars     |      260 |        58 |
| Avril    |      310 |        66 |
| Mai      |      420 |        80 |

```mermaid
pie showData
    title Temps passe par type de document
    "Rapports" : 40
    "Notes" : 35
    "Presentations" : 25
```

## Une carte

Un bloc `leaflet`, à la façon d'Obsidian : des points sur une carte, et le bouton plein écran
pour s'y promener.

```leaflet
id: demo-suisse-romande
minZoom: 6
maxZoom: 14
height: 420px
marker: 46.204, 6.143, [[Genève]]
marker: 46.519, 6.632, [[Lausanne]]
marker: 46.990, 6.929, [[Neuchâtel]]
marker: 46.806, 7.161, [[Fribourg]]
```

## Des formules

Dans la ligne, entre deux `$` : l'identité d'Euler $e^{i\pi} + 1 = 0$, ou l'intérêt composé
$C_n = C_0\,(1 + t)^n$. Un prix reste un prix : 5 $ et 10 $.

En bloc, entre deux `$$` :

$$
x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}
$$

## Du code

```swift
struct Bienvenue {
    let message = "Bonjour depuis md Viewer"
    func dire() { print(message) }
}
```

## Des entités

Avec l'option Analytic, md Viewer repère les personnes, les organisations et les lieux, et les
colore. Touchez-en une pour sa fiche.

[[OK-ia]] a conçu md Viewer à [[Genève]]. L'app tourne sur les appareils d'[[Apple]] ; l'aide
assistée répond par [[Infomaniak]], en Suisse. [[Ada Lovelace]] écrivait déjà des programmes
en 1843.

[^1]: Dans cet exemple, la réponse s'écrit dans une copie : rouvrez-le, il repart à zéro.

[illustration-1]: data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAxMjAwIDYwMCIgcm9sZT0iaW1nIiBhcmlhLWxhYmVsPSJtZCBWaWV3ZXIgOiB1biBmaWNoaWVyIE1hcmtkb3duIGRldmllbnQgdW4gZG9jdW1lbnQgaWxsdXN0csOpIj4KICA8ZGVmcz4KICAgIDxsaW5lYXJHcmFkaWVudCBpZD0iY2llbCIgeDE9IjAiIHkxPSIwIiB4Mj0iMCIgeTI9IjEiPgogICAgICA8c3RvcCBvZmZzZXQ9IjAiIHN0b3AtY29sb3I9IiNGRkUzQzIiLz4KICAgICAgPHN0b3Agb2Zmc2V0PSIxIiBzdG9wLWNvbG9yPSIjRkZGNEU2Ii8+CiAgICA8L2xpbmVhckdyYWRpZW50PgogICAgPGxpbmVhckdyYWRpZW50IGlkPSJzb2xlaWwiIHgxPSIwIiB5MT0iMCIgeDI9IjAiIHkyPSIxIj4KICAgICAgPHN0b3Agb2Zmc2V0PSIwIiBzdG9wLWNvbG9yPSIjRjZCMjZCIi8+CiAgICAgIDxzdG9wIG9mZnNldD0iMSIgc3RvcC1jb2xvcj0iI0U4OTcyRSIvPgogICAgPC9saW5lYXJHcmFkaWVudD4KICAgIDxmaWx0ZXIgaWQ9Im9tYnJlIiB4PSItMTAlIiB5PSItMTAlIiB3aWR0aD0iMTIwJSIgaGVpZ2h0PSIxMzAlIj4KICAgICAgPGZlRHJvcFNoYWRvdyBkeD0iMCIgZHk9IjEwIiBzdGREZXZpYXRpb249IjE0IiBmbG9vZC1jb2xvcj0iIzdBM0UxMCIgZmxvb2Qtb3BhY2l0eT0iMC4xOCIvPgogICAgPC9maWx0ZXI+CiAgPC9kZWZzPgogIDxyZWN0IHdpZHRoPSIxMjAwIiBoZWlnaHQ9IjYwMCIgZmlsbD0idXJsKCNjaWVsKSIvPgogIDxjaXJjbGUgY3g9IjEwNDAiIGN5PSIxMjAiIHI9IjcwIiBmaWxsPSJ1cmwoI3NvbGVpbCkiIG9wYWNpdHk9IjAuOSIvPgogIDxwYXRoIGQ9Ik0wIDQ3MCBDIDE4MCA0MjAgMzIwIDUwMCA1MjAgNDU1IFMgOTAwIDQwMCAxMjAwIDQ1MCBMMTIwMCA2MDAgTDAgNjAwIFoiIGZpbGw9IiNGNkIyNkIiIG9wYWNpdHk9IjAuNTUiLz4KICA8cGF0aCBkPSJNMCA1MjAgQyAyMjAgNDgwIDQyMCA1NjAgNjUwIDUxNSBTIDEwMDAgNDgwIDEyMDAgNTIwIEwxMjAwIDYwMCBMMCA2MDAgWiIgZmlsbD0iI0Q5ODIyQiIgb3BhY2l0eT0iMC41Ii8+CgogIDwhLS0gTGUgZmljaGllciBNYXJrZG93biAtLT4KICA8ZyB0cmFuc2Zvcm09InRyYW5zbGF0ZSg5MCAxMjApIiBmaWx0ZXI9InVybCgjb21icmUpIj4KICAgIDxyZWN0IHdpZHRoPSIyNjAiIGhlaWdodD0iMzMwIiByeD0iMTgiIGZpbGw9IiMyMjMwM0MiLz4KICAgIDxwYXRoIGQ9Ik0yMDAgMCBIMjQyIGExOCAxOCAwIDAgMSAxOCAxOCBWNjAgWiIgZmlsbD0iIzVDNzA4MCIvPgogICAgPHRleHQgeD0iMjgiIHk9IjYyIiBmb250LWZhbWlseT0iTWVubG8sIG1vbm9zcGFjZSIgZm9udC1zaXplPSIzMCIgZm9udC13ZWlnaHQ9IjcwMCIgZmlsbD0iI0U4OTcyRSI+IzwvdGV4dD4KICAgIDxyZWN0IHg9IjU4IiB5PSI0MiIgd2lkdGg9IjE1MCIgaGVpZ2h0PSIxNiIgcng9IjgiIGZpbGw9IiNGN0Y5RkIiLz4KICAgIDxyZWN0IHg9IjI4IiB5PSI5MiIgd2lkdGg9IjIwNCIgaGVpZ2h0PSIxMCIgcng9IjUiIGZpbGw9IiM5QUE5QjgiLz4KICAgIDxyZWN0IHg9IjI4IiB5PSIxMTYiIHdpZHRoPSIxODAiIGhlaWdodD0iMTAiIHJ4PSI1IiBmaWxsPSIjOUFBOUI4Ii8+CiAgICA8cmVjdCB4PSIyOCIgeT0iMTQwIiB3aWR0aD0iMTk2IiBoZWlnaHQ9IjEwIiByeD0iNSIgZmlsbD0iIzlBQTlCOCIvPgogICAgPHRleHQgeD0iMjgiIHk9IjE5NCIgZm9udC1mYW1pbHk9Ik1lbmxvLCBtb25vc3BhY2UiIGZvbnQtc2l6ZT0iMjIiIGZpbGw9IiNGNkIyNkIiPmBgYG1lcm1haWQ8L3RleHQ+CiAgICA8cmVjdCB4PSIyOCIgeT0iMjEyIiB3aWR0aD0iMTQwIiBoZWlnaHQ9IjEwIiByeD0iNSIgZmlsbD0iIzVDNzA4MCIvPgogICAgPHJlY3QgeD0iMjgiIHk9IjIzNiIgd2lkdGg9IjE3MCIgaGVpZ2h0PSIxMCIgcng9IjUiIGZpbGw9IiM1QzcwODAiLz4KICAgIDx0ZXh0IHg9IjI4IiB5PSIyOTAiIGZvbnQtZmFtaWx5PSJNZW5sbywgbW9ub3NwYWNlIiBmb250LXNpemU9IjIyIiBmaWxsPSIjOUFBOUI4Ij4tIFt4XSAgOjo8L3RleHQ+CiAgPC9nPgoKICA8IS0tIExhIGZsw6hjaGUgLS0+CiAgPGcgZmlsbD0ibm9uZSIgc3Ryb2tlPSIjQzg1NTNEIiBzdHJva2Utd2lkdGg9IjgiIHN0cm9rZS1saW5lY2FwPSJyb3VuZCIgc3Ryb2tlLWxpbmVqb2luPSJyb3VuZCI+CiAgICA8cGF0aCBkPSJNMzgwIDI4NSBDIDQzMCAyNTAgNDcwIDI1MCA1MjAgMjg1Ii8+CiAgICA8cGF0aCBkPSJNNTAwIDI2MiBMNTIyIDI4NyBMNDk0IDMwMCIvPgogIDwvZz4KCiAgPCEtLSBMZSBkb2N1bWVudCByZW5kdSAtLT4KICA8ZyB0cmFuc2Zvcm09InRyYW5zbGF0ZSg1NjAgNzApIiBmaWx0ZXI9InVybCgjb21icmUpIj4KICAgIDxyZWN0IHdpZHRoPSI1NDAiIGhlaWdodD0iNDIwIiByeD0iMjIiIGZpbGw9IiNGRkZGRkYiLz4KICAgIDxyZWN0IHg9IjM0IiB5PSIzNCIgd2lkdGg9IjI1MCIgaGVpZ2h0PSIyMiIgcng9IjExIiBmaWxsPSIjMjIzMDNDIi8+CiAgICA8cmVjdCB4PSIzNCIgeT0iNzAiIHdpZHRoPSIxNzAiIGhlaWdodD0iMTIiIHJ4PSI2IiBmaWxsPSIjOUFBOUI4Ii8+CiAgICA8IS0tIHRhYmxlIGRlcyBtYXRpw6hyZXMgLS0+CiAgICA8cmVjdCB4PSIzNCIgeT0iMTA0IiB3aWR0aD0iMjAwIiBoZWlnaHQ9IjExMiIgcng9IjEyIiBmaWxsPSIjRkZGNEU2Ii8+CiAgICA8cmVjdCB4PSIzNCIgeT0iMTA0IiB3aWR0aD0iNiIgaGVpZ2h0PSIxMTIiIGZpbGw9IiNFODk3MkUiLz4KICAgIDxyZWN0IHg9IjU2IiB5PSIxMjIiIHdpZHRoPSIxMTAiIGhlaWdodD0iOSIgcng9IjQuNSIgZmlsbD0iI0Q5ODIyQiIvPgogICAgPHJlY3QgeD0iNTYiIHk9IjE0NiIgd2lkdGg9IjE1MCIgaGVpZ2h0PSI5IiByeD0iNC41IiBmaWxsPSIjNUM3MDgwIi8+CiAgICA8cmVjdCB4PSI3MiIgeT0iMTY4IiB3aWR0aD0iMTIwIiBoZWlnaHQ9IjkiIHJ4PSI0LjUiIGZpbGw9IiM5QUE5QjgiLz4KICAgIDxyZWN0IHg9IjU2IiB5PSIxOTAiIHdpZHRoPSIxNDAiIGhlaWdodD0iOSIgcng9IjQuNSIgZmlsbD0iIzVDNzA4MCIvPgogICAgPCEtLSBkaWFncmFtbWUgLS0+CiAgICA8ZyB0cmFuc2Zvcm09InRyYW5zbGF0ZSgyNzAgMTA0KSI+CiAgICAgIDxyZWN0IHdpZHRoPSIyMzYiIGhlaWdodD0iMTEyIiByeD0iMTIiIGZpbGw9IiNGN0Y5RkIiLz4KICAgICAgPHJlY3QgeD0iMTYiIHk9IjIwIiB3aWR0aD0iNjAiIGhlaWdodD0iMzAiIHJ4PSI4IiBmaWxsPSIjRTg5NzJFIi8+CiAgICAgIDxyZWN0IHg9IjE2MCIgeT0iMjAiIHdpZHRoPSI2MCIgaGVpZ2h0PSIzMCIgcng9IjgiIGZpbGw9IiMyMjMwM0MiLz4KICAgICAgPHJlY3QgeD0iODgiIHk9IjY2IiB3aWR0aD0iNjAiIGhlaWdodD0iMzAiIHJ4PSI4IiBmaWxsPSIjOUFBOUI4Ii8+CiAgICAgIDxwYXRoIGQ9Ik03NiAzNSBIMTYwIE00NiA1MCBMMTAwIDY2IE0xOTAgNTAgTDEzNiA2NiIgc3Ryb2tlPSIjNUM3MDgwIiBzdHJva2Utd2lkdGg9IjMiIGZpbGw9Im5vbmUiLz4KICAgIDwvZz4KICAgIDwhLS0gZm9ybXVsYWlyZSAtLT4KICAgIDxnIHRyYW5zZm9ybT0idHJhbnNsYXRlKDM0IDI0MCkiPgogICAgICA8cmVjdCB3aWR0aD0iMjI2IiBoZWlnaHQ9IjE0NiIgcng9IjEyIiBmaWxsPSIjRjdGOUZCIi8+CiAgICAgIDxyZWN0IHg9IjE2IiB5PSIxOCIgd2lkdGg9IjcwIiBoZWlnaHQ9IjkiIHJ4PSI0LjUiIGZpbGw9IiM1QzcwODAiLz4KICAgICAgPHJlY3QgeD0iOTYiIHk9IjEyIiB3aWR0aD0iMTE0IiBoZWlnaHQ9IjIyIiByeD0iNiIgZmlsbD0iI0ZGRkZGRiIgc3Ryb2tlPSIjOUFBOUI4IiBzdHJva2Utd2lkdGg9IjIiLz4KICAgICAgPHJlY3QgeD0iMTYiIHk9IjU2IiB3aWR0aD0iNjAiIGhlaWdodD0iOSIgcng9IjQuNSIgZmlsbD0iIzVDNzA4MCIvPgogICAgICA8cmVjdCB4PSI5NiIgeT0iNTAiIHdpZHRoPSIxMTQiIGhlaWdodD0iMjIiIHJ4PSI2IiBmaWxsPSIjRkZGRkZGIiBzdHJva2U9IiM5QUE5QjgiIHN0cm9rZS13aWR0aD0iMiIvPgogICAgICA8cmVjdCB4PSIxNiIgeT0iOTQiIHdpZHRoPSIyMCIgaGVpZ2h0PSIyMCIgcng9IjUiIGZpbGw9IiNFODk3MkUiLz4KICAgICAgPHBhdGggZD0iTTIwIDEwNCBMMjUgMTA5IEwzMiA5OSIgc3Ryb2tlPSIjRkZGRkZGIiBzdHJva2Utd2lkdGg9IjMiIGZpbGw9Im5vbmUiIHN0cm9rZS1saW5lY2FwPSJyb3VuZCIvPgogICAgICA8cmVjdCB4PSI0NiIgeT0iOTkiIHdpZHRoPSIxMTAiIGhlaWdodD0iOSIgcng9IjQuNSIgZmlsbD0iIzVDNzA4MCIvPgogICAgICA8Y2lyY2xlIGN4PSIyNiIgY3k9IjEzMCIgcj0iOCIgZmlsbD0ibm9uZSIgc3Ryb2tlPSIjOUFBOUI4IiBzdHJva2Utd2lkdGg9IjIuNSIvPgogICAgICA8Y2lyY2xlIGN4PSI5NiIgY3k9IjEzMCIgcj0iOCIgZmlsbD0iI0U4OTcyRSIvPgogICAgICA8cmVjdCB4PSI0MCIgeT0iMTI2IiB3aWR0aD0iMzYiIGhlaWdodD0iOCIgcng9IjQiIGZpbGw9IiM5QUE5QjgiLz4KICAgICAgPHJlY3QgeD0iMTEwIiB5PSIxMjYiIHdpZHRoPSIzNiIgaGVpZ2h0PSI4IiByeD0iNCIgZmlsbD0iIzlBQTlCOCIvPgogICAgPC9nPgogICAgPCEtLSBncmFwaGlxdWUgZXQgY2FydGUgLS0+CiAgICA8ZyB0cmFuc2Zvcm09InRyYW5zbGF0ZSgyODAgMjQwKSI+CiAgICAgIDxyZWN0IHdpZHRoPSIyMjYiIGhlaWdodD0iMTQ2IiByeD0iMTIiIGZpbGw9IiNGN0Y5RkIiLz4KICAgICAgPHJlY3QgeD0iMjAiIHk9Ijg2IiB3aWR0aD0iMjQiIGhlaWdodD0iNDQiIHJ4PSI0IiBmaWxsPSIjRjZCMjZCIi8+CiAgICAgIDxyZWN0IHg9IjU0IiB5PSI2MCIgd2lkdGg9IjI0IiBoZWlnaHQ9IjcwIiByeD0iNCIgZmlsbD0iI0U4OTcyRSIvPgogICAgICA8cmVjdCB4PSI4OCIgeT0iMzYiIHdpZHRoPSIyNCIgaGVpZ2h0PSI5NCIgcng9IjQiIGZpbGw9IiNDODU1M0QiLz4KICAgICAgPHBhdGggZD0iTTE1MCAxMjAgQyAxNTAgMTIwIDE4NiA4MiAxODYgNTggYTM2IDM2IDAgMCAwIC03MiAwIEMgMTE0IDgyIDE1MCAxMjAgMTUwIDEyMCBaIiB0cmFuc2Zvcm09InRyYW5zbGF0ZSgzMCAtOCkgc2NhbGUoMC44NSkiIGZpbGw9IiMyMjMwM0MiLz4KICAgICAgPGNpcmNsZSBjeD0iMTU3LjUiIGN5PSI0MSIgcj0iMTEiIGZpbGw9IiNGRkY0RTYiLz4KICAgIDwvZz4KICA8L2c+Cjwvc3ZnPgo=
