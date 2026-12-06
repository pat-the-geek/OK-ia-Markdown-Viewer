/* =========================================================================
   md Viewer — la section « Entités » d'un document devient un diagramme.

   Patrick, 6/12/2026 : « penses-tu qu'il est possible dans le visualisateur de présenter les
   entités sous la forme de diagramme plutôt que d'une liste », puis « ceci peut être une option à
   activer dans le document… cette option fonctionnerait comme pour les graphiques, ceux qui sont
   produits depuis les tableaux ».

   Comme graphiques.js : une pastille sur le titre de la section ; elle change la liste en
   diagramme, et revient. Le choix est gardé par document (une empreinte des noms), sur
   l'appareil. Option Analytic : sans elle, aucune pastille.

   - Les nœuds : les noms de la liste, à la couleur de leur genre, à la taille de leur nombre
     (« Agence France-Presse (456) »).
   - Les liens : deux noms cités dans un même paragraphe du document. Puis, si l'appareil a son
     modèle de langue, les relations qu'il lit dans le texte (« finance », « siège à ») : un lien
     nommé, plus fort. L'app répond à `relationsEntites` par `relations(cle, liste)`.
   - Chaque nom garde ses trois liens les plus significatifs (documents communs rapportés à la
     présence de chacun, comme le graphe du coffre) : sinon le plus cité se relie à tout.
   - Placement par forces (Fruchterman-Reingold), toujours le même pour les mêmes noms, sans
     chevauchement ; les noms sans lien se rangent dessous.
   - Toucher un nom : ses liens et leurs relations ressortent ; le toucher encore ouvre sa fiche.
   - La liste reste dans la page, cachée : traduction, recherche, export Word et PowerPoint la
     voient toujours.
   ========================================================================= */
(function () {
  'use strict';

  /* ---- Langue et libellés --------------------------------------------------- */

  function langue() {
    try { return (window.OKIA && window.OKIA.langue && window.OKIA.langue()) || 'fr'; } catch (e) { return 'fr'; }
  }

  var STRINGS = {
    'Afficher en diagramme': { en: 'Show as diagram', de: 'Als Diagramm anzeigen', es: 'Mostrar como diagrama',
      it: 'Mostra come diagramma', ja: '図で表示', ko: '다이어그램으로 보기', 'zh-Hans': '以关系图显示',
      'pt-BR': 'Mostrar como diagrama', nl: 'Als diagram tonen', ru: 'Показать схемой', uk: 'Показати схемою',
      tr: 'Diyagram olarak göster', vi: 'Hiển thị dạng sơ đồ', hi: 'आरेख के रूप में दिखाएँ' },
    'Revenir à la liste': { en: 'Back to list', de: 'Zurück zur Liste', es: 'Volver a la lista',
      it: 'Torna all’elenco', ja: 'リストに戻る', ko: '목록으로 돌아가기', 'zh-Hans': '返回列表',
      'pt-BR': 'Voltar à lista', nl: 'Terug naar lijst', ru: 'Вернуться к списку', uk: 'Повернутися до списку',
      tr: 'Listeye dön', vi: 'Quay lại danh sách', hi: 'सूची पर वापस जाएँ' },
    'Liens : cités dans un même paragraphe.': { en: 'Links: named in the same paragraph.',
      de: 'Verbindungen: im selben Absatz genannt.', es: 'Vínculos: citados en un mismo párrafo.',
      it: 'Collegamenti: citati nello stesso paragrafo.', ja: 'つながり：同じ段落に登場。',
      ko: '연결: 같은 단락에 등장.', 'zh-Hans': '连线：出现在同一段落。', 'pt-BR': 'Ligações: citados no mesmo parágrafo.',
      nl: 'Verbanden: in dezelfde alinea genoemd.', ru: 'Связи: упомянуты в одном абзаце.',
      uk: 'Зв’язки: згадані в одному абзаці.', tr: 'Bağlar: aynı paragrafta geçenler.',
      vi: 'Liên kết: cùng xuất hiện trong một đoạn.', hi: 'संबंध: एक ही अनुच्छेद में उल्लिखित।' },
    'Le modèle de l’appareil lit les relations…': { en: 'The on-device model is reading the relations…',
      de: 'Das Modell des Geräts liest die Beziehungen …', es: 'El modelo del dispositivo lee las relaciones…',
      it: 'Il modello del dispositivo legge le relazioni…', ja: 'デバイスのモデルが関係を読み取っています…',
      ko: '기기 모델이 관계를 읽는 중…', 'zh-Hans': '设备上的模型正在读取关系…',
      'pt-BR': 'O modelo do aparelho está lendo as relações…', nl: 'Het model van het apparaat leest de relaties…',
      ru: 'Модель устройства читает связи…', uk: 'Модель пристрою читає зв’язки…',
      tr: 'Cihazdaki model ilişkileri okuyor…', vi: 'Mô hình trên thiết bị đang đọc các quan hệ…',
      hi: 'डिवाइस का मॉडल संबंध पढ़ रहा है…' },
    'Relations lues par le modèle de l’appareil.': { en: 'Relations read by the on-device model.',
      de: 'Beziehungen vom Modell des Geräts gelesen.', es: 'Relaciones leídas por el modelo del dispositivo.',
      it: 'Relazioni lette dal modello del dispositivo.', ja: '関係はデバイスのモデルが読み取りました。',
      ko: '관계는 기기 모델이 읽었습니다.', 'zh-Hans': '关系由设备上的模型读取。',
      'pt-BR': 'Relações lidas pelo modelo do aparelho.', nl: 'Relaties gelezen door het model van het apparaat.',
      ru: 'Связи прочитаны моделью устройства.', uk: 'Зв’язки прочитані моделлю пристрою.',
      tr: 'İlişkiler cihazdaki model tarafından okundu.', vi: 'Quan hệ do mô hình trên thiết bị đọc.',
      hi: 'संबंध डिवाइस के मॉडल ने पढ़े।' },
    'Le modèle de l’appareil n’est pas disponible.': { en: 'The on-device model is not available.',
      de: 'Das Modell des Geräts ist nicht verfügbar.', es: 'El modelo del dispositivo no está disponible.',
      it: 'Il modello del dispositivo non è disponibile.', ja: 'デバイスのモデルは利用できません。',
      ko: '기기 모델을 사용할 수 없습니다.', 'zh-Hans': '设备上的模型不可用。',
      'pt-BR': 'O modelo do aparelho não está disponível.', nl: 'Het model van het apparaat is niet beschikbaar.',
      ru: 'Модель устройства недоступна.', uk: 'Модель пристрою недоступна.',
      tr: 'Cihazdaki model kullanılamıyor.', vi: 'Mô hình trên thiết bị không khả dụng.',
      hi: 'डिवाइस का मॉडल उपलब्ध नहीं है।' },
    'Pointillés : ce que votre coffre relie au-delà de ce document — noms cités ensemble ailleurs, ou liés par Wikidata.': {
      en: 'Dotted: what your vault links beyond this document — names cited together elsewhere, or linked by Wikidata.',
      de: 'Gepunktet: was Ihr Tresor über dieses Dokument hinaus verbindet — anderswo zusammen genannte Namen oder über Wikidata verbunden.',
      es: 'Punteado: lo que tu bóveda enlaza más allá de este documento — nombres citados juntos en otros lugares, o enlazados por Wikidata.',
      it: 'Tratteggiato: ciò che il tuo archivio collega oltre questo documento — nomi citati insieme altrove, o collegati da Wikidata.',
      ja: '点線：この文書を超えて保管庫がつなぐもの — 他の文書で一緒に登場する名前、または Wikidata によるつながり。',
      ko: '점선: 보관함이 이 문서 너머로 잇는 것 — 다른 문서에 함께 등장한 이름, 또는 Wikidata로 연결된 이름.',
      'zh-Hans': '虚线：资料库在本文档之外建立的关联——在其他文档中一同出现的名称，或由 Wikidata 关联。',
      'pt-BR': 'Pontilhado: o que seu cofre liga além deste documento — nomes citados juntos em outros lugares, ou ligados pelo Wikidata.',
      nl: 'Gestippeld: wat je kluis verbindt buiten dit document — namen die elders samen voorkomen, of verbonden via Wikidata.',
      ru: 'Пунктир: то, что ваше хранилище связывает за пределами документа, — имена, упомянутые вместе в других местах, или связи из Wikidata.',
      uk: 'Пунктир: те, що ваше сховище пов’язує поза цим документом, — імена, згадані разом деінде, або зв’язки з Wikidata.',
      tr: 'Noktalı: kasanızın bu belgenin ötesinde bağladıkları — başka yerlerde birlikte geçen adlar ya da Wikidata bağları.',
      vi: 'Nét chấm: những gì kho của bạn nối ngoài tài liệu này — các tên cùng xuất hiện ở nơi khác, hoặc liên kết qua Wikidata.',
      hi: 'बिंदीदार: इस दस्तावेज़ से आगे आपकी तिजोरी जो जोड़ती है — कहीं और साथ उल्लिखित नाम, या Wikidata से जुड़े।' },
    '1 document en commun': { en: '1 document in common', de: '1 gemeinsames Dokument',
      es: '1 documento en común', it: '1 documento in comune', ja: '共通の文書 1 件', ko: '공통 문서 1개',
      'zh-Hans': '共同文档 1 篇', 'pt-BR': '1 documento em comum', nl: '1 gemeenschappelijk document',
      ru: '1 общий документ', uk: '1 спільний документ', tr: '1 ortak belge', vi: '1 tài liệu chung',
      hi: '1 साझा दस्तावेज़' },
    '{n} documents en commun': { en: '{n} documents in common', de: '{n} gemeinsame Dokumente',
      es: '{n} documentos en común', it: '{n} documenti in comune', ja: '共通の文書 {n} 件', ko: '공통 문서 {n}개',
      'zh-Hans': '共同文档 {n} 篇', 'pt-BR': '{n} documentos em comum', nl: '{n} gemeenschappelijke documenten',
      ru: 'общих документов: {n}', uk: 'спільних документів: {n}', tr: '{n} ortak belge', vi: '{n} tài liệu chung',
      hi: '{n} साझा दस्तावेज़' },
    'Sans lien': { en: 'No link', de: 'Ohne Verbindung', es: 'Sin vínculo', it: 'Senza collegamento',
      ja: 'つながりなし', ko: '연결 없음', 'zh-Hans': '无连线', 'pt-BR': 'Sem ligação', nl: 'Zonder verband',
      ru: 'Без связей', uk: 'Без зв’язків', tr: 'Bağsız', vi: 'Không liên kết', hi: 'बिना संबंध' },
    'Toucher un nom montre ses liens ; le toucher encore ouvre sa fiche.': {
      en: 'Tap a name to see its links; tap it again to open its card.',
      de: 'Einen Namen antippen zeigt seine Verbindungen; erneut antippen öffnet sein Profil.',
      es: 'Toca un nombre para ver sus vínculos; tócalo otra vez para abrir su ficha.',
      it: 'Tocca un nome per vederne i collegamenti; toccalo di nuovo per aprirne la scheda.',
      ja: '名前をタップするとつながりを表示、もう一度タップでカードを開きます。',
      ko: '이름을 누르면 연결이 보이고, 다시 누르면 카드가 열립니다.',
      'zh-Hans': '轻点名称查看其连线，再次轻点打开其卡片。',
      'pt-BR': 'Toque num nome para ver suas ligações; toque de novo para abrir a ficha.',
      nl: 'Tik op een naam om de verbanden te zien; tik nog eens om de kaart te openen.',
      ru: 'Коснитесь имени, чтобы увидеть связи; ещё раз — чтобы открыть карточку.',
      uk: 'Торкніться імені, щоб побачити зв’язки; ще раз — щоб відкрити картку.',
      tr: 'Bağlarını görmek için bir ada dokunun; kartını açmak için yeniden dokunun.',
      vi: 'Chạm vào một tên để xem liên kết; chạm lần nữa để mở thẻ.',
      hi: 'किसी नाम को छूकर उसके संबंध देखें; फिर छूकर उसका कार्ड खोलें।' }
  };
  function TXT(k) {
    var l = langue();
    if (l === 'fr') return k;
    var t = STRINGS[k];
    return (t && t[l]) || (t && t.en) || k;
  }

  /* ---- La section ------------------------------------------------------------ */

  // Le titre de la section, comme render.js le reconnaît (isEntityHeading) : quinze langues.
  var TITRE_RE = /^(?:entit(?:es?|y|ies|a|at(?:en)?|aet(?:en)?|eit(?:en)?)|entidad(?:es)?|thuc the|varl[iı]klar)$/;
  var TITRES = { 'エンティティ': 1, '개체': 1, '实体': 1, 'сущности': 1, 'сутності': 1, 'इकाइयाँ': 1,
                 'varlıklar': 1, 'varliklar': 1 };
  function estTitreEntites(texte) {
    var brut = (texte || '').trim().toLowerCase();
    if (brut.normalize) brut = brut.normalize('NFC');
    if (brut in TITRES) return true;
    var ascii = brut.normalize ? brut.normalize('NFD').replace(/[̀-ͯ]/g, '') : brut;
    return TITRE_RE.test(ascii);
  }
  function niveau(el) { var m = /^H([1-6])$/.exec(el.tagName || ''); return m ? +m[1] : 0; }

  /** La section : son titre, ses éléments jusqu'au titre suivant de même niveau ou plus haut. */
  function trouverSection(container) {
    var titres = container.querySelectorAll('h1, h2, h3, h4, h5, h6');
    for (var i = 0; i < titres.length; i++) {
      var h = titres[i];
      if (!estTitreEntites(texteTitre(h))) continue;
      var n = niveau(h), elements = [], el = h.nextElementSibling, genre = null, noms = [];
      while (el && !(niveau(el) && niveau(el) <= n)) {
        elements.push(el);
        el = el.nextElementSibling;
      }
      // Les noms, dans l'ordre de la liste, avec leur genre (le sous-titre) et leur nombre.
      var vus = {};
      elements.forEach(function (e) {
        if (niveau(e)) { genre = { nom: e.textContent.trim(), couleur: e.style.color || '' }; return; }
        Array.prototype.forEach.call(e.querySelectorAll('.wiki-link'), function (w) {
          var nom = (w.getAttribute('data-wiki') || w.textContent || '').trim();
          if (!nom || vus[nom]) return;
          vus[nom] = 1;
          noms.push({ nom: nom, genre: genre ? genre.nom : '', couleur: genre ? genre.couleur : '',
                      nombre: nombreApres(w) });
        });
      });
      if (noms.length >= 2) return { titre: h, elements: elements, noms: noms };
    }
    return null;
  }
  // Le titre sans la pastille.
  function texteTitre(h) {
    var t = '';
    Array.prototype.forEach.call(h.childNodes, function (c) {
      if (!(c.classList && c.classList.contains('okia-eg-bascule'))) t += c.textContent;
    });
    return t;
  }
  // « [[Nom]] (456) » : le nombre qui suit le nom.
  function nombreApres(w) {
    var n = w.nextSibling, t = '';
    for (var k = 0; n && k < 3; k++, n = n.nextSibling) {
      if (n.nodeType === 3) t += n.nodeValue; else break;
    }
    var m = /^\s*\(\s*([\d\s'’., ]+)\s*\)/.exec(t);
    if (!m) return null;
    var v = parseInt(m[1].replace(/[^\d]/g, ''), 10);
    return isFinite(v) ? v : null;
  }

  /* ---- Le graphe ------------------------------------------------------------- */

  var MAX_NOMS = 60;

  /** Les paragraphes du document où chaque nom paraît (hors de la section). */
  function paragraphes(container, section, index) {
    var parNom = {}, blocs = [];
    Array.prototype.forEach.call(container.querySelectorAll('mark.ner-tag'), function (m) {
      if (section.elements.some(function (e) { return e.contains(m); })) return;
      var i = index[m.textContent.trim()];
      if (i === undefined) return;
      var b = m.closest('p, li, td, th, dd, dt, blockquote, figcaption, h4, h5, h6') || m.parentNode;
      var k = blocs.indexOf(b);
      if (k < 0) { k = blocs.length; blocs.push(b); }
      (parNom[i] = parNom[i] || {})[k] = 1;
    });
    return parNom;
  }

  /** Le texte lu par le modèle : le document sans la section d'entités. */
  function texteDuDocument(container, section) {
    var t = [];
    Array.prototype.forEach.call(container.querySelectorAll('p, li, td, blockquote, h1, h2, h3, h4, h5, h6'), function (b) {
      if (b === section.titre || section.elements.some(function (e) { return e.contains(b); })) return;
      if (b.closest('pre, .mermaid, .okia-map, .okia-graphique, .okia-eg-carte, .footnotes, .ner-legend')) return;
      if (b.querySelector('p, li')) return;
      var s = b.textContent.replace(/\s+/g, ' ').trim();
      if (s) t.push(s);
    });
    return t.join('\n');
  }

  function cle(noms) {
    var s = noms.map(function (n) { return n.nom; }).join('\u001f'), h = 5381;
    for (var i = 0; i < s.length; i++) h = ((h << 5) + h + s.charCodeAt(i)) | 0;
    return (h >>> 0).toString(36) + '-' + noms.length;
  }

  /**
   * Les liens : les paragraphes communs, puis les relations du modèle. Chaque nom garde ses trois
   * liens les plus significatifs ; une relation nommée reste toujours.
   */
  function liens(n, parNom, relations) {
    var paires = {};
    function paire(a, b) {
      if (a === b) return null;
      var k = a < b ? a + ':' + b : b + ':' + a;
      return paires[k] || (paires[k] = { a: Math.min(a, b), b: Math.max(a, b), communs: 0, relation: null });
    }
    var compte = [];
    for (var i = 0; i < n; i++) compte[i] = parNom[i] ? Object.keys(parNom[i]).length : 0;
    for (var a = 0; a < n; a++) {
      if (!parNom[a]) continue;
      for (var b = a + 1; b < n; b++) {
        if (!parNom[b]) continue;
        var c = 0;
        for (var k in parNom[a]) if (parNom[b][k]) c++;
        if (c) paire(a, b).communs = c;
      }
    }
    (relations || []).forEach(function (r) {
      var p = paire(r.a, r.b);
      if (!p) return;
      p.relation = p.relation ? p.relation : r.r;
      p.communs += 2;
    });
    var liste = Object.keys(paires).map(function (k) { return paires[k]; });
    liste.forEach(function (l) {
      l.affinite = l.communs / Math.sqrt(Math.max(1, compte[l.a] + (l.relation ? 2 : 0)) *
                                         Math.max(1, compte[l.b] + (l.relation ? 2 : 0)));
    });
    var garde = {};
    for (var x = 0; x < n; x++) {
      liste.filter(function (l) { return l.a === x || l.b === x; })
        .sort(function (p, q) { return q.affinite - p.affinite || q.communs - p.communs; })
        .forEach(function (l, rang) { if (rang < 3 || l.relation) garde[l.a + ':' + l.b] = l; });
    }
    return Object.keys(garde).map(function (k) { return garde[k]; });
  }

  /**
   * Les ponts entre les grappes (Wikidata et le coffre, `PontsEntites` côté app) : seulement ceux
   * qui relient deux grappes encore séparées, les sûrs d'abord (Wikidata), puis les plus forts —
   * juste assez pour tout relier, pas une pelote.
   */
  function relierGrappes(n, ls, ponts) {
    if (!ponts || !ponts.length) return ls;
    var chef = [];
    for (var i = 0; i < n; i++) chef[i] = i;
    function racine(x) { while (chef[x] !== x) { chef[x] = chef[chef[x]]; x = chef[x]; } return x; }
    ls.forEach(function (l) { chef[racine(l.a)] = racine(l.b); });
    var tries = ponts.slice().sort(function (p, q) {
      return (q.sorte === 'wikidata') - (p.sorte === 'wikidata') || q.force - p.force || q.n - p.n;
    });
    var ajoutes = [];
    tries.forEach(function (p) {
      var ra = racine(p.a), rb = racine(p.b);
      if (ra === rb) return;
      chef[ra] = rb;
      ajoutes.push({ a: Math.min(p.a, p.b), b: Math.max(p.a, p.b), communs: 0, relation: motDuPont(p),
                     pont: p.sorte, force: p.force, n: p.n });
    });
    return ls.concat(ajoutes);
  }

  function motDuPont(p) {
    return p.sorte === 'wikidata' ? p.r
         : (p.n === 1 ? TXT('1 document en commun') : TXT('{n} documents en commun').replace('{n}', p.n));
  }

  /**
   * Une fois les grappes placées, chaque pont prend, parmi ceux de même sorte et de force voisine
   * entre les deux mêmes grappes, le plus court : il ne traverse pas une constellation entière.
   */
  function raccourcirPonts(ls, ponts, noeuds) {
    if (!ponts || !ponts.length) return;
    var chef = noeuds.map(function (_, i) { return i; });
    function racine(x) { while (chef[x] !== x) { chef[x] = chef[chef[x]]; x = chef[x]; } return x; }
    ls.forEach(function (l) { if (!l.pont) chef[racine(l.a)] = racine(l.b); });
    function longueur(a, b) { var dx = noeuds[a].x - noeuds[b].x, dy = noeuds[a].y - noeuds[b].y; return dx * dx + dy * dy; }
    ls.forEach(function (l) {
      if (!l.pont) return;
      var ga = racine(l.a), gb = racine(l.b), mieux = null, d = longueur(l.a, l.b);
      ponts.forEach(function (p) {
        if (p.sorte !== l.pont) return;
        var pa = racine(p.a), pb = racine(p.b);
        if (!((pa === ga && pb === gb) || (pa === gb && pb === ga))) return;
        if (p.sorte === 'coffre' && p.force < 0.8 * l.force) return;
        var dp = longueur(p.a, p.b);
        if (dp < d) { d = dp; mieux = p; }
      });
      if (mieux) {
        l.a = Math.min(mieux.a, mieux.b); l.b = Math.max(mieux.a, mieux.b);
        l.relation = motDuPont(mieux); l.n = mieux.n; l.force = mieux.force;
      }
    });
  }

  // Un hasard toujours le même : le même graphe pour les mêmes noms.
  function alea(graine) {
    var s = graine >>> 0 || 1;
    return function () { s ^= s << 13; s ^= s >>> 17; s ^= s << 5; return ((s >>> 0) % 100000) / 100000; };
  }

  /** Placement par forces des noms liés, grappe par grappe ; ceux sans lien, dessous, en rangées.
   *  Les noms gardent leur taille : une grappe trop large se resserre en largeur et s'allonge. */
  function placer(noeuds, ls, L, graine, proportion) {
    var lies = {}, voisins = {};
    // Les grappes se forment par les liens du document ; un pont (coffre, Wikidata) ne fond pas
    // deux constellations en une, il les range côte à côte.
    ls.forEach(function (l) {
      lies[l.a] = 1; lies[l.b] = 1;
      if (l.pont) return;
      (voisins[l.a] = voisins[l.a] || []).push(l.b); (voisins[l.b] = voisins[l.b] || []).push(l.a);
    });
    var tous = noeuds.map(function (_, i) { return i; });
    var seuls = tous.filter(function (i) { return !lies[i]; });
    var marge = 14, utile = L - 2 * marge, r = alea(graine);
    var maxC = ls.reduce(function (s, l) { return Math.max(s, l.communs); }, 1);
    var x = [], y = [];

    // Les grappes : les noms reliés entre eux, de proche en proche.
    var vu = {}, grappes = [];
    tous.forEach(function (i) {
      if (!lies[i] || vu[i]) return;
      var g = [], pile = [i]; vu[i] = 1;
      while (pile.length) {
        var k = pile.pop(); g.push(k);
        (voisins[k] || []).forEach(function (v) { if (!vu[v]) { vu[v] = 1; pile.push(v); } });
      }
      grappes.push(g);
    });
    grappes.sort(function (a, b) { return b.length - a.length; });
    // Les grappes reliées par un pont se suivent : la plus grande d'abord, puis, tant qu'il y en a,
    // celle qu'un pont attache à la dernière posée (ou à une autre déjà posée).
    var grappeDe = {};
    grappes.forEach(function (g, k) { g.forEach(function (i) { grappeDe[i] = k; }); });
    var pontsEntre = {};
    ls.forEach(function (l) {
      if (!l.pont) return;
      var ga = grappeDe[l.a], gb = grappeDe[l.b];
      if (ga === undefined || gb === undefined || ga === gb) return;
      (pontsEntre[ga] = pontsEntre[ga] || {})[gb] = 1; (pontsEntre[gb] = pontsEntre[gb] || {})[ga] = 1;
    });
    if (grappes.length > 2) {
      var ordre = [0], reste = grappes.map(function (_, k) { return k; }).slice(1);
      while (reste.length) {
        var choix = -1;
        for (var o = ordre.length - 1; o >= 0 && choix < 0; o--) {
          for (var rr = 0; rr < reste.length; rr++) {
            if (pontsEntre[ordre[o]] && pontsEntre[ordre[o]][reste[rr]]) { choix = rr; break; }
          }
        }
        ordre.push(reste.splice(choix < 0 ? 0 : choix, 1)[0]);
      }
      grappes = ordre.map(function (k) { return grappes[k]; });
    }

    function haut(i) { return y[i] - noeuds[i].rayon; }
    function bas(i) { return y[i] + noeuds[i].rayon + 17; }
    function demi(i) { return Math.max(noeuds[i].largeur, 2 * noeuds[i].rayon) / 2; }

    // Deux noms ne se couvrent pas ; seulementY : on ne les écarte qu'en hauteur.
    function ecarter(g, seulementY) {
      for (var pas = 0; pas < 80; pas++) {
        var bouge = false;
        for (var p = 0; p < g.length; p++) {
          for (var q = p + 1; q < g.length; q++) {
            var i = g[p], j = g[q];
            var ox = demi(i) + demi(j) + 22 - Math.abs(x[i] - x[j]);
            var oy = Math.min(bas(i), bas(j)) - Math.max(haut(i), haut(j)) + 18;
            if (ox <= 0 || oy <= 0) continue;
            bouge = true;
            if (!seulementY && ox < oy) {
              var sx = (x[i] < x[j] || (x[i] === x[j] && i < j) ? -1 : 1) * ox / 2;
              x[i] += sx; x[j] -= sx;
            } else {
              var sy = (y[i] < y[j] || (y[i] === y[j] && i < j) ? -1 : 1) * oy / 2;
              y[i] += sy; y[j] -= sy;
            }
          }
        }
        if (!bouge) break;
      }
    }

    var boites = grappes.map(function (g) {
      var m = g.length, kk = 110, dans = {};
      g.forEach(function (i) { dans[i] = 1; });
      var lg = ls.filter(function (l) { return !l.pont && dans[l.a] && dans[l.b]; });
      var rayon = kk * Math.sqrt(m) / 2;
      g.forEach(function (i, k) {
        var a = 2 * Math.PI * k / m;
        x[i] = Math.cos(a) * rayon + (r() - 0.5) * 10;
        y[i] = Math.sin(a) * rayon + (r() - 0.5) * 10;
      });
      var t = kk;
      for (var it = 0; it < 300 && m > 1; it++) {
        var dx = {}, dy = {};
        g.forEach(function (i) { dx[i] = 0; dy[i] = 0; });
        for (var p = 0; p < m; p++) {
          for (var q = p + 1; q < m; q++) {
            var i = g[p], j = g[q], ex = x[i] - x[j], ey = y[i] - y[j];
            var d = Math.max(0.01, Math.sqrt(ex * ex + ey * ey)), f = kk * kk / d;
            dx[i] += ex / d * f; dy[i] += ey / d * f; dx[j] -= ex / d * f; dy[j] -= ey / d * f;
          }
        }
        lg.forEach(function (l) {
          var ex = x[l.a] - x[l.b], ey = y[l.a] - y[l.b];
          var d = Math.max(0.01, Math.sqrt(ex * ex + ey * ey));
          var f = d * d / kk * (0.6 + 0.8 * l.communs / maxC);
          dx[l.a] -= ex / d * f; dy[l.a] -= ey / d * f; dx[l.b] += ex / d * f; dy[l.b] += ey / d * f;
        });
        g.forEach(function (i) {
          dx[i] -= x[i] * 0.05; dy[i] -= y[i] * 0.05;
          var d = Math.max(0.01, Math.sqrt(dx[i] * dx[i] + dy[i] * dy[i]));
          x[i] += dx[i] / d * Math.min(d, t); y[i] += dy[i] / d * Math.min(d, t);
        });
        t = Math.max(0.5, t * 0.98);
      }
      // Les noms sont plus larges que hauts, et l'écran a sa forme : en paysage la grappe s'étale
      // en largeur, en portrait elle reste ramassée (Patrick, 6/12/2026 : « si je choisis une
      // orientation du device en paysage ou portrait on peut refaire une présentation adaptée »).
      // La grappe vise la proportion voulue (largeur sur hauteur de ses centres), puis s'écarte.
      if (m > 2) {
        var cx0 = Infinity, cx1 = -Infinity, cy0 = Infinity, cy1 = -Infinity;
        g.forEach(function (i) {
          cx0 = Math.min(cx0, x[i]); cx1 = Math.max(cx1, x[i]); cy0 = Math.min(cy0, y[i]); cy1 = Math.max(cy1, y[i]);
        });
        var actuelle = Math.max(1, cx1 - cx0) / Math.max(1, cy1 - cy0);
        var sx = Math.sqrt((proportion || 1.5) / actuelle);
        sx = Math.max(0.6, Math.min(2.2, sx));
        g.forEach(function (i) { x[i] *= sx * 1.15; y[i] /= sx; });
      } else {
        g.forEach(function (i) { x[i] *= 1.5; });
      }
      ecarter(g, false);
      // Trop large pour la page : on resserre en largeur, et les noms s'écartent en hauteur.
      for (var essai = 0; essai < 4; essai++) {
        var gx = Infinity, dx2 = -Infinity;
        g.forEach(function (i) { gx = Math.min(gx, x[i] - demi(i)); dx2 = Math.max(dx2, x[i] + demi(i)); });
        if (dx2 - gx <= utile) break;
        var c = (gx + dx2) / 2, e = Math.max(0.3, (utile - 4) / (dx2 - gx));
        g.forEach(function (i) { x[i] = c + (x[i] - c) * e; });
        ecarter(g, true);
      }
      var b = { g: g, x0: Infinity, x1: -Infinity, y0: Infinity, y1: -Infinity };
      g.forEach(function (i) {
        b.x0 = Math.min(b.x0, x[i] - demi(i)); b.x1 = Math.max(b.x1, x[i] + demi(i));
        b.y0 = Math.min(b.y0, haut(i)); b.y1 = Math.max(b.y1, bas(i));
      });
      b.l = Math.min(utile, b.x1 - b.x0); b.h = b.y1 - b.y0;
      return b;
    });

    // Les grappes rangées en lignes, chaque ligne centrée.
    var ECART = 44, hauteur = marge, ligne = [], largeurLigne = 0;
    function poserLigne() {
      if (!ligne.length) return;
      var h = 0, cx = marge + (utile - largeurLigne) / 2;
      ligne.forEach(function (b) {
        b.g.forEach(function (i) {
          noeuds[i].x = Math.max(marge + demi(i), Math.min(L - marge - demi(i), cx + (x[i] - b.x0)));
          noeuds[i].y = hauteur + (y[i] - b.y0);
        });
        cx += b.l + ECART; h = Math.max(h, b.h);
      });
      hauteur += h + ECART; ligne = []; largeurLigne = 0;
    }
    boites.forEach(function (b) {
      if (ligne.length && largeurLigne + ECART + b.l > utile) poserLigne();
      largeurLigne += (ligne.length ? ECART : 0) + b.l;
      ligne.push(b);
    });
    poserLigne();
    if (boites.length) hauteur += marge - ECART;

    // Les noms sans lien, en rangées sous le graphe.
    var titreSeuls = 0;
    if (seuls.length) {
      titreSeuls = boites.length ? hauteur + 6 : 0;
      var cx = marge, cy = boites.length ? titreSeuls + 26 : marge, rangee = 0;
      seuls.forEach(function (i) {
        var nd = noeuds[i], w = 2 * demi(i) + 22;
        if (cx + w > L - marge && cx > marge) { cx = marge; cy += rangee + 14; rangee = 0; }
        nd.x = cx + w / 2; nd.y = cy + nd.rayon;
        rangee = Math.max(rangee, 2 * nd.rayon + 20);
        cx += w;
      });
      hauteur = cy + rangee + marge;
    }
    return { H: Math.max(hauteur, 80), titreSeuls: titreSeuls };
  }

  /* ---- Le dessin --------------------------------------------------------------- */

  var NS = 'http://www.w3.org/2000/svg';
  function svgEl(nom, attrs, parent) {
    var e = document.createElementNS(NS, nom);
    for (var k in attrs) e.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(e);
    return e;
  }
  function couleur(nd) {
    var m = /rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)/.exec(nd.couleur || '');
    return m ? m[1] + ',' + m[2] + ',' + m[3] : '232,151,46';
  }

  function dessiner(eg) {
    var carte = eg.carte, L = Math.max(280, Math.round(carte.clientWidth || eg.section.titre.clientWidth || 600));
    var noms = eg.section.noms.slice(0, MAX_NOMS);
    var index = {};
    noms.forEach(function (n, i) { index[n.nom] = i; });
    var parNom = paragraphes(eg.container, eg.section, index);
    var maxN = noms.reduce(function (s, n) {
      return Math.max(s, n.nombre || (parNom[index[n.nom]] ? Object.keys(parNom[index[n.nom]]).length : 1));
    }, 1);
    var noeuds = noms.map(function (n, i) {
      var poids = n.nombre || (parNom[i] ? Object.keys(parNom[i]).length : 1);
      var rayon = 7 + 15 * Math.sqrt(poids / maxN);
      return { nom: n.nom, couleur: n.couleur, rayon: rayon, largeur: Math.min(n.nom.length * 6.6 + 10, 180), x: 0, y: 0 };
    });
    var ls = relierGrappes(noeuds.length, liens(noeuds.length, parNom, eg.relations), eg.pontsListe);
    // La forme de l'écran : largeur du diagramme sur la hauteur visible (paysage > 1, portrait < 1).
    var forme = L / Math.max(260, (window.innerHeight || 800) - 140);
    // Plusieurs proportions de grappe s'essaient : des grappes aplaties s'empilent, des grappes
    // rondes se rangent côte à côte. On garde le dessin dont l'ensemble épouse le mieux l'écran.
    var essais = [Math.max(0.9, Math.min(3, forme * 1.3)), 1.4, 1.0], g = null, meilleur = Infinity, places = null;
    essais.forEach(function (prop) {
      var copie = noeuds.map(function (n) { return { rayon: n.rayon, largeur: n.largeur, x: 0, y: 0 }; });
      var r = placer(copie, ls, L, parseInt(eg.cle, 36), prop);
      var ecart = Math.abs(Math.log((L / r.H) / forme));
      if (ecart < meilleur - 0.05) { meilleur = ecart; g = r; places = copie; }
    });
    places.forEach(function (c, i) { noeuds[i].x = c.x; noeuds[i].y = c.y; });
    raccourcirPonts(ls, eg.pontsListe, noeuds);
    eg.dessin = { noeuds: noeuds, liens: ls };

    var toile = carte.querySelector('.okia-eg-toile');
    toile.innerHTML = '';
    var svg = svgEl('svg', { viewBox: '0 0 ' + L + ' ' + Math.round(g.H), width: '100%', role: 'img',
                             'aria-label': eg.section.titre.textContent.trim() }, toile);
    var gl = svgEl('g', { 'class': 'okia-eg-liens' }, svg);
    var vie = { noeuds: [], lignes: [], mots: [] };
    var maxC = ls.reduce(function (s, l) { return Math.max(s, l.communs); }, 1);
    ls.forEach(function (l, k) {
      var a = noeuds[l.a], b = noeuds[l.b], f = l.pont ? 0.3 : l.communs / maxC;
      var ligne = svgEl('line', { x1: a.x.toFixed(1), y1: a.y.toFixed(1), x2: b.x.toFixed(1), y2: b.y.toFixed(1),
                                  'stroke-width': (l.pont ? 1.6 : 0.8 + 3.2 * f).toFixed(2), 'data-a': l.a, 'data-b': l.b,
                                  'class': l.pont ? 'okia-eg-lien okia-eg-pont' : l.relation ? 'okia-eg-lien okia-eg-nomme' : 'okia-eg-lien' }, gl);
      ligne.style.opacity = l.pont ? '0.7' : (0.25 + 0.5 * f).toFixed(2);
      ligne.style.animationDelay = (0.15 + k * 0.008).toFixed(3) + 's';
      vie.lignes.push({ el: ligne, a: l.a, b: l.b });
    });
    // Les relations nommées : leur mot au milieu du lien, montré quand l'un des deux est choisi,
    // ou d'emblée s'il y en a peu.
    var gr = svgEl('g', { 'class': 'okia-eg-relations' }, svg);
    var nommes = ls.filter(function (l) { return l.relation; });
    // Chaque mot se pose le long de son lien, là où il ne couvre ni un nom ni un autre mot ;
    // sans place libre, il ne paraît qu'au toucher d'un des deux noms.
    var pris = noeuds.map(function (nd) {
      var w = Math.max(nd.largeur, 2 * nd.rayon) / 2;
      return { x0: nd.x - w, x1: nd.x + w, y0: nd.y - nd.rayon, y1: nd.y + nd.rayon + 17 };
    });
    function libre(bx) {
      return pris.every(function (p) { return bx.x1 < p.x0 || bx.x0 > p.x1 || bx.y1 < p.y0 || bx.y0 > p.y1; });
    }
    nommes.forEach(function (l) {
      var a = noeuds[l.a], b = noeuds[l.b], mot = l.relation.length > 26 ? l.relation.slice(0, 25) + '…' : l.relation;
      var w = mot.length * 5.4 + 6, place = null;
      [0.5, 0.4, 0.6, 0.3, 0.7].some(function (f) {
        var cx = a.x + (b.x - a.x) * f, cy = a.y + (b.y - a.y) * f;
        var bx = { x0: cx - w / 2, x1: cx + w / 2, y0: cy - 9, y1: cy + 5, cx: cx, cy: cy, f: f };
        if (libre(bx)) { place = bx; return true; }
        return false;
      });
      var visible = !!place && nommes.length <= 12;
      if (!place) place = { cx: (a.x + b.x) / 2, cy: (a.y + b.y) / 2, f: 0.5 };
      else pris.push(place);
      var t = svgEl('text', { x: place.cx.toFixed(1), y: (place.cy + 3).toFixed(1),
                              'text-anchor': 'middle', 'data-a': l.a, 'data-b': l.b,
                              'class': 'okia-eg-relation' + (l.pont ? ' okia-eg-pont-mot' : '') + (visible ? ' okia-eg-voit' : '') }, gr);
      t.textContent = mot;
      vie.mots.push({ el: t, a: l.a, b: l.b, f: place.f });
    });
    var gn = svgEl('g', { 'class': 'okia-eg-noeuds' }, svg);
    noeuds.forEach(function (nd, i) {
      var c = couleur(nd);
      var gg = svgEl('g', { 'class': 'okia-eg-noeud', 'data-i': i, tabindex: '0', role: 'button',
                            'aria-label': nd.nom, transform: 'translate(' + nd.x.toFixed(1) + ' ' + nd.y.toFixed(1) + ')' }, gn);
      var corps = svgEl('g', { 'class': 'okia-eg-corps' }, gg);
      corps.style.animationDelay = (i * 0.012).toFixed(3) + 's';
      // Un fond plein d'abord : les liens s'arrêtent au bord du cercle au lieu de le traverser.
      svgEl('circle', { r: nd.rayon.toFixed(1), 'class': 'okia-eg-fond' }, corps);
      svgEl('circle', { r: nd.rayon.toFixed(1), fill: 'rgba(' + c + ',.18)', stroke: 'rgb(' + c + ')', 'stroke-width': 2 }, corps);
      var t = svgEl('text', { y: (nd.rayon + 13).toFixed(1), 'text-anchor': 'middle', 'class': 'okia-eg-nom' }, corps);
      t.textContent = nd.nom.length > 28 ? nd.nom.slice(0, 26) + '…' : nd.nom;
      // Chaque nom flotte à son rythme : une ellipse de deux ou trois points, en sept à onze
      // secondes, d'une phase à lui (toujours la même pour le même nom).
      var h = 0;
      for (var c2 = 0; c2 < nd.nom.length; c2++) h = (h * 31 + nd.nom.charCodeAt(c2)) >>> 0;
      vie.noeuds.push({ el: gg, x: nd.x, y: nd.y, ax: 2 + (h % 7) / 6, ay: 1.6 + ((h >> 3) % 7) / 6,
                        w: 2 * Math.PI / (7 + (h % 41) / 10), ph: (h % 628) / 100, dx: 0, dy: 0 });
    });
    eg.vie = vie;
    vivre(eg);
    if (g.titreSeuls) {
      var ts = svgEl('text', { x: 14, y: (g.titreSeuls + 10).toFixed(1), 'class': 'okia-eg-seuls' }, svg);
      ts.textContent = TXT('Sans lien');
    }
    choisir(eg, eg.choisi);
    majPied(eg);
  }

  /* ---- La vie : les noms flottent doucement ------------------------------------------------ */

  // Patrick, 6/12/2026 : « faire vivre les entités en les faisant bouger légèrement ». Rien ne
  // bouge si l'utilisateur a demandé moins de mouvement, en mode livre, ni quand le diagramme est
  // hors de l'écran ou la page cachée : la boucle s'arrête d'elle-même.
  var mouvementReduit = window.matchMedia ? window.matchMedia('(prefers-reduced-motion: reduce)') : null;
  var boucle = null, derniere = 0;
  function peutVivre(eg) {
    return eg && eg.on && eg.carte && !eg.carte.hidden && eg.vie && eg.visible !== false && !document.hidden &&
           !(mouvementReduit && mouvementReduit.matches) &&
           !document.documentElement.classList.contains('okia-livre');
  }
  function vivre(eg) {
    if (!eg.observe && eg.carte && window.IntersectionObserver) {
      eg.observe = true;
      new IntersectionObserver(function (e) {
        eg.visible = e[0].isIntersecting;
        if (eg.visible) vivre(eg);
      }).observe(eg.carte);
    }
    if (boucle || !peutVivre(eg)) return;
    // Une seule boucle, qui anime toujours le diagramme courant (un nouveau rendu la reprend).
    boucle = requestAnimationFrame(function pas(t) {
      if (!peutVivre(courant)) { boucle = null; return; }
      boucle = requestAnimationFrame(pas);
      if (t - derniere < 33) return;           // trente images par seconde suffisent
      derniere = t;
      var s = t / 1000, v = courant.vie;
      v.noeuds.forEach(function (n) {
        n.dx = n.ax * Math.sin(s * n.w + n.ph);
        n.dy = n.ay * Math.cos(s * n.w * 0.83 + n.ph * 1.7);
        n.el.setAttribute('transform', 'translate(' + (n.x + n.dx).toFixed(1) + ' ' + (n.y + n.dy).toFixed(1) + ')');
      });
      v.lignes.forEach(function (l) {
        var a = v.noeuds[l.a], b = v.noeuds[l.b];
        l.el.setAttribute('x1', (a.x + a.dx).toFixed(1)); l.el.setAttribute('y1', (a.y + a.dy).toFixed(1));
        l.el.setAttribute('x2', (b.x + b.dx).toFixed(1)); l.el.setAttribute('y2', (b.y + b.dy).toFixed(1));
      });
      v.mots.forEach(function (m) {
        var a = v.noeuds[m.a], b = v.noeuds[m.b];
        var x0 = a.x + a.dx, y0 = a.y + a.dy, x1 = b.x + b.dx, y1 = b.y + b.dy;
        m.el.setAttribute('x', (x0 + (x1 - x0) * m.f).toFixed(1));
        m.el.setAttribute('y', (y0 + (y1 - y0) * m.f + 3).toFixed(1));
      });
    });
  }
  document.addEventListener('visibilitychange', function () { if (courant) vivre(courant); });

  /** Un nom choisi : ses liens et leurs relations ressortent, le reste s'efface. */
  function choisir(eg, i) {
    eg.choisi = i;
    var svg = eg.carte.querySelector('svg');
    if (!svg) return;
    svg.classList.toggle('okia-eg-focus', i !== null && i !== undefined);
    var voisins = {};
    if (i !== null && i !== undefined) {
      voisins[i] = 1;
      eg.dessin.liens.forEach(function (l) { if (l.a === i) voisins[l.b] = 1; if (l.b === i) voisins[l.a] = 1; });
    }
    Array.prototype.forEach.call(svg.querySelectorAll('.okia-eg-noeud'), function (n) {
      var k = +n.getAttribute('data-i');
      n.classList.toggle('okia-eg-proche', !!voisins[k]);
      n.classList.toggle('okia-eg-choisi', k === i);
    });
    Array.prototype.forEach.call(svg.querySelectorAll('.okia-eg-lien, .okia-eg-relation'), function (l) {
      var a = +l.getAttribute('data-a'), b = +l.getAttribute('data-b');
      l.classList.toggle('okia-eg-proche', a === i || b === i);
    });
  }

  function majPied(eg) {
    var p = eg.carte.querySelector('.okia-eg-pied');
    if (!p) return;
    var lignes = [TXT('Liens : cités dans un même paragraphe.')];
    if (eg.attente) lignes.push(TXT('Le modèle de l’appareil lit les relations…'));
    else if (eg.relations && eg.relations.length) lignes.push(TXT('Relations lues par le modèle de l’appareil.'));
    else if (eg.relations === null && eg.demande) lignes.push(TXT('Le modèle de l’appareil n’est pas disponible.'));
    if (eg.dessin && eg.dessin.liens.some(function (l) { return l.pont; })) {
      lignes.push(TXT('Pointillés : ce que votre coffre relie au-delà de ce document — noms cités ensemble ailleurs, ou liés par Wikidata.'));
    }
    lignes.push(TXT('Toucher un nom montre ses liens ; le toucher encore ouvre sa fiche.'));
    p.textContent = lignes.join(' ');
    eg.carte.classList.toggle('okia-eg-attente', !!eg.attente);
  }

  /* ---- La bascule ---------------------------------------------------------------- */

  var ICONE_DIAGRAMME = '<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">' +
    '<circle cx="6" cy="7" r="2.6"/><circle cx="18" cy="6" r="2.6"/><circle cx="12" cy="18" r="2.6"/>' +
    '<path d="M8.4 7.6 15.5 6.4M7.3 9.3l3.4 6.4M16.8 8.3l-3.6 7.4"/></svg>';
  var ICONE_LISTE = '<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round">' +
    '<path d="M9 6.5h11M9 12h11M9 17.5h11"/><circle cx="4.5" cy="6.5" r=".9" fill="currentColor"/>' +
    '<circle cx="4.5" cy="12" r=".9" fill="currentColor"/><circle cx="4.5" cy="17.5" r=".9" fill="currentColor"/></svg>';

  var PREFIXE = 'okia.entites.diagramme.';
  var courant = null;

  function permis() { return window.okiaAnalytic === true; }

  function majBascule(eg) {
    var b = eg.bascule, on = eg.on;
    b.innerHTML = on ? ICONE_LISTE : ICONE_DIAGRAMME;
    b.title = TXT(on ? 'Revenir à la liste' : 'Afficher en diagramme');
    b.setAttribute('aria-label', b.title);
    b.setAttribute('aria-pressed', on ? 'true' : 'false');
    b.classList.toggle('okia-eg-actif', on);
  }

  function montrer(eg, on) {
    eg.on = on;
    try { if (on) localStorage.setItem(PREFIXE + eg.cle, '1'); else localStorage.removeItem(PREFIXE + eg.cle); } catch (e) { /* privé */ }
    majBascule(eg);
    eg.section.elements.forEach(function (e) { e.classList.toggle('okia-eg-cache', on); });
    if (!on) { if (eg.carte) eg.carte.hidden = true; return; }
    if (!eg.carte) {
      var c = document.createElement('div');
      c.className = 'okia-eg-carte';
      c.innerHTML = '<div class="okia-eg-toile"></div><div class="okia-eg-pied"></div>';
      eg.section.titre.parentNode.insertBefore(c, eg.section.titre.nextSibling);
      eg.carte = c;
      c.addEventListener('click', function (ev) {
        var n = ev.target.closest && ev.target.closest('.okia-eg-noeud');
        if (!n) { choisir(eg, null); return; }
        var i = +n.getAttribute('data-i');
        if (eg.choisi === i) {
          // Le même nom, une seconde fois : sa fiche (comme un [[lien]] de la liste).
          var nom = eg.dessin.noeuds[i].nom;
          try { window.webkit.messageHandlers.wikiLien.postMessage({ nom: nom }); } catch (e) { /* navigateur */ }
          return;
        }
        choisir(eg, i);
      });
    }
    eg.carte.hidden = false;
    eg.carte.classList.remove('okia-eg-joue');
    void eg.carte.offsetWidth;
    eg.carte.classList.add('okia-eg-joue');
    dessiner(eg);
    demanderPonts(eg);
    demanderRelations(eg);
  }

  /** Les ponts entre grappes, à l'app (Wikidata et le coffre ; immédiat, sans le modèle). */
  function demanderPonts(eg) {
    if (eg.pontsDemandes) return;
    var h = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.pontsEntites;
    if (!h) return;
    eg.pontsDemandes = true;
    try {
      h.postMessage({ cle: eg.cle, entites: eg.section.noms.slice(0, MAX_NOMS).map(function (n) { return n.nom; }) });
    } catch (e) { /* navigateur */ }
  }

  /** La réponse de l'app : [{a, b, sorte, n, force, r}] par noms. */
  function ponts(c, liste) {
    var eg = courant;
    if (!eg || eg.cle !== c || !liste) return;
    var index = {};
    eg.section.noms.slice(0, MAX_NOMS).forEach(function (n, i) { index[n.nom] = i; });
    eg.pontsListe = liste.map(function (p) {
      return { a: index[p.a], b: index[p.b], sorte: p.sorte, n: p.n || 0, force: p.force || 0,
               r: (p.r || '').length > 26 ? p.r.slice(0, 25) + '…' : (p.r || '') };
    }).filter(function (p) { return p.a !== undefined && p.b !== undefined && p.a !== p.b; });
    if (eg.pontsListe.length && eg.on && eg.carte && !eg.carte.hidden) dessiner(eg);
  }

  /** Les relations du texte, au modèle de l'appareil (une fois par document ; l'app les garde). */
  function demanderRelations(eg) {
    if (eg.demande) return;
    var h = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.relationsEntites;
    if (!h) return;
    eg.demande = true;
    eg.attente = true;
    majPied(eg);
    try {
      h.postMessage({ cle: eg.cle, langue: langue(),
                      entites: eg.section.noms.slice(0, MAX_NOMS).map(function (n) { return n.nom; }),
                      texte: texteDuDocument(eg.container, eg.section) });
    } catch (e) { eg.attente = false; majPied(eg); }
  }

  /** La réponse de l'app : [{a, b, r}] par noms, ou null (pas de modèle). */
  function relations(c, liste) {
    var eg = courant;
    if (!eg || eg.cle !== c) return;
    eg.attente = false;
    if (!liste) { eg.relations = null; majPied(eg); return; }
    var index = {};
    eg.section.noms.slice(0, MAX_NOMS).forEach(function (n, i) { index[n.nom] = i; });
    eg.relations = liste.map(function (r) { return { a: index[r.a], b: index[r.b], r: r.r }; })
      .filter(function (r) { return r.a !== undefined && r.b !== undefined && r.a !== r.b && r.r; });
    if (eg.on && eg.carte && !eg.carte.hidden) dessiner(eg); else majPied(eg);
  }

  function poser(container) {
    if (!container || !container.querySelectorAll || !permis()) return;
    if (courant && courant.container === container && courant.section.titre.isConnected) return;
    var section = trouverSection(container);
    if (!section) { courant = null; return; }
    var eg = { container: container, section: section, cle: cle(section.noms), on: false, carte: null,
               relations: undefined, demande: false, attente: false, choisi: null };
    courant = eg;
    var b = document.createElement('button');
    b.type = 'button';
    b.className = 'okia-eg-bascule';
    b.addEventListener('click', function (ev) { ev.preventDefault(); ev.stopPropagation(); montrer(eg, !eg.on); });
    section.titre.appendChild(b);
    eg.bascule = b;
    var garde = false;
    try { garde = localStorage.getItem(PREFIXE + eg.cle) === '1'; } catch (e) { /* privé */ }
    if (garde) montrer(eg, true); else majBascule(eg);
  }

  // La largeur change (rotation, fenêtre, Duo) : le diagramme se refait à la nouvelle mesure.
  var attente = null, largeur = 0;
  window.addEventListener('resize', function () {
    if (!courant || !courant.on || !courant.carte) return;
    clearTimeout(attente);
    attente = setTimeout(function () {
      var l = courant.carte.clientWidth;
      if (l && Math.abs(l - largeur) > 20) { largeur = l; dessiner(courant); }
    }, 200);
  });

  // L'option achetée (ou rendue) pendant la lecture.
  function permettre(oui) {
    oui = !!oui;
    if (oui === permis() && (oui ? courant : !courant)) return;
    window.okiaAnalytic = oui;
    var racine = document.getElementById('content');
    if (oui) { poser(racine); return; }
    if (courant) {
      courant.section.elements.forEach(function (e) { e.classList.remove('okia-eg-cache'); });
      if (courant.bascule) courant.bascule.remove();
      if (courant.carte) courant.carte.remove();
      courant = null;
    }
  }

  window.OKIA_ENTITES_GRAPHE = {
    poser: poser,
    permettre: permettre,
    relations: relations,
    ponts: ponts,
    // Pour les essais.
    section: trouverSection
  };
})();
