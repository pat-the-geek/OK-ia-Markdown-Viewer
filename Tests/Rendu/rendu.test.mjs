// 1.7 — Le rendu des documents (render.js), du texte au HTML, sans navigateur.
// Lancé par scripts/tests.sh (node --test). Ce qui se passe une fois le HTML dans la page
// (entités surlignées, cartes dessinées, diagrammes Mermaid) n'est pas couvert ici.
import { test, describe } from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import fs from 'node:fs';
import { charger } from './charger.mjs';

const R = charger('fr');
const html = (md, fichier = 'document.md') => R.htmlDuDocument(md, fichier).html;
const titre = (md, fichier = 'document.md') => R.htmlDuDocument(md, fichier).header.title;
const md = (texte) => R.marked.parse(texte, { breaks: true, gfm: true });
// Les objets nés dans le contexte de render.js n'ont pas les prototypes de Node : comparés en données.
const brut = (x) => JSON.parse(JSON.stringify(x));

describe('En-tête et titre', () => {
  test('le titre du front matter, sinon le premier # , sinon le nom du fichier', () => {
    assert.equal(titre('---\ntitle: "Rapport"\n---\n# Autre'), 'Rapport');
    assert.equal(titre('# Premier titre\n\ntexte'), 'Premier titre');
    assert.equal(titre('texte seul', 'mon_rapport-2026.md'), 'mon rapport 2026');
    assert.equal(titre('texte seul', ''), 'Document');
  });

  test('« Sans titre » dans l\'en-tête cède au vrai titre du texte (15 langues, numéroté)', () => {
    for (const defaut of ['Sans titre', 'Sans titre 3', 'Untitled', 'untitled 2', 'Ohne Titel', 'Sin título',
                          'Senza titolo', 'Sem título', 'Naamloos', 'Без названия', 'Без назви', 'Adsız',
                          'Không tên', 'शीर्षकहीन', '名称未設定', '未命名', '제목 없음']) {
      assert.equal(titre(`---\ntitle: ${defaut}\n---\n# Le vrai titre`), 'Le vrai titre', defaut);
    }
  });

  test('un vrai titre qui ressemble à « Sans titre » reste', () => {
    assert.equal(R.titreParDefaut('Sans titre de gloire'), false);
    assert.equal(titre('---\ntitle: Sans titre\n---\n# Sans titre 2'), 'Sans titre');
  });

  test('date, source, auteur, lien vers l\'article', () => {
    const h = html('---\ndate: 2026-12-08\nsource: Le Temps\nauteur: A. B.\nurl: https://ok-ia.ch\n---\ntexte');
    assert.match(h, /<span class="meta-date">8 décembre 2026<\/span>/);
    assert.match(h, /<span class="meta-source">Le Temps<\/span>/);
    assert.match(h, /<span class="meta-author">A\. B\.<\/span>/);
    assert.match(h, /<a href="https:\/\/ok-ia\.ch" target="_blank" rel="noopener">Lire l'article ↗<\/a>/);
    assert.match(html('---\ndate: 08.12.2026\n---\nx'), /8 décembre 2026/);   // la forme suisse
  });

  test('le titre est échappé', () => {
    assert.match(html('# <script>x</script>'), /<h1 class="okia-title">&lt;script&gt;x&lt;\/script&gt;<\/h1>/);
  });

  test('front matter : guillemets retirés, BOM accepté, absent = texte intact', () => {
    assert.deepEqual(brut(R.parseFrontmatter('\uFEFF---\ntitle: \'A\'\nlang: de\n---\ncorps')),
                     { meta: { title: 'A', lang: 'de' }, body: 'corps' });
    assert.deepEqual(brut(R.parseFrontmatter('# Pas d\'en-tête')), { meta: {}, body: '# Pas d\'en-tête' });
  });
});

describe('Cartes (format Obsidian Leaflet)', () => {
  test('le type du marqueur n\'est pas son nom (bouton Carte de l\'éditeur, prompt carte pour Siri)', () => {
    assert.deepEqual(brut(R.parseMarkerLine('default, 46.8065, 7.1620, Fribourg')),
                     { lat: 46.8065, lng: 7.162, label: 'Fribourg', link: null });
    assert.deepEqual(brut(R.parseMarkerLine('default, -33.8688, 151.2093, Sydney')),
                     { lat: -33.8688, lng: 151.2093, label: 'Sydney', link: null });
  });

  test('un lien [[…]] donne le nom et la cible (Carte des lieux de l\'app)', () => {
    assert.deepEqual(brut(R.parseMarkerLine('default,46.8,7.15,[[Fribourg]]')),
                     { lat: 46.8, lng: 7.15, label: 'Fribourg', link: 'Fribourg' });
    assert.deepEqual(brut(R.parseMarkerLine('default, 46.8, 7.15, [[Fribourg|Fribourg FR]]')),
                     { lat: 46.8, lng: 7.15, label: 'Fribourg FR', link: 'Fribourg' });
  });

  test('sans type, et un nom qui contient une virgule', () => {
    assert.deepEqual(brut(R.parseMarkerLine('46.2, 6.14, Genève, Suisse')),
                     { lat: 46.2, lng: 6.14, label: 'Genève, Suisse', link: null });
    assert.equal(R.parseMarkerLine('default, abc'), null);
  });

  test('le bloc entier : centre, zoom, hauteur, marqueurs', () => {
    const cfg = R.parseLeafletBlock('id: carte\nlat: 46.8\nlong: 7.15\ndefaultZoom: 8\nheight: 300\n' +
                                    'marker: default, 46.2044, 6.1432, Genève\nmarker: default, 46.8, 7.15, [[Fribourg]]');
    assert.equal(cfg.lat, 46.8);
    assert.equal(cfg.lng, 7.15);
    assert.equal(cfg.zoom, 8);
    assert.equal(cfg.height, '300px');
    assert.deepEqual(brut(cfg.markers.map((m) => m.label)), ['Genève', 'Fribourg']);
  });

  test('dans le document : un emplacement de carte qui porte sa configuration', () => {
    const h = html('```leaflet\nid: c\nlat: 46.8\nlong: 7.15\nmarker: default, 46.8, 7.15, Fribourg\n```');
    const b64 = h.match(/<div class="okia-map" data-okia-map="([^"]+)"><\/div>/);
    assert.ok(b64, h);
    assert.equal(JSON.parse(R.b64decode(b64[1])).markers[0].label, 'Fribourg');
  });
});

describe('Diagrammes', () => {
  test('un bloc mermaid devient <pre class="mermaid">, échappé', () => {
    assert.match(html('```mermaid\ngraph TD\n  A-->B\n```'), /<pre class="mermaid">graph TD\n {2}A--&gt;B<\/pre>/);
  });

  test('xychart : les étiquettes de l\'axe x sans guillemets en reçoivent', () => {
    assert.equal(R.reparerXychart('xychart-beta\n  x-axis [29/10, 30/10, "févr, mars"]\n  bar [1,2,3]'),
                 'xychart-beta\n  x-axis ["29/10", "30/10", "févr, mars"]\n  bar [1,2,3]');
  });

  test('les autres diagrammes ne sont pas touchés', () => {
    const src = 'graph TD\n  x-axis [a, b]';
    assert.equal(R.reparerXychart(src), src);
  });

  test('sankey : les noms non ASCII deviennent des jetons, la valeur et l\'ASCII restent', () => {
    const r = brut(R.reparerSankey('sankey-beta\n%% budget\n予算,住居,40\n予算,"食費, 外食",30\nBudget,Loisirs,30'));
    assert.equal(r.src, 'sankey-beta\n%% budget\nokiaSk0z,okiaSk1z,40\nokiaSk0z,okiaSk2z,30\nBudget,Loisirs,30');
    assert.deepEqual(r.noms, { okiaSk0z: '予算', okiaSk1z: '住居', okiaSk2z: '食費, 外食' });
  });

  test('sankey tout ASCII, ou autre diagramme : rien à faire', () => {
    assert.equal(R.reparerSankey('sankey-beta\nA,B,10'), null);
    assert.equal(R.reparerSankey('graph TD\n  É --> F'), null);
  });
});

describe('Encadrés, surlignage, liens', () => {
  test('encadré Obsidian : couleur, icône, titre, contenu en Markdown', () => {
    const h = R.transformCallouts('> [!warning] Attention\n> Texte **gras**\nSuite');
    assert.match(h, /<div class="callout callout-warning" style="--callout-color:#e8971e">/);
    assert.match(h, /<span class="callout-icon">⚠️<\/span>Attention<\/div>/);
    assert.match(h, /<strong>gras<\/strong>/);
    assert.match(h, /\nSuite$/);
  });

  test('encadré sans titre : le type sert de titre ; type inconnu : couleur d\'OK-ia', () => {
    assert.match(R.transformCallouts('> [!tip]\n> x'), /💡<\/span>Tip<\/div>/);
    assert.match(R.transformCallouts('> [!truc] T\n> x'), /--callout-color:#E8972E.*📌/);
  });

  test('==surligné==, jamais dans le code, ni une ligne de =', () => {
    assert.equal(R.transformHighlights('a ==b== c\n`==d==`\n====='), 'a <mark>b</mark> c\n`==d==`\n=====');
    assert.equal(R.transformHighlights('```\n==x==\n```'), '```\n==x==\n```');
  });

  test('[[liens wiki]] et alias, échappés', () => {
    assert.equal(R.transformWikiLinks('[[Genève]] et [[Fribourg|la ville]]'),
                 '<span class="wiki-link" data-wiki="Genève">Genève</span> et ' +
                 '<span class="wiki-link" data-wiki="Fribourg">la ville</span>');
    assert.match(R.transformWikiLinks('[[a<b]]'), /data-wiki="a&lt;b">a&lt;b</);
  });
});

describe('Notes de bas de page (rapports de fornews)', () => {
  const texte = 'Phrase.[^1] Autre.[^a] Encore.[^1]\n\n[^1]: [Source](https://a.ch) · Média\n[^a]: Deux';

  test('les appels deviennent des exposants numérotés, deux appels = deux retours', () => {
    const h = R.transformFootnotes(texte, null);
    assert.match(h, /<sup class="fn-ref"><a href="#fn-1" id="fnref-1-1" data-fn="1">1<\/a><\/sup>/);
    assert.match(h, /id="fnref-a-1" data-fn="a">2<\/a>/);
    assert.match(h, /href="#fnref-1-2" class="fn-back"/);
    assert.match(h, /<span class="fn-texte"><a href="https:\/\/a\.ch">Source<\/a> · Média<\/span>/);
  });

  test('le titre de la section suit la langue du document', () => {
    assert.match(R.transformFootnotes(texte, null), /<h2>Notes<\/h2>/);
    assert.match(R.transformFootnotes(texte, 'de'), /<h2>Anmerkungen<\/h2>/);
    assert.match(html('---\nlang: de-CH\n---\n' + texte), /<h2>Anmerkungen<\/h2>/);
  });

  test('deux appels collés : le second marqué pour la virgule', () => {
    assert.match(R.transformFootnotes('x[^1][^2]\n\n[^1]: a\n[^2]: b', null), /<sup class="fn-ref fn-suite">/);
  });

  test('sans définition, rien ne change', () => {
    assert.equal(R.transformFootnotes('x[^1]', null), 'x[^1]');
  });
});

describe('Formules (KaTeX)', () => {
  test('$…$ et $$…$$ deviennent du MathML, la source gardée', () => {
    const h = md('Aire $\\frac{a}{b}$ et $$E=mc^2$$');
    assert.match(h, /<span class="okia-math" data-tex="\\frac\{a\}\{b\}"><span class="katex"><math/);
    assert.match(h, /data-tex="E=mc\^2"/);
  });

  test('un prix n\'est pas une formule', () => {
    assert.doesNotMatch(md('Le café coûte 5 $ et le thé 10 $.'), /okia-math/);
    assert.doesNotMatch(md('Entre $5 et $10.'), /okia-math/);
  });

  test('une formule fausse reste lisible, signalée', () => {
    assert.match(md('$\\frac{a$ x'), /<span class="okia-math okia-math-erreur" data-tex="\\frac\{a"[^>]*>\$\\frac\{a\$<\/span>/);
  });
});

describe('Texte', () => {
  test('gras collé au chinois (réponses d\'Apple Intelligence)', () => {
    assert.match(md('增长**+2%**增长'), /增长<strong>\+2%<\/strong>增长/);
  });

  test('tableaux, images paresseuses', () => {
    const h = html('| a | b |\n|---|---|\n| 1 | 2 |\n\n![photo](x.jpg)');
    assert.match(h, /<table>[\s\S]*<td>1<\/td>[\s\S]*<\/table>/);
    assert.match(h, /<img loading="lazy" decoding="async" src="x\.jpg" alt="photo">/);
  });

  test('images embarquées des imports (Word, PDF) : posées après le rendu', () => {
    assert.match(html('![fig][img1]\n\n[img1]: data:image/png;base64,AAAA'),
                 /<img loading="lazy" decoding="async" src="data:image\/png;base64,AAAA" alt="fig">/);
  });

  test('la section Entités donne la légende', () => {
    assert.match(html('# R\n\nGenève.\n\n## Entités\n\n### Lieux\n- Genève\n'),
                 /<div class="ner-legend"><span class="ner-chip"[^>]*><span class="ner-dot"><\/span>Lieux<\/span><\/div>/);
  });
});

describe('Gestes sur une carte (défilement de la page)', () => {
  // Un faux cadre de carte : ses classes, ses écouteurs ; une fausse carte Leaflet : son glisser.
  function monter({ tactile, classes = [], pageClasses = [] }) {
    const G = charger();
    G.ctx.document = {
      documentElement: { classList: { contains: (c) => pageClasses.includes(c) } },
      body: { classList: { contains: (c) => pageClasses.includes(c) } },
    };
    if (tactile) G.ctx.ontouchstart = null;
    const ecoute = {};
    const el = {
      classList: { contains: (c) => classes.includes(c) },
      closest: () => null,
      addEventListener: (t, f) => { ecoute[t] = f; },
    };
    const glisser = { actif: true, enable() { this.actif = true; }, disable() { this.actif = false; } };
    G.gestesDeCarte(el, { dragging: glisser });
    // Une molette : vrai si elle est arrêtée avant Leaflet (donc la page défile).
    const molette = (ctrlKey = false) => { let arretee = false;
      ecoute.wheel({ ctrlKey, stopPropagation: () => { arretee = true; } }); return arretee; };
    return { el, ecoute, glisser, molette, classes };
  }

  test('au doigt, dans la page : un doigt fait défiler, la carte ne glisse pas', () => {
    assert.equal(monter({ tactile: true }).glisser.actif, false);
  });

  test('au doigt, en plein écran : la carte glisse de nouveau', () => {
    const c = monter({ tactile: true });
    c.classes.push('okia-map-fullscreen');
    c.el._okiaGestes();
    assert.equal(c.glisser.actif, true);
  });

  test('carte seule (plein écran natif) et diaporama : tous les gestes à la carte', () => {
    assert.equal(monter({ tactile: true, pageClasses: ['okia-carte-seule'] }).glisser.actif, true);
    assert.equal(monter({ tactile: true, pageClasses: ['present-body'] }).glisser.actif, true);
    assert.equal(monter({ tactile: false, pageClasses: ['okia-carte-seule'] }).molette(), false);
  });

  test('à la souris : le glisser reste, la molette fait défiler la page', () => {
    const c = monter({ tactile: false });
    assert.equal(c.glisser.actif, true);
    assert.equal(c.molette(), true);
    assert.equal(c.molette(true), false);      // pincement au trackpad : zoom de la carte
  });

  test('un clic rend la molette à la carte, jusqu\'à ce que le pointeur sorte', () => {
    const c = monter({ tactile: false });
    c.ecoute.mousedown();
    assert.equal(c.molette(), false);
    c.ecoute.mouseleave();
    assert.equal(c.molette(), true);
  });
});

describe('Langues de l\'app', () => {
  test('codes de langue : variantes régionales, chinois traditionnel exclu', () => {
    assert.equal(R.codeLangue('de-CH'), 'de');
    assert.equal(R.codeLangue('fr_CH'), 'fr');
    assert.equal(R.codeLangue('pt-PT'), 'pt-BR');
    assert.equal(R.codeLangue('zh-CN'), 'zh-Hans');
    assert.equal(R.codeLangue('zh-TW'), null);
    assert.equal(R.codeLangue('xx'), null);
  });

  test('en anglais, le lien de l\'article et la date', () => {
    const E = charger('en');
    const h = E.htmlDuDocument('---\ndate: 2026-12-08\nurl: https://a.ch\n---\nx', 'x.md').html;
    assert.match(h, /Read the article ↗/);
    assert.match(h, /8 December 2026/);   // l'anglais britannique de l'app
  });
});

describe('Couleurs des diagrammes (en-tête « diagram-colors »)', () => {
  // Le thème Mermaid de l'app, chargé seul : une erreur de syntaxe y laissait tous les
  // diagrammes aux couleurs par défaut de Mermaid (vu le 8/12/2026 pendant le travail).
  const theme = () => {
    const ctx = { window: {} };
    vm.runInNewContext(fs.readFileSync(new URL('../../OKiaMarkdownViewer/Web/mermaid-okia-theme.js', import.meta.url), 'utf8'), ctx);
    return ctx.window;
  };

  test('chaque palette change les couleurs, OK-ia reste la configuration d\'origine', () => {
    const w = theme();
    assert.equal(w.okiaMermaidConfig('ocean').themeVariables.pie1, '#2B6CB0');
    assert.equal(w.okiaMermaidConfig('forest').themeVariables.lineColor, '#3A7D44');
    assert.deepEqual(brut(w.okiaMermaidConfig('okia')), brut(w.OKIA_MERMAID_CONFIG));
    for (const p of ['okia', 'ocean', 'forest', 'pastel', 'mono']) assert.equal(w.okiaPaletteDiagrammes(p), p);
  });

  test('un nom inconnu ou absent donne OK-ia, la casse ne compte pas', () => {
    const w = theme();
    assert.equal(w.okiaPaletteDiagrammes('violet'), 'okia');
    assert.equal(w.okiaPaletteDiagrammes(undefined), 'okia');
    assert.equal(w.okiaPaletteDiagrammes(' Ocean '), 'ocean');
  });

  test('l\'en-tête du document porte la palette', () => {
    const doc = R.htmlDuDocument('---\ntitle: x\ndiagram-colors: forest\n---\n# x', 'x.md');
    assert.equal(doc.meta['diagram-colors'], 'forest');
  });
});

describe('Images envoyées à part par l’app', () => {
  test('la clé dans le texte devient l’image, en ligne comme en référence', () => {
    const adresse = 'data:image/png;base64,' + 'A'.repeat(300);
    R.ctx.__okiaImages = { g0123456789abcdef: adresse };
    try {
      const h = html('# Doc\n\n![photo](okia-image-embarquee:g0123456789abcdef)\n\n![réf][i1]\n\n[i1]: okia-image-embarquee:g0123456789abcdef\n');
      assert.equal(h.split('src="' + adresse + '"').length - 1, 2);
      assert.ok(!h.includes('okia-image-embarquee:'));
    } finally {
      delete R.ctx.__okiaImages;
    }
  });

  test('une clé inconnue reste telle quelle', () => {
    R.ctx.__okiaImages = {};
    try {
      assert.ok(html('![x](okia-image-embarquee:gffffffffffffffff)').includes('okia-image-embarquee:gffffffffffffffff'));
    } finally {
      delete R.ctx.__okiaImages;
    }
  });
});

describe('Images à la manière d’Obsidian', () => {
  test('![[photo.png]] devient une image, plus « !photo.png »', () => {
    const t = R.transformWikiLinks('Avant ![[photo.png]] après');
    assert.equal(t, 'Avant ![photo](photo.png) après');
    assert.ok(!html('![[photo.png]]').includes('wiki-link'));
  });

  test('largeur, légende, chemin avec espaces et parenthèses', () => {
    assert.equal(R.transformWikiLinks('![[a/Ma photo (1).jpg|300]]'), '![Ma photo (1)|300](a/Ma%20photo%20%281%29.jpg)');
    assert.equal(R.transformWikiLinks('![[p.webp|300 x 200]]'), '![p|300x200](p.webp)');
    assert.equal(R.transformWikiLinks('![[p.png|Le lac]]'), '![Le lac](p.png)');
    assert.match(html('![[p.png|300]]'), /<img[^>]*src="p\.png"[^>]*alt="p\|300"|<img[^>]*alt="p\|300"[^>]*src="p\.png"/);
  });

  test('une note incluse reste un lien wiki, sans le « ! »', () => {
    assert.equal(R.transformWikiLinks('![[Ma note]]'),
                 '<span class="wiki-link" data-wiki="Ma note">Ma note</span>');
  });
  test('une cible déjà encodée ne l’est pas deux fois', () => {
    assert.match(R.transformWikiLinks('![[Pi%C3%A8ces jointes/a.png]]'), /\]\(Pi%C3%A8ces%20jointes\/a\.png\)/);
  });
});

// 1.7 (1 bis) — Le plan des diapositives : presentation.js réécrit le fichier, l'app l'enregistre.
describe('Plan des diapositives', () => {
  const P = charger('fr');
  vm.runInContext(fs.readFileSync(new URL('../../OKiaMarkdownViewer/Web/presentation.js', import.meta.url), 'utf8'), P.ctx);
  const { _planDuTexte: planDe, _texteDuPlan: reecrire } = P.ctx.OKIA_PRESENT;
  const md = '---\ntitle: Essai\n---\n\n# Un\n\nTexte ![a][img1]\n\n<!--\nNote un\n-->\n\n---\n\n'
    + '<!-- okia:masquee -->\n# Deux\n\n[img2]: data:image/png;base64,BBBB\n\n---\n\n'
    + '# Trois\n\n```\n---\n```\n\n---\n\n[img1]: data:image/png;base64,AAAA\n';

  test('le plan compte les masquées, pas les définitions seules ni un --- de code', () => {
    assert.deepEqual(JSON.parse(JSON.stringify(planDe(md))), [
      { titre: 'Un', masquee: false }, { titre: 'Deux', masquee: true }, { titre: 'Trois', masquee: false },
    ]);
  });

  test('réordonner, masquer, montrer, ajouter : en-tête, notes et définitions gardés', () => {
    const r = reecrire(md, [
      { source: 2, masquee: true }, { source: 0, masquee: false }, { source: 1, masquee: false }, { source: null, masquee: false },
    ]);
    assert.ok(r.startsWith('---\ntitle: Essai\n---\n\n<!-- okia:masquee -->\n# Trois'));
    assert.ok(r.includes('# Un\n\nTexte ![a][img1]\n\n<!--\nNote un\n-->'));
    assert.ok(!/okia:masquee -->\n# Deux/.test(r), 'Deux est montrée');
    assert.ok(r.includes('# Nouvelle diapositive'));
    assert.ok(r.trimEnd().endsWith('[img1]: data:image/png;base64,AAAA'));
    assert.deepEqual([...planDe(r).map((d) => d.titre)], ['Trois', 'Un', 'Deux', 'Nouvelle diapositive']);
  });

  test('supprimer une diapositive garde ses définitions pour les autres', () => {
    const r = reecrire(md, [{ source: 0, masquee: false }, { source: 2, masquee: false }]);
    assert.ok(!r.includes('# Deux'));
    assert.ok(r.includes('[img2]: data:image/png;base64,BBBB'));
    assert.deepEqual([...planDe(r).map((d) => d.titre)], ['Un', 'Trois']);
  });

  test('présenter depuis la diapositive du curseur (rangDe)', () => {
    const { rangDe } = P.ctx.OKIA_PRESENT;
    const at = (t) => md.indexOf(t);
    assert.equal(rangDe(md, at('title')), 0, 'dans l’en-tête : la première');
    assert.equal(rangDe(md, at('Texte')), 0);
    assert.equal(rangDe(md, at('Note un')), 0, 'dans les notes : sa diapositive');
    assert.equal(rangDe(md, at('# Deux')), 1, 'masquée : la suivante, au rang 1 du diaporama');
    assert.equal(rangDe(md, at('# Trois')), 1);
    assert.equal(rangDe(md, at('```\n---') + 4), 1, 'un --- de code ne coupe pas');
    assert.equal(rangDe(md, md.indexOf('\n---\n\n# Trois') + 1), 1, 'sur le séparateur : celle qui suit');
    assert.equal(rangDe('# A\n\n---\n\n# B\n\n---\n\n# C', 18), 2);
    assert.equal(rangDe('# Seule', 3), 0);
  });

  test('l’éditeur d’une diapositive : texte et notes à part, puis recomposés', () => {
    const { diapositiveSeule: seule, recomposer } = P.ctx.OKIA_PRESENT;
    const d = seule('<!-- okia:masquee -->\n# Titre\n\nTexte\n\n<!--\nMa note\n-->\n\n[img1]: data:x');
    assert.equal(d.notes, 'Ma note');
    assert.equal(d.corps, '<!-- okia:masquee -->\n# Titre\n\nTexte\n\n[img1]: data:x');
    assert.equal(recomposer(d.corps, 'Autre -- note'),
      '<!-- okia:masquee -->\n# Titre\n\nTexte\n\n<!--\nAutre — note\n-->\n\n[img1]: data:x');
    assert.equal(recomposer('# T', ''), '# T');
    assert.equal(recomposer('', 'Seule'), '<!--\nSeule\n-->');
    assert.equal(seule('```\n<!-- code -->\n```').notes, '', 'un commentaire dans du code n’est pas une note');
  });

  test('le texte suivi : dit et montré, puis le fichier réécrit', () => {
    const { texteSuivi, deTexteSuivi } = P.ctx.OKIA_PRESENT;
    const t = JSON.parse(JSON.stringify(texteSuivi(md)));
    assert.equal(t.length, 3);
    assert.equal(t[0].notes, 'Note un');
    assert.equal(t[1].masquee, true);
    assert.equal(deTexteSuivi(md, t), md, 'rien de changé : le fichier tel quel');
    // Une phrase dite devient montrée : elle sort du commentaire et entre dans la diapositive.
    t[0].corps += '\n\nNote un'; t[0].notes = '';
    const r = deTexteSuivi(md, t);
    assert.ok(r.includes('Texte ![a][img1]\n\nNote un\n\n---'), r);
    assert.ok(!r.includes('<!--\nNote un'));
    assert.ok(r.startsWith('---\ntitle: Essai\n---\n'));
    assert.ok(r.trimEnd().endsWith('[img1]: data:image/png;base64,AAAA'));
    t[2].notes = 'Dit à la fin';
    assert.ok(deTexteSuivi(md, t).includes('# Trois\n\n```\n---\n```\n\n<!--\nDit à la fin\n-->'));
    assert.equal(deTexteSuivi(md, t.slice(1)), null, 'un plan qui ne correspond plus : rien');
  });

  test('dupliquer', () => {
    const r = reecrire(md, [{ source: 0, masquee: false }, { source: 0, masquee: false }, { source: 1, masquee: true }, { source: 2, masquee: false }]);
    assert.equal(r.split('Note un').length - 1, 2);
    assert.equal(reecrire(md, []), null);
  });

  test('où commence chaque diapositive (mdviewer_present)', () => {
    const debuts = Array.from(P.ctx.OKIA_PRESENT._debutsDuPlan(md));
    assert.equal(debuts.length, 3);
    assert.ok(md.slice(debuts[0]).startsWith('# Un'));
    assert.ok(md.slice(debuts[1]).startsWith('<!-- okia:masquee -->'));
    assert.ok(md.slice(debuts[2]).startsWith('# Trois'));
  });
});

describe('SVG des assistants (1.7, 11/12/2026)', () => {
  const svgDe = (h) => [...h.matchAll(/data:image\/svg\+xml;base64,([A-Za-z0-9+/=]+)/g)]
    .map((m) => Buffer.from(m[1], 'base64').toString('utf8'));
  const enImage = (svg) => `![x][i1]\n\n[i1]: data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}\n`;

  test('sans xmlns, avec & nu, &nbsp; ou « < 5 % » : réparé, sinon <img> ne l\'affiche pas', () => {
    const [svg] = svgDe(html(enImage('<svg viewBox="0 0 10 10"><text>IA & travail&nbsp;: < 5 %</text></svg>')));
    assert.match(svg, /^<svg width="1200" height="1200" xmlns="http:\/\/www\.w3\.org\/2000\/svg" viewBox/);
    assert.match(svg, /IA &amp; travail&#160;: &lt; 5 %/);
  });

  test('xlink déclaré quand il sert ; CDATA et commentaires laissés tels quels', () => {
    const s = R.svgRepare('<svg xmlns="http://www.w3.org/2000/svg"><use xlink:href="#a"/><style><![CDATA[a&b<c]]></style><!-- a & b --></svg>');
    assert.match(s, /xmlns:xlink="http:\/\/www\.w3\.org\/1999\/xlink"/);
    assert.match(s, /<!\[CDATA\[a&b<c\]\]>/);
    assert.match(s, /<!-- a & b -->/);
  });

  test('sans taille en pixels (viewBox seul, width="100%") : celle du viewBox, sinon il tombe à zéro sous le bouton ⤢', () => {
    assert.match(R.svgRepare('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 450"></svg>'), /^<svg width="1200" height="675" /);
    assert.match(R.svgRepare('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0,0,1600,900" width="100%"></svg>'),
                 /^<svg width="1600" height="900" xmlns="http:\/\/www\.w3\.org\/2000\/svg" viewBox="0,0,1600,900">/);
    // Ni taille ni viewBox : la boîte par défaut du navigateur (300 × 150) le montre déjà.
    assert.equal(R.svgRepare('<svg xmlns="http://www.w3.org/2000/svg"></svg>'), '<svg xmlns="http://www.w3.org/2000/svg"></svg>');
  });

  test('un SVG correct passe à l\'identique', () => {
    const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="20" viewBox="0 0 10 10"><text>A &amp; B &#8212; &lt;5</text></svg>';
    assert.equal(R.svgRepare(svg), svg);
    assert.equal(svgDe(html(enImage(svg)))[0], svg);
  });
});

// 1.7 — Ce que le plan de test laissait à la main et qui se joue sans navigateur (13/12/2026).
describe('Formules écrites comme les assistants (297)', () => {
  test('\\(…\\) dans une phrase et \\[…\\] seule sur sa ligne deviennent des formules', () => {
    const h = md('Le carré \\(x^2\\) grandit vite.\n\n\\[ E = mc^2 \\]\n');
    assert.match(h, /data-tex="x\^2"/);
    assert.match(h, /data-tex=" ?E = mc\^2 ?"/);
  });

  test('un renvoi « \\[1\\] » dans une phrase n\'est pas une formule lisible', () => {
    const h = md('Comme le dit l\'article \\[1\\], la suite.');
    // Le renvoi garde son 1, en clair ou en formule : il ne disparaît pas.
    assert.match(h.replace(/<[^>]+>/g, ''), /1/);
  });
});

describe('La coloration du code (301, 304)', () => {
  const C = (() => {
    const ctx = { console, document: R.ctx.document, navigator: { userAgent: 'node' } };
    ctx.window = ctx;
    vm.createContext(ctx);
    vm.runInContext(fs.readFileSync(new URL('../../OKiaMarkdownViewer/Web/coloration.js', import.meta.url), 'utf8'), ctx);
    return ctx.OKIA_COLORATION;
  })();
  const classes = (code, famille) => [...C.colorer(code, famille).matchAll(/okia-tk-(\w+)">([^<]*)</g)].map(m => m[1] + ':' + m[2]);

  test('dix langages courants ont leurs familles, sans réseau', () => {
    for (const f of ['swift', 'python', 'js', 'sql', 'sh', 'json', 'yaml', 'html', 'css', 'diff']) {
      assert.ok(C.familles.includes(f), `famille ${f} absente`);
    }
  });

  test('Python : mot-clé, chaîne, commentaire', () => {
    const k = classes('def f(x):\n    return "ok"  # fini', 'python');
    assert.ok(k.includes('k:def') && k.includes('k:return'), k.join(' '));
    assert.ok(k.some(t => t.startsWith('s:') && t.includes('ok')), k.join(' '));
    assert.ok(k.some(t => t.startsWith('c:#')), k.join(' '));
  });

  test('le texte reste intact et échappé', () => {
    const code = 'if (a < b && c > "d") { return; }';
    const h = C.colorer(code, 'js');
    assert.doesNotMatch(h, /<(?!\/?span)/);
    assert.equal(h.replace(/<[^>]+>/g, '').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&').replace(/&quot;/g, '"'), code);
  });

  test('klingon et neuralese, pour s\'amuser', () => {
    assert.ok(C.familles.includes('klingon') && C.familles.includes('neuralese'));
    assert.ok(classes('// Qapla\'\n', 'klingon').some(t => t.startsWith('c:')));
    assert.ok(classes('<|begin|> attention [MASK]', 'neuralese').some(t => t.startsWith('p:')));
  });

  test('le prompt : rubrique, rôle, balise, variable, mots qui crient, commentaire', () => {
    const k = classes('## Objectif\nSystem: tu es précis.\n<sujet>{{sujet}}</sujet>\nNE JAMAIS inventer.\n<!-- note -->', 'prompt');
    assert.ok(k.includes('k:## Objectif'), k.join(' | '));
    assert.ok(k.some(t => t.startsWith('f:System')), k.join(' | '));
    assert.ok(k.includes('m:&lt;sujet&gt;') && k.includes('m:&lt;/sujet&gt;'), k.join(' | '));
    assert.ok(k.includes('v:{{sujet}}'), k.join(' | '));
    assert.ok(k.some(t => t.startsWith('x:')), k.join(' | '));
    assert.ok(k.includes('c:&lt;!-- note --&gt;'), k.join(' | '));
  });
});

describe('Les images rangées en fin de fichier (13/12/2026)', () => {
  // Un bloc de code resté ouvert (un `~~~` collé à une balise HTML) avalait la définition, une fois
  // l'image remplacée par sa clé dans l'app : l'illustration s'affichait en « ![…][x] ».
  const doc = (adresse) => '---\ntitre: Prompt\n---\n![Illustration][illustration-1]\n\n<exemple>\n~~~markdown\n# Exemple\n\ntexte\n~~~\n</exemple>\n\nFin.\n\n[illustration-1]: ' + adresse + '\n';
  test('une définition en data: devient une image', () => {
    assert.match(html(doc('data:image/png;base64,iVBORw0KGgo=')), /<img[^>]+src="data:image\/png;base64,iVBORw0KGgo="/);
  });
  test('une définition déjà remplacée par sa clé aussi', () => {
    const h = html(doc('okia-image-embarquee:g0011223344556677'));
    assert.match(h, /<img[^>]+src="okia-image-embarquee:g0011223344556677"/);
    assert.doesNotMatch(h, /!\[Illustration\]/);
  });
});

describe('Les champs de formulaire (13/12/2026)', () => {
  // Les mêmes lignes et le même ordre que `ChampsFormulaire` dans l'app : la page envoie le rang du
  // champ rempli, l'app l'écrit à ce rang.
  const doc = [
    '# Inscription', '', 'Nom:: ___', '- **Prénom**:: Jean', "Date d'arrivée:: AAAA-MM-JJ", 'Heure:: HH:MM',
    'Personnes:: 2', 'Repas:: (x) viande ( ) végétarien', 'Pays:: {Suisse, (France), Italie}',
    "> J'accepte les conditions:: [ ]", '', '```cpp', 'Code:: std::vector', '```', '<!--', 'Note:: cachée', '-->',
    'Utilise std::vector pour la liste.', '## Titre:: pas un champ', '[Lien](https://exemple.ch):: non',
  ].join('\n');
  test('chaque ligne de champ devient un repère, numéroté dans l’ordre', () => {
    const h = html(doc);
    const rangs = [...h.matchAll(/class="okia-champ" data-rang="(\d+)" data-libelle="([^"]*)"/g)].map((m) => [m[1], decodeURIComponent(m[2])]);
    assert.deepEqual(rangs, [['0', 'Nom'], ['1', '**Prénom**'], ['2', "Date d'arrivée"], ['3', 'Heure'], ['4', 'Personnes'],
      ['5', 'Repas'], ['6', 'Pays'], ['7', "J'accepte les conditions"]]);
    assert.match(h, /<span class="okia-champ-libelle"><strong>Prénom<\/strong><\/span>/);
    assert.match(h, /Code:: std::vector/);
    assert.doesNotMatch(h, /data-libelle="Titre"/);
  });
  test('la sorte se lit à la valeur, comme dans l’app', () => {
    const a = (v) => R.analyserChamp(v);
    assert.equal(a('___').sorte, 'texte');
    assert.equal(a('Jean').valeur, 'Jean');
    assert.equal(a('AAAA-MM-JJ').sorte, 'date');
    assert.equal(a('YYYY-MM-DD').valeur, '');
    assert.equal(a('2026-12-20').valeur, '2026-12-20');
    assert.equal(a('HH:MM').sorte, 'heure');
    assert.equal(a('2,5').sorte, 'nombre');
    assert.equal(JSON.stringify(a('(x) viande ( ) végétarien').options), '["viande","végétarien"]');
    assert.equal(a('{Suisse, (France), Italie}').retenu, 'France');
    assert.equal(a('[x]').valeur, 'x');
  });
});

describe('Le code reste du code (13/12/2026)', () => {
  test('un exemple ```mermaid ou ```leaflet dans un bloc ````prompt reste du texte', () => {
    const h = html('````prompt\nSystem:\n\n```mermaid\nflowchart\n  A --> B\n```\n\n```leaflet\nid: x\nmarker: default, 46, 7, [[Lieu]]\n```\n\n[[Lien]] et ==surligné==\n````\n\n```mermaid\nflowchart\n  C --> D\n```');
    assert.equal((h.match(/<pre class="mermaid">/g) || []).length, 1);
    assert.doesNotMatch(h, /okia-map/);
    assert.match(h, /class="language-prompt"/);
    assert.match(h, /```mermaid\nflowchart\n  A --&gt; B\n```/);
    assert.match(h, /\[\[Lien\]\] et ==surligné==/);
  });

  test('un exemple dans un bloc ~~~markdown aussi', () => {
    const h = html('~~~markdown\n```mermaid\ntimeline\n```\n~~~');
    assert.doesNotMatch(h, /<pre class="mermaid">/);
  });
});


describe('La table des matières (13/12/2026)', () => {
  test('les marqueurs, seuls sur leur ligne, deviennent la table ; ailleurs, rien', () => {
    for (const m of ['[TOC]', '[toc]', '[[_TOC_]]', '[[TOC]]', '${toc}', '  [TOC]  ']) {
      const h = html(['# Titre', '', m, '', '## Un', '', 'texte'].join('\n'));
      assert.match(h, /<nav class="okia-tdm" aria-label="Table des matières"><p class="okia-tdm-titre">Table des matières<\/p><\/nav>/, m);
    }
    const ailleurs = html(['# Titre', '', 'Voir [TOC] plus bas.', '', '`[TOC]`', '', '```', '[TOC]', '```'].join('\n'));
    assert.doesNotMatch(ailleurs, /okia-tdm/);
    assert.match(ailleurs, /\[TOC\]/);
  });
  test('le titre suit la langue du document, sinon celle de l’app', () => {
    assert.match(R.transformTableDesMatieres('[TOC]', 'de'), /Inhalt/);
    assert.match(R.transformTableDesMatieres('[TOC]', 'ja'), /目次/);
    assert.match(R.transformTableDesMatieres('[TOC]', 'xx'), /Table des matières/);
  });
});

describe('La carte de lien (13/12/2026)', () => {
  test('« Insérer › Lien internet » donne la citation que poserCartesLiens reconnaît', () => {
    const h = html(['# T', '', '> [![Le titre](images/v.jpg)](https://exemple.ch/a)', '>',
      '> **[Le titre](https://exemple.ch/a)**  ', '> *Exemple*', '>', '> Le résumé.'].join('\n'));
    assert.match(h, /<blockquote>\s*<p><a href="https:\/\/exemple\.ch\/a"><img [^>]*src="images\/v\.jpg"[^>]*><\/a><\/p>\s*<p><strong><a href="https:\/\/exemple\.ch\/a">Le titre<\/a><\/strong><br><em>Exemple<\/em><\/p>\s*<p>Le résumé\.<\/p>\s*<\/blockquote>/);
  });
  test('Deux liens insérés l\'un après l\'autre restent deux citations voisines (la liste compacte)', () => {
    const carte = (u) => ['> [![T](images/v.jpg)](' + u + ')', '>', '> **[T](' + u + ')**  ', '> *Site*', '>', '> Résumé.'].join('\n');
    const h = html(['# T', '', carte('https://a.ch/'), '', carte('https://b.ch/'), ''].join('\n'));
    assert.match(h, /<\/blockquote>\s*<blockquote>/);
    assert.equal((h.match(/<blockquote>/g) || []).length, 2);
  });
});

describe('La case vide (16/12/2026)', () => {
  test('« - [ ] » sans texte est une case, comme le compte CasesACocher', () => {
    const h = html(['# Contact', '', '## À faire', '', '- [ ] ', '- [ ] Appeler', '- [x]'].join('\n'));
    assert.equal((h.match(/type="checkbox"/g) || []).length, 3);
    assert.doesNotMatch(h, /<li>\[ \]<\/li>/);
  });
  test('dans un bloc de code, rien ne change', () => {
    const h = html(['```', '- [ ]', '```'].join('\n'));
    assert.doesNotMatch(h, /type="checkbox"/);
  });
});

// Deux fonctions du même nom au même niveau de render.js : la seconde efface la première, sans
// erreur. C'est arrivé deux fois : « blocsLecture » (la reprise de lecture masquait l'écoute, du 13 au
// 18/12/2026) et « poserSeparateur » (les exports masquaient les séparateurs du livre, du 19/11).
describe('render.js', () => {
  test('pas deux fonctions du même nom au premier niveau', () => {
    const source = fs.readFileSync(new URL('../../OKiaMarkdownViewer/Web/render.js', import.meta.url), 'utf8');
    const noms = [...source.matchAll(/^  function ([A-Za-z0-9_$]+)\s*\(/gm)].map((m) => m[1]);
    const doublons = [...new Set(noms.filter((n, i) => noms.indexOf(n) !== i))];
    assert.deepEqual(doublons, []);
  });

  test('l\'écoute reçoit des phrases, pas des éléments de la page', () => {
    // Du JSON pour LecteurVocal (une chaîne), même sans page ; la fonction masquante rendait un tableau.
    assert.equal(typeof R.ctx.OKIA.blocsLecture(), 'string');
  });
});
