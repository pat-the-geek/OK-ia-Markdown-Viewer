import Foundation

// 1.5.1 — Les textes du coffre expliqué (AGENTS.md, CLAUDE.md, les index de `.mdviewer/`) dans les
// quinze langues de l'app : un assistant les lit dans la langue de l'utilisateur (Patrick,
// 26/11/2026 : « les consignes sont à placer dans la langue de l'utilisateur »).
// Fichier généré à partir des traductions ; les chemins, les noms de fichiers et les clés YAML
// (`coffre md viewer`, `titre`, `date`…) restent tels quels : ce sont ceux que l'app écrit.

extension CoffreExplique {

    struct Textes: Sendable {
        let agents: String
        let claude: String
        let indexTitre: String
        /// `%d` : le nombre de documents.
        let indexIntro: String
        let indexColonnes: [String]
        let entitesTitre: String
        let entitesIntro: String
        let entitesColonnes: [String]

        /// La langue de l'app (`Localization.code`) ; l'anglais pour une langue inconnue.
        nonisolated static func pour(_ code: String) -> Textes {
            if let t = tous[code] { return t }
            if let t = tous.first(where: { code.hasPrefix($0.key) || $0.key.hasPrefix(code) })?.value { return t }
            return tous["en"]!
        }

        nonisolated private static let tous: [String: Textes] = [
            "fr": Textes(
                agents: """
            # Ce coffre, pour les assistants

            Ce dossier est un coffre de **md Viewer** (ok-ia.ch) : des documents Markdown. md Viewer a écrit ce
            fichier et le tient à jour. Pour y mettre vos propres consignes, retirez la première ligne : md Viewer
            ne le touchera plus.

            ## Où trouver quoi

            - `.mdviewer/index.md` : tous les documents, un par ligne, avec leur titre, leur date et leur source.
              Commencez par lui ; `index.json` en est la version pour les programmes.
            - `.mdviewer/entites.md` (après l'analyse du coffre) : les personnes, organisations, lieux… et les
              documents où ils apparaissent ; `entites.json` donne la liste des documents de chacun.
            - `.mdviewer/annotations.md` : les surlignages, soulignements et notes manuscrites de l'utilisateur,
              document par document, avec le texte annoté ; `annotations.json` pour les programmes.
            - `coffre md viewer/AAAA/MM/` : les documents importés dans md Viewer (Word, PDF, PowerPoint, pages
              web…), rangés par année et par mois.
            - Les dossiers `rapports-…` : des rapports de fornews.ai. Les autres dossiers sont ceux de
              l'utilisateur.

            ## Lire un document

            - Un en-tête YAML facultatif entre deux lignes `---` : `titre` ou `title`, `date`, `source` ou `url`,
              `auteur`, `tags`.
            - Un diaporama : les diapositives sont séparées par une ligne `---` ; les commentaires HTML
              `<!-- … -->` d'une diapositive sont les notes de l'orateur.
            - Les blocs ```` ```mermaid ```` sont des diagrammes, ```` ```leaflet ```` des cartes ; `$…$` et
              `$$…$$` des formules en LaTeX.
            - Un formulaire : une ligne `Libellé:: valeur` par champ — `___` (vide), `AAAA-MM-JJ`, `HH:MM`, un nombre,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Pour le remplir, changez seulement la valeur après `::`, dans la même syntaxe.
              Un choix : déplacez `(x)` sur l'option retenue, une seule, sans retirer les autres ; une liste : mettez entre parenthèses la seule option retenue, `{a, (b), c}` ; une case : `[x]` ; une date et une heure en chiffres, `2026-12-20`, `14:30`. Ne changez jamais le libellé avant `::` : `filename_from` s'en sert pour nommer le document.
            - Les rapports de fornews.ai ont une section « Entités » : des noms classés par genre, souvent
              reliés à Wikidata.
            - Un lien vers un autre document du coffre : `[[Titre]]` ou `[[Titre|texte]]`, retrouvé par le nom du fichier (sans `.md`), ou `mdviewer://coffre/<chemin>`. md Viewer en tire « Cité par » ; pour relier deux documents, écrivez le lien ainsi. Les `[[Nom]]` de la section « Entités » d'un rapport fornews ne sont pas des liens : ce sont des noms.
            - Un bloc `<!-- md-viewer-annotations … -->` à la fin d'un fichier garde les surlignages et les notes
              de l'utilisateur : ne le modifiez jamais et ne le recopiez pas.
            - Des images sont parfois intégrées en `data:` (base64) : vous pouvez les ignorer.

            ## Citer

            Citez chaque document par son chemin depuis la racine du coffre et son titre, par exemple :
            `coffre md viewer/2026/11/budget.md` — « Le budget 2027 ». N'avancez aucun fait, chiffre ou date
            qui ne soit dans un document.

            ## Écrire

            - Ne supprimez, ne déplacez et ne renommez aucun fichier sans que l'utilisateur le demande.
            - Un nouveau document va de préférence dans `coffre md viewer/AAAA/MM/`, avec un en-tête YAML
              (`titre`, `date`).
            - Un modèle, proposé ensuite dans « Nouveau document » › « Mes modèles » : un fichier `.md` dans
              `coffre md viewer/Modèles/` ; `{{title}}`, `{{date}}` et `{{time}}` y sont remplis à la création.
              Par MCP : `mdviewer_create_document` avec `template: true`.
            - Un modèle peut nommer le document d'après ses champs : `filename_from: "{{Prénom}} {{Nom de famille}}"` dans son en-tête YAML. Une fois ces champs remplis, le fichier et le titre en prennent le nom.
            - Ne modifiez pas le dossier `.mdviewer/` : md Viewer le réécrit.

            ## Les pensées

            - `coffre md viewer/Pensées/` : les pensées de l'utilisateur, de courtes notes comme des post-it, une par fichier ; elles se reconnaissent à `genre: pensée` dans l'en-tête (avec `date`, `couleur`, parfois `auteur`). Elles lui appartiennent : ne les modifiez pas et ne les supprimez pas.
            - Une pensée dont l'en-tête dit `tache: agent` est une tâche laissée à un assistant. Lisez-la avec les documents qu'elle cite, faites le travail et rendez-le dans un **nouveau document** (en-tête : `date`, et `source` = le chemin de la pensée), en citant les documents utilisés. Si la demande n'est pas claire, laissez la tâche en attente et dites ce qui manque.
            - Clôturez ensuite la tâche, dans l'en-tête de la pensée seulement : `tache: faite`, `tache_par: "<votre nom>"`, `tache_le:` (date et heure ISO 8601) et `tache_document: "<chemin du document créé>"`. C'est la seule écriture permise dans une pensée. Par MCP : `mdviewer_list_tasks`, puis `mdviewer_complete_task`.

            """,
                claude: "Les consignes pour ce coffre sont dans AGENTS.md :",
                indexTitre: "Index du coffre",
                indexIntro: "%d documents, du plus récent au plus ancien. Écrit par md Viewer ; ne pas modifier.",
                indexColonnes: ["Document", "Titre", "Date", "Source", "Étiquettes"],
                entitesTitre: "Les entités du coffre",
                entitesIntro: "Trouvées par l'analyse du coffre de md Viewer, les plus présentes d'abord. Le détail, avec les documents, est dans `entites.json`.",
                entitesColonnes: ["Nom", "Genre", "Wikidata", "Documents", "Première", "Dernière", "Souvent avec"]),
            "en": Textes(
                agents: """
            # This vault, for assistants

            This folder is an **md Viewer** vault (ok-ia.ch): Markdown documents. md Viewer wrote this file and
            keeps it up to date. To put your own instructions here, remove the first line: md Viewer will not
            touch it again.

            ## Where to find what

            - `.mdviewer/index.md`: every document, one per line, with its title, date and source. Start there;
              `index.json` is the version for programs.
            - `.mdviewer/entites.md` (after the vault analysis): people, organizations, places… and the documents
              they appear in; `entites.json` lists each one's documents.
            - `.mdviewer/annotations.md`: the user's highlights, underlines and handwritten notes, document by
              document, with the annotated text; `annotations.json` for programs.
            - `coffre md viewer/YYYY/MM/`: documents imported into md Viewer (Word, PDF, PowerPoint, web
              pages…), filed by year and month.
            - `rapports-…` folders: reports from fornews.ai. Other folders are the user's own.

            ## Reading a document

            - An optional YAML header between two `---` lines: `titre` or `title`, `date`, `source` or `url`,
              `auteur` (author), `tags`.
            - A slideshow: slides are separated by a `---` line; the HTML comments `<!-- … -->` of a slide are
              the speaker notes.
            - ```` ```mermaid ```` blocks are diagrams, ```` ```leaflet ```` blocks are maps; `$…$` and `$$…$$`
              are LaTeX formulas.
            - A form: one `Label:: value` line per field — `___` (empty), `YYYY-MM-DD`, `HH:MM`, a number,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. To fill it in, change only the value after `::`, in the same syntax.
              A choice: move `(x)` to the chosen option, only one, without removing the others; a list: put only the chosen option in parentheses, `{a, (b), c}`; a checkbox: `[x]`; a date and a time in digits, `2026-12-20`, `14:30`. Never change the label before `::`: `filename_from` uses it to name the document.
            - fornews.ai reports have an "Entités" section: names grouped by kind, often linked to Wikidata.
            - A link to another vault document: `[[Title]]` or `[[Title|text]]`, resolved by the file name (without `.md`), or `mdviewer://coffre/<path>`. md Viewer builds “Cited by” from them; to link two documents, write the link this way. The `[[Name]]` entries in the “Entités” section of a fornews report are not links: they are names.
            - A `<!-- md-viewer-annotations … -->` block at the end of a file holds the user's highlights and
              notes: never edit it and do not copy it.
            - Images are sometimes embedded as `data:` (base64): you can ignore them.

            ## Citing

            Cite each document by its path from the vault root and its title, for example:
            `coffre md viewer/2026/11/budget.md` — "Le budget 2027". State no fact, figure or date that is not
            in a document.

            ## Writing

            - Do not delete, move or rename any file unless the user asks.
            - A new document preferably goes in `coffre md viewer/YYYY/MM/`, with a YAML header (`titre`,
              `date`).
            - A template, then offered in “New Document” › “My templates”: a `.md` file in
              `coffre md viewer/Templates/`; `{{title}}`, `{{date}}` and `{{time}}` are filled in on creation.
              Over MCP: `mdviewer_create_document` with `template: true`.
            - A template can name the document from its fields: `filename_from: "{{First name}} {{Last name}}"` in its YAML header. Once those fields are filled in, the file and the title take that name.
            - Do not edit the `.mdviewer/` folder: md Viewer rewrites it.

            ## Thoughts

            - `coffre md viewer/Thoughts/`: the user's thoughts, short notes like sticky notes, one per file; they are recognized by `genre: pensée` in the header (with `date`, `couleur` (color), sometimes `auteur`). They belong to the user: do not edit or delete them.
            - A thought whose header says `tache: agent` is a task left for an assistant. Read it along with the documents it cites, do the work and deliver it in a **new document** (header: `date`, and `source` = the thought's path), citing the documents used. If the request is unclear, leave the task pending and say what is missing.
            - Then close the task, in the thought's header only: `tache: faite`, `tache_par: "<your name>"`, `tache_le:` (ISO 8601 date and time) and `tache_document: "<path of the created document>"`. This is the only write allowed in a thought. Over MCP: `mdviewer_list_tasks`, then `mdviewer_complete_task`.

            """,
                claude: "The instructions for this vault are in AGENTS.md:",
                indexTitre: "Vault index",
                indexIntro: "%d documents, newest first. Written by md Viewer; do not edit.",
                indexColonnes: ["Document", "Title", "Date", "Source", "Tags"],
                entitesTitre: "Entities in the vault",
                entitesIntro: "Found by md Viewer's vault analysis, most frequent first. The details, with the documents, are in `entites.json`.",
                entitesColonnes: ["Name", "Kind", "Wikidata", "Documents", "First", "Last", "Often with"]),
            "de": Textes(
                agents: """
            # Diese Ablage, für Assistenten

            Dieser Ordner ist eine Ablage von **md Viewer** (ok-ia.ch): Markdown-Dokumente. md Viewer hat diese Datei geschrieben und hält sie aktuell. Um eigene Anweisungen einzutragen, entfernen Sie die erste Zeile: md Viewer rührt die Datei dann nicht mehr an.

            ## Wo was liegt

            - `.mdviewer/index.md`: alle Dokumente, eines pro Zeile, mit Titel, Datum und Quelle. Beginnen Sie dort; `index.json` ist die Fassung für Programme.
            - `.mdviewer/entites.md` (nach der Analyse der Ablage): Personen, Organisationen, Orte… und die Dokumente, in denen sie vorkommen; `entites.json` listet die Dokumente jedes Eintrags.
            - `.mdviewer/annotations.md`: die Markierungen, Unterstreichungen und handschriftlichen Notizen des Benutzers, Dokument für Dokument, mit dem markierten Text; `annotations.json` für Programme.
            - `coffre md viewer/JJJJ/MM/`: in md Viewer importierte Dokumente (Word, PDF, PowerPoint, Webseiten…), nach Jahr und Monat abgelegt.
            - Ordner `rapports-…`: Berichte von fornews.ai. Alle anderen Ordner gehören dem Benutzer.

            ## Ein Dokument lesen

            - Ein optionaler YAML-Kopf zwischen zwei Zeilen `---`: `titre` oder `title`, `date`, `source` oder `url`, `auteur` (Autor), `tags`.
            - Eine Diashow: Die Folien sind durch eine Zeile `---` getrennt; die HTML-Kommentare `<!-- … -->` einer Folie sind die Sprechernotizen.
            - Blöcke ```` ```mermaid ```` sind Diagramme, ```` ```leaflet ```` Karten; `$…$` und `$$…$$` sind LaTeX-Formeln.
            - Ein Formular: eine Zeile `Beschriftung:: Wert` je Feld — `___` (leer), `JJJJ-MM-TT`, `HH:MM`, eine Zahl,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Zum Ausfüllen nur den Wert nach `::` ändern, in derselben Syntax.
              Eine Auswahl: `(x)` auf die gewählte Option setzen, nur eine, ohne die anderen zu entfernen; eine Liste: nur die gewählte Option in Klammern setzen, `{a, (b), c}`; ein Kästchen: `[x]`; Datum und Uhrzeit in Ziffern, `2026-12-20`, `14:30`. Ändern Sie nie die Bezeichnung vor `::`: `filename_from` benennt damit das Dokument.
            - Berichte von fornews.ai haben einen Abschnitt „Entités“: Namen nach Art geordnet, oft mit Wikidata verknüpft.
            - Ein Link auf ein anderes Dokument des Tresors: `[[Titel]]` oder `[[Titel|Text]]`, aufgelöst über den Dateinamen (ohne `.md`), oder `mdviewer://coffre/<Pfad>`. Daraus bildet md Viewer „Zitiert in“; um zwei Dokumente zu verknüpfen, schreiben Sie den Link so. Die `[[Name]]` im Abschnitt „Entités“ eines fornews-Berichts sind keine Links, sondern Namen.
            - Ein Block `<!-- md-viewer-annotations … -->` am Ende einer Datei enthält die Markierungen und Notizen des Benutzers: Ändern Sie ihn nie und kopieren Sie ihn nicht.
            - Bilder sind manchmal als `data:` (base64) eingebettet: Sie können sie ignorieren.

            ## Zitieren

            Zitieren Sie jedes Dokument mit seinem Pfad ab der Wurzel der Ablage und seinem Titel, zum Beispiel: `coffre md viewer/2026/11/budget.md` – „Das Budget 2027“. Nennen Sie keine Tatsache, Zahl oder Datum, die nicht in einem Dokument stehen.

            ## Schreiben

            - Löschen, verschieben oder benennen Sie keine Datei um, ohne dass der Benutzer es verlangt.
            - Ein neues Dokument gehört vorzugsweise nach `coffre md viewer/JJJJ/MM/`, mit einem YAML-Kopf (`titre`, `date`).
            - Eine Vorlage, danach angeboten unter „Neues Dokument“ › „Meine Vorlagen“: eine `.md`-Datei in
              `coffre md viewer/Vorlagen/`; `{{title}}`, `{{date}}` und `{{time}}` werden beim Anlegen ausgefüllt.
              Per MCP: `mdviewer_create_document` mit `template: true`.
            - Eine Vorlage kann das Dokument nach seinen Feldern benennen: `filename_from: "{{Vorname}} {{Nachname}}"` in ihrem YAML-Kopf. Sind diese Felder ausgefüllt, tragen Datei und Titel diesen Namen.
            - Ändern Sie den Ordner `.mdviewer/` nicht: md Viewer schreibt ihn neu.

            ## Gedanken

            - `coffre md viewer/Gedanken/`: die Gedanken des Benutzers, kurze Notizen wie Haftnotizen, eine pro Datei; erkennbar an `genre: pensée` im Kopf (mit `date`, `couleur` (Farbe), manchmal `auteur`). Sie gehören dem Benutzer: Ändern und löschen Sie sie nicht.
            - Ein Gedanke mit `tache: agent` im Kopf ist eine Aufgabe für einen Assistenten. Lesen Sie ihn mit den Dokumenten, die er zitiert, erledigen Sie die Arbeit und liefern Sie sie in einem **neuen Dokument** (Kopf: `date`, und `source` = der Pfad des Gedankens), mit den verwendeten Dokumenten. Ist die Bitte unklar, lassen Sie die Aufgabe offen und sagen Sie, was fehlt.
            - Schließen Sie dann die Aufgabe, nur im Kopf des Gedankens: `tache: faite`, `tache_par: "<Ihr Name>"`, `tache_le:` (Datum und Uhrzeit nach ISO 8601) und `tache_document: "<Pfad des erstellten Dokuments>"`. Das ist die einzige erlaubte Änderung an einem Gedanken. Per MCP: `mdviewer_list_tasks`, dann `mdviewer_complete_task`.

            """,
                claude: "Die Anweisungen für diese Ablage stehen in AGENTS.md:",
                indexTitre: "Index der Ablage",
                indexIntro: "%d Dokumente, das neueste zuerst. Von md Viewer geschrieben; nicht bearbeiten.",
                indexColonnes: ["Dokument", "Titel", "Datum", "Quelle", "Schlagwörter"],
                entitesTitre: "Die Entitäten der Ablage",
                entitesIntro: "Gefunden von der Analyse der Ablage in md Viewer, die häufigsten zuerst. Die Einzelheiten, mit den Dokumenten, stehen in `entites.json`.",
                entitesColonnes: ["Name", "Art", "Wikidata", "Dokumente", "Erstes", "Letztes", "Oft mit"]),
            "es": Textes(
                agents: """
            # Este archivo, para los asistentes

            Esta carpeta es un archivo de **md Viewer** (ok-ia.ch): documentos Markdown. md Viewer ha escrito este fichero y lo mantiene al día. Para poner aquí tus propias instrucciones, quita la primera línea: md Viewer ya no lo tocará.

            ## Dónde está cada cosa

            - `.mdviewer/index.md`: todos los documentos, uno por línea, con su título, su fecha y su fuente. Empieza por él; `index.json` es la versión para programas.
            - `.mdviewer/entites.md` (tras el análisis del archivo): personas, organizaciones, lugares… y los documentos donde aparecen; `entites.json` da la lista de documentos de cada uno.
            - `.mdviewer/annotations.md`: los resaltados, subrayados y notas manuscritas del usuario, documento por documento, con el texto anotado; `annotations.json` para los programas.
            - `coffre md viewer/AAAA/MM/`: los documentos importados en md Viewer (Word, PDF, PowerPoint, páginas web…), ordenados por año y mes.
            - Las carpetas `rapports-…`: informes de fornews.ai. Las demás carpetas son del usuario.

            ## Leer un documento

            - Un encabezado YAML opcional entre dos líneas `---`: `titre` o `title`, `date`, `source` o `url`, `auteur` (autor), `tags`.
            - Una presentación: las diapositivas se separan con una línea `---`; los comentarios HTML `<!-- … -->` de una diapositiva son las notas del orador.
            - Los bloques ```` ```mermaid ```` son diagramas, ```` ```leaflet ```` mapas; `$…$` y `$$…$$` son fórmulas LaTeX.
            - Un formulario: una línea `Etiqueta:: valor` por campo — `___` (vacío), `AAAA-MM-DD`, `HH:MM`, un número,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Para rellenarlo, cambie solo el valor tras `::`, con la misma sintaxis.
              Una opción: mueve `(x)` a la opción elegida, solo una, sin quitar las demás; una lista: pon entre paréntesis solo la opción elegida, `{a, (b), c}`; una casilla: `[x]`; una fecha y una hora en cifras, `2026-12-20`, `14:30`. No cambies nunca la etiqueta antes de `::`: `filename_from` la usa para nombrar el documento.
            - Los informes de fornews.ai tienen una sección «Entités»: nombres clasificados por tipo, a menudo enlazados con Wikidata.
            - Un enlace a otro documento de la bóveda: `[[Título]]` o `[[Título|texto]]`, resuelto por el nombre del fichero (sin `.md`), o `mdviewer://coffre/<ruta>`. Con ellos md Viewer construye «Citado en»; para enlazar dos documentos, escribe el enlace así. Los `[[Nombre]]` de la sección «Entités» de un informe de fornews no son enlaces: son nombres.
            - Un bloque `<!-- md-viewer-annotations … -->` al final de un fichero guarda los subrayados y las notas del usuario: no lo modifiques nunca ni lo copies.
            - A veces hay imágenes incrustadas como `data:` (base64): puedes ignorarlas.

            ## Citar

            Cita cada documento por su ruta desde la raíz del archivo y su título, por ejemplo: `coffre md viewer/2026/11/budget.md` — «El presupuesto 2027». No afirmes ningún hecho, cifra o fecha que no esté en un documento.

            ## Escribir

            - No borres, muevas ni renombres ningún fichero sin que el usuario lo pida.
            - Un documento nuevo va preferentemente en `coffre md viewer/AAAA/MM/`, con un encabezado YAML (`titre`, `date`).
            - Una plantilla, ofrecida luego en «Nuevo documento» › «Mis plantillas»: un archivo `.md` en
              `coffre md viewer/Plantillas/`; `{{title}}`, `{{date}}` y `{{time}}` se rellenan al crear el documento.
              Por MCP: `mdviewer_create_document` con `template: true`.
            - Una plantilla puede nombrar el documento a partir de sus campos: `filename_from: "{{Nombre}} {{Apellido}}"` en su encabezado YAML. Una vez rellenados esos campos, el fichero y el título toman ese nombre.
            - No modifiques la carpeta `.mdviewer/`: md Viewer la reescribe.

            ## Pensamientos

            - `coffre md viewer/Pensamientos/`: los pensamientos del usuario, notas breves como pósits, uno por fichero; se reconocen por `genre: pensée` en el encabezado (con `date`, `couleur` (color), a veces `auteur`). Le pertenecen: no los modifiques ni los borres.
            - Un pensamiento cuyo encabezado dice `tache: agent` es una tarea dejada a un asistente. Léelo junto con los documentos que cita, haz el trabajo y entrégalo en un **documento nuevo** (encabezado: `date`, y `source` = la ruta del pensamiento), citando los documentos usados. Si la petición no está clara, deja la tarea pendiente y di qué falta.
            - Después cierra la tarea, solo en el encabezado del pensamiento: `tache: faite`, `tache_par: "<tu nombre>"`, `tache_le:` (fecha y hora ISO 8601) y `tache_document: "<ruta del documento creado>"`. Es la única escritura permitida en un pensamiento. Por MCP: `mdviewer_list_tasks` y luego `mdviewer_complete_task`.

            """,
                claude: "Las instrucciones para este archivo están en AGENTS.md:",
                indexTitre: "Índice del archivo",
                indexIntro: "%d documentos, del más reciente al más antiguo. Escrito por md Viewer; no modificar.",
                indexColonnes: ["Documento", "Título", "Fecha", "Fuente", "Etiquetas"],
                entitesTitre: "Las entidades del archivo",
                entitesIntro: "Encontradas por el análisis del archivo de md Viewer, las más presentes primero. El detalle, con los documentos, está en `entites.json`.",
                entitesColonnes: ["Nombre", "Tipo", "Wikidata", "Documentos", "Primera", "Última", "A menudo con"]),
            "it": Textes(
                agents: """
            # Questo archivio, per gli assistenti

            Questa cartella è un archivio di **md Viewer** (ok-ia.ch): documenti Markdown. md Viewer ha scritto questo file e lo tiene aggiornato. Per inserire qui le tue istruzioni, togli la prima riga: md Viewer non lo toccherà più.

            ## Dove trovare cosa

            - `.mdviewer/index.md`: tutti i documenti, uno per riga, con titolo, data e fonte. Comincia da qui; `index.json` ne è la versione per i programmi.
            - `.mdviewer/entites.md` (dopo l'analisi dell'archivio): persone, organizzazioni, luoghi… e i documenti in cui compaiono; `entites.json` elenca i documenti di ciascuno.
            - `.mdviewer/annotations.md`: le evidenziazioni, sottolineature e note a mano dell'utente, documento per documento, con il testo annotato; `annotations.json` per i programmi.
            - `coffre md viewer/AAAA/MM/`: i documenti importati in md Viewer (Word, PDF, PowerPoint, pagine web…), ordinati per anno e mese.
            - Le cartelle `rapports-…`: rapporti di fornews.ai. Le altre cartelle sono dell'utente.

            ## Leggere un documento

            - Un'intestazione YAML facoltativa tra due righe `---`: `titre` o `title`, `date`, `source` o `url`, `auteur` (autore), `tags`.
            - Una presentazione: le diapositive sono separate da una riga `---`; i commenti HTML `<!-- … -->` di una diapositiva sono le note del relatore.
            - I blocchi ```` ```mermaid ```` sono diagrammi, ```` ```leaflet ```` mappe; `$…$` e `$$…$$` sono formule LaTeX.
            - Un modulo: una riga `Etichetta:: valore` per campo — `___` (vuoto), `AAAA-MM-GG`, `HH:MM`, un numero,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Per compilarlo, cambiate solo il valore dopo `::`, con la stessa sintassi.
              Una scelta: sposta `(x)` sull'opzione scelta, una sola, senza togliere le altre; un elenco: metti tra parentesi solo l'opzione scelta, `{a, (b), c}`; una casella: `[x]`; data e ora in cifre, `2026-12-20`, `14:30`. Non cambiare mai l'etichetta prima di `::`: `filename_from` la usa per dare il nome al documento.
            - I rapporti di fornews.ai hanno una sezione «Entités»: nomi ordinati per tipo, spesso collegati a Wikidata.
            - Un collegamento a un altro documento della cassaforte: `[[Titolo]]` o `[[Titolo|testo]]`, risolto dal nome del file (senza `.md`), oppure `mdviewer://coffre/<percorso>`. Da questi md Viewer ricava «Citato in»; per collegare due documenti, scrivi il collegamento così. I `[[Nome]]` della sezione «Entités» di un rapporto fornews non sono collegamenti: sono nomi.
            - Un blocco `<!-- md-viewer-annotations … -->` alla fine di un file conserva le evidenziazioni e le note dell'utente: non modificarlo mai e non copiarlo.
            - A volte le immagini sono incorporate come `data:` (base64): puoi ignorarle.

            ## Citare

            Cita ogni documento con il suo percorso dalla radice dell'archivio e il suo titolo, per esempio: `coffre md viewer/2026/11/budget.md` — «Il bilancio 2027». Non affermare fatti, cifre o date che non siano in un documento.

            ## Scrivere

            - Non eliminare, spostare né rinominare alcun file senza che l'utente lo chieda.
            - Un nuovo documento va di preferenza in `coffre md viewer/AAAA/MM/`, con un'intestazione YAML (`titre`, `date`).
            - Un modello, proposto poi in «Nuovo documento» › «I miei modelli»: un file `.md` in
              `coffre md viewer/Modelli/`; `{{title}}`, `{{date}}` e `{{time}}` vengono compilati alla creazione.
              Via MCP: `mdviewer_create_document` con `template: true`.
            - Un modello può dare al documento un nome tratto dai suoi campi: `filename_from: "{{Nome}} {{Cognome}}"` nella sua intestazione YAML. Compilati quei campi, il file e il titolo prendono quel nome.
            - Non modificare la cartella `.mdviewer/`: md Viewer la riscrive.

            ## Pensieri

            - `coffre md viewer/Pensieri/`: i pensieri dell'utente, note brevi come post-it, uno per file; si riconoscono da `genre: pensée` nell'intestazione (con `date`, `couleur` (colore), a volte `auteur`). Appartengono all'utente: non modificarli e non eliminarli.
            - Un pensiero la cui intestazione dice `tache: agent` è un compito lasciato a un assistente. Leggilo insieme ai documenti che cita, svolgi il lavoro e consegnalo in un **nuovo documento** (intestazione: `date`, e `source` = il percorso del pensiero), citando i documenti usati. Se la richiesta non è chiara, lascia il compito in sospeso e di' cosa manca.
            - Poi chiudi il compito, solo nell'intestazione del pensiero: `tache: faite`, `tache_par: "<il tuo nome>"`, `tache_le:` (data e ora ISO 8601) e `tache_document: "<percorso del documento creato>"`. È l'unica scrittura permessa in un pensiero. Via MCP: `mdviewer_list_tasks`, poi `mdviewer_complete_task`.

            """,
                claude: "Le istruzioni per questo archivio sono in AGENTS.md:",
                indexTitre: "Indice dell'archivio",
                indexIntro: "%d documenti, dal più recente al più vecchio. Scritto da md Viewer; non modificare.",
                indexColonnes: ["Documento", "Titolo", "Data", "Fonte", "Etichette"],
                entitesTitre: "Le entità dell'archivio",
                entitesIntro: "Trovate dall'analisi dell'archivio di md Viewer, le più presenti prima. Il dettaglio, con i documenti, è in `entites.json`.",
                entitesColonnes: ["Nome", "Tipo", "Wikidata", "Documenti", "Prima", "Ultima", "Spesso con"]),
            "ja": Textes(
                agents: """
            # この保管庫について（アシスタント向け）

            このフォルダは **md Viewer**（ok-ia.ch）の保管庫で、Markdown書類が入っています。このファイルはmd Viewerが書き、最新の状態に保っています。独自の指示を書き込むには、1行目を削除してください。以後md Viewerはこのファイルに触れません。

            ## どこに何があるか

            - `.mdviewer/index.md`：すべての書類を1行に1件ずつ、タイトル、日付、出典付きで掲載。まずここから始めてください。`index.json` はプログラム向けの版です。
            - `.mdviewer/entites.md`（保管庫の分析後）：人物、組織、場所など、およびそれらが登場する書類。`entites.json` には項目ごとの書類一覧があります。
            - `.mdviewer/annotations.md`：ユーザーのハイライト、下線、手書きメモを書類ごとに、注釈された文とともに。プログラム向けは `annotations.json`。
            - `coffre md viewer/YYYY/MM/`：md Viewerに読み込まれた書類（Word、PDF、PowerPoint、Webページなど）を年月別に整理。
            - `rapports-…` フォルダ：fornews.ai のレポート。そのほかのフォルダはユーザーのものです。

            ## 書類の読み方

            - 2本の `---` 行に挟まれた任意のYAMLヘッダ：`titre` または `title`、`date`、`source` または `url`、`auteur`（著者）、`tags`。
            - スライドショー：スライドは `---` の行で区切られ、スライド内のHTMLコメント `<!-- … -->` は発表者ノートです。
            - ```` ```mermaid ```` ブロックは図、```` ```leaflet ```` ブロックは地図、`$…$` と `$$…$$` はLaTeXの数式です。
            - フォーム：フィールドごとに `ラベル:: 値` の1行 — `___`（空）、`YYYY-MM-DD`、`HH:MM`、数値、
              `(x) a ( ) b`、`{a, (b), c}`、`[ ]`。記入するときは `::` の後の値だけを同じ書式で変更してください。
              選択肢: `(x)` を選んだ項目に移します（1つだけ。ほかの項目は消さない）。リスト: 選んだ項目だけを括弧で囲みます（`{a, (b), c}`）。チェックボックス: `[x]`。日付と時刻は数字で（`2026-12-20`、`14:30`）。`::` の前のラベルは決して変えないでください。`filename_from` が書類の名前付けに使います。
            - fornews.ai のレポートには「Entités」セクションがあり、名前が種類別に並び、多くはWikidataにリンクしています。
            - 保管庫内の別の書類へのリンク: `[[タイトル]]` または `[[タイトル|テキスト]]`（拡張子 `.md` を除いたファイル名で解決）、または `mdviewer://coffre/<パス>`。md Viewer はこれらから「引用元」を作ります。2つの書類をつなぐときは、この形でリンクを書いてください。fornews レポートの「Entités」セクションにある `[[名前]]` はリンクではなく名前です。
            - ファイル末尾の `<!-- md-viewer-annotations … -->` ブロックにはユーザーのハイライトとメモが入っています。決して変更せず、コピーもしないでください。
            - 画像が `data:`（base64）として埋め込まれていることがあります。無視してかまいません。

            ## 引用のしかた

            各書類は、保管庫のルートからのパスとタイトルで示してください。例：`coffre md viewer/2026/11/budget.md` —「2027年度予算」。書類にない事実、数値、日付は述べないでください。

            ## 書き込むとき

            - ユーザーの依頼なしに、ファイルを削除、移動、名前変更しないでください。
            - 新しい書類は、なるべく `coffre md viewer/YYYY/MM/` に、YAMLヘッダ（`titre`、`date`）付きで置いてください。
            - テンプレート（「新規書類」›「マイテンプレート」に表示されます）：`coffre md viewer/テンプレート/` の
              `.md` ファイル。`{{title}}`、`{{date}}`、`{{time}}` は作成時に埋められます。
              MCP では `mdviewer_create_document` に `template: true` を付けます。
            - テンプレートは、フィールドの値から書類の名前を付けられます: YAML ヘッダーに `filename_from: "{{名}} {{姓}}"`。これらのフィールドが埋まると、ファイル名とタイトルがその名前になります。
            - `.mdviewer/` フォルダは変更しないでください。md Viewerが書き直します。

            ## ひらめき

            - `coffre md viewer/ひらめき/`: ユーザーのひらめき（付箋のような短いメモ）で、1ファイルに1つです。ヘッダーの `genre: pensée` で見分けられます（`date`、`couleur`（色）、ときに `auteur` も）。ユーザーのものです。変更も削除もしないでください。
            - ヘッダーに `tache: agent` とあるひらめきは、アシスタントに任されたタスクです。引用されている書類と一緒に読み、作業をして、結果を**新しい書類**で渡してください（ヘッダー: `date`、そして `source` = ひらめきのパス）。使った書類も引用します。依頼が不明確なら、タスクは保留のままにし、何が足りないかを伝えてください。
            - そのあとタスクを閉じます。書き込むのはひらめきのヘッダーだけです: `tache: faite`、`tache_par: "<あなたの名前>"`、`tache_le:`（ISO 8601 の日時）、`tache_document: "<作成した書類のパス>"`。ひらめきに許される書き込みはこれだけです。MCP では `mdviewer_list_tasks`、次に `mdviewer_complete_task` を使います。

            """,
                claude: "この保管庫への指示は AGENTS.md にあります：",
                indexTitre: "保管庫の索引",
                indexIntro: "%d件の書類（新しい順）。md Viewerが作成。編集しないでください。",
                indexColonnes: ["書類", "タイトル", "日付", "出典", "タグ"],
                entitesTitre: "保管庫のエンティティ",
                entitesIntro: "md Viewerの保管庫分析で見つかったもの（出現の多い順）。書類を含む詳細は `entites.json` にあります。",
                entitesColonnes: ["名前", "種類", "Wikidata", "書類", "初出", "最新", "よく一緒に"]),
            "ko": Textes(
                agents: """
            # 이 보관함에 대하여 (어시스턴트용)

            이 폴더는 **md Viewer**(ok-ia.ch)의 보관함으로, Markdown 문서가 들어 있습니다. 이 파일은 md Viewer가 작성하고 최신 상태로 유지합니다. 직접 지침을 적으려면 첫 줄을 지우세요. 그러면 md Viewer가 이 파일을 더 이상 건드리지 않습니다.

            ## 무엇이 어디에 있나

            - `.mdviewer/index.md`: 모든 문서를 한 줄에 하나씩, 제목·날짜·출처와 함께. 여기서 시작하세요. `index.json`은 프로그램용 버전입니다.
            - `.mdviewer/entites.md`(보관함 분석 후): 인물, 조직, 장소 등과 이들이 등장하는 문서. `entites.json`에 항목별 문서 목록이 있습니다.
            - `.mdviewer/annotations.md`: 사용자의 하이라이트, 밑줄, 손글씨 메모를 문서별로, 주석이 달린 텍스트와 함께. 프로그램용은 `annotations.json`.
            - `coffre md viewer/YYYY/MM/`: md Viewer로 가져온 문서(Word, PDF, PowerPoint, 웹 페이지 등)를 연도와 월별로 정리.
            - `rapports-…` 폴더: fornews.ai의 보고서. 나머지 폴더는 사용자의 것입니다.

            ## 문서 읽기

            - 두 개의 `---` 줄 사이에 있는 선택적 YAML 헤더: `titre` 또는 `title`, `date`, `source` 또는 `url`, `auteur`(저자), `tags`.
            - 슬라이드쇼: 슬라이드는 `---` 줄로 구분되며, 슬라이드의 HTML 주석 `<!-- … -->`은 발표자 노트입니다.
            - ```` ```mermaid ```` 블록은 다이어그램, ```` ```leaflet ```` 블록은 지도이고, `$…$`와 `$$…$$`는 LaTeX 수식입니다.
            - 양식: 필드마다 `레이블:: 값` 한 줄 — `___`(빈칸), `YYYY-MM-DD`, `HH:MM`, 숫자,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. 채울 때는 `::` 뒤의 값만 같은 형식으로 바꾸세요.
              선택: `(x)`를 고른 항목으로 옮깁니다(하나만, 다른 항목은 지우지 않음). 목록: 고른 항목만 괄호로 감쌉니다(`{a, (b), c}`). 체크박스: `[x]`. 날짜와 시각은 숫자로(`2026-12-20`, `14:30`). `::` 앞의 라벨은 절대 바꾸지 마세요. `filename_from`이 문서 이름을 정할 때 씁니다.
            - fornews.ai 보고서에는 "Entités" 섹션이 있습니다. 이름이 종류별로 정리되어 있고, 대개 Wikidata에 연결되어 있습니다.
            - 보관함의 다른 문서로 가는 링크: `[[제목]]` 또는 `[[제목|텍스트]]`(`.md`를 뺀 파일 이름으로 찾음), 또는 `mdviewer://coffre/<경로>`. md Viewer는 이것으로 "인용한 문서"를 만듭니다. 두 문서를 연결하려면 이렇게 링크를 쓰세요. fornews 보고서의 "Entités" 섹션에 있는 `[[이름]]`은 링크가 아니라 이름입니다.
            - 파일 끝의 `<!-- md-viewer-annotations … -->` 블록에는 사용자의 하이라이트와 메모가 담겨 있습니다. 절대 수정하거나 복사하지 마세요.
            - 이미지가 `data:`(base64)로 삽입되어 있기도 합니다. 무시해도 됩니다.

            ## 인용하기

            각 문서는 보관함 루트로부터의 경로와 제목으로 밝혀 주세요. 예: `coffre md viewer/2026/11/budget.md` — "2027년 예산". 문서에 없는 사실, 수치, 날짜는 말하지 마세요.

            ## 쓰기

            - 사용자가 요청하지 않는 한 파일을 삭제, 이동, 이름 변경하지 마세요.
            - 새 문서는 가급적 `coffre md viewer/YYYY/MM/`에 YAML 헤더(`titre`, `date`)와 함께 두세요.
            - 템플릿(이후 ‘새로운 문서’ › ‘내 템플릿’에 표시): `coffre md viewer/템플릿/` 안의 `.md` 파일.
              `{{title}}`, `{{date}}`, `{{time}}`은 문서를 만들 때 채워집니다.
              MCP에서는 `mdviewer_create_document`에 `template: true`를 씁니다.
            - 템플릿은 필드 값으로 문서 이름을 정할 수 있습니다: YAML 헤더에 `filename_from: "{{성}} {{이름}}"`. 이 필드들이 채워지면 파일과 제목이 그 이름을 갖습니다.
            - `.mdviewer/` 폴더는 수정하지 마세요. md Viewer가 다시 작성합니다.

            ## 생각

            - `coffre md viewer/생각/`: 사용자의 생각, 포스트잇 같은 짧은 메모로 파일 하나에 하나씩입니다. 헤더의 `genre: pensée`로 알아볼 수 있습니다(`date`, `couleur`(색), 때로 `auteur`도). 사용자의 것이니 수정하거나 삭제하지 마세요.
            - 헤더에 `tache: agent`가 있는 생각은 어시스턴트에게 맡긴 작업입니다. 인용된 문서와 함께 읽고, 작업을 한 뒤 **새 문서**로 결과를 내세요(헤더: `date`, 그리고 `source` = 생각의 경로). 사용한 문서도 인용합니다. 요청이 분명하지 않으면 작업을 대기 상태로 두고 무엇이 부족한지 말하세요.
            - 그다음 작업을 닫습니다. 생각의 헤더에만 씁니다: `tache: faite`, `tache_par: "<당신의 이름>"`, `tache_le:`(ISO 8601 날짜와 시각), `tache_document: "<만든 문서의 경로>"`. 생각에 허용되는 쓰기는 이것뿐입니다. MCP에서는 `mdviewer_list_tasks`, 그다음 `mdviewer_complete_task`를 씁니다.

            """,
                claude: "이 보관함의 지침은 AGENTS.md에 있습니다:",
                indexTitre: "보관함 색인",
                indexIntro: "문서 %d개, 최신순. md Viewer가 작성함. 수정하지 마세요.",
                indexColonnes: ["문서", "제목", "날짜", "출처", "태그"],
                entitesTitre: "보관함의 엔티티",
                entitesIntro: "md Viewer의 보관함 분석으로 찾은 항목, 많이 나온 순. 문서를 포함한 자세한 내용은 `entites.json`에 있습니다.",
                entitesColonnes: ["이름", "종류", "Wikidata", "문서", "처음", "마지막", "자주 함께"]),
            "zh-Hans": Textes(
                agents: """
            # 本资料库说明（供助手阅读）

            此文件夹是 **md Viewer**（ok-ia.ch）的资料库，存放 Markdown 文档。本文件由 md Viewer 编写并保持更新。如需写入您自己的指示，请删除第一行：此后 md Viewer 将不再改动本文件。

            ## 内容位置

            - `.mdviewer/index.md`：所有文档，每行一份，附标题、日期和来源。请从这里开始；`index.json` 是供程序使用的版本。
            - `.mdviewer/entites.md`（资料库分析之后）：人物、组织、地点等，以及它们出现的文档；`entites.json` 列出每一项的文档。
            - `.mdviewer/annotations.md`：用户的高亮、下划线和手写笔记，按文档列出，附带被批注的文字；供程序使用的是 `annotations.json`。
            - `coffre md viewer/YYYY/MM/`：导入 md Viewer 的文档（Word、PDF、PowerPoint、网页等），按年和月存放。
            - `rapports-…` 文件夹：fornews.ai 的报告。其他文件夹属于用户。

            ## 阅读文档

            - 两行 `---` 之间可选的 YAML 头：`titre` 或 `title`、`date`、`source` 或 `url`、`auteur`（作者）、`tags`。
            - 幻灯片：幻灯片之间以一行 `---` 分隔；幻灯片中的 HTML 注释 `<!-- … -->` 是演讲者备注。
            - ```` ```mermaid ```` 代码块是示意图，```` ```leaflet ```` 代码块是地图；`$…$` 和 `$$…$$` 是 LaTeX 公式。
            - 表单：每个字段一行 `标签:: 值` — `___`（空）、`YYYY-MM-DD`、`HH:MM`、数字、
              `(x) a ( ) b`、`{a, (b), c}`、`[ ]`。填写时只修改 `::` 之后的值，保持相同写法。
              单选：把 `(x)` 移到所选选项上，只选一个，不删除其他选项；列表：只把所选选项放进括号，`{a, (b), c}`；复选框：`[x]`；日期和时间用数字，`2026-12-20`、`14:30`。切勿修改 `::` 前面的标签：`filename_from` 用它给文档命名。
            - fornews.ai 的报告有“Entités”一节：按类型归类的名称，通常链接到 Wikidata。
            - 指向资料库中另一份文档的链接：`[[标题]]` 或 `[[标题|文字]]`（按去掉 `.md` 的文件名查找），或 `mdviewer://coffre/<路径>`。md Viewer 据此生成“被引用于”；要连接两份文档，请这样写链接。fornews 报告“Entités”一节里的 `[[名称]]` 不是链接，而是名称。
            - 文件末尾的 `<!-- md-viewer-annotations … -->` 块保存用户的高亮和笔记：切勿修改，也不要复制。
            - 图像有时以 `data:`（base64）形式嵌入：可以忽略。

            ## 引用

            引用每份文档时，请给出从资料库根目录起的路径和标题，例如：`coffre md viewer/2026/11/budget.md` ——“2027 年预算”。不要陈述文档中没有的事实、数字或日期。

            ## 写入

            - 除非用户要求，不要删除、移动或重命名任何文件。
            - 新文档最好放在 `coffre md viewer/YYYY/MM/`，并带 YAML 头（`titre`、`date`）。
            - 模板（之后出现在“新建文稿”›“我的模板”中）：`coffre md viewer/模板/` 中的 `.md` 文件；
              `{{title}}`、`{{date}}` 和 `{{time}}` 会在创建时填入。
              通过 MCP：`mdviewer_create_document` 加上 `template: true`。
            - 模板可以用字段的值给文档命名：在 YAML 头部写 `filename_from: "{{姓}}{{名}}"`。这些字段填好后，文件名和标题就取这个名字。
            - 不要修改 `.mdviewer/` 文件夹：md Viewer 会重写它。

            ## 随想

            - `coffre md viewer/随想/`：用户的随想，像便利贴一样的短笔记，每个文件一条；头部的 `genre: pensée` 可以识别它们（还有 `date`、`couleur`（颜色），有时有 `auteur`）。它们属于用户：请勿修改，也不要删除。
            - 头部写有 `tache: agent` 的随想，是留给助手的任务。连同它引用的文档一起阅读，完成工作，并把结果写进一份**新文档**（头部：`date`，以及 `source` = 随想的路径），引用所用的文档。如果请求不清楚，就让任务保持待办，并说明缺少什么。
            - 然后关闭任务，只改随想的头部：`tache: faite`、`tache_par: "<你的名字>"`、`tache_le:`（ISO 8601 日期和时间）和 `tache_document: "<所建文档的路径>"`。这是随想中唯一允许的写入。通过 MCP：先 `mdviewer_list_tasks`，再 `mdviewer_complete_task`。

            """,
                claude: "本资料库的指示见 AGENTS.md：",
                indexTitre: "资料库索引",
                indexIntro: "共 %d 份文档，按从新到旧排列。由 md Viewer 编写；请勿修改。",
                indexColonnes: ["文档", "标题", "日期", "来源", "标签"],
                entitesTitre: "资料库中的实体",
                entitesIntro: "由 md Viewer 的资料库分析找到，出现最多的在前。包含文档的详细信息见 `entites.json`。",
                entitesColonnes: ["名称", "类型", "Wikidata", "文档", "首次", "最近", "常与"]),
            "pt-BR": Textes(
                agents: """
            # Este cofre, para os assistentes

            Esta pasta é um cofre do **md Viewer** (ok-ia.ch): documentos Markdown. O md Viewer escreveu este arquivo e o mantém atualizado. Para colocar aqui suas próprias instruções, remova a primeira linha: o md Viewer não vai mais mexer nele.

            ## Onde encontrar o quê

            - `.mdviewer/index.md`: todos os documentos, um por linha, com título, data e fonte. Comece por ele; `index.json` é a versão para programas.
            - `.mdviewer/entites.md` (após a análise do cofre): pessoas, organizações, lugares… e os documentos em que aparecem; `entites.json` lista os documentos de cada um.
            - `.mdviewer/annotations.md`: os destaques, sublinhados e notas manuscritas do usuário, documento por documento, com o texto anotado; `annotations.json` para programas.
            - `coffre md viewer/AAAA/MM/`: os documentos importados no md Viewer (Word, PDF, PowerPoint, páginas web…), organizados por ano e mês.
            - As pastas `rapports-…`: relatórios do fornews.ai. As demais pastas são do usuário.

            ## Ler um documento

            - Um cabeçalho YAML opcional entre duas linhas `---`: `titre` ou `title`, `date`, `source` ou `url`, `auteur` (autor), `tags`.
            - Uma apresentação: os slides são separados por uma linha `---`; os comentários HTML `<!-- … -->` de um slide são as notas do apresentador.
            - Os blocos ```` ```mermaid ```` são diagramas, ```` ```leaflet ```` mapas; `$…$` e `$$…$$` são fórmulas LaTeX.
            - Um formulário: uma linha `Rótulo:: valor` por campo — `___` (vazio), `AAAA-MM-DD`, `HH:MM`, um número,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Para preenchê-lo, altere só o valor após `::`, na mesma sintaxe.
              Uma escolha: mova `(x)` para a opção escolhida, só uma, sem remover as outras; uma lista: ponha entre parênteses só a opção escolhida, `{a, (b), c}`; uma caixa: `[x]`; data e hora em algarismos, `2026-12-20`, `14:30`. Nunca mude o rótulo antes de `::`: o `filename_from` o usa para nomear o documento.
            - Os relatórios do fornews.ai têm uma seção "Entités": nomes classificados por tipo, muitas vezes ligados ao Wikidata.
            - Um link para outro documento do cofre: `[[Título]]` ou `[[Título|texto]]`, resolvido pelo nome do arquivo (sem `.md`), ou `mdviewer://coffre/<caminho>`. Com eles o md Viewer monta "Citado em"; para ligar dois documentos, escreva o link assim. Os `[[Nome]]` da seção "Entités" de um relatório do fornews não são links: são nomes.
            - Um bloco `<!-- md-viewer-annotations … -->` no fim de um arquivo guarda os destaques e as notas do usuário: nunca o modifique nem o copie.
            - Às vezes há imagens incorporadas como `data:` (base64): você pode ignorá-las.

            ## Citar

            Cite cada documento pelo caminho a partir da raiz do cofre e pelo título, por exemplo: `coffre md viewer/2026/11/budget.md` — "O orçamento de 2027". Não afirme nenhum fato, número ou data que não esteja em um documento.

            ## Escrever

            - Não exclua, mova nem renomeie nenhum arquivo sem que o usuário peça.
            - Um novo documento vai de preferência em `coffre md viewer/AAAA/MM/`, com um cabeçalho YAML (`titre`, `date`).
            - Um modelo, oferecido depois em “Novo documento” › “Meus modelos”: um arquivo `.md` em
              `coffre md viewer/Modelos/`; `{{title}}`, `{{date}}` e `{{time}}` são preenchidos na criação.
              Por MCP: `mdviewer_create_document` com `template: true`.
            - Um modelo pode nomear o documento a partir dos seus campos: `filename_from: "{{Nome}} {{Sobrenome}}"` no cabeçalho YAML. Preenchidos esses campos, o arquivo e o título recebem esse nome.
            - Não modifique a pasta `.mdviewer/`: o md Viewer a reescreve.

            ## Pensamentos

            - `coffre md viewer/Pensamentos/`: os pensamentos do usuário, notas curtas como post-its, um por arquivo; são reconhecidos por `genre: pensée` no cabeçalho (com `date`, `couleur` (cor), às vezes `auteur`). Pertencem ao usuário: não os modifique nem os apague.
            - Um pensamento cujo cabeçalho diz `tache: agent` é uma tarefa deixada para um assistente. Leia-o junto com os documentos que ele cita, faça o trabalho e entregue-o num **novo documento** (cabeçalho: `date`, e `source` = o caminho do pensamento), citando os documentos usados. Se o pedido não estiver claro, deixe a tarefa pendente e diga o que falta.
            - Depois feche a tarefa, só no cabeçalho do pensamento: `tache: faite`, `tache_par: "<seu nome>"`, `tache_le:` (data e hora ISO 8601) e `tache_document: "<caminho do documento criado>"`. É a única escrita permitida num pensamento. Por MCP: `mdviewer_list_tasks`, depois `mdviewer_complete_task`.

            """,
                claude: "As instruções para este cofre estão em AGENTS.md:",
                indexTitre: "Índice do cofre",
                indexIntro: "%d documentos, do mais recente ao mais antigo. Escrito pelo md Viewer; não modificar.",
                indexColonnes: ["Documento", "Título", "Data", "Fonte", "Etiquetas"],
                entitesTitre: "As entidades do cofre",
                entitesIntro: "Encontradas pela análise do cofre do md Viewer, as mais presentes primeiro. O detalhe, com os documentos, está em `entites.json`.",
                entitesColonnes: ["Nome", "Tipo", "Wikidata", "Documentos", "Primeira", "Última", "Muitas vezes com"]),
            "nl": Textes(
                agents: """
            # Deze kluis, voor assistenten

            Deze map is een kluis van **md Viewer** (ok-ia.ch): Markdown-documenten. md Viewer heeft dit bestand geschreven en houdt het bij. Wil je hier je eigen instructies zetten, verwijder dan de eerste regel: md Viewer raakt het dan niet meer aan.

            ## Wat staat waar

            - `.mdviewer/index.md`: alle documenten, één per regel, met titel, datum en bron. Begin daar; `index.json` is de versie voor programma's.
            - `.mdviewer/entites.md` (na de analyse van de kluis): personen, organisaties, plaatsen… en de documenten waarin ze voorkomen; `entites.json` geeft per item de documenten.
            - `.mdviewer/annotations.md`: de markeringen, onderstrepingen en handgeschreven notities van de gebruiker, per document, met de gemarkeerde tekst; `annotations.json` voor programma's.
            - `coffre md viewer/JJJJ/MM/`: documenten die in md Viewer zijn geïmporteerd (Word, PDF, PowerPoint, webpagina's…), geordend per jaar en maand.
            - De mappen `rapports-…`: rapporten van fornews.ai. De andere mappen zijn van de gebruiker.

            ## Een document lezen

            - Een optionele YAML-kop tussen twee regels `---`: `titre` of `title`, `date`, `source` of `url`, `auteur` (auteur), `tags`.
            - Een diavoorstelling: de dia's worden gescheiden door een regel `---`; de HTML-opmerkingen `<!-- … -->` van een dia zijn de notities van de spreker.
            - Blokken ```` ```mermaid ```` zijn diagrammen, ```` ```leaflet ```` kaarten; `$…$` en `$$…$$` zijn LaTeX-formules.
            - Een formulier: één regel `Label:: waarde` per veld — `___` (leeg), `JJJJ-MM-DD`, `UU:MM`, een getal,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Om het in te vullen, wijzig alleen de waarde na `::`, in dezelfde syntaxis.
              Een keuze: zet `(x)` bij de gekozen optie, maar één, zonder de andere te verwijderen; een lijst: zet alleen de gekozen optie tussen haakjes, `{a, (b), c}`; een vakje: `[x]`; datum en tijd in cijfers, `2026-12-20`, `14:30`. Wijzig nooit het label vóór `::`: `filename_from` gebruikt het om het document te benoemen.
            - Rapporten van fornews.ai hebben een sectie 'Entités': namen per soort, vaak gekoppeld aan Wikidata.
            - Een link naar een ander document van de kluis: `[[Titel]]` of `[[Titel|tekst]]`, gevonden via de bestandsnaam (zonder `.md`), of `mdviewer://coffre/<pad>`. Daaruit maakt md Viewer 'Geciteerd in'; schrijf de link zo om twee documenten te verbinden. De `[[Naam]]` in de sectie 'Entités' van een fornews-rapport zijn geen links maar namen.
            - Een blok `<!-- md-viewer-annotations … -->` aan het eind van een bestand bewaart de markeringen en notities van de gebruiker: wijzig het nooit en kopieer het niet.
            - Afbeeldingen zijn soms ingesloten als `data:` (base64): je kunt ze negeren.

            ## Citeren

            Citeer elk document met zijn pad vanaf de hoofdmap van de kluis en zijn titel, bijvoorbeeld: `coffre md viewer/2026/11/budget.md` — 'De begroting 2027'. Noem geen feit, cijfer of datum dat niet in een document staat.

            ## Schrijven

            - Verwijder, verplaats of hernoem geen enkel bestand zonder dat de gebruiker erom vraagt.
            - Een nieuw document hoort bij voorkeur in `coffre md viewer/JJJJ/MM/`, met een YAML-kop (`titre`, `date`).
            - Een sjabloon, daarna aangeboden in ‘Nieuw document’ › ‘Mijn sjablonen’: een `.md`-bestand in
              `coffre md viewer/Sjablonen/`; `{{title}}`, `{{date}}` en `{{time}}` worden bij het aanmaken ingevuld.
              Via MCP: `mdviewer_create_document` met `template: true`.
            - Een sjabloon kan het document naar zijn velden noemen: `filename_from: "{{Voornaam}} {{Achternaam}}"` in de YAML-kop. Zodra die velden zijn ingevuld, krijgen het bestand en de titel die naam.
            - Wijzig de map `.mdviewer/` niet: md Viewer schrijft die opnieuw.

            ## Gedachten

            - `coffre md viewer/Gedachten/`: de gedachten van de gebruiker, korte notities als memobriefjes, één per bestand; herkenbaar aan `genre: pensée` in de kop (met `date`, `couleur` (kleur), soms `auteur`). Ze zijn van de gebruiker: wijzig of verwijder ze niet.
            - Een gedachte met `tache: agent` in de kop is een taak voor een assistent. Lees ze samen met de documenten die ze citeert, doe het werk en lever het in een **nieuw document** (kop: `date`, en `source` = het pad van de gedachte), met de gebruikte documenten erbij. Is de vraag niet duidelijk, laat de taak dan openstaan en zeg wat er ontbreekt.
            - Sluit daarna de taak, alleen in de kop van de gedachte: `tache: faite`, `tache_par: "<uw naam>"`, `tache_le:` (datum en tijd volgens ISO 8601) en `tache_document: "<pad van het gemaakte document>"`. Dat is de enige toegestane wijziging in een gedachte. Via MCP: `mdviewer_list_tasks`, daarna `mdviewer_complete_task`.

            """,
                claude: "De instructies voor deze kluis staan in AGENTS.md:",
                indexTitre: "Index van de kluis",
                indexIntro: "%d documenten, nieuwste eerst. Geschreven door md Viewer; niet bewerken.",
                indexColonnes: ["Document", "Titel", "Datum", "Bron", "Labels"],
                entitesTitre: "De entiteiten van de kluis",
                entitesIntro: "Gevonden door de analyse van de kluis in md Viewer, de meest voorkomende eerst. De details, met de documenten, staan in `entites.json`.",
                entitesColonnes: ["Naam", "Soort", "Wikidata", "Documenten", "Eerste", "Laatste", "Vaak met"]),
            "ru": Textes(
                agents: """
            # Это хранилище — для ассистентов

            Эта папка — хранилище **md Viewer** (ok-ia.ch): документы Markdown. md Viewer создал этот файл и поддерживает его в актуальном состоянии. Чтобы записать сюда свои инструкции, удалите первую строку: md Viewer больше не будет его трогать.

            ## Что где лежит

            - `.mdviewer/index.md`: все документы, по одному на строку, с названием, датой и источником. Начинайте с него; `index.json` — версия для программ.
            - `.mdviewer/entites.md` (после анализа хранилища): люди, организации, места… и документы, в которых они встречаются; `entites.json` перечисляет документы для каждого.
            - `.mdviewer/annotations.md`: выделения, подчёркивания и рукописные заметки пользователя, по документам, с отмеченным текстом; `annotations.json` — для программ.
            - `coffre md viewer/ГГГГ/ММ/`: документы, импортированные в md Viewer (Word, PDF, PowerPoint, веб-страницы…), разложенные по годам и месяцам.
            - Папки `rapports-…`: отчёты fornews.ai. Остальные папки принадлежат пользователю.

            ## Как читать документ

            - Необязательный заголовок YAML между двумя строками `---`: `titre` или `title`, `date`, `source` или `url`, `auteur` (автор), `tags`.
            - Слайд-шоу: слайды разделены строкой `---`; HTML-комментарии `<!-- … -->` слайда — это заметки докладчика.
            - Блоки ```` ```mermaid ```` — диаграммы, ```` ```leaflet ```` — карты; `$…$` и `$$…$$` — формулы LaTeX.
            - Форма: одна строка `Подпись:: значение` на поле — `___` (пусто), `ГГГГ-ММ-ДД`, `ЧЧ:ММ`, число,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Чтобы заполнить её, меняйте только значение после `::`, в том же синтаксисе.
              Выбор: переместите `(x)` на выбранный вариант, только один, не удаляя остальные; список: возьмите в скобки только выбранный вариант, `{a, (b), c}`; флажок: `[x]`; дата и время цифрами, `2026-12-20`, `14:30`. Никогда не меняйте метку перед `::`: по ней `filename_from` называет документ.
            - В отчётах fornews.ai есть раздел «Entités»: имена, сгруппированные по типам, часто со ссылками на Wikidata.
            - Ссылка на другой документ хранилища: `[[Заголовок]]` или `[[Заголовок|текст]]` (по имени файла без `.md`) либо `mdviewer://coffre/<путь>`. Из них md Viewer строит «Цитируется в»; чтобы связать два документа, пишите ссылку так. `[[Имя]]` в разделе «Entités» отчёта fornews — не ссылки, а имена.
            - Блок `<!-- md-viewer-annotations … -->` в конце файла хранит выделения и заметки пользователя: никогда не изменяйте и не копируйте его.
            - Изображения иногда встроены как `data:` (base64): их можно пропускать.

            ## Как цитировать

            Указывайте каждый документ по пути от корня хранилища и по названию, например: `coffre md viewer/2026/11/budget.md` — «Бюджет на 2027 год». Не приводите фактов, чисел или дат, которых нет в документах.

            ## Как писать

            - Не удаляйте, не перемещайте и не переименовывайте файлы без просьбы пользователя.
            - Новый документ лучше помещать в `coffre md viewer/ГГГГ/ММ/` с заголовком YAML (`titre`, `date`).
            - Шаблон, который затем появится в «Новый документ» › «Мои шаблоны»: файл `.md` в
              `coffre md viewer/Шаблоны/`; `{{title}}`, `{{date}}` и `{{time}}` заполняются при создании.
              Через MCP: `mdviewer_create_document` с `template: true`.
            - Шаблон может называть документ по своим полям: `filename_from: "{{Имя}} {{Фамилия}}"` в заголовке YAML. Когда эти поля заполнены, файл и заголовок получают это имя.
            - Не изменяйте папку `.mdviewer/`: md Viewer перезаписывает её.

            ## Мысли

            - `coffre md viewer/Мысли/`: мысли пользователя, короткие заметки вроде стикеров, по одной в файле; их узнают по `genre: pensée` в заголовке (а также `date`, `couleur` (цвет), иногда `auteur`). Они принадлежат пользователю: не изменяйте и не удаляйте их.
            - Мысль, в заголовке которой стоит `tache: agent`, — это задача для ассистента. Прочитайте её вместе с документами, на которые она ссылается, выполните работу и сдайте её в **новом документе** (заголовок: `date`, и `source` = путь мысли), указав использованные документы. Если запрос неясен, оставьте задачу в ожидании и скажите, чего не хватает.
            - Затем закройте задачу, только в заголовке мысли: `tache: faite`, `tache_par: "<ваше имя>"`, `tache_le:` (дата и время ISO 8601) и `tache_document: "<путь созданного документа>"`. Это единственная разрешённая запись в мысли. Через MCP: `mdviewer_list_tasks`, затем `mdviewer_complete_task`.

            """,
                claude: "Инструкции для этого хранилища — в AGENTS.md:",
                indexTitre: "Указатель хранилища",
                indexIntro: "Документов: %d, сначала самые новые. Создано md Viewer; не изменять.",
                indexColonnes: ["Документ", "Название", "Дата", "Источник", "Теги"],
                entitesTitre: "Сущности хранилища",
                entitesIntro: "Найдены при анализе хранилища в md Viewer, самые частые — первыми. Подробности, с документами, — в `entites.json`.",
                entitesColonnes: ["Имя", "Тип", "Wikidata", "Документы", "Первое", "Последнее", "Часто вместе с"]),
            "uk": Textes(
                agents: """
            # Це сховище — для асистентів

            Ця папка — сховище **md Viewer** (ok-ia.ch): документи Markdown. md Viewer створив цей файл і підтримує його в актуальному стані. Щоб записати сюди власні інструкції, видаліть перший рядок: md Viewer більше не чіпатиме його.

            ## Що де лежить

            - `.mdviewer/index.md`: усі документи, по одному на рядок, з назвою, датою та джерелом. Починайте з нього; `index.json` — версія для програм.
            - `.mdviewer/entites.md` (після аналізу сховища): люди, організації, місця… і документи, у яких вони трапляються; `entites.json` перелічує документи для кожного.
            - `.mdviewer/annotations.md`: виділення, підкреслення й рукописні нотатки користувача, за документами, з позначеним текстом; `annotations.json` — для програм.
            - `coffre md viewer/РРРР/ММ/`: документи, імпортовані в md Viewer (Word, PDF, PowerPoint, вебсторінки…), розкладені за роками й місяцями.
            - Папки `rapports-…`: звіти fornews.ai. Решта папок належить користувачеві.

            ## Як читати документ

            - Необов'язковий заголовок YAML між двома рядками `---`: `titre` або `title`, `date`, `source` або `url`, `auteur` (автор), `tags`.
            - Слайд-шоу: слайди розділені рядком `---`; HTML-коментарі `<!-- … -->` слайда — це нотатки доповідача.
            - Блоки ```` ```mermaid ```` — діаграми, ```` ```leaflet ```` — карти; `$…$` і `$$…$$` — формули LaTeX.
            - Форма: один рядок `Підпис:: значення` на поле — `___` (порожньо), `РРРР-ММ-ДД`, `ГГ:ХХ`, число,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Щоб заповнити її, змінюйте лише значення після `::`, у тому самому синтаксисі.
              Вибір: перемістіть `(x)` на вибраний варіант, лише один, не видаляючи інших; список: візьміть у дужки лише вибраний варіант, `{a, (b), c}`; прапорець: `[x]`; дата й час цифрами, `2026-12-20`, `14:30`. Ніколи не змінюйте мітку перед `::`: за нею `filename_from` називає документ.
            - У звітах fornews.ai є розділ «Entités»: імена, згруповані за типами, часто з посиланнями на Wikidata.
            - Посилання на інший документ сховища: `[[Заголовок]]` або `[[Заголовок|текст]]` (за назвою файлу без `.md`) чи `mdviewer://coffre/<шлях>`. З них md Viewer будує «Цитується в»; щоб пов'язати два документи, пишіть посилання так. `[[Ім'я]]` у розділі «Entités» звіту fornews — не посилання, а імена.
            - Блок `<!-- md-viewer-annotations … -->` у кінці файлу зберігає виділення та нотатки користувача: ніколи не змінюйте й не копіюйте його.
            - Зображення іноді вбудовані як `data:` (base64): їх можна пропускати.

            ## Як цитувати

            Указуйте кожен документ за шляхом від кореня сховища та за назвою, наприклад: `coffre md viewer/2026/11/budget.md` — «Бюджет на 2027 рік». Не наводьте фактів, чисел чи дат, яких немає в документах.

            ## Як писати

            - Не видаляйте, не переміщуйте й не перейменовуйте файли без прохання користувача.
            - Новий документ краще розміщувати в `coffre md viewer/РРРР/ММ/` із заголовком YAML (`titre`, `date`).
            - Шаблон, який потім з’явиться в «Новий документ» › «Мої шаблони»: файл `.md` у
              `coffre md viewer/Шаблони/`; `{{title}}`, `{{date}}` і `{{time}}` заповнюються під час створення.
              Через MCP: `mdviewer_create_document` з `template: true`.
            - Шаблон може називати документ за своїми полями: `filename_from: "{{Ім'я}} {{Прізвище}}"` у заголовку YAML. Коли ці поля заповнено, файл і заголовок отримують цю назву.
            - Не змінюйте папку `.mdviewer/`: md Viewer перезаписує її.

            ## Думки

            - `coffre md viewer/Думки/`: думки користувача, короткі нотатки на кшталт стікерів, по одній у файлі; їх упізнають за `genre: pensée` у заголовку (а також `date`, `couleur` (колір), іноді `auteur`). Вони належать користувачеві: не змінюйте й не видаляйте їх.
            - Думка, у заголовку якої стоїть `tache: agent`, — це завдання для асистента. Прочитайте її разом із документами, на які вона посилається, виконайте роботу й здайте її в **новому документі** (заголовок: `date`, і `source` = шлях думки), зазначивши використані документи. Якщо запит неясний, залиште завдання в очікуванні й скажіть, чого бракує.
            - Потім закрийте завдання, лише в заголовку думки: `tache: faite`, `tache_par: "<ваше ім'я>"`, `tache_le:` (дата й час ISO 8601) і `tache_document: "<шлях створеного документа>"`. Це єдиний дозволений запис у думці. Через MCP: `mdviewer_list_tasks`, потім `mdviewer_complete_task`.

            """,
                claude: "Інструкції для цього сховища — в AGENTS.md:",
                indexTitre: "Покажчик сховища",
                indexIntro: "Документів: %d, спершу найновіші. Створено md Viewer; не змінювати.",
                indexColonnes: ["Документ", "Назва", "Дата", "Джерело", "Теги"],
                entitesTitre: "Сутності сховища",
                entitesIntro: "Знайдені під час аналізу сховища в md Viewer, найчастіші — першими. Подробиці, з документами, — в `entites.json`.",
                entitesColonnes: ["Ім'я", "Тип", "Wikidata", "Документи", "Перше", "Останнє", "Часто разом із"]),
            "tr": Textes(
                agents: """
            # Bu kasa, asistanlar için

            Bu klasör bir **md Viewer** kasasıdır (ok-ia.ch): Markdown belgeleri. Bu dosyayı md Viewer yazdı ve güncel tutuyor. Buraya kendi talimatlarınızı yazmak için ilk satırı silin: md Viewer dosyaya bir daha dokunmaz.

            ## Ne nerede

            - `.mdviewer/index.md`: tüm belgeler, her satırda bir tane, başlığı, tarihi ve kaynağıyla. Buradan başlayın; `index.json` programlar için olan sürümüdür.
            - `.mdviewer/entites.md` (kasa analizinden sonra): kişiler, kuruluşlar, yerler… ve geçtikleri belgeler; `entites.json` her birinin belgelerini listeler.
            - `.mdviewer/annotations.md`: kullanıcının vurgulamaları, altını çizdikleri ve el yazısı notları, belge belge, işaretlenen metinle; programlar için `annotations.json`.
            - `coffre md viewer/YYYY/AA/`: md Viewer'a içe aktarılan belgeler (Word, PDF, PowerPoint, web sayfaları…), yıla ve aya göre düzenlenmiş.
            - `rapports-…` klasörleri: fornews.ai raporları. Diğer klasörler kullanıcıya aittir.

            ## Bir belgeyi okumak

            - İki `---` satırı arasında isteğe bağlı bir YAML başlığı: `titre` veya `title`, `date`, `source` veya `url`, `auteur` (yazar), `tags`.
            - Bir slayt gösterisi: slaytlar bir `---` satırıyla ayrılır; bir slayttaki `<!-- … -->` HTML yorumları konuşmacı notlarıdır.
            - ```` ```mermaid ```` blokları diyagramdır, ```` ```leaflet ```` blokları haritadır; `$…$` ve `$$…$$` LaTeX formülleridir.
            - Bir form: her alan için bir `Etiket:: değer` satırı — `___` (boş), `YYYY-AA-GG`, `SS:DD`, bir sayı,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Doldurmak için yalnızca `::` sonrasındaki değeri aynı sözdizimiyle değiştirin.
              Bir seçim: `(x)` işaretini seçilen seçeneğe taşıyın, yalnızca bir tane, diğerlerini silmeden; bir liste: yalnızca seçilen seçeneği paranteze alın, `{a, (b), c}`; bir onay kutusu: `[x]`; tarih ve saat rakamla, `2026-12-20`, `14:30`. `::` öncesindeki etiketi asla değiştirmeyin: `filename_from` belgeyi adlandırmak için onu kullanır.
            - fornews.ai raporlarında bir "Entités" bölümü vardır: türe göre gruplanmış adlar, çoğu zaman Wikidata'ya bağlı.
            - Kasadaki başka bir belgeye bağlantı: `[[Başlık]]` veya `[[Başlık|metin]]` (`.md` olmadan dosya adıyla bulunur) ya da `mdviewer://coffre/<yol>`. md Viewer bunlardan "Alıntılayanlar"ı oluşturur; iki belgeyi bağlamak için bağlantıyı böyle yazın. Bir fornews raporunun "Entités" bölümündeki `[[Ad]]` öğeleri bağlantı değil, addır.
            - Bir dosyanın sonundaki `<!-- md-viewer-annotations … -->` bloğu, kullanıcının vurgularını ve notlarını saklar: onu asla değiştirmeyin ve kopyalamayın.
            - Görseller bazen `data:` (base64) olarak gömülüdür: bunları yok sayabilirsiniz.

            ## Kaynak göstermek

            Her belgeyi kasanın kökünden itibaren yolu ve başlığıyla belirtin, örneğin: `coffre md viewer/2026/11/budget.md` — "2027 Bütçesi". Bir belgede bulunmayan hiçbir olgu, sayı veya tarih öne sürmeyin.

            ## Yazmak

            - Kullanıcı istemedikçe hiçbir dosyayı silmeyin, taşımayın veya yeniden adlandırmayın.
            - Yeni bir belge tercihen `coffre md viewer/YYYY/AA/` içine, bir YAML başlığıyla (`titre`, `date`) konur.
            - Bir şablon (sonra “Yeni belge” › “Şablonlarım” altında sunulur): `coffre md viewer/Şablonlar/`
              içinde bir `.md` dosyası; `{{title}}`, `{{date}}` ve `{{time}}` oluşturulurken doldurulur.
              MCP ile: `template: true` ile `mdviewer_create_document`.
            - Bir şablon, belgeye alanlarından ad verebilir: YAML başlığında `filename_from: "{{Ad}} {{Soyad}}"`. Bu alanlar doldurulunca dosya ve başlık bu adı alır.
            - `.mdviewer/` klasörünü değiştirmeyin: md Viewer onu yeniden yazar.

            ## Düşünceler

            - `coffre md viewer/Düşünceler/`: kullanıcının düşünceleri, yapışkan not gibi kısa notlar, her dosyada bir tane; başlıktaki `genre: pensée` ile tanınırlar (ayrıca `date`, `couleur` (renk), bazen `auteur`). Kullanıcıya aittirler: onları değiştirmeyin ve silmeyin.
            - Başlığında `tache: agent` yazan bir düşünce, bir asistana bırakılmış görevdir. Alıntıladığı belgelerle birlikte okuyun, işi yapın ve sonucu **yeni bir belgede** teslim edin (başlık: `date` ve `source` = düşüncenin yolu), kullanılan belgeleri belirterek. İstek açık değilse görevi beklemede bırakın ve neyin eksik olduğunu söyleyin.
            - Ardından görevi kapatın, yalnızca düşüncenin başlığında: `tache: faite`, `tache_par: "<adınız>"`, `tache_le:` (ISO 8601 tarih ve saat) ve `tache_document: "<oluşturulan belgenin yolu>"`. Bir düşüncede izin verilen tek yazma budur. MCP ile: `mdviewer_list_tasks`, ardından `mdviewer_complete_task`.

            """,
                claude: "Bu kasa için talimatlar AGENTS.md dosyasında:",
                indexTitre: "Kasa dizini",
                indexIntro: "%d belge, en yeniden en eskiye. md Viewer tarafından yazıldı; değiştirmeyin.",
                indexColonnes: ["Belge", "Başlık", "Tarih", "Kaynak", "Etiketler"],
                entitesTitre: "Kasadaki varlıklar",
                entitesIntro: "md Viewer'ın kasa analiziyle bulundu, en sık geçenler önce. Belgelerle birlikte ayrıntılar `entites.json` içinde.",
                entitesColonnes: ["Ad", "Tür", "Wikidata", "Belgeler", "İlk", "Son", "Sık birlikte"]),
            "vi": Textes(
                agents: """
            # Kho này, dành cho trợ lý

            Thư mục này là một kho của **md Viewer** (ok-ia.ch): các tài liệu Markdown. md Viewer đã viết tệp này và luôn cập nhật nó. Để ghi chỉ dẫn riêng của bạn vào đây, hãy xóa dòng đầu tiên: md Viewer sẽ không động đến tệp nữa.

            ## Tìm gì ở đâu

            - `.mdviewer/index.md`: mọi tài liệu, mỗi dòng một tài liệu, kèm tiêu đề, ngày và nguồn. Hãy bắt đầu từ đây; `index.json` là phiên bản dành cho chương trình.
            - `.mdviewer/entites.md` (sau khi phân tích kho): người, tổ chức, địa điểm… và các tài liệu nhắc đến họ; `entites.json` liệt kê tài liệu của từng mục.
            - `.mdviewer/annotations.md`: các đoạn tô sáng, gạch chân và ghi chú viết tay của người dùng, theo từng tài liệu, kèm đoạn văn được chú thích; `annotations.json` dành cho chương trình.
            - `coffre md viewer/YYYY/MM/`: các tài liệu đã nhập vào md Viewer (Word, PDF, PowerPoint, trang web…), xếp theo năm và tháng.
            - Các thư mục `rapports-…`: báo cáo của fornews.ai. Các thư mục khác là của người dùng.

            ## Đọc một tài liệu

            - Một phần đầu YAML tùy chọn nằm giữa hai dòng `---`: `titre` hoặc `title`, `date`, `source` hoặc `url`, `auteur` (tác giả), `tags`.
            - Một bài trình chiếu: các slide được ngăn bằng một dòng `---`; các chú thích HTML `<!-- … -->` của một slide là ghi chú của người thuyết trình.
            - Các khối ```` ```mermaid ```` là sơ đồ, ```` ```leaflet ```` là bản đồ; `$…$` và `$$…$$` là công thức LaTeX.
            - Một biểu mẫu: mỗi trường một dòng `Nhãn:: giá trị` — `___` (trống), `YYYY-MM-DD`, `HH:MM`, một số,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Để điền, chỉ thay giá trị sau `::`, giữ nguyên cú pháp.
              Một lựa chọn: chuyển `(x)` sang phương án được chọn, chỉ một, không xoá các phương án khác; một danh sách: chỉ đặt phương án được chọn trong ngoặc, `{a, (b), c}`; một ô đánh dấu: `[x]`; ngày và giờ viết bằng số, `2026-12-20`, `14:30`. Không bao giờ đổi nhãn trước `::`: `filename_from` dùng nó để đặt tên tài liệu.
            - Báo cáo của fornews.ai có một mục "Entités": các tên được xếp theo loại, thường liên kết với Wikidata.
            - Liên kết tới một tài liệu khác trong kho: `[[Tiêu đề]]` hoặc `[[Tiêu đề|chữ]]`, tìm theo tên tệp (không có `.md`), hoặc `mdviewer://coffre/<đường dẫn>`. md Viewer dựa vào đó để tạo "Được trích dẫn trong"; muốn nối hai tài liệu, hãy viết liên kết như vậy. Các `[[Tên]]` trong mục "Entités" của báo cáo fornews không phải liên kết mà là tên.
            - Khối `<!-- md-viewer-annotations … -->` ở cuối tệp lưu phần tô sáng và ghi chú của người dùng: tuyệt đối không sửa và không sao chép nó.
            - Đôi khi hình ảnh được nhúng dưới dạng `data:` (base64): bạn có thể bỏ qua.

            ## Trích dẫn

            Trích dẫn mỗi tài liệu bằng đường dẫn từ gốc kho và tiêu đề của nó, ví dụ: `coffre md viewer/2026/11/budget.md` — "Ngân sách 2027". Không đưa ra sự kiện, con số hay ngày tháng nào không có trong tài liệu.

            ## Viết

            - Không xóa, di chuyển hay đổi tên tệp nào nếu người dùng không yêu cầu.
            - Tài liệu mới nên đặt trong `coffre md viewer/YYYY/MM/`, kèm phần đầu YAML (`titre`, `date`).
            - Một mẫu, sau đó xuất hiện trong “Tài liệu mới” › “Mẫu của tôi”: một tệp `.md` trong
              `coffre md viewer/Mẫu/`; `{{title}}`, `{{date}}` và `{{time}}` được điền khi tạo tài liệu.
              Qua MCP: `mdviewer_create_document` với `template: true`.
            - Một mẫu có thể đặt tên tài liệu theo các trường của nó: `filename_from: "{{Họ}} {{Tên}}"` trong phần đầu YAML. Khi các trường này đã điền, tệp và tiêu đề sẽ mang tên đó.
            - Không sửa thư mục `.mdviewer/`: md Viewer sẽ ghi lại nó.

            ## Suy nghĩ

            - `coffre md viewer/Suy nghĩ/`: các suy nghĩ của người dùng, ghi chú ngắn như giấy nhớ, mỗi tệp một suy nghĩ; nhận ra nhờ `genre: pensée` trong phần đầu (cùng `date`, `couleur` (màu), đôi khi `auteur`). Chúng thuộc về người dùng: không sửa và không xoá.
            - Một suy nghĩ có `tache: agent` trong phần đầu là một việc để lại cho trợ lý. Hãy đọc nó cùng các tài liệu nó trích dẫn, làm việc đó và trả kết quả trong một **tài liệu mới** (phần đầu: `date`, và `source` = đường dẫn của suy nghĩ), có trích dẫn các tài liệu đã dùng. Nếu yêu cầu chưa rõ, hãy để việc ở trạng thái chờ và nói còn thiếu gì.
            - Sau đó đóng việc, chỉ trong phần đầu của suy nghĩ: `tache: faite`, `tache_par: "<tên của bạn>"`, `tache_le:` (ngày giờ ISO 8601) và `tache_document: "<đường dẫn tài liệu đã tạo>"`. Đây là lần ghi duy nhất được phép trong một suy nghĩ. Qua MCP: `mdviewer_list_tasks`, rồi `mdviewer_complete_task`.

            """,
                claude: "Chỉ dẫn cho kho này nằm trong AGENTS.md:",
                indexTitre: "Chỉ mục của kho",
                indexIntro: "%d tài liệu, mới nhất trước. Do md Viewer viết; không chỉnh sửa.",
                indexColonnes: ["Tài liệu", "Tiêu đề", "Ngày", "Nguồn", "Nhãn"],
                entitesTitre: "Các thực thể trong kho",
                entitesIntro: "Được tìm thấy qua phân tích kho của md Viewer, xuất hiện nhiều nhất trước. Chi tiết, kèm tài liệu, nằm trong `entites.json`.",
                entitesColonnes: ["Tên", "Loại", "Wikidata", "Tài liệu", "Đầu tiên", "Gần nhất", "Thường đi cùng"]),
            "hi": Textes(
                agents: """
            # यह वॉल्ट, सहायकों के लिए

            यह फ़ोल्डर **md Viewer** (ok-ia.ch) का वॉल्ट है: Markdown दस्तावेज़। यह फ़ाइल md Viewer ने लिखी है और इसे अपडेट रखता है। यहाँ अपने निर्देश लिखने के लिए पहली पंक्ति हटा दें: फिर md Viewer इसे नहीं छुएगा।

            ## क्या कहाँ है

            - `.mdviewer/index.md`: सभी दस्तावेज़, हर पंक्ति में एक, शीर्षक, तारीख़ और स्रोत के साथ। यहीं से शुरू करें; `index.json` प्रोग्रामों के लिए उसका संस्करण है।
            - `.mdviewer/entites.md` (वॉल्ट के विश्लेषण के बाद): व्यक्ति, संगठन, स्थान… और वे दस्तावेज़ जिनमें वे आते हैं; `entites.json` हर एक के दस्तावेज़ों की सूची देता है।
            - `.mdviewer/annotations.md`: उपयोगकर्ता के हाइलाइट, रेखांकन और हाथ से लिखे नोट, दस्तावेज़ दर दस्तावेज़, एनोटेट किए गए पाठ के साथ; प्रोग्रामों के लिए `annotations.json`।
            - `coffre md viewer/YYYY/MM/`: md Viewer में इम्पोर्ट किए गए दस्तावेज़ (Word, PDF, PowerPoint, वेब पेज…), साल और महीने के अनुसार रखे हुए।
            - `rapports-…` फ़ोल्डर: fornews.ai की रिपोर्टें। बाक़ी फ़ोल्डर उपयोगकर्ता के हैं।

            ## दस्तावेज़ पढ़ना

            - दो `---` पंक्तियों के बीच एक वैकल्पिक YAML हेडर: `titre` या `title`, `date`, `source` या `url`, `auteur` (लेखक), `tags`।
            - स्लाइडशो: स्लाइडें एक `---` पंक्ति से अलग होती हैं; किसी स्लाइड की HTML टिप्पणियाँ `<!-- … -->` प्रस्तुतकर्ता नोट्स हैं।
            - ```` ```mermaid ```` ब्लॉक डायग्राम हैं, ```` ```leaflet ```` ब्लॉक मैप हैं; `$…$` और `$$…$$` LaTeX फ़ॉर्मूले हैं।
            - एक फ़ॉर्म: हर फ़ील्ड के लिए एक पंक्ति `लेबल:: मान` — `___` (खाली), `YYYY-MM-DD`, `HH:MM`, एक संख्या,
              `(x) a ( ) b`, `{a, (b), c}`, `[ ]`। भरने के लिए केवल `::` के बाद का मान उसी सिंटैक्स में बदलें।
              विकल्प: `(x)` को चुने गए विकल्प पर ले जाएँ, केवल एक, बाकी हटाए बिना; सूची: केवल चुने गए विकल्प को कोष्ठक में रखें, `{a, (b), c}`; चेकबॉक्स: `[x]`; तारीख और समय अंकों में, `2026-12-20`, `14:30`। `::` से पहले का लेबल कभी न बदलें: `filename_from` उसी से दस्तावेज़ का नाम रखता है।
            - fornews.ai की रिपोर्टों में एक "Entités" सेक्शन होता है: प्रकार के अनुसार समूहित नाम, अक्सर Wikidata से जुड़े।
            - कोष के किसी दूसरे दस्तावेज़ का लिंक: `[[शीर्षक]]` या `[[शीर्षक|पाठ]]` (`.md` के बिना फ़ाइल नाम से खोजा जाता है), या `mdviewer://coffre/<पथ>`। इन्हीं से md Viewer "इसमें उद्धृत" बनाता है; दो दस्तावेज़ जोड़ने के लिए लिंक ऐसे ही लिखें। fornews रिपोर्ट के "Entités" सेक्शन के `[[नाम]]` लिंक नहीं, नाम हैं।
            - किसी फ़ाइल के अंत में `<!-- md-viewer-annotations … -->` ब्लॉक उपयोगकर्ता की हाइलाइट और नोट्स रखता है: इसे कभी न बदलें और न कॉपी करें।
            - इमेज कभी-कभी `data:` (base64) के रूप में जुड़ी होती हैं: आप उन्हें अनदेखा कर सकते हैं।

            ## हवाला देना

            हर दस्तावेज़ का हवाला वॉल्ट की जड़ से उसके पाथ और उसके शीर्षक से दें, उदाहरण: `coffre md viewer/2026/11/budget.md` — "बजट 2027"। कोई ऐसा तथ्य, आँकड़ा या तारीख़ न बताएँ जो किसी दस्तावेज़ में न हो।

            ## लिखना

            - उपयोगकर्ता के कहे बिना कोई फ़ाइल न मिटाएँ, न हटाएँ, न उसका नाम बदलें।
            - नया दस्तावेज़ बेहतर है कि `coffre md viewer/YYYY/MM/` में, YAML हेडर (`titre`, `date`) के साथ रखें।
            - एक टेम्पलेट, जो फिर “नया दस्तावेज़” › “मेरे टेम्पलेट” में दिखेगा: `coffre md viewer/टेम्पलेट/` में
              एक `.md` फ़ाइल; `{{title}}`, `{{date}}` और `{{time}}` बनाते समय भरे जाते हैं।
              MCP से: `mdviewer_create_document` के साथ `template: true`।
            - कोई टेम्पलेट अपने फ़ील्ड से दस्तावेज़ का नाम रख सकता है: YAML हेडर में `filename_from: "{{पहला नाम}} {{उपनाम}}"`। ये फ़ील्ड भरते ही फ़ाइल और शीर्षक को वही नाम मिल जाता है।
            - `.mdviewer/` फ़ोल्डर न बदलें: md Viewer उसे फिर से लिखता है।

            ## विचार

            - `coffre md viewer/विचार/`: उपयोगकर्ता के विचार, चिपकने वाली पर्चियों जैसे छोटे नोट, हर फ़ाइल में एक; हेडर में `genre: pensée` से पहचाने जाते हैं (साथ में `date`, `couleur` (रंग), कभी-कभी `auteur`)। ये उपयोगकर्ता के हैं: इन्हें न बदलें और न हटाएँ।
            - जिस विचार के हेडर में `tache: agent` लिखा हो, वह किसी सहायक के लिए छोड़ा गया काम है। उसे उन दस्तावेज़ों के साथ पढ़ें जिनका वह हवाला देता है, काम करें और नतीजा एक **नए दस्तावेज़** में दें (हेडर: `date`, और `source` = विचार का पथ), इस्तेमाल किए गए दस्तावेज़ों का हवाला देते हुए। अगर अनुरोध साफ़ न हो, तो काम को बाकी रहने दें और बताएँ कि क्या कमी है।
            - फिर काम बंद करें, केवल विचार के हेडर में: `tache: faite`, `tache_par: "<आपका नाम>"`, `tache_le:` (ISO 8601 तारीख और समय) और `tache_document: "<बनाए गए दस्तावेज़ का पथ>"`। किसी विचार में केवल यही लिखना अनुमत है। MCP से: `mdviewer_list_tasks`, फिर `mdviewer_complete_task`।

            """,
                claude: "इस वॉल्ट के निर्देश AGENTS.md में हैं:",
                indexTitre: "वॉल्ट इंडेक्स",
                indexIntro: "%d दस्तावेज़, सबसे नए पहले। md Viewer द्वारा लिखा गया; संपादित न करें।",
                indexColonnes: ["दस्तावेज़", "शीर्षक", "तारीख़", "स्रोत", "टैग"],
                entitesTitre: "वॉल्ट की एंटिटी",
                entitesIntro: "md Viewer के वॉल्ट विश्लेषण से मिलीं, सबसे ज़्यादा आने वाली पहले। दस्तावेज़ों सहित विवरण `entites.json` में है।",
                entitesColonnes: ["नाम", "प्रकार", "Wikidata", "दस्तावेज़", "पहली", "आख़िरी", "अक्सर साथ"]),
        ]
    }
}
