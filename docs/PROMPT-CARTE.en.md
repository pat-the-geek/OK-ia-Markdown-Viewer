# Map prompt — a map for md Viewer, with Siri

A short prompt (under 1,500 characters, well below Siri's limit of about 3,650) that has Siri, or
any assistant, write a Markdown document with a map md Viewer displays: a ` ```leaflet ` block, the
format of Obsidian's Leaflet plugin, which both apps read.

Siri gives the coordinates from memory: right for a well-known city or landmark, worth checking for
a hamlet or an address. For reliable coordinates, another way: type the list of places in the md
Viewer editor, select it and tap **Map** (Maps looks them up).

The prompt asks for no center and no zoom: without them, md Viewer fits the map to all the places.

Siri's **Copy** button copies only the inside of a code block, without its ` ``` ` lines. No
matter: pasted into the md Viewer editor, bare `id:` and `marker:` lines are put back into a
` ```leaflet ` block (since 1.7).

---

`````text
Prepare a map for the md Viewer app, in Markdown.

Places: (your places, one per line: a city, a landmark, a summit)

Rules:
- Start with:
---
title: (a short title)
---
- Then one sentence saying what the map shows.
- Then the map: a code block that starts with the line ```leaflet and ends with the line ```
- In that block, the first line is: id: map
- Then one line per place, exactly in this form:
marker: default, latitude, longitude, Place name
  in decimal degrees, 4 digits after the point (example: marker: default, 46.2044, 6.1432, Geneva). North and east positive, south and west negative.
- No other line in the block: no lat, long or zoom, md Viewer fits the map to all the places.
- After the map, the list of places, one line of description each.
- If you are not sure of a place's coordinates, do not make them up: leave it off the map and say so in the list.
- Deliver the whole file in a code block opened and closed with four backticks (````), because it contains the ```leaflet block.
`````

## Filled-in example

`````text
Prepare a map for the md Viewer app, in Markdown.

Places:
Geneva
Lausanne
Fribourg
Bern
Neuchâtel
Sion

Rules:
(the same)
`````
