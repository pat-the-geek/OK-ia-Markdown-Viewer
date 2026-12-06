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
   - La liste reste dans la page, cachée : traduction et recherche la voient toujours. Les exports
     Word, ePub et PowerPoint reçoivent l'image du diagramme, avec sa légende, à sa place ; le PDF
     l'imprime tel qu'il est.
   - Le diaporama le montre vivant sur sa diapositive : le lecteur garde, par document, les noms
     et leurs liens (`okia.entites.modele.<clé>`), qu'une diapositive seule ne saurait recalculer.
   - Le fichier le garde (Patrick : « Oui, dans le .md ») : une balise `<!-- okia:entites {…} -->`
     sous le titre, écrite par l'app (`BaliseEntites`) — le choix du diagramme, les paragraphes où
     paraît chaque nom, les relations du modèle et les ponts. Relue à l'ouverture, au lecteur
     comme au diaporama et dans la présentation générée, sur tout appareil : rien ne se recalcule,
     et le document s'ouvre sur son diagramme. La liste reste dans le fichier : elle est la source
     des noms, des liens du coffre et de ce que lisent les autres éditeurs.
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
    'Plein écran': { en: 'Full screen', de: 'Vollbild', es: 'Pantalla completa', it: 'Schermo intero',
      ja: '全画面', ko: '전체 화면', 'zh-Hans': '全屏', 'pt-BR': 'Tela cheia', nl: 'Volledig scherm',
      ru: 'Во весь экран', uk: 'На весь екран', tr: 'Tam ekran', vi: 'Toàn màn hình', hi: 'पूर्ण स्क्रीन' },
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
      if (noms.length >= 2) return { titre: h, elements: elements, noms: noms, balise: lireBalise(h, n) };
    }
    return null;
  }

  /**
   * La balise du fichier (`BaliseEntites` côté app) : un commentaire `<!-- okia:entites {…} -->`
   * sous le titre. Elle garde les entrées du calcul — les paragraphes où paraît chaque nom, les
   * relations du modèle, les ponts — et le choix du diagramme ; le placement se refait à l'écran.
   */
  function lireBalise(h, n) {
    for (var nd = h.nextSibling; nd && !(niveau(nd) && niveau(nd) <= n); nd = nd.nextSibling) {
      if (nd.nodeType !== 8) continue;
      var t = String(nd.nodeValue || '').replace(/^\s+/, '');
      if (t.indexOf('okia:entites') !== 0) continue;
      try {
        var b = JSON.parse(t.slice('okia:entites'.length));
        if (b && b.v === 1) return b;
      } catch (e) { /* abîmée : comme sans balise */ }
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

  // Les grappes déjà démêlées (`placer`), par graine, noms et liens.
  var GRAPPES_DEMELEES = {};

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
      // On part d'un bout de la chaîne des ponts (la grappe qui en a le moins, la plus grande à
      // égalité) : celle qu'un pont relie à deux autres se range alors entre elles, et ses ponts
      // ne traversent plus une constellation entière (vu le 6/12/2026, un pont de haut en bas).
      var degre = grappes.map(function (_, k) { return pontsEntre[k] ? Object.keys(pontsEntre[k]).length : 0; });
      var depart = 0;
      degre.forEach(function (d, k) { if (d > 0 && (degre[depart] === 0 || d < degre[depart])) depart = k; });
      var ordre = [depart], reste = grappes.map(function (_, k) { return k; }).filter(function (k) { return k !== depart; });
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

    // Deux segments qui se coupent vraiment (un bout commun ne compte pas : le lien part du même nom).
    function coupe(ax, ay, bx, by, cx, cy, dx, dy) {
      function o(px, py, qx, qy, rx, ry) { var v = (qx - px) * (ry - py) - (qy - py) * (rx - px); return v > 1e-9 ? 1 : (v < -1e-9 ? -1 : 0); }
      return o(ax, ay, bx, by, cx, cy) * o(ax, ay, bx, by, dx, dy) < 0 && o(cx, cy, dx, dy, ax, ay) * o(cx, cy, dx, dy, bx, by) < 0;
    }
    // Un lien qui passe sur un nom qui n'est pas l'un de ses bouts.
    function couvre(l, i) {
      if (l.a === i || l.b === i) return false;
      var lim0 = noeuds[i].rayon + 6, xi = x[i], yi = y[i];
      if (xi + lim0 < Math.min(x[l.a], x[l.b]) || xi - lim0 > Math.max(x[l.a], x[l.b]) ||
          yi + lim0 < Math.min(y[l.a], y[l.b]) || yi - lim0 > Math.max(y[l.a], y[l.b])) return false;
      var ax = x[l.a], ay = y[l.a], vx = x[l.b] - ax, vy = y[l.b] - ay, n2 = vx * vx + vy * vy;
      var t = n2 ? Math.max(0, Math.min(1, ((x[i] - ax) * vx + (y[i] - ay) * vy) / n2)) : 0;
      var ex = ax + t * vx - x[i], ey = ay + t * vy - y[i], lim = noeuds[i].rayon + 6;
      return ex * ex + ey * ey < lim * lim;
    }
    function croisent(p, q) {
      if (p.a === q.a || p.a === q.b || p.b === q.a || p.b === q.b) return false;
      // Les boîtes d'abord : deux liens loin l'un de l'autre ne se coupent pas (le gros du travail).
      var pa = x[p.a], pb = x[p.b], qa = x[q.a], qb = x[q.b];
      if ((pa < pb ? pb : pa) < (qa < qb ? qa : qb) || (qa < qb ? qb : qa) < (pa < pb ? pa : pb)) return false;
      pa = y[p.a]; pb = y[p.b]; qa = y[q.a]; qb = y[q.b];
      if ((pa < pb ? pb : pa) < (qa < qb ? qa : qb) || (qa < qb ? qb : qa) < (pa < pb ? pa : pb)) return false;
      return coupe(x[p.a], y[p.a], x[p.b], y[p.b], x[q.a], y[q.a], x[q.b], y[q.b]);
    }
    /** Démêle une grappe : chaque nom, tour à tour, essaie d'autres places — au milieu de ses
     *  voisins, autour d'eux, près de la sienne — et prend celle où ses liens croisent le moins
     *  (un lien qui passe sur un nom compte pour un croisement et demi), sans trop s'allonger ni
     *  s'approcher d'un autre nom. Rend ce qui reste de croisements. */
    function demeler(g, lg, kk, final) {
      if (lg.length < 2) return 0;
      var inc = {}, vois = {};
      g.forEach(function (i) { inc[i] = []; vois[i] = []; });
      lg.forEach(function (l, k) { inc[l.a].push(k); inc[l.b].push(k); vois[l.a].push(l.b); vois[l.b].push(l.a); });
      var proche = kk * 0.6;
      function total() {
        var c = 0;
        for (var k1 = 0; k1 < lg.length; k1++) {
          for (var k2 = k1 + 1; k2 < lg.length; k2++) if (croisent(lg[k1], lg[k2])) c += 1;
          for (var n = 0; n < g.length; n++) if (couvre(lg[k1], g[n])) c += 1.5;
        }
        return c;
      }
      // Ce qui dépend de la place de i.
      function cout(i) {
        var c = 0;
        inc[i].forEach(function (k1) {
          var l = lg[k1];
          for (var k2 = 0; k2 < lg.length; k2++) if (k2 !== k1 && croisent(l, lg[k2])) c += 1;
          for (var n = 0; n < g.length; n++) if (couvre(l, g[n])) c += 1.5;
          var ex = x[l.a] - x[l.b], ey = y[l.a] - y[l.b], d = Math.sqrt(ex * ex + ey * ey) / kk;
          c += 0.15 * (d - 1) * (d - 1);
        });
        for (var k = 0; k < lg.length; k++) if (couvre(lg[k], i)) c += 1.5;
        // Deux liens qui partent d'un même nom presque dans la même direction se confondent : pire
        // qu'un croisement franc (vu au banc : des grappes en fuseau, liens superposés).
        c += serres(i, -1);
        vois[i].forEach(function (j) { c += serres(j, i); });
        for (var n = 0; n < g.length; n++) {
          var j = g[n];
          if (j === i) continue;
          if (final) {
            // Sur le dessin final : les étiquettes ne se chevauchent pas (la règle d'`ecarter`).
            var ox = demi(i) + demi(j) + 22 - Math.abs(x[i] - x[j]);
            var oy = Math.min(bas(i), bas(j)) - Math.max(haut(i), haut(j)) + 18;
            if (ox > 0 && oy > 0) c += 6;
            continue;
          }
          var dx = x[j] - x[i], dy = y[j] - y[i], d = Math.sqrt(dx * dx + dy * dy);
          if (d < proche) c += 1 + 4 * (1 - d / proche);
        }
        return c;
      }
      // Les liens de v trop proches en angle ; seul : ne compter que les paires avec le lien v–seul.
      var SERRE = 0.3, POIDS_SERRE = 0.8;  // ~17°
      function serres(v, seul) {
        var c = 0, vs = vois[v];
        for (var p = 0; p < vs.length; p++) {
          for (var q = p + 1; q < vs.length; q++) {
            if (seul >= 0 && vs[p] !== seul && vs[q] !== seul) continue;
            var ax = x[vs[p]] - x[v], ay = y[vs[p]] - y[v], bx = x[vs[q]] - x[v], by = y[vs[q]] - y[v];
            var na = Math.sqrt(ax * ax + ay * ay), nb = Math.sqrt(bx * bx + by * by);
            if (!na || !nb) { c += 1.5; continue; }
            var ang = Math.acos(Math.max(-1, Math.min(1, (ax * bx + ay * by) / (na * nb))));
            if (ang < SERRE) c += POIDS_SERRE * (1 - ang / SERRE);
          }
        }
        return c;
      }
      var depart = total();
      // Sur le dessin final, seulement si réduire et écarter ont rajouté des croisements.
      if (!depart || (final && depart <= final.avant)) return depart;
      // Sur le dessin final, un nom reste dans le cadre de sa grappe (sa largeur est celle de la
      // page) ; la longueur de référence est celle des liens tels qu'ils sont.
      var bx0 = Infinity, bx1 = -Infinity, by0 = Infinity, by1 = -Infinity;
      if (final) {
        g.forEach(function (i) {
          bx0 = Math.min(bx0, x[i] - demi(i)); bx1 = Math.max(bx1, x[i] + demi(i));
          by0 = Math.min(by0, y[i]); by1 = Math.max(by1, y[i]);
        });
        by0 -= kk * 0.3; by1 += kk * 0.3;
        var longueurs = lg.map(function (l) { return Math.sqrt(Math.pow(x[l.a] - x[l.b], 2) + Math.pow(y[l.a] - y[l.b], 2)); }).sort(function (p, q) { return p - q; });
        kk = Math.max(40, longueurs[Math.floor(longueurs.length / 2)]);
      }
      // Le centre de la grappe : un nom peut aussi passer au milieu des autres, ou tout autour.
      var gx = 0, gy = 0;
      g.forEach(function (i) { gx += x[i]; gy += y[i]; });
      gx /= g.length; gy /= g.length;
      for (var passe = 0; passe < 12; passe++) {
        var gagne = false;
        g.forEach(function (i) {
          if (!inc[i].length) return;
          var bx = x[i], by = y[i], base = cout(i), mieux = base, mx = bx, my = by;
          var vx = 0, vy = 0;
          vois[i].forEach(function (j) { vx += x[j]; vy += y[j]; });
          vx /= vois[i].length; vy /= vois[i].length;
          var c = [[vx, vy]];
          for (var a = 0; a < 12; a++) {
            var t = 2 * Math.PI * a / 12;
            c.push([vx + Math.cos(t) * kk * 0.7, vy + Math.sin(t) * kk * 0.7]);
            c.push([vx + Math.cos(t + 0.26) * kk * 1.2, vy + Math.sin(t + 0.26) * kk * 1.2]);
            if (a % 2 === 0) c.push([bx + Math.cos(t) * kk * 0.5, by + Math.sin(t) * kk * 0.5]);
            if (a % 3 === 0) c.push([gx + Math.cos(t) * kk * 0.45, gy + Math.sin(t) * kk * 0.45]);
          }
          c.forEach(function (p) {
            if (final && (p[0] - demi(i) < bx0 || p[0] + demi(i) > bx1 || p[1] < by0 || p[1] > by1)) return;
            x[i] = p[0]; y[i] = p[1];
            var v = cout(i);
            if (v < mieux - 0.01) { mieux = v; mx = p[0]; my = p[1]; }
          });
          x[i] = mx; y[i] = my;
          if (mieux < base - 0.01) gagne = true;
        });
        if (!gagne) break;
      }
      return total();
    }

    var boites = grappes.map(function (g) {
      var m = g.length, kk = 110, dans = {}, r = alea((graine + 7919 * g[0] + 104729 * m) >>> 0);
      g.forEach(function (i) { dans[i] = 1; });
      var lg = ls.filter(function (l) { return !l.pont && dans[l.a] && dans[l.b]; });
      var rayon = kk * Math.sqrt(m) / 2;
      // Les forces, depuis un cercle où les noms se suivent dans l'ordre donné.
      // `dedans` : les premiers noms partent d'un petit cercle au milieu — une grappe où tous se
      // tiennent ne se dessine sans croisement qu'en anneaux (un triangle dans un triangle).
      function forcer(ordre, dedans) {
        dedans = dedans || 0;
        ordre.forEach(function (i, k) {
          var interieur = k < dedans, n = interieur ? dedans : m - dedans, kk2 = interieur ? k : k - dedans;
          var a = 2 * Math.PI * kk2 / n + (interieur ? Math.PI / n : 0);
          x[i] = Math.cos(a) * rayon * (interieur ? 0.35 : 1) + (r() - 0.5) * 10;
          y[i] = Math.sin(a) * rayon * (interieur ? 0.35 : 1) + (r() - 0.5) * 10;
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
      }
      // Les liens qui se croisent, ou qui passent sur un nom (Patrick, 6/12/2026 : « met en place un
      // système d'auto arrange pour éviter trop de croisements de liens ») : plusieurs départs, l'ordre
      // des noms sur le cercle changeant, puis, sur chacun, des noms qui échangent leurs places tant
      // que l'échange défait des croisements. Le dessin le moins emmêlé l'emporte. Tourner, étirer
      // ou resserrer ensuite ne crée pas de croisement.
      // Le même dessin pour les mêmes noms et les mêmes liens : calculer() essaie plusieurs formes
      // de page, la grappe, elle, ne change pas — elle ne se démêle qu'une fois.
      var cleG = graine + '|' + g.map(function (i) { return i + ':' + noeuds[i].rayon; }).join(',') + '|' +
                 lg.map(function (l) { return l.a + '-' + l.b + '-' + l.communs; }).join(',');
      var mieux = GRAPPES_DEMELEES[cleG];
      if (!mieux) {
        var departs = m < 4 || !lg.length ? 1 : (m <= 8 ? 16 : (m <= 24 ? 6 : 1));
        for (var dep = 0; dep < departs; dep++) {
          var ordre = g.slice();
          for (var s = dep ? ordre.length - 1 : 0; s > 0; s--) {
            var z = Math.floor(r() * (s + 1)), tmp = ordre[s]; ordre[s] = ordre[z]; ordre[z] = tmp;
          }
          forcer(ordre, m >= 5 && m <= 12 ? [0, 1, 2, 3][dep % 4] : 0);
          var cout = demeler(g, lg, kk);
          if (!mieux || cout < mieux.cout) mieux = { cout: cout, x: g.map(function (i) { return x[i]; }), y: g.map(function (i) { return y[i]; }) };
          if (cout === 0) break;
        }
        if (Object.keys(GRAPPES_DEMELEES).length > 300) GRAPPES_DEMELEES = {};
        GRAPPES_DEMELEES[cleG] = mieux;
      }
      g.forEach(function (i, k) { x[i] = mieux.x[k]; y[i] = mieux.y[k]; });
      // Les noms sont plus larges que hauts, et l'écran a sa forme : en paysage la grappe s'étale
      // en largeur, en portrait elle reste ramassée (Patrick, 6/12/2026 : « si je choisis une
      // orientation du device en paysage ou portrait on peut refaire une présentation adaptée »).
      // La grappe vise la proportion voulue (largeur sur hauteur de ses centres), puis s'écarte.
      if (m > 2) {
        // D'abord tourner : l'axe long de la grappe suit l'écran (couché en paysage, debout en
        // portrait). Une rotation garde la longueur des liens — l'étirer allongeait une chaîne de
        // noms sur toute la hauteur et laissait le reste vide (Patrick, 6/12/2026 : « beaucoup de
        // place perdue », « essaie de bien utiliser l'espace d'affichage »).
        var mx = 0, my = 0;
        g.forEach(function (i) { mx += x[i]; my += y[i]; });
        mx /= m; my /= m;
        var sxx = 0, syy = 0, sxy = 0;
        g.forEach(function (i) { var ux = x[i] - mx, uy = y[i] - my; sxx += ux * ux; syy += uy * uy; sxy += ux * uy; });
        var axe = 0.5 * Math.atan2(2 * sxy, sxx - syy);           // l'axe long, depuis l'horizontale
        var vise = (proportion || 1.5) >= 1 ? 0 : Math.PI / 2;
        var tour = vise - axe, co = Math.cos(tour), si = Math.sin(tour);
        g.forEach(function (i) {
          var ux = x[i] - mx, uy = y[i] - my;
          x[i] = ux * co - uy * si; y[i] = ux * si + uy * co;
        });
        // Puis, à peine, vers la proportion voulue : les noms sont plus larges que hauts.
        var cx0 = Infinity, cx1 = -Infinity, cy0 = Infinity, cy1 = -Infinity;
        g.forEach(function (i) {
          cx0 = Math.min(cx0, x[i]); cx1 = Math.max(cx1, x[i]); cy0 = Math.min(cy0, y[i]); cy1 = Math.max(cy1, y[i]);
        });
        var actuelle = Math.max(1, cx1 - cx0) / Math.max(1, cy1 - cy0);
        var sx = Math.sqrt((proportion || 1.5) / actuelle);
        sx = Math.max(0.8, Math.min(1.35, sx));
        g.forEach(function (i) { x[i] *= sx * 1.15; y[i] /= sx; });
      } else {
        g.forEach(function (i) { x[i] *= 1.5; });
      }
      // Trop large pour la page : d'abord la réduire en entier (largeur et hauteur ensemble), ce qui
      // garde ses angles — la resserrer en largeur seulement tassait les liens les uns sur les
      // autres et défaisait le démêlage (vu au banc). Les noms s'écartent ensuite s'il le faut.
      if (m > 2) {
        var lx0 = Infinity, lx1 = -Infinity;
        g.forEach(function (i) { lx0 = Math.min(lx0, x[i] - demi(i)); lx1 = Math.max(lx1, x[i] + demi(i)); });
        if (lx1 - lx0 > utile) {
          var cxg = (lx0 + lx1) / 2, eg0 = Math.max(0.55, (utile - 4) / (lx1 - lx0));
          g.forEach(function (i) { x[i] = cxg + (x[i] - cxg) * eg0; y[i] *= eg0; });
        }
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
      // Les noms ont bougé (réduits, écartés) : un dernier démêlage, sur le dessin tel qu'il sera.
      if (m > 3 && lg.length > 2) {
        var cleF = cleG + '|' + Math.round(utile) + '|' + Math.round((proportion || 1.5) * 100);
        var fin = GRAPPES_DEMELEES[cleF];
        if (!fin) {
          demeler(g, lg, kk, { avant: mieux.cout });
          fin = GRAPPES_DEMELEES[cleF] = { x: g.map(function (i) { return x[i]; }), y: g.map(function (i) { return y[i]; }) };
        }
        g.forEach(function (i, k) { x[i] = fin.x[k]; y[i] = fin.y[k]; });
      }
      var b = { g: g, x0: Infinity, x1: -Infinity, y0: Infinity, y1: -Infinity };
      g.forEach(function (i) {
        b.x0 = Math.min(b.x0, x[i] - demi(i)); b.x1 = Math.max(b.x1, x[i] + demi(i));
        b.y0 = Math.min(b.y0, haut(i)); b.y1 = Math.max(b.y1, bas(i));
      });
      b.l = Math.min(utile, b.x1 - b.x0); b.h = b.y1 - b.y0;
      return b;
    });

    // Les grappes rangées comme des pièces : chacune se loge au plus haut qu'elle peut, contre le
    // bord gauche ou contre une grappe déjà posée — une petite grappe remplit le creux à côté
    // d'une grande, au lieu d'ouvrir une ligne à elle (les lignes de jadis prenaient la hauteur
    // de leur plus grande grappe et laissaient le reste vide). Deux ordres s'essaient — celui des
    // ponts, et du plus haut au plus bas — et le plus court l'emporte (l'ordre des ponts à 8 % près).
    var ECART = 30;
    function ranger(ordre) {
      var poses = [];
      ordre.forEach(function (b) {
        var w = b.l, h = b.h, xs = [0];
        poses.forEach(function (q) { xs.push(q.x + q.w + ECART); xs.push(q.x + q.w - w); });
        var mieux = null;
        xs.forEach(function (x0) {
          if (x0 < 0 || x0 + w > utile + 0.5) return;
          var y0 = 0;
          poses.forEach(function (q) {
            if (x0 < q.x + q.w + ECART && x0 + w + ECART > q.x) y0 = Math.max(y0, q.y + q.h + ECART);
          });
          if (!mieux || y0 < mieux.y - 0.5 || (Math.abs(y0 - mieux.y) <= 0.5 && x0 < mieux.x)) mieux = { x: x0, y: y0 };
        });
        if (!mieux) mieux = { x: 0, y: poses.reduce(function (s, q) { return Math.max(s, q.y + q.h + ECART); }, 0) };
        poses.push({ b: b, x: mieux.x, y: mieux.y, w: w, h: h });
      });
      var H = poses.reduce(function (s, q) { return Math.max(s, q.y + q.h); }, 0);
      var W = poses.reduce(function (s, q) { return Math.max(s, q.x + q.w); }, 0);
      return { poses: poses, H: H, W: W };
    }
    var rangement = ranger(boites);
    if (boites.length > 2) {
      var autre = ranger(boites.slice().sort(function (p, q) { return q.h - p.h || q.l - p.l; }));
      if (autre.H < rangement.H * 0.92) rangement = autre;
    }
    var decale = marge + Math.max(0, (utile - rangement.W) / 2);
    rangement.poses.forEach(function (q) {
      q.b.g.forEach(function (i) {
        noeuds[i].x = Math.max(marge + demi(i), Math.min(L - marge - demi(i), decale + q.x + (x[i] - q.b.x0)));
        noeuds[i].y = marge + q.y + (y[i] - q.b.y0);
      });
    });
    var hauteur = boites.length ? marge + rangement.H + marge : marge;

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

  /* ---- Le modèle : ce qui ne dépend pas de l'écran --------------------------------------- */

  // Une diapositive n'a sous les yeux que la liste, sans les paragraphes du document : le lecteur
  // garde donc, par document, les noms et leurs liens (relations du modèle et ponts compris). Le
  // diaporama, son export PowerPoint et la présentation générée les reprennent tels quels.
  var MODELE = 'okia.entites.modele.';
  function aLeTexte(eg) {
    var marks = eg.container.querySelectorAll('mark.ner-tag');
    for (var i = 0; i < marks.length; i++) {
      var m = marks[i];
      if (!eg.section.elements.some(function (e) { return e.contains(m); })) return true;
    }
    return false;
  }
  function modele(eg) {
    var texte = aLeTexte(eg);
    var b = eg.section.balise;
    if (!texte && !(b && b.cle === eg.cle && b.paragraphes)) {
      try {
        var garde = JSON.parse(localStorage.getItem(MODELE + eg.cle) || 'null');
        if (garde && garde.noeuds && garde.noeuds.length) return garde;
      } catch (e) { /* privé, ou abîmé */ }
    }
    var noms = eg.section.noms.slice(0, MAX_NOMS);
    var index = {};
    noms.forEach(function (n, i) { index[n.nom] = i; });
    var parBalise = !texte && b && b.cle === eg.cle && b.paragraphes;
    var parNom = parBalise ? depuisBalise(b.paragraphes, index) : paragraphes(eg.container, eg.section, index);
    eg.parNom = texte ? parNom : null;
    var maxN = noms.reduce(function (s, n) {
      return Math.max(s, n.nombre || (parNom[index[n.nom]] ? Object.keys(parNom[index[n.nom]]).length : 1));
    }, 1);
    var noeuds = noms.map(function (n, i) {
      var poids = n.nombre || (parNom[i] ? Object.keys(parNom[i]).length : 1);
      return { nom: n.nom, couleur: n.couleur, rayon: 7 + 15 * Math.sqrt(poids / maxN),
               largeur: Math.min(n.nom.length * 6.6 + 10, 180) };
    });
    var m = { noeuds: noeuds, liens: relierGrappes(noeuds.length, liens(noeuds.length, parNom, eg.relations), eg.pontsListe),
              ponts: eg.pontsListe || [] };
    if (texte) { try { localStorage.setItem(MODELE + eg.cle, JSON.stringify(m)); } catch (e) { /* privé */ } }
    return m;
  }

  // Les paragraphes de la balise, par noms → par index.
  function depuisBalise(par, index) {
    var parNom = {};
    Object.keys(par || {}).forEach(function (nom) {
      var i = index[nom];
      if (i === undefined || !Array.isArray(par[nom])) return;
      parNom[i] = {};
      par[nom].forEach(function (k) { parNom[i][k] = 1; });
    });
    return parNom;
  }

  /**
   * Les fiches de l'app (`FichesDiagramme`) posées sur le modèle : la couleur du TYPE de chaque nom
   * — celle du graphe du coffre et des fiches —, et un cercle plus grand pour qui a une photo
   * (Patrick, 6/12/2026 : « agrandir le cercle des entités et y mettre leur image », « utiliser des
   * couleurs par type d'entités »). Un nom que l'analyse ne connaît pas prend le type des autres
   * noms de son genre dans la liste (« Personnes »), sinon garde la couleur de la liste.
   */
  function avecFiches(m, eg) {
    var f = eg.fiches;
    if (!f) return m;
    var genres = eg.section.noms, parGenre = {};
    m.noeuds.forEach(function (n, i) {
      var g = genres[i] && genres[i].genre, fi = f[n.nom];
      if (g && fi && !parGenre[g]) parGenre[g] = fi;
    });
    return { liens: m.liens, ponts: m.ponts, noeuds: m.noeuds.map(function (n, i) {
      var fi = f[n.nom] || (genres[i] && parGenre[genres[i].genre]);
      var photo = !!(f[n.nom] && (f[n.nom].photo || f[n.nom].image));
      return { nom: n.nom, couleur: fi ? 'rgb(' + fi.rgb + ')' : n.couleur, largeur: n.largeur, photo: photo,
               rayon: photo ? Math.max(n.rayon * 1.45, 20) : n.rayon };
    }) };
  }

  /**
   * Le placement pour une largeur et une forme (largeur sur hauteur visible : paysage > 1,
   * portrait < 1). Plusieurs proportions de grappe s'essaient : des grappes aplaties s'empilent,
   * des grappes rondes se rangent côte à côte ; on garde le dessin qui épouse le mieux la forme.
   */
  function calculer(m, L, forme, graine) {
    var noeuds = m.noeuds.map(function (n) {
      return { nom: n.nom, couleur: n.couleur, rayon: n.rayon, largeur: n.largeur, photo: n.photo, x: 0, y: 0 };
    });
    var ls = m.liens.map(function (l) { var c = {}; for (var k in l) c[k] = l[k]; return c; });
    var essais = [Math.max(0.9, Math.min(3, forme * 1.3)), 1.4, 1.0], g = null, meilleur = Infinity, places = null;
    essais.forEach(function (prop) {
      var copie = noeuds.map(function (n) { return { rayon: n.rayon, largeur: n.largeur, x: 0, y: 0 }; });
      var r = placer(copie, ls, L, graine, prop);
      var ecart = Math.abs(Math.log((L / r.H) / forme));
      if (ecart < meilleur - 0.05) { meilleur = ecart; g = r; places = copie; }
    });
    places.forEach(function (c, i) { noeuds[i].x = c.x; noeuds[i].y = c.y; });
    raccourcirPonts(ls, m.ponts, noeuds);
    return { noeuds: noeuds, liens: ls, L: L, H: Math.round(g.H), titreSeuls: g.titreSeuls };
  }

  /**
   * Les mots des relations nommées : chacun le long de son lien, là où il ne couvre ni un nom ni
   * un autre mot ; sans place libre, il ne paraît qu'au toucher d'un des deux noms.
   */
  function placerMots(d) {
    var noeuds = d.noeuds, nommes = d.liens.filter(function (l) { return l.relation; });
    var pris = noeuds.map(function (nd) {
      var w = Math.max(nd.largeur, 2 * nd.rayon) / 2;
      return { x0: nd.x - w, x1: nd.x + w, y0: nd.y - nd.rayon, y1: nd.y + nd.rayon + 17 };
    });
    function libre(bx) {
      return pris.every(function (p) { return bx.x1 < p.x0 || bx.x0 > p.x1 || bx.y1 < p.y0 || bx.y0 > p.y1; });
    }
    return nommes.map(function (l) {
      var a = noeuds[l.a], b = noeuds[l.b], mot = l.relation.length > 26 ? l.relation.slice(0, 25) + '…' : l.relation;
      var w = mot.length * 5.4 + 6, place = null;
      [0.5, 0.4, 0.6, 0.3, 0.7].some(function (f) {
        var cx = a.x + (b.x - a.x) * f, cy = a.y + (b.y - a.y) * f;
        var bx = { x0: cx - w / 2, x1: cx + w / 2, y0: cy - 9, y1: cy + 5, cx: cx, cy: cy, f: f };
        if (libre(bx)) { place = bx; return true; }
        return false;
      });
      var libreTrouve = !!place;
      if (!place) place = { cx: (a.x + b.x) / 2, cy: (a.y + b.y) / 2, f: 0.5 };
      else pris.push(place);
      return { l: l, mot: mot, cx: place.cx, cy: place.cy, f: place.f, libre: libreTrouve,
               visible: libreTrouve && nommes.length <= 12 };
    });
  }

  // Une diapositive : la toile fait 720 de haut, marges et titre ôtés il en reste environ 530.
  function dansDiapositive(carte) { return !!(carte && carte.closest && carte.closest('.slide-inner')); }

  function dessiner(eg) {
    var carte = eg.carte, large = Math.max(280, Math.round(carte.clientWidth || eg.section.titre.clientWidth || 600));
    // La forme de l'écran : largeur du diagramme sur la hauteur visible (paysage > 1, portrait < 1).
    var diapo = dansDiapositive(carte);
    var forme = large / (diapo ? 530 : Math.max(260, (window.innerHeight || 800) - 140));
    // Sur une diapositive, le dessin se fait plus étroit et s'agrandit à la largeur : les noms se
    // lisent de loin, comme le reste du texte projeté.
    var L = diapo ? Math.min(large, 820) : large;
    var d = calculer(avecFiches(modele(eg), eg), L, forme, parseInt(eg.cle, 36));
    var noeuds = d.noeuds, ls = d.liens;
    eg.dessin = d;
    eg.largeur = large;

    var toile = carte.querySelector('.okia-eg-toile');
    toile.innerHTML = '';
    var svg = svgEl('svg', { viewBox: '0 0 ' + L + ' ' + d.H, width: '100%', role: 'img',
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
    placerMots(d).forEach(function (p) {
      var l = p.l;
      var t = svgEl('text', { x: p.cx.toFixed(1), y: (p.cy + 3).toFixed(1),
                              'text-anchor': 'middle', 'data-a': l.a, 'data-b': l.b,
                              'class': 'okia-eg-relation' + (l.pont ? ' okia-eg-pont-mot' : '') + (p.visible ? ' okia-eg-voit' : '') }, gr);
      t.textContent = p.mot;
      vie.mots.push({ el: t, a: l.a, b: l.b, f: p.f });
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
      var src = nd.photo && eg.fiches && eg.fiches[nd.nom] && eg.fiches[nd.nom].image;
      if (nd.photo) {
        var id = 'okia-eg-rond-' + (++numero);
        var cp = svgEl('clipPath', { id: id }, corps);
        svgEl('circle', { r: (nd.rayon - 1).toFixed(1) }, cp);
        svgEl('image', { href: src || '', x: (-nd.rayon).toFixed(1), y: (-nd.rayon).toFixed(1),
                         width: (2 * nd.rayon).toFixed(1), height: (2 * nd.rayon).toFixed(1),
                         preserveAspectRatio: 'xMidYMid slice', 'clip-path': 'url(#' + id + ')', 'class': 'okia-eg-photo' }, corps);
      }
      svgEl('circle', { r: nd.rayon.toFixed(1), fill: src ? 'none' : 'rgba(' + c + ',.18)', stroke: 'rgb(' + c + ')',
                        'stroke-width': nd.photo ? 2.5 : 2, 'class': 'okia-eg-anneau' }, corps);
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
    if (d.titreSeuls) {
      var ts = svgEl('text', { x: 14, y: (d.titreSeuls + 10).toFixed(1), 'class': 'okia-eg-seuls' }, svg);
      ts.textContent = TXT('Sans lien');
    }
    choisir(eg, eg.choisi);
    majPied(eg);
  }

  var numero = 0;

  /* ---- La vie : les noms flottent doucement ------------------------------------------------ */

  // Patrick, 6/12/2026 : « faire vivre les entités en les faisant bouger légèrement ». Rien ne
  // bouge si l'utilisateur a demandé moins de mouvement, en mode livre, ni quand le diagramme est
  // hors de l'écran ou la page cachée : la boucle s'arrête d'elle-même.
  var mouvementReduit = window.matchMedia ? window.matchMedia('(prefers-reduced-motion: reduce)') : null;
  var boucle = null, derniere = 0;
  function peutVivre(eg) {
    return eg && eg.on && eg.carte && eg.carte.isConnected && !eg.carte.hidden && eg.vie && eg.visible !== false &&
           !document.hidden && !(mouvementReduit && mouvementReduit.matches) &&
           !document.documentElement.classList.contains('okia-livre');
  }
  function vivre(eg) {
    if (eg && !eg.observe && eg.carte && window.IntersectionObserver) {
      eg.observe = true;
      new IntersectionObserver(function (e) {
        eg.visible = e[0].isIntersecting;
        if (eg.visible) vivre(eg);
      }).observe(eg.carte);
    }
    if (boucle || !tous.some(peutVivre)) return;
    // Une seule boucle pour tous les diagrammes de la page (le lecteur, une diapositive) ; elle
    // s'arrête quand aucun n'est à l'écran.
    boucle = requestAnimationFrame(function pas(t) {
      var vivants = tous.filter(peutVivre);
      if (!vivants.length) { boucle = null; return; }
      boucle = requestAnimationFrame(pas);
      if (t - derniere < 33) return;           // trente images par seconde suffisent
      derniere = t;
      vivants.forEach(function (e) { bouger(e.vie, t / 1000); });
    });
  }
  function bouger(v, s) {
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
  }
  document.addEventListener('visibilitychange', function () { vivre(null); });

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
    var p = eg.carte && eg.carte.querySelector('.okia-eg-pied');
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
    // Les couleurs des types, dans l'ordre où ils paraissent.
    var types = [], vus = {};
    if (eg.fiches && eg.dessin) eg.dessin.noeuds.forEach(function (n) {
      var fi = eg.fiches[n.nom];
      if (fi && !vus[fi.type]) { vus[fi.type] = 1; types.push(fi); }
    });
    if (types.length) {
      var lg = document.createElement('div');
      lg.className = 'okia-eg-types';
      types.forEach(function (fi) {
        var t = document.createElement('span');
        t.className = 'okia-eg-type';
        t.style.setProperty('--okia-eg-rgb', fi.rgb);
        t.textContent = fi.libelle;
        lg.appendChild(t);
      });
      p.insertBefore(lg, p.firstChild);
    }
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
  // Les diagrammes de la page : celui du lecteur, ou ceux des diapositives rendues (le diaporama
  // en rend plusieurs, et une de plus, hors de l'écran, pour l'export PowerPoint).
  var tous = [];
  function memeCle(c) { return tous.filter(function (eg) { return eg.cle === c; }); }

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
    if (!on) { if (eg.carte) eg.carte.hidden = true; garder(eg); return; }
    if (!eg.carte) {
      var c = document.createElement('div');
      c.className = 'okia-eg-carte';
      c.innerHTML = '<div class="okia-eg-toile"></div><div class="okia-eg-pied"></div>';
      // ⤢ : le diagramme en plein écran, où il se pince et s'agrandit (comme un diagramme Mermaid).
      var z = document.createElement('button');
      z.type = 'button';
      z.className = 'okia-agrandir okia-eg-agrandir';
      z.title = TXT('Plein écran');
      z.setAttribute('aria-label', z.title);
      z.innerHTML = ICONE_AGRANDIR;
      z.addEventListener('click', function (ev) {
        ev.preventDefault(); ev.stopPropagation();
        if (!eg.dessin) return;
        try {
          window.webkit.messageHandlers.diagramTapped.postMessage({
            svg: svgTexte(eg.dessin, eg.fiches).svg, title: eg.section.titre.textContent.trim() });
        } catch (e) { /* navigateur */ }
      });
      c.appendChild(z);
      eg.section.titre.parentNode.insertBefore(c, eg.section.titre.nextSibling);
      eg.carte = c;
      c.__okiaEg = eg;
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
    demanderFiches(eg);
    demanderPonts(eg);
    demanderRelations(eg);
    garder(eg);
  }

  /** Le type, la couleur et la photo de chaque nom, à l'app (l'analyse et le cache des photos). */
  function demanderFiches(eg) {
    if (eg.fichesDemandees) return;
    var h = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.fichesEntites;
    if (!h) return;
    eg.fichesDemandees = true;
    // Le genre de chaque nom (le titre de sa liste) et le texte : pour les noms que l'analyse du
    // coffre ne connaît pas encore, l'app cherche leur fiche — dans la langue du document, le texte
    // départageant les homonymes — et renvoie les photos dès qu'elles arrivent.
    var noms = eg.section.noms.slice(0, MAX_NOMS);
    var texte = ((eg.container && eg.container.innerText) || '').slice(0, 20000);
    try {
      h.postMessage({ cle: eg.cle, entites: noms.map(function (n) { return n.nom; }),
                      genres: noms.map(function (n) { return n.genre || ''; }), texte: texte });
    }
    catch (e) { /* navigateur */ }
  }

  /**
   * La réponse : {nom: {type, rgb, libelle, photo, image}} — d'abord sans les images, puis avec.
   * Les photos arrivées, le dessin ne bouge pas : la place des cercles était déjà prise.
   */
  function fiches(c, f) {
    if (!f) return;
    memeCle(c).forEach(function (eg) {
      var avant = eg.fiches;
      eg.fiches = f;
      if (!(eg.on && eg.carte && !eg.carte.hidden)) return;
      var memeForme = avant && Object.keys(f).every(function (k) {
        return avant[k] && avant[k].rgb === f[k].rgb && !!(avant[k].photo || avant[k].image) === !!(f[k].photo || f[k].image);
      });
      if (!memeForme || !eg.dessin) { dessiner(eg); return; }
      // Les photos, à leur place.
      Array.prototype.forEach.call(eg.carte.querySelectorAll('.okia-eg-noeud'), function (gg) {
        var nd = eg.dessin.noeuds[+gg.getAttribute('data-i')], fi = nd && f[nd.nom];
        var img = gg.querySelector('.okia-eg-photo');
        if (!fi || !fi.image || !img) return;
        img.setAttribute('href', fi.image);
        gg.querySelector('.okia-eg-anneau').setAttribute('fill', 'none');
      });
      majPied(eg);
    });
  }

  /**
   * Garde le diagramme dans le fichier : seulement au lecteur (le texte entier sous les yeux),
   * une fois le diagramme montré, et les relations et les ponts reçus. L'app n'écrit que si la
   * balise change.
   */
  function garder(eg) {
    var h = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.baliseEntites;
    if (!h || !(eg.on || eg.section.balise) || !aLeTexte(eg)) return;
    clearTimeout(eg.minuteur);
    eg.minuteur = setTimeout(function () {
      if (eg.attente || (eg.pontsDemandes && eg.pontsBruts === undefined) || !eg.parNom) return;
      var noms = eg.section.noms.slice(0, MAX_NOMS), par = {};
      noms.forEach(function (n, i) {
        if (eg.parNom[i]) par[n.nom] = Object.keys(eg.parNom[i]).map(Number).sort(function (x, y) { return x - y; });
      });
      var b = { v: 1, vue: eg.on ? 'diagramme' : 'liste', cle: eg.cle, paragraphes: par,
                relations: eg.relationsBrutes === undefined ? null : eg.relationsBrutes,
                ponts: eg.pontsBruts || [] };
      eg.section.balise = b;
      try { h.postMessage({ json: JSON.stringify(b) }); } catch (e) { /* navigateur */ }
    }, 800);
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
    if (!liste) return;
    memeCle(c).forEach(function (eg) { pontsDe(eg, liste); });
  }
  function pontsDe(eg, liste) {
    eg.pontsBruts = liste.map(function (p) {
      return { a: p.a, b: p.b, sorte: p.sorte, n: p.n || 0, force: p.force || 0, r: p.r || '' };
    });
    var index = {};
    eg.section.noms.slice(0, MAX_NOMS).forEach(function (n, i) { index[n.nom] = i; });
    eg.pontsListe = liste.map(function (p) {
      return { a: index[p.a], b: index[p.b], sorte: p.sorte, n: p.n || 0, force: p.force || 0,
               r: (p.r || '').length > 26 ? p.r.slice(0, 25) + '…' : (p.r || '') };
    }).filter(function (p) { return p.a !== undefined && p.b !== undefined && p.a !== p.b; });
    if (eg.pontsListe.length && eg.on && eg.carte && !eg.carte.hidden) dessiner(eg);
    garder(eg);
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
    memeCle(c).forEach(function (eg) { relationsDe(eg, liste); });
  }
  function relationsDe(eg, liste) {
    eg.attente = false;
    eg.relationsBrutes = liste ? liste.map(function (r) { return { a: r.a, b: r.b, r: r.r }; }) : null;
    if (!liste) { eg.relations = null; majPied(eg); garder(eg); return; }
    var index = {};
    eg.section.noms.slice(0, MAX_NOMS).forEach(function (n, i) { index[n.nom] = i; });
    eg.relations = liste.map(function (r) { return { a: index[r.a], b: index[r.b], r: r.r }; })
      .filter(function (r) { return r.a !== undefined && r.b !== undefined && r.a !== r.b && r.r; });
    if (eg.on && eg.carte && !eg.carte.hidden) dessiner(eg); else majPied(eg);
    garder(eg);
  }

  function poser(container) {
    if (!container || !container.querySelectorAll || !permis()) return;
    // Ceux dont la page a été refaite s'en vont ; un conteneur déjà posé ne l'est pas deux fois.
    tous = tous.filter(function (e) { return e.section.titre.isConnected && e.container.contains(e.section.titre); });
    if (tous.some(function (e) { return e.container === container; })) return;
    var section = trouverSection(container);
    if (!section) return;
    var eg = { container: container, section: section, cle: cle(section.noms), on: false, carte: null,
               relations: undefined, demande: false, attente: false, choisi: null };
    tous.push(eg);
    var b = document.createElement('button');
    b.type = 'button';
    b.className = 'okia-eg-bascule';
    b.addEventListener('click', function (ev) { ev.preventDefault(); ev.stopPropagation(); montrer(eg, !eg.on); });
    section.titre.appendChild(b);
    eg.bascule = b;
    var garde = false;
    try { garde = localStorage.getItem(PREFIXE + eg.cle) === '1'; } catch (e) { /* privé */ }
    // La balise du fichier l'emporte : le choix suit le document d'un appareil à l'autre, et ce
    // que l'app a déjà calculé — relations du modèle, ponts — ne se redemande pas.
    var bal = section.balise;
    if (bal) {
      garde = bal.vue === 'diagramme';
      if (bal.cle === eg.cle) {
        if (Array.isArray(bal.relations)) { relationsDe(eg, bal.relations); eg.demande = true; }
        if (Array.isArray(bal.ponts)) { pontsDe(eg, bal.ponts); eg.pontsDemandes = true; }
      }
    }
    if (garde) montrer(eg, true); else majBascule(eg);
  }

  // La largeur change (rotation, fenêtre, Duo) : le diagramme se refait à la nouvelle mesure.
  var attente = null;
  window.addEventListener('resize', function () {
    clearTimeout(attente);
    attente = setTimeout(function () {
      tous.forEach(function (eg) {
        if (!eg.on || !eg.carte || !eg.carte.isConnected || eg.carte.hidden) return;
        var l = eg.carte.clientWidth;
        if (l && Math.abs(l - (eg.largeur || 0)) > 20) dessiner(eg);
      });
    }, 200);
  });

  // L'option achetée (ou rendue) pendant la lecture.
  function permettre(oui) {
    oui = !!oui;
    if (oui === permis() && (oui ? tous.length : !tous.length)) return;
    window.okiaAnalytic = oui;
    var racine = document.getElementById('content');
    if (oui) { poser(racine); return; }
    tous.forEach(function (eg) {
      eg.section.elements.forEach(function (e) { e.classList.remove('okia-eg-cache'); });
      if (eg.bascule) eg.bascule.remove();
      if (eg.carte) eg.carte.remove();
    });
    tous = [];
  }

  /* ---- L'export : une image sur fond clair ------------------------------------------------ */

  // Word, ePub et PowerPoint reçoivent une image fixe (le diaporama, lui, garde le diagramme
  // vivant) : un SVG écrit ici, couleurs en clair dans ses attributs — dessiné depuis une adresse
  // data:, il ne voit pas la feuille de style —, sur fond blanc quel que soit le thème.
  var CLAIR = { fond: '#FFFFFF', fg: '#131313', muted: '#6b6b63', accent: '#E8972E' };
  var POLICE = "-apple-system, BlinkMacSystemFont, 'Helvetica Neue', Helvetica, Arial, sans-serif";
  function echapper(t) {
    return String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }
  function svgTexte(d, fiches) {
    var P = CLAIR, marge = 18, W = d.L + 2 * marge, H = d.H + 2 * marge, o = [];
    o.push('<svg xmlns="http://www.w3.org/2000/svg" width="' + W + '" height="' + H + '" viewBox="' +
           (-marge) + ' ' + (-marge) + ' ' + W + ' ' + H + '">');
    o.push('<rect x="' + (-marge) + '" y="' + (-marge) + '" width="' + W + '" height="' + H + '" fill="' + P.fond + '"/>');
    var maxC = d.liens.reduce(function (s, l) { return Math.max(s, l.communs); }, 1);
    d.liens.forEach(function (l) {
      var a = d.noeuds[l.a], b = d.noeuds[l.b], f = l.pont ? 0.3 : l.communs / maxC;
      o.push('<line x1="' + a.x.toFixed(1) + '" y1="' + a.y.toFixed(1) + '" x2="' + b.x.toFixed(1) + '" y2="' + b.y.toFixed(1) +
             '" stroke="' + (l.pont ? P.muted : l.relation ? P.accent : P.fg) + '" stroke-width="' +
             (l.pont ? 1.6 : 0.8 + 3.2 * f).toFixed(2) + '" stroke-opacity="' + (l.pont ? 0.7 : l.relation ? 0.8 : 0.16 + 0.36 * f).toFixed(2) +
             '"' + (l.pont ? ' stroke-dasharray="5 4"' : '') + ' stroke-linecap="round"/>');
    });
    var halo = ' paint-order="stroke" stroke="' + P.fond + '" stroke-width="3" stroke-linejoin="round"';
    placerMots(d).forEach(function (p) {
      if (!p.libre) return;
      o.push('<text x="' + p.cx.toFixed(1) + '" y="' + (p.cy + 3).toFixed(1) + '" text-anchor="middle" font-family="' +
             echapper(POLICE) + '" font-size="10" font-style="italic" font-weight="600" fill="' +
             (p.l.pont ? P.muted : P.accent) + '"' + halo + '>' + echapper(p.mot) + '</text>');
    });
    d.noeuds.forEach(function (nd, i) {
      var c = couleur(nd), x = nd.x.toFixed(1), y = nd.y.toFixed(1), r = nd.rayon.toFixed(1);
      var src = nd.photo && fiches && fiches[nd.nom] && fiches[nd.nom].image;
      o.push('<circle cx="' + x + '" cy="' + y + '" r="' + r + '" fill="' + P.fond + '"/>');
      if (src) {
        o.push('<clipPath id="r' + i + '"><circle cx="' + x + '" cy="' + y + '" r="' + (nd.rayon - 1).toFixed(1) + '"/></clipPath>');
        o.push('<image href="' + src + '" x="' + (nd.x - nd.rayon).toFixed(1) + '" y="' + (nd.y - nd.rayon).toFixed(1) +
               '" width="' + (2 * nd.rayon).toFixed(1) + '" height="' + (2 * nd.rayon).toFixed(1) +
               '" preserveAspectRatio="xMidYMid slice" clip-path="url(#r' + i + ')"/>');
      }
      o.push('<circle cx="' + x + '" cy="' + y + '" r="' + r + '" fill="' + (src ? 'none' : 'rgb(' + c + ')') +
             '" fill-opacity="0.18" stroke="rgb(' + c + ')" stroke-width="' + (src ? 2.5 : 2) + '"/>');
      o.push('<text x="' + x + '" y="' + (nd.y + nd.rayon + 13).toFixed(1) + '" text-anchor="middle" font-family="' +
             echapper(POLICE) + '" font-size="11" font-weight="600" fill="' + P.fg + '"' + halo + '>' +
             echapper(nd.nom.length > 28 ? nd.nom.slice(0, 26) + '…' : nd.nom) + '</text>');
    });
    if (d.titreSeuls) {
      o.push('<text x="14" y="' + (d.titreSeuls + 10).toFixed(1) + '" font-family="' + echapper(POLICE) +
             '" font-size="11" font-weight="600" letter-spacing="0.5" fill="' + P.muted + '">' +
             echapper(TXT('Sans lien').toUpperCase()) + '</text>');
    }
    o.push('</svg>');
    return { svg: o.join(''), W: W, H: H };
  }

  /** L'image du diagramme d'une carte : {png (base64), w, h}, ou null. */
  function image(carte) {
    return new Promise(function (resolve) {
      var eg = carte && carte.__okiaEg;
      if (!eg || !eg.on) { resolve(null); return; }
      try {
        // Une page de Word : plutôt haute ; une diapositive : large.
        var diapo = dansDiapositive(carte), echelle = 2.5;
        var d = calculer(avecFiches(modele(eg), eg), diapo ? 820 : 720, diapo ? 2.1 : 1.35, parseInt(eg.cle, 36));
        var r = svgTexte(d, eg.fiches);
        var img = new Image();
        img.onload = function () {
          try {
            var cv = document.createElement('canvas');
            cv.width = Math.round(r.W * echelle); cv.height = Math.round(r.H * echelle);
            var ctx = cv.getContext('2d');
            ctx.fillStyle = '#FFFFFF'; ctx.fillRect(0, 0, cv.width, cv.height);
            ctx.drawImage(img, 0, 0, cv.width, cv.height);
            resolve({ png: cv.toDataURL('image/png').split(',')[1], w: cv.width, h: cv.height });
          } catch (err) { resolve(null); }
        };
        img.onerror = function () { resolve(null); };
        img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(r.svg);
      } catch (err) { resolve(null); }
    });
  }

  /** Sa légende, pour l'export : ce que disent les traits, sans le mode d'emploi du toucher. */
  function legende(carte) {
    var eg = carte && carte.__okiaEg;
    if (!eg) return '';
    var lignes = [TXT('Liens : cités dans un même paragraphe.')];
    var d = eg.dessin;
    if (d && d.liens.some(function (l) { return l.relation && !l.pont; })) lignes.push(TXT('Relations lues par le modèle de l’appareil.'));
    if (d && d.liens.some(function (l) { return l.pont; })) {
      lignes.push(TXT('Pointillés : ce que votre coffre relie au-delà de ce document — noms cités ensemble ailleurs, ou liés par Wikidata.'));
    }
    return lignes.join(' ');
  }

  /** Les noms, si l'image manque : la liste revient, en une ligne. */
  function noms(carte) {
    var eg = carte && carte.__okiaEg;
    return eg ? eg.section.noms.map(function (n) { return n.nom; }) : [];
  }

  var ICONE_AGRANDIR = '<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true" fill="none" ' +
    'stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">' +
    '<path d="M14 4h6v6M20 4l-6.5 6.5M10 20H4v-6M4 20l6.5-6.5"/></svg>';

  window.OKIA_ENTITES_GRAPHE = {
    poser: poser,
    permettre: permettre,
    relations: relations,
    fiches: fiches,
    ponts: ponts,
    image: image,
    legende: legende,
    noms: noms,
    // Pour les essais.
    section: trouverSection
  };
})();
