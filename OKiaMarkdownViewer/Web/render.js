/* ===========================================================================
   OK-ia Markdown Viewer — rendering pipeline
   Reproduces the ok-ia.ch viewer: frontmatter → mermaid → callouts → wiki-links
   → NER → marked.parse → mermaid normalize/run/recolor. Images are never probed
   before painting: they load lazily and drop themselves if they fail.
   Exposes window.OKIA.render(markdown, filename).
   =========================================================================== */
(function () {
  'use strict';

  var NOIR = '#111111';

  // App language, injected by the host app. md Viewer 1.4 speaks fifteen languages: it passes the
  // real one in window.OKIA_LANG_APP, and in window.OKIA_LANG the language its own strings use
  // (English for the ten newest, for now); fornews passes OKIA_LANG only. The real language wins.
  // ⚠️ zh-Hans and pt-BR are not two-letter codes: never truncate a code to its first two letters.
  // An unknown language reads English, not French.
  var LANGS = ['fr', 'en', 'de', 'es', 'it', 'ja', 'ko', 'zh-Hans', 'pt-BR', 'nl', 'ru', 'uk', 'tr', 'vi', 'hi'];
  // A code → one of LANGS: exact match (case ignored), else by base language (« de-CH » → de,
  // « pt-PT » → pt-BR, « zh-CN » → zh-Hans). Traditional Chinese is not simplified: it reads English.
  function codeLangue(raw) {
    if (!raw) return null;
    var c = String(raw).trim().replace(/_/g, '-').toLowerCase();
    if (!c) return null;
    for (var i = 0; i < LANGS.length; i++) if (LANGS[i].toLowerCase() === c) return LANGS[i];
    if (/^zh-(hant|tw|hk|mo)\b/.test(c)) return null;
    var base = c.split('-')[0];
    for (var k = 0; k < LANGS.length; k++) if (LANGS[k].split('-')[0].toLowerCase() === base) return LANGS[k];
    return null;
  }
  var LANG = codeLangue(window.OKIA_LANG_APP) || codeLangue(window.OKIA_LANG) || 'en';

  // The French text is the key, so French needs no entry of its own. A missing translation falls
  // back to English, then to French.
  var STRINGS = {
    'Lire l\'article': { en: 'Read the article', de: 'Den Artikel lesen', es: 'Leer el artículo',
      it: 'Leggi l\'articolo', ja: '記事を読む', ko: '기사 읽기', 'zh-Hans': '阅读文章',
      'pt-BR': 'Ler o artigo', nl: 'Het artikel lezen', ru: 'Читать статью', uk: 'Читати статтю',
      tr: 'Makaleyi oku', vi: 'Đọc bài viết', hi: 'लेख पढ़ें' },
    'Erreur de rendu': { en: 'Rendering error', de: 'Rendering-Fehler', es: 'Error de renderizado',
      it: 'Errore di rendering', ja: 'レンダリングエラー', ko: '렌더링 오류', 'zh-Hans': '渲染错误',
      'pt-BR': 'Erro de renderização', nl: 'Weergavefout', ru: 'Ошибка отображения',
      uk: 'Помилка відображення', tr: 'Görüntüleme hatası', vi: 'Lỗi hiển thị', hi: 'रेंडरिंग त्रुटि' },
    'Erreur de rendu Mermaid': { en: 'Mermaid rendering error', de: 'Mermaid-Rendering-Fehler',
      es: 'Error de renderizado de Mermaid', it: 'Errore di rendering Mermaid', ja: 'Mermaid のレンダリングエラー',
      ko: 'Mermaid 렌더링 오류', 'zh-Hans': 'Mermaid 渲染错误', 'pt-BR': 'Erro de renderização do Mermaid',
      nl: 'Mermaid-weergavefout', ru: 'Ошибка отображения Mermaid', uk: 'Помилка відображення Mermaid',
      tr: 'Mermaid görüntüleme hatası', vi: 'Lỗi hiển thị Mermaid', hi: 'Mermaid रेंडरिंग त्रुटि' },
    'Document volumineux, rendu en cours…': { en: 'Large document, rendering…',
      de: 'Umfangreiches Dokument, wird gerendert…', es: 'Documento voluminoso, procesando…',
      it: 'Documento voluminoso, rendering in corso…', ja: '大きな文書です。表示しています…',
      ko: '큰 문서입니다. 표시하는 중…', 'zh-Hans': '文档较大，正在渲染…', 'pt-BR': 'Documento grande, renderizando…',
      nl: 'Groot document, wordt weergegeven…', ru: 'Большой документ, идёт отображение…',
      uk: 'Великий документ, триває відображення…', tr: 'Büyük belge, görüntüleniyor…',
      vi: 'Tài liệu lớn, đang hiển thị…', hi: 'बड़ा दस्तावेज़, प्रदर्शित हो रहा है…' },
    'Carte indisponible hors connexion': { en: 'Map unavailable offline',
      de: 'Karte offline nicht verfügbar', es: 'Mapa no disponible sin conexión',
      it: 'Mappa non disponibile offline', ja: 'オフラインでは地図を表示できません',
      ko: '오프라인에서는 지도를 사용할 수 없습니다', 'zh-Hans': '离线时地图不可用',
      'pt-BR': 'Mapa indisponível offline', nl: 'Kaart niet beschikbaar zonder verbinding',
      ru: 'Карта недоступна без подключения', uk: 'Мапа недоступна без з’єднання',
      tr: 'Harita çevrimdışı kullanılamıyor', vi: 'Bản đồ không khả dụng khi ngoại tuyến',
      hi: 'ऑफ़लाइन होने पर नक्शा उपलब्ध नहीं है' },
    'Aller à la note': { en: 'Go to the note', de: 'Zur Anmerkung', es: 'Ir a la nota', it: 'Vai alla nota',
      ja: '注へ移動', ko: '주석으로 이동', 'zh-Hans': '转到注释', 'pt-BR': 'Ir para a nota', nl: 'Naar de noot',
      ru: 'К примечанию', uk: 'До примітки', tr: 'Nota git', vi: 'Đến chú thích', hi: 'टिप्पणी पर जाएँ' },
    'Retour au texte': { en: 'Back to the text', de: 'Zurück zum Text', es: 'Volver al texto',
      it: 'Torna al testo', ja: '本文に戻る', ko: '본문으로 돌아가기', 'zh-Hans': '返回正文',
      'pt-BR': 'Voltar ao texto', nl: 'Terug naar de tekst', ru: 'Вернуться к тексту',
      uk: 'Повернутися до тексту', tr: 'Metne dön', vi: 'Quay lại văn bản', hi: 'पाठ पर लौटें' },
    'Dates passées': { en: 'Past dates', de: 'Vergangene Daten', es: 'Fechas pasadas', it: 'Date passate',
      ja: '過去の日付', ko: '지난 날짜', 'zh-Hans': '过去的日期', 'pt-BR': 'Datas passadas', nl: 'Afgelopen data',
      ru: 'Прошедшие даты', uk: 'Минулі дати', tr: 'Geçmiş tarihler', vi: 'Ngày đã qua', hi: 'बीती तारीखें' },
    'Dates à venir': { en: 'Upcoming dates', de: 'Kommende Daten', es: 'Fechas próximas', it: 'Date future',
      ja: '今後の日付', ko: '다가오는 날짜', 'zh-Hans': '即将到来的日期', 'pt-BR': 'Próximas datas',
      nl: 'Komende data', ru: 'Предстоящие даты', uk: 'Майбутні дати', tr: 'Yaklaşan tarihler',
      vi: 'Ngày sắp tới', hi: 'आने वाली तारीखें' },
    'Montants': { en: 'Amounts', de: 'Beträge', es: 'Importes', it: 'Importi', ja: '金額', ko: '금액',
      'zh-Hans': '金额', 'pt-BR': 'Valores', nl: 'Bedragen', ru: 'Суммы', uk: 'Суми', tr: 'Tutarlar',
      vi: 'Số tiền', hi: 'राशियाँ' },
    'Chargement de la carte…': { en: 'Loading the map…', de: 'Karte wird geladen…',
      es: 'Cargando el mapa…', it: 'Caricamento della mappa…', ja: '地図を読み込み中…',
      ko: '지도를 불러오는 중…', 'zh-Hans': '正在加载地图…', 'pt-BR': 'Carregando o mapa…',
      nl: 'Kaart wordt geladen…', ru: 'Загрузка карты…', uk: 'Завантаження мапи…',
      tr: 'Harita yükleniyor…', vi: 'Đang tải bản đồ…', hi: 'नक्शा लोड हो रहा है…' },
    'Image introuvable': { en: 'Image not found', de: 'Bild nicht gefunden', es: 'Imagen no encontrada',
      it: 'Immagine non trovata', ja: '画像が見つかりません', ko: '이미지를 찾을 수 없음', 'zh-Hans': '找不到图片',
      'pt-BR': 'Imagem não encontrada', nl: 'Afbeelding niet gevonden', ru: 'Изображение не найдено',
      uk: 'Зображення не знайдено', tr: 'Görsel bulunamadı', vi: 'Không tìm thấy hình ảnh',
      hi: 'छवि नहीं मिली' },
    'Code QR du lien': { en: 'Link QR code', de: 'QR-Code des Links', es: 'Código QR del enlace',
      it: 'Codice QR del link', ja: 'リンクのQRコード', ko: '링크 QR 코드', 'zh-Hans': '链接二维码',
      'pt-BR': 'Código QR do link', nl: 'QR-code van de link', ru: 'QR-код ссылки', uk: 'QR-код посилання',
      tr: 'Bağlantının QR kodu', vi: 'Mã QR của liên kết', hi: 'लिंक का QR कोड' },
    'Plein écran': { en: 'Full screen', de: 'Vollbild', es: 'Pantalla completa', it: 'Schermo intero',
      ja: '全画面表示', ko: '전체 화면', 'zh-Hans': '全屏', 'pt-BR': 'Tela cheia', nl: 'Volledig scherm',
      ru: 'Во весь экран', uk: 'На весь екран', tr: 'Tam ekran', vi: 'Toàn màn hình', hi: 'पूर्ण स्क्रीन' },
    'Quitter le plein écran': { en: 'Exit full screen', de: 'Vollbild beenden',
      es: 'Salir de pantalla completa', it: 'Esci da schermo intero', ja: '全画面表示を終了',
      ko: '전체 화면 종료', 'zh-Hans': '退出全屏', 'pt-BR': 'Sair da tela cheia', nl: 'Volledig scherm verlaten',
      ru: 'Выйти из полноэкранного режима', uk: 'Вийти з повноекранного режиму', tr: 'Tam ekrandan çık',
      vi: 'Thoát toàn màn hình', hi: 'पूर्ण स्क्रीन से बाहर निकलें' }
  };
  function TXT(fr) {
    if (LANG === 'fr') return fr;
    var entry = STRINGS[fr];
    return (entry && (entry[LANG] || entry.en)) || fr;
  }

  // Date formatting locale per language (Swiss variants where the app has one).
  var DATE_LOCALE = { fr: 'fr-CH', en: 'en-GB', de: 'de-CH', es: 'es-ES', it: 'it-CH', ja: 'ja-JP',
                      ko: 'ko-KR', 'zh-Hans': 'zh-Hans-CN', 'pt-BR': 'pt-BR', nl: 'nl-NL', ru: 'ru-RU',
                      uk: 'uk-UA', tr: 'tr-TR', vi: 'vi-VN', hi: 'hi-IN' };

  /* ---- native bridge ----------------------------------------------------- */
  function post(name, payload) {
    try {
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers[name]) {
        window.webkit.messageHandlers[name].postMessage(payload);
      }
    } catch (e) { /* running outside WKWebView (e.g. browser preview) */ }
  }

  /* ---- HTML escaping ----------------------------------------------------- */
  function escapeHtml(s) {
    return String(s)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  }
  function escapeRegExp(s) { return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); }

  /* ---- gras et italique en chinois, japonais, coréen ----------------------
     CommonMark laisse « **+2%**增长 » en clair : un ** fermant précédé d'une ponctuation et suivi
     d'une lettre n'est pas « right-flanking ». Sans espaces entre les mots, le cas est courant en
     CJK (réponses d'Apple Intelligence en chinois). Ces règles ne prennent la main que si le texte
     touche un caractère CJK ; ailleurs, marked garde les siennes. presentation.js en profite aussi. */
  var CJK = /[⺀-鿿가-힯豈-﫿＀-￯]/;
  function emphaseCJK(nom, delim, balise) {
    var d = escapeRegExp(delim);
    var motif = new RegExp('^' + d + '(?![\\s*])([\\s\\S]*?[^\\s*\\\\])' + d + '(?!\\*)');
    return {
      name: nom, level: 'inline',
      start: function (src) { var i = src.indexOf(delim); return i < 0 ? undefined : i; },
      tokenizer: function (src) {
        var m = motif.exec(src);
        if (!m || !(CJK.test(m[1]) || CJK.test(src.charAt(m[0].length)))) return;
        return { type: nom, raw: m[0], tokens: this.lexer.inlineTokens(m[1]) };
      },
      renderer: function (t) {
        return '<' + balise + '>' + this.parser.parseInline(t.tokens) + '</' + balise + '>';
      }
    };
  }
  if (window.marked && window.marked.use) {
    window.marked.use({ extensions: [emphaseCJK('grasCJK', '**', 'strong'), emphaseCJK('italiqueCJK', '*', 'em')] });
  }

  /* ---- les formules mathématiques (26/11/2026, pour tous) -----------------
     La syntaxe de GitHub et d'Obsidian : `$…$` dans la ligne, `$$…$$` en bloc, et les blocs
     ```math. Rendues par KaTeX (vendor/katex.min.js, embarqué : rien n'est chargé du web), en
     MathML, que WebKit dessine lui-même : ni feuille de style ni polices de plus, et VoiceOver lit
     la formule. Un prix n'est pas une formule (« 5 $ et 10 $ », « $5 et $10 ») : comme GitHub, pas
     d'espace juste après le `$` ouvrant ni juste avant le fermant, et pas de chiffre juste après le
     fermant. Une formule que KaTeX ne comprend pas reste en clair, signalée, jamais perdue. La
     source reste sur l'élément (`data-tex`) : la copie, les exports et l'IA la retrouvent. */
  // `balise` : span pour un `$$…$$` au milieu d'un paragraphe (un div n'a pas sa place dans un p).
  function formule(tex, bloc, balise) {
    var b = balise || (bloc ? 'div' : 'span');
    var source = String(tex).trim();
    var attrs = ' data-tex="' + escapeHtml(source) + '"';
    if (!window.katex) {
      return '<' + b + ' class="okia-math okia-math-brut' + (bloc ? ' okia-math-bloc' : '') + '"' + attrs + '>' +
             escapeHtml(bloc ? '$$' + source + '$$' : '$' + source + '$') + '</' + b + '>';
    }
    var html;
    try {
      html = window.katex.renderToString(source, { displayMode: !!bloc, output: 'mathml', throwOnError: true,
                                                   strict: 'ignore', trust: false, maxExpand: 1000 });
    } catch (e) {
      var brut = bloc ? '$$' + source + '$$' : '$' + source + '$';
      return '<' + b + ' class="okia-math okia-math-erreur' + (bloc ? ' okia-math-bloc' : '') + '"' + attrs +
             ' title="' + escapeHtml(String(e && e.message || '')) + '">' + escapeHtml(brut) + '</' + b + '>';
    }
    return '<' + b + ' class="okia-math' + (bloc ? ' okia-math-bloc' : '') + '"' + attrs + '>' + lettresAccentuees(html) + '</' + b + '>';
  }

  // KaTeX décompose une lettre accentuée — « é » de \text{médiane}, mais aussi « ç », « ü », « î » —
  // en une lettre surmontée d'un accent (`<mover>`). WebKit place mal cet accent, décalé à l'écran
  // comme dans le PDF, et la cédille de « ç » monte au-dessus du c (fornews, 27/11/2026). On rend
  // la lettre entière : base et accent recomposés (NFC), puis les morceaux de texte recollés.
  var ACCENTS_KATEX = { 'ˋ': '̀', 'ˊ': '́', 'ˆ': '̂', '˜': '̃',
                        'ˉ': '̄', '˘': '̆', '˙': '̇', '¨': '̈',
                        '˚': '̊', '˝': '̋', 'ˇ': '̌', '¸': '̧' };
  function lettresAccentuees(html) {
    if (html.indexOf('<mover accent="true">') < 0) return html;
    var r = html.replace(/<mover accent="true"><(mtext|mi)>([A-Za-zıȷ])<\/\1><mo>([^<])<\/mo><\/mover>/g,
      function (tout, balise, lettre, accent) {
        var comb = ACCENTS_KATEX[accent];
        if (!comb) return tout;   // \hat, \vec… : de vrais accents mathématiques, gardés
        var base = lettre === 'ı' ? 'i' : lettre === 'ȷ' ? 'j' : lettre;
        return '<' + balise + '>' + (base + comb).normalize('NFC') + '</' + balise + '>';
      });
    return r.replace(/<\/mtext><mtext>/g, '');
  }
  var FORMULE_BLOC = /^ {0,3}\$\$((?:(?!\$\$)[\s\S])+?)\$\$[ \t]*(?:\n+|$)/;
  var FORMULE_CLOTUREE = /^ {0,3}(`{3,}|~{3,})[ \t]*math[ \t]*\n([\s\S]*?)\n {0,3}\1[ \t]*(?:\n+|$)/;
  var FORMULE_LIGNE = /^\$(?!\s)((?:\\\$|[^$\n])*?[^\s\\])\$(?![0-9])/;
  var FORMULE_LIGNE_DOUBLE = /^\$\$(?!\s)([^$\n]+?)\$\$/;
  // `\(…\)` dans la ligne, `\[…\]` en bloc : la notation de LaTeX, celle qu'écrivent ChatGPT et
  // souvent Claude (11/12/2026). Sans elles, marked y voyait des caractères échappés : `\(x^2\)`
  // s'affichait « (x^2) », la formule perdue. Une formule ne traverse pas une ligne vide.
  var FORMULE_BLOC_CROCHETS = /^ {0,3}\\\[((?:(?!\\\]|\n[ \t]*\n)[\s\S])+?)\\\][ \t]*(?:\n+|$)/;
  var FORMULE_LIGNE_PARENTHESES = /^\\\(((?:(?!\\\)|\n[ \t]*\n)[\s\S])+?)\\\)/;
  var FORMULE_LIGNE_CROCHETS = /^\\\[((?:(?!\\\]|\n[ \t]*\n)[\s\S])+?)\\\]/;
  // Un `\[…\]` au milieu d'une phrase est souvent un crochet échappé (« \[1\] », « \[sic\] ») : il
  // n'est une formule que s'il en a l'air (une commande, un exposant, un indice, une accolade, un
  // signe de comparaison ou d'opération).
  function aLAirDUneFormule(tex) { return /[\\^_{}=<>+]|[0-9a-z]\s*[-*/]\s*[0-9a-z(]/i.test(tex); }
  function debutFormuleLigne(src) {
    var i = -1;
    [/\$/, /\\\(/, /\\\[/].forEach(function (re) {
      var m = src.search(re);
      if (m >= 0 && (i < 0 || m < i)) i = m;
    });
    return i < 0 ? undefined : i;
  }
  if (window.marked && window.marked.use) {
    window.marked.use({ extensions: [
      { name: 'formuleBloc', level: 'block',
        start: function (src) { var m = src.match(/(^|\n) {0,3}(\$\$|\\\[|`{3,}[ \t]*math|~{3,}[ \t]*math)/); return m ? m.index + m[1].length : undefined; },
        tokenizer: function (src) {
          var m = FORMULE_CLOTUREE.exec(src);
          if (m) return { type: 'formuleBloc', raw: m[0], tex: m[2] };
          m = FORMULE_BLOC.exec(src);
          if (m) return { type: 'formuleBloc', raw: m[0], tex: m[1] };
          m = FORMULE_BLOC_CROCHETS.exec(src);
          if (m) return { type: 'formuleBloc', raw: m[0], tex: m[1] };
        },
        renderer: function (t) { return formule(t.tex, true) + '\n'; } },
      { name: 'formuleLigne', level: 'inline',
        start: debutFormuleLigne,
        tokenizer: function (src) {
          var m = FORMULE_LIGNE_DOUBLE.exec(src);
          if (m) return { type: 'formuleLigne', raw: m[0], tex: m[1], bloc: true };
          m = FORMULE_LIGNE.exec(src);
          if (m) return { type: 'formuleLigne', raw: m[0], tex: m[1] };
          m = FORMULE_LIGNE_PARENTHESES.exec(src);
          if (m) return { type: 'formuleLigne', raw: m[0], tex: m[1] };
          m = FORMULE_LIGNE_CROCHETS.exec(src);
          if (m && aLAirDUneFormule(m[1])) return { type: 'formuleLigne', raw: m[0], tex: m[1], bloc: true };
        },
        renderer: function (t) { return formule(t.tex, !!t.bloc, 'span'); } }
    ] });
  }

  /* =========================================================================
     1. FRONTMATTER
     ========================================================================= */
  function parseFrontmatter(md) {
    var meta = {};
    var m = md.match(/^﻿?---\r?\n([\s\S]*?)\r?\n---\r?\n?/);
    if (!m) return { meta: meta, body: md };
    var lines = m[1].split(/\r?\n/);
    lines.forEach(function (line) {
      var kv = line.match(/^([A-Za-z0-9_\-]+)\s*:\s*(.*)$/);
      if (!kv) return;
      var key = kv[1].toLowerCase();
      var val = kv[2].trim().replace(/^["']/, '').replace(/["']$/, '');
      meta[key] = val;
    });
    return { meta: meta, body: md.slice(m[0].length) };
  }

  function pick(meta) {
    for (var i = 1; i < arguments.length; i++) {
      if (meta[arguments[i]]) return meta[arguments[i]];
    }
    return null;
  }

  function cleanFilename(name) {
    if (!name) return null;
    return name.replace(/\.[^.]+$/, '').replace(/[_-]+/g, ' ').trim();
  }

  function formatDate(raw) {
    if (!raw) return null;
    var d = null;
    var iso = raw.match(/^(\d{4})-(\d{2})-(\d{2})/);
    var ch = raw.match(/^(\d{1,2})[.\/](\d{1,2})[.\/](\d{4})/);
    if (iso) d = new Date(parseInt(iso[1]), parseInt(iso[2]) - 1, parseInt(iso[3]));
    else if (ch) d = new Date(parseInt(ch[3]), parseInt(ch[2]) - 1, parseInt(ch[1]));
    if (!d || isNaN(d.getTime())) return raw;
    try {
      return new Intl.DateTimeFormat(DATE_LOCALE[LANG],
                                     { day: 'numeric', month: 'long', year: 'numeric' }).format(d);
    } catch (e) { return raw; }
  }

  function firstH1(body) {
    var m = body.match(/^#\s+(.+?)\s*$/m);
    return m ? m[1].trim() : null;
  }

  // 1.7 : le titre que « Nouveau document » donne à l'en-tête (« Sans titre », « Sans titre 2 »,
  // « Untitled », ou leur nom dans les 15 langues de l'app) n'est pas un vrai titre : le premier titre `#` du texte passe
  // devant (Patrick, 8/12/2026 : « Je vois toujours sans titre alors qu'il y en a un »).
  var TITRES_PAR_DEFAUT = ['sans titre', 'untitled', 'ohne titel', 'sin título', 'senza titolo', 'sem título', 'naamloos', 'без названия', 'без назви', 'adsız', 'không tên', 'शीर्षकहीन', '名称未設定', '未命名', '제목 없음'];
  function titreParDefaut(t) {
    var b = String(t || '').trim().replace(/\s+\d+$/, '').toLowerCase();
    return TITRES_PAR_DEFAUT.indexOf(b) >= 0;
  }

  function buildHeader(meta, body, filename) {
    var duEntete = pick(meta, 'title', 'titre');
    var h1 = firstH1(body);
    if (duEntete && h1 && titreParDefaut(duEntete) && !titreParDefaut(h1)) duEntete = null;
    var title = duEntete || h1 || cleanFilename(filename) || 'Document';
    var source = pick(meta, 'source');
    var dateStr = formatDate(pick(meta, 'date', 'date_publication'));
    var lecture = pick(meta, 'temps_lecture');
    var url = pick(meta, 'url');
    var author = pick(meta, 'auteur', 'author');

    var parts = [];
    if (source) parts.push('<span class="meta-source">' + escapeHtml(source) + '</span>');
    if (author) parts.push('<span class="meta-author">' + escapeHtml(author) + '</span>');
    if (dateStr) parts.push('<span class="meta-date">' + escapeHtml(dateStr) + '</span>');
    if (lecture) parts.push('<span class="meta-read">' + escapeHtml(lecture) + '</span>');
    if (url) parts.push('<a href="' + escapeHtml(url) + '" target="_blank" rel="noopener">' +
                        TXT('Lire l\'article') + ' ↗</a>');

    var metaBar = parts.length
      ? '<div class="okia-meta">' + parts.join('<span class="sep">·</span>') + '</div>'
      : '';

    var headerHtml = '<h1 class="okia-title">' + escapeHtml(title) + '</h1>' + metaBar;
    return { title: title, headerHtml: headerHtml };
  }

  /* =========================================================================
     2. MERMAID BLOCKS  ```mermaid ... ```  ->  <pre class="mermaid">
     ========================================================================= */
  /* 1.7 — Les blocs de code qui ne sont ni un diagramme ni une carte sont mis de côté avant les
     transformations du texte, et rendus avant marked : l'exemple d'un prompt (````prompt, ou
     ~~~markdown) qui montre un bloc ```mermaid ou ```leaflet reste du code, au lieu de devenir un
     diagramme échappé dans le bloc (13/12/2026, « Le prompt idéal »). Une clôture de quatre accents
     garde ses blocs intérieurs à trois. */
  function garderBlocsDeCode(md) {
    var lignes = md.split('\n'), out = [], gardes = [], ouvert = null, tampon = [];
    for (var i = 0; i < lignes.length; i++) {
      var l = lignes[i];
      var m = /^ {0,3}(`{3,}|~{3,})(.*)$/.exec(l);
      if (ouvert) {
        tampon.push(l);
        if (m && m[1].charAt(0) === ouvert.c && m[1].length >= ouvert.n && !m[2].trim()) {
          if (ouvert.garder) { gardes.push(tampon.join('\n')); out.push('OKIABLOCGARDE' + (gardes.length - 1) + 'Z'); }
          else out.push.apply(out, tampon);
          ouvert = null; tampon = [];
        }
        continue;
      }
      if (m && !(m[1].charAt(0) === '`' && m[2].indexOf('`') >= 0)) {
        var langage = (m[2].trim().split(/\s+/)[0] || '').toLowerCase();
        ouvert = { c: m[1].charAt(0), n: m[1].length, garder: langage !== 'mermaid' && langage !== 'leaflet' };
        tampon = [l];
        continue;
      }
      out.push(l);
    }
    if (ouvert) out.push.apply(out, tampon);   // jamais fermé : laissé tel quel
    return {
      texte: out.join('\n'),
      rendre: function (s) { return s.replace(/OKIABLOCGARDE(\d+)Z/g, function (_, k) { return gardes[+k]; }); }
    };
  }

  function transformMermaid(md) {
    return md.replace(/```mermaid[ \t]*\r?\n([\s\S]*?)```/g, function (_, code) {
      return '\n<pre class="mermaid">' + escapeHtml(code.replace(/\s+$/, '')) + '</pre>\n';
    });
  }

  /* =========================================================================
     2b. OBSIDIAN LEAFLET MAPS  ```leaflet ... ```  ->  <div class="okia-map">
         Parses the Obsidian Leaflet plugin block into a config object, which is
         base64-encoded onto the placeholder and consumed after marked.parse.
     ========================================================================= */
  function b64encode(str) {
    try { return btoa(unescape(encodeURIComponent(str))); } catch (e) { return ''; }
  }
  function b64decode(str) {
    try { return decodeURIComponent(escape(atob(str))); } catch (e) { return ''; }
  }

  // Pull the two coordinates + an optional [[link]] / free-text label out of a marker line.
  function parseMarkerLine(value) {
    // Le format d'Obsidian : « type, lat, long, lien ou nom » (marker: default, 46.8, 7.15, Fribourg).
    // Le type n'est pas l'étiquette : sans ce retrait, le point s'appelait « default, , , Fribourg »
    // (1.7, trouvé par les tests du rendu le 8/12/2026 ; le bouton Carte de l'éditeur et le prompt
    // carte pour Siri écrivent cette forme).
    var champs = value.split(',');
    if (champs.length >= 3 && !/\d/.test(champs[0]) && /^\s*-?\d+(?:\.\d+)?\s*$/.test(champs[1]) &&
        /^\s*-?\d+(?:\.\d+)?\s*$/.test(champs[2])) {
      value = champs.slice(1).join(',');
    }
    var link = null;
    var wl = value.match(/\[\[([^\]|]+)(?:\|([^\]]+))?\]\]/);
    if (wl) { link = { target: wl[1].trim(), label: (wl[2] || wl[1]).trim() }; }
    var cleaned = value.replace(/\[\[[^\]]*\]\]/g, '').replace(/[\[\]]/g, ' ');
    var nums = cleaned.match(/-?\d+(?:\.\d+)?/g);
    if (!nums || nums.length < 2) return null;
    var lat = parseFloat(nums[0]), lng = parseFloat(nums[1]);
    if (!isFinite(lat) || !isFinite(lng)) return null;
    // Any trailing free text (after the coords, not a wiki-link) becomes the label.
    var rest = cleaned.replace(nums[0], '').replace(nums[1], '')
                      .replace(/^[\s,]+|[\s,]+$/g, '').trim();
    var label = link ? link.label : (rest || null);
    return { lat: lat, lng: lng, label: label, link: link ? link.target : null };
  }

  function parseLeafletBlock(code) {
    var cfg = { markers: [], lat: null, lng: null, zoom: null,
                minZoom: 0, maxZoom: 19, height: '420px', defaultTiles: null };
    code.split(/\r?\n/).forEach(function (raw) {
      var line = raw.trim();
      if (!line) return;
      var kv = line.match(/^([A-Za-z_]+)\s*:\s*(.*)$/);
      if (!kv) return;
      var key = kv[1].toLowerCase(), val = kv[2].trim();
      switch (key) {
        case 'lat':      cfg.lat = parseFloat(val); break;
        case 'long':     cfg.lng = parseFloat(val); break;
        case 'minzoom':  cfg.minZoom = parseInt(val, 10); break;
        case 'maxzoom':  cfg.maxZoom = parseInt(val, 10); break;
        case 'defaultzoom':
        case 'zoom':     cfg.zoom = parseFloat(val); break;
        case 'height':   cfg.height = /^\d+$/.test(val) ? val + 'px' : val; break;
        case 'tileserver':
        case 'tiles':    cfg.defaultTiles = val; break;
        case 'marker':
        case 'markers': {
          var m = parseMarkerLine(val);
          if (m) cfg.markers.push(m);
          break;
        }
        default: break;
      }
    });
    return cfg;
  }

  function transformLeaflet(md) {
    return md.replace(/```leaflet[ \t]*\r?\n([\s\S]*?)```/g, function (_, code) {
      var cfg = parseLeafletBlock(code);
      return '\n<div class="okia-map" data-okia-map="' +
             b64encode(JSON.stringify(cfg)) + '"></div>\n';
    });
  }

  /* =========================================================================
     3. OBSIDIAN CALLOUTS  > [!type] Title
     ========================================================================= */
  var CALLOUTS = {
    note:    { color: '#4a9eff', icon: '📝' }, info:    { color: '#4a9eff', icon: 'ℹ️' },
    todo:    { color: '#4a9eff', icon: '☑️' },
    tip:     { color: '#34c98e', icon: '💡' }, hint:    { color: '#34c98e', icon: '💡' },
    success: { color: '#34c98e', icon: '✅' }, check:   { color: '#34c98e', icon: '✅' },
    done:    { color: '#34c98e', icon: '✅' },
    important:{ color: '#e8971e', icon: '🔔' }, warning:{ color: '#e8971e', icon: '⚠️' },
    caution: { color: '#e8971e', icon: '⚠️' },
    failure: { color: '#ef5350', icon: '❌' }, danger:  { color: '#ef5350', icon: '🚫' },
    error:   { color: '#ef5350', icon: '⛔' }, bug:     { color: '#ef5350', icon: '🐛' },
    question:{ color: '#b39ddb', icon: '❓' }, help:    { color: '#b39ddb', icon: '❓' },
    faq:     { color: '#b39ddb', icon: '❓' },
    example: { color: '#8e6bbf', icon: '📋' },
    quote:   { color: '#9e9e9e', icon: '💬' }, cite:    { color: '#9e9e9e', icon: '💬' },
    abstract:{ color: '#7ecef4', icon: '📄' }, summary: { color: '#7ecef4', icon: '📄' },
    tldr:    { color: '#7ecef4', icon: '📄' },
    // 1.7 : le mode d'emploi d'un document prompt (il ne part pas avec le prompt copié).
    howto:   { color: '#E8972E', icon: '🧭' }
  };

  function transformCallouts(md) {
    var lines = md.split(/\r?\n/);
    var out = [];
    for (var i = 0; i < lines.length; i++) {
      var head = lines[i].match(/^>\s*\[!(\w+)\][+-]?\s*(.*)$/);
      if (!head) { out.push(lines[i]); continue; }
      var type = head[1].toLowerCase();
      var def = CALLOUTS[type] || { color: '#E8972E', icon: '📌' };
      var titleText = head[2].trim() || (type.charAt(0).toUpperCase() + type.slice(1));
      var content = [];
      var j = i + 1;
      while (j < lines.length && /^>/.test(lines[j])) {
        content.push(lines[j].replace(/^>\s?/, ''));
        j++;
      }
      var innerHtml = marked.parse(content.join('\n'), { breaks: true, gfm: true });
      out.push(
        '<div class="callout callout-' + type + '" style="--callout-color:' + def.color + '">' +
          '<div class="callout-title"><span class="callout-icon">' + def.icon + '</span>' +
          escapeHtml(titleText) + '</div>' +
          '<div class="callout-content">' + innerHtml + '</div>' +
        '</div>'
      );
      i = j - 1;
    }
    return out.join('\n');
  }

  /* =========================================================================
     3b. LE TEXTE HORS CODE — les transformations qui suivent ne touchent jamais un bloc
     de code (``` ou ~~~) ni du code inline. `fn` reçoit chaque morceau de prose.
     ========================================================================= */
  function surLaProse(lines, fn) {
    var fence = null;
    return lines.map(function (l) {
      var f = l.match(/^\s{0,3}(`{3,}|~{3,})/);
      if (fence) {
        if (f && f[1].charAt(0) === fence.charAt(0) && f[1].length >= fence.length) fence = null;
        return l;
      }
      if (f) { fence = f[1]; return l; }
      // Les parties impaires sont du code inline, laissé tel quel.
      return l.split(/(`[^`]*`)/).map(function (part, i) { return i % 2 ? part : fn(part); }).join('');
    });
  }

  /* =========================================================================
     3c. NOTES DE BAS DE PAGE  « …phrase.[^3] » + « [^3]: [Titre](url) · Média · date »
     Demandées par fornews.ai, dont les rapports de veille appellent leurs sources ainsi.
     Un pré-traitement plutôt que l'extension marked-footnote : les callouts sont parsés à
     part (transformCallouts), et l'extension y aurait ouvert une section Notes par callout.
     Ici, les appels deviennent des exposants et les définitions une seule section, quel que
     soit l'endroit d'où on les appelle — callout, cadre HTML ou prose.
     ========================================================================= */
  var NOTES_TITRE = { fr: 'Notes', en: 'Notes', de: 'Anmerkungen', es: 'Notas', it: 'Note', ja: '注',
                      ko: '주석', 'zh-Hans': '注释', 'pt-BR': 'Notas', nl: 'Noten', ru: 'Примечания',
                      uk: 'Примітки', tr: 'Notlar', vi: 'Chú thích', hi: 'टिप्पणियाँ' };
  var FN_DEF = /^\[\^([^\]\s]+)\]:[ \t]?(.*)$/;
  var HR = /^\s{0,3}([-*_])(?:\s*\1){2,}\s*$/;

  // La langue du document, pour le titre de la section : celle du titre de sa section
  // d'entités (fornews l'écrit dans la langue du rapport), sinon celle du frontmatter.
  function langueDuDocument(body, meta) {
    var m, re = /^#{2,4}\s+(.+?)\s*$/gm;   // la section, de ## à #### (11/11/2026)
    while ((m = re.exec(body))) {
      if (!isEntityHeading(m[1])) continue;
      var brut = m[1].trim().toLowerCase();
      if (brut.normalize) brut = brut.normalize('NFC');
      if (brut in ENTITY_HEADINGS_LANG) return ENTITY_HEADINGS_LANG[brut];
      var a = brut;
      if (a.normalize) a = a.normalize('NFD').replace(/[̀-ͯ]/g, '');
      // « Entidades » est espagnol ET portugais : même titre de notes (« Notas »), l'espagnol suffit.
      if (/^entidad/.test(a)) return 'es';
      if (/^entit(?:y|ies)$/.test(a)) return 'en';
      if (a === 'entita') return 'it';
      if (/^entit(?:at|aet)/.test(a)) return 'de';
      if (/^entiteit/.test(a)) return 'nl';
      if (a in ENTITY_HEADINGS_LANG) return ENTITY_HEADINGS_LANG[a];
      return 'fr';
    }
    // ⚠️ Not truncated to two letters: « zh-Hans », « pt-BR ».
    var code = codeLangue((meta && (meta.lang || meta.langue || meta.language)) || '');
    return code && NOTES_TITRE[code] ? code : null;
  }

  function transformFootnotes(md, langue) {
    var lines = md.split(/\r?\n/);
    // 1. Retirer les définitions, hors code, en retenant où elles étaient.
    var defs = {}, out = [], place = -1, fence = null;
    for (var i = 0; i < lines.length; i++) {
      var l = lines[i];
      var f = l.match(/^\s{0,3}(`{3,}|~{3,})/);
      if (fence) {
        if (f && f[1].charAt(0) === fence.charAt(0) && f[1].length >= fence.length) fence = null;
        out.push(l); continue;
      }
      if (f) { fence = f[1]; out.push(l); continue; }
      var d = l.match(FN_DEF);
      if (!d) { out.push(l); continue; }
      var texte = d[2];
      while (i + 1 < lines.length && /^(?: {2,}|\t)\S/.test(lines[i + 1])) texte += ' ' + lines[++i].trim();
      if (!(d[1] in defs)) defs[d[1]] = texte;            // la première définition l'emporte
      if (place < 0) place = out.length;
    }
    var etiquettes = Object.keys(defs);
    if (!etiquettes.length) return md;

    // 2. Les appels deviennent des exposants. Un même numéro peut être appelé plusieurs
    //    fois : chaque appel a son identifiant de retour (fnref-3-1, fnref-3-2…).
    var appels = {}, ordre = [], numeros = {};
    function idDe(e) { return e.replace(/[^\w-]/g, '_'); }
    function numeroDe(e) {
      if (!(e in numeros)) numeros[e] = /^\d+$/.test(e) ? e : String(Object.keys(numeros).length + 1);
      return numeros[e];
    }
    out = surLaProse(out, function (prose) {
      return prose.replace(/\[\^([^\]\s]+)\](?!:)/g, function (m, e) {
        if (!(e in defs)) return m;
        var n = appels[e] = (appels[e] || 0) + 1;
        if (n === 1) ordre.push(e);
        return '<sup class="fn-ref"><a href="#fn-' + idDe(e) + '" id="fnref-' + idDe(e) + '-' + n +
               '" data-fn="' + idDe(e) + '">' + escapeHtml(numeroDe(e)) + '</a></sup>';
      // Deux appels collés, « [^6][^3] », se lisent 6,3 et non 63 : la virgule ne va qu'entre
      // appels contigus — une règle CSS « sup + sup » sauterait le texte qui les sépare.
      }).replace(/<\/sup><sup class="fn-ref">/g, '</sup><sup class="fn-ref fn-suite">');
    });

    // 3. La section Notes : les notes appelées dans l'ordre des appels, puis les autres.
    var liste = ordre.concat(etiquettes.filter(function (e) { return !(e in appels); }));
    var items = liste.map(function (e) {
      var id = idDe(e), n = appels[e] || 0, retours = '';
      for (var k = 1; k <= n; k++) {
        retours += ' <a href="#fnref-' + id + '-' + k + '" class="fn-back" aria-label="' +
                   escapeHtml(TXT('Retour au texte')) + '">↩\uFE0E' + (n > 1 ? '<sup>' + k + '</sup>' : '') + '</a>';
      }
      return '<li id="fn-' + id + '" value="' + escapeHtml(numeroDe(e)) + '">' +
             '<span class="fn-texte">' + marked.parseInline(defs[e]) + '</span>' + retours + '</li>';
    }).join('');
    // Une seule ligne, sans ligne vide : marked garde le bloc HTML entier.
    var section = '<section class="footnotes" id="notes"><h2>' + escapeHtml(NOTES_TITRE[langue] || 'Notes') +
                  '</h2><ol>' + items + '</ol></section>';

    // 4. Où la poser : là où étaient les définitions. Mais un document qui se termine par un
    //    filet puis une ligne en italique (l'avertissement sur les erreurs de l'IA) garde
    //    cette ligne en dernier : la section passe alors avant le filet.
    var fin = out.length - 1;
    while (fin >= 0 && !out[fin].trim()) fin--;
    if (fin > 0 && /^\s*([*_])(?!\1).*\1\s*$/.test(out[fin])) {
      var filet = fin - 1;
      while (filet >= 0 && !out[filet].trim()) filet--;
      while (filet > 0 && HR.test(out[filet])) {          // un ou plusieurs filets d'affilée
        var avant = filet - 1;
        while (avant >= 0 && !out[avant].trim()) avant--;
        if (avant >= 0 && HR.test(out[avant])) filet = avant; else break;
      }
      if (filet >= 0 && HR.test(out[filet]) && place > filet) place = filet;
    }
    if (place < 0 || place > out.length) place = out.length;
    out.splice(place, 0, '', section, '');
    return out.join('\n');
  }

  /* =========================================================================
     3d. ==SURLIGNÉ== — la syntaxe d'Obsidian, rendue comme <mark>, hors du code.
     Une ligne de « = » (titre souligné) n'est pas touchée : il faut du texte entre.
     ========================================================================= */
  function transformHighlights(md) {
    if (md.indexOf('==') < 0) return md;
    return surLaProse(md.split(/\r?\n/), function (prose) {
      return prose.replace(/(^|[^=])==(?=[^\s=])([^\n]*?[^\s=])==(?!=)/g, '$1<mark>$2</mark>');
    }).join('\n');
  }

  /* =========================================================================
     4. WIKI-LINKS  [[Name]] / [[Name|Alias]]
     ========================================================================= */
  // 1.7 — Une image incluse à la manière d'Obsidian, `![[photo.png|300]]` (ce qu'Obsidian écrit quand
  // on colle une image), devient `![photo|300](photo.png)`. L'app a déjà remplacé par leur fichier
  // celles qu'elle a trouvées dans le coffre ; celles qui restent sont introuvables : retirées à la
  // lecture, montrées dans l'aperçu de l'éditeur. Une note incluse (`![[note]]`) reste un lien vers
  // elle, sans le « ! » qu'on lisait devant.
  var IMAGE_EXT_RE = /\.(png|jpe?g|gif|webp|svg|heic|heif|avif|bmp|tiff?)$/i;
  function transformObsidianEmbeds(md) {
    if (md.indexOf('![[') === -1) return md;
    return md.replace(/!\[\[([^\]|\n]+?)(?:\|([^\]\n]*))?\]\]/g, function (tout, name, option) {
      var cible = name.trim().split('#')[0];
      if (!IMAGE_EXT_RE.test(cible)) return tout.slice(1);
      var o = (option || '').trim();
      var nom = cible.split('/').pop().replace(/\.[^.]+$/, '');
      var legende = /^\d+(\s*x\s*\d+)?$/.test(o) ? nom + '|' + o.replace(/\s+/g, '') : (o || nom);
      // Une cible déjà encodée (`Pi%C3%A8ces`) ne l'est pas deux fois.
      var brut = cible; try { brut = decodeURI(cible); } catch (e) {}
      var lien = encodeURI(brut).replace(/\(/g, '%28').replace(/\)/g, '%29');
      return '![' + legende.replace(/[\[\]]/g, '') + '](' + lien + ')';
    });
  }

  function transformWikiLinks(md) {
    md = transformObsidianEmbeds(md);
    return md.replace(/\[\[([^\]|]+)(?:\|([^\]]+))?\]\]/g, function (_, name, alias) {
      var label = (alias || name).trim();
      return '<span class="wiki-link" data-wiki="' + escapeHtml(name.trim()) + '">' +
             escapeHtml(label) + '</span>';
    });
  }

  /* =========================================================================
     5. BROKEN IMAGES (offline-tolerant)
     ========================================================================= */
  // Images used to be probed BEFORE anything was painted: every remote URL was downloaded
  // in full (new Image() fetches the file, it is not a HEAD) just to learn which ones were
  // dead, and `container.innerHTML` waited on all of them. Measured on a 858-article
  // briefing with 815 remote images: 468 ms to parse and paint the whole document, but
  // 2 449 ms once the probe ran — and that was against a local server with no latency.
  // Over a real network it is what turned a large report into an indefinitely blank screen.
  //
  // Now nothing is probed. The browser fetches each image when it scrolls into view, and
  // reports failures itself; the two helpers below carry what the probe used to provide.

  // `loading="lazy"` has to be in the markup BEFORE it reaches the DOM — the browser starts
  // fetching the instant the element exists, so setting the attribute afterwards is too late
  // to save the request.
  function withLazyImages(html) {
    return html.replace(/<img\b/gi, '<img loading="lazy" decoding="async"');
  }

  // A caption is the paragraph right after an image when it holds nothing but emphasis —
  // the shape `![](…)` + `*Légende*` produces, and what the old probe stripped alongside a
  // dead image.
  function isCaptionParagraph(node) {
    if (!node || node.tagName !== 'P' || node.children.length !== 1) return false;
    var only = node.children[0];
    return (only.tagName === 'EM' || only.tagName === 'I') &&
           node.textContent.trim() === only.textContent.trim();
  }

  function dropBrokenImage(img) {
    if (!img.parentNode) return;
    // Une image posée dans son enveloppe à bouton ⤢ (`poserBoutonsAgrandir`) part avec elle :
    // retirée seule, elle laissait le bouton flotter dans la page (1.7, image web cassée).
    var unite = img.parentNode.classList && img.parentNode.classList.contains('okia-agrandissable')
      ? img.parentNode : img;
    var host = unite.parentNode;
    if (!host) return;
    // 1.7 — Dans l'aperçu de l'éditeur, un chemin faux se voit : un cadre qui le montre, au lieu
    // d'une image qui disparaît sans bruit (relevé du 10/12/2026). À la lecture, rien ne change.
    if (window.okiaEdition) {
      var adresse = img.getAttribute('src') || '';
      try { adresse = decodeURI(adresse); } catch (e) {}
      if (/^data:/i.test(adresse)) adresse = adresse.slice(0, 30) + '…';
      var cadre = document.createElement('span');
      cadre.className = 'okia-image-introuvable';
      cadre.textContent = TXT('Image introuvable') + (LANG === 'fr' ? ' : ' : ': ') + adresse;
      host.replaceChild(cadre, unite);
      return;
    }
    // `![](…)` alone on its line becomes a <p> holding just the image: drop the paragraph
    // and its caption, so no empty gap is left behind.
    if (host.tagName === 'P' && host.textContent.trim() === '' &&
        host.querySelectorAll('img').length === 1) {
      var caption = host.nextElementSibling;
      if (isCaptionParagraph(caption)) caption.parentNode.removeChild(caption);
      host.parentNode.removeChild(host);
    } else {
      host.removeChild(unite);   // inline in a paragraph: drop just the image
    }
  }

  // 1.7 — La largeur à la manière d'Obsidian, dans le texte de remplacement : `![légende|300](…)`,
  // `![|300x200](…)` (et `![[photo.png|300]]`, ramené à cette forme). Le texte de remplacement garde
  // la légende seule ; l'image ne dépasse jamais la page.
  function poserLargeur(img) {
    var m = /^(.*?)\s*\|\s*(\d+)(?:\s*x\s*(\d+))?\s*$/.exec(img.getAttribute('alt') || '');
    if (!m) return;
    img.setAttribute('alt', m[1]);
    img.style.width = m[2] + 'px';
    img.style.height = m[3] ? m[3] + 'px' : 'auto';
    if (m[3]) img.style.objectFit = 'contain';
  }

  function watchImages(container) {
    var imgs = container.querySelectorAll('img');
    for (var i = 0; i < imgs.length; i++) {
      var img = imgs[i];
      if (img.getAttribute('data-okia-watched') === '1') continue;
      img.setAttribute('data-okia-watched', '1');
      poserLargeur(img);
      img.addEventListener('error', function () { dropBrokenImage(this); });
      // A cached failure can land before the listener is attached: `complete` with no
      // intrinsic width means the fetch already finished and produced nothing.
      if (img.complete && img.naturalWidth === 0 && img.getAttribute('loading') !== 'lazy') {
        dropBrokenImage(img);
      }
    }
  }


  /* =========================================================================
     6. NER  — parse `## Entités` section, build color map + legend.
     Highlighting is applied to text nodes after marked.parse (DOM-safe).
     ========================================================================= */
  var NER_PALETTE = [[232,151,46],[59,130,246],[139,92,246],[16,185,129],
                     [239,68,68],[245,158,11],[236,72,153],[20,184,166]];

  // Titre de la section d'entités dans les cinq langues d'export de fornews.ai
  // (fr/en/de/es/it), singulier ou pluriel. Le titre est d'abord dépouillé de ses
  // accents, donc « Entités », « Entites », « Entità » et « Entitäten » se ramènent
  // tous à une forme ASCII. La liste reste fermée : « Sources » n'est pas reconnu.
  // ⭐ 1.7.4 (md Viewer 1.4, quinze langues) : le néerlandais « Entiteiten » et, hors alphabet latin,
  // les titres de `RapportObsidian.labels` — comparés tels quels, sans dépouillement (le NFD
  // décomposerait les kana et le devanagari).
  var ENTITY_HEADING_RE =
    /^(?:entit(?:es?|y|ies|a|at(?:en)?|aet(?:en)?|eit(?:en)?)|entidad(?:es)?|thuc the|varl[iı]klar)$/;
  var ENTITY_HEADINGS_LANG = { 'エンティティ': 'ja', '개체': 'ko', '实体': 'zh-Hans', 'сущности': 'ru',
                               'сутності': 'uk', 'इकाइयाँ': 'hi', 'thuc the': 'vi', 'varlıklar': 'tr',
                               'varliklar': 'tr' };

  function isEntityHeading(title) {
    var brut = title.trim().toLowerCase();
    if (brut.normalize) brut = brut.normalize('NFC');
    if (brut in ENTITY_HEADINGS_LANG) return true;
    var ascii = brut;
    // NFD + suppression des diacritiques : é→e, ä→a, à→a…
    if (ascii.normalize) ascii = ascii.normalize('NFD').replace(/[\u0300-\u036f]/g, '');
    return ENTITY_HEADING_RE.test(ascii);
  }

  function extractEntities(body) {
    var lines = body.split(/\r?\n/);
    var inSection = false, sectionLevel = 0, subtype = null, colorIdx = 0;
    var subtypes = {};            // subtype -> rgb
    var entities = {};            // entityName -> rgb
    // Les thèmes d'une fiche (« Pouvoir », « Sécurité ») ne sont pas des entités.
    var THEMES = /^(th[eè]me|thema|tema|テーマ|主题|주제|тем|konu|chủ đề|विषय)/i;
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i];
      // La section à tout niveau de titre, ses genres au niveau suivant : un rapport fornews
      // l'écrit en ## / ###, une fiche « personnalité du jour » en ### / #### (11/11/2026).
      var h = line.match(/^(#{1,6})\s+(.+?)\s*$/);
      if (h) {
        var level = h[1].length;
        if (isEntityHeading(h[2])) { inSection = true; sectionLevel = level; subtype = null; }
        else if (inSection && level > sectionLevel) {
          subtype = THEMES.test(h[2].trim()) ? null : h[2].trim();
          if (subtype && !(subtype in subtypes)) {
            subtypes[subtype] = NER_PALETTE[colorIdx % NER_PALETTE.length];
            colorIdx++;
          }
        } else { inSection = false; subtype = null; }
        continue;
      }
      if (!inSection || !subtype) continue;
      // Une entité par ligne, ou toutes sur une ligne : « [[Microsoft]] (1674) · [[OpenAI]] (1060) ».
      var re = /\[\[([^\]|]+)(?:\|[^\]]+)?\]\]/g, ent;
      while ((ent = re.exec(line))) {
        var name = ent[1].trim();
        if (name) entities[name] = subtypes[subtype];
      }
    }
    return { subtypes: subtypes, entities: entities };
  }

  // Dates et montants : fornews les balise lui-même dans la prose, avec trois teintes
  // tenues hors de la palette des entités. La légende les nomme quand le document en porte.
  var TEINTES_FORNEWS = [
    { rgb: '100,116,139', libelle: 'Dates passées' },
    { rgb: '67,56,202',   libelle: 'Dates à venir' },
    { rgb: '101,163,13',  libelle: 'Montants' }
  ];
  function teintesPresentes(body) {
    return TEINTES_FORNEWS.filter(function (t) {
      return new RegExp('class="ner-tag"[^>]*--ner-rgb:\\s*' + t.rgb.replace(/,/g, '\\s*,\\s*')).test(body);
    });
  }

  function buildLegend(subtypes, teintes) {
    var keys = Object.keys(subtypes);
    teintes = teintes || [];
    if (!keys.length && !teintes.length) return '';
    var chips = keys.map(function (k) {
      var rgb = subtypes[k].join(',');
      return '<span class="ner-chip" style="--ner-rgb:' + rgb + '">' +
             '<span class="ner-dot"></span>' + escapeHtml(k) + '</span>';
    }).concat(teintes.map(function (t) {
      return '<span class="ner-chip" style="--ner-rgb:' + t.rgb + '">' +
             '<span class="ner-dot"></span>' + escapeHtml(TXT(t.libelle)) + '</span>';
    }));
    return '<div class="ner-legend">' + chips.join('') + '</div>';
  }

  function highlightEntities(container, entities, subtypes) {
    var names = Object.keys(entities);
    if (names.length) {
      names.sort(function (a, b) { return b.length - a.length; });
      // Des mots entiers seulement : l'entité « Si » se surlignait au milieu de « Six Colors » et
      // de « Siri ». Pas de \b, qui ignore les lettres accentuées : des bornes Unicode.
      var pattern = new RegExp('(?<![\\p{L}\\p{N}])(' + names.map(escapeRegExp).join('|') +
                               ')(?![\\p{L}\\p{N}])', 'gu');
      var SKIP = { CODE: 1, PRE: 1, A: 1, MARK: 1, SUP: 1, SCRIPT: 1, STYLE: 1, H1: 1, H2: 1, H3: 1 };
      var walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT, null);
      var todo = [], node;
      while ((node = walker.nextNode())) {
        if (node.parentNode && SKIP[node.parentNode.nodeName]) continue;
        if (node.parentNode && node.parentNode.classList &&
            node.parentNode.classList.contains('callout-title')) continue;
        if (pattern.test(node.nodeValue)) { pattern.lastIndex = 0; todo.push(node); }
      }
      todo.forEach(function (textNode) {
        var frag = document.createDocumentFragment();
        var text = textNode.nodeValue, last = 0, mm;
        pattern.lastIndex = 0;
        while ((mm = pattern.exec(text)) !== null) {
          if (mm.index > last) frag.appendChild(document.createTextNode(text.slice(last, mm.index)));
          var mark = document.createElement('mark');
          mark.className = 'ner-tag';
          mark.style.setProperty('--ner-rgb', entities[mm[1]].join(','));
          mark.textContent = mm[1];
          frag.appendChild(mark);
          last = mm.index + mm[1].length;
        }
        if (last < text.length) frag.appendChild(document.createTextNode(text.slice(last)));
        textNode.parentNode.replaceChild(frag, textNode);
      });
    }
    // Color the entity sub-headings (Organisations / Personnes / …)
    container.querySelectorAll('h3').forEach(function (h) {
      var key = h.textContent.trim();
      if (subtypes[key]) h.style.color = 'rgb(' + subtypes[key].join(',') + ')';
    });
  }

  /* =========================================================================
     3c (suite). NOTES : aller-retour et aperçu
     Le clic sur un appel descend à sa note, ↩ remonte à l'appel, en défilement doux et
     avec un éclat sur la cible. Avec une souris (Mac), survoler un appel montre la note ;
     au doigt (iPhone, iPad), toucher un appel l'ouvre en aperçu, d'où l'on peut descendre
     à la note — sans quoi chaque source lue ferait perdre sa place dans le texte.
     ========================================================================= */
  var apercuNote = null, apercuMinuteur = null;

  function fermerApercu() {
    clearTimeout(apercuMinuteur);
    if (apercuNote) { apercuNote.remove(); apercuNote = null; }
  }

  function allerA(id) {
    var cible = document.getElementById(id);
    if (!cible) return;
    fermerApercu();
    cible.scrollIntoView({ behavior: 'smooth', block: 'center' });
    // Les images chargées en route (loading="lazy") allongent la page pendant le trajet : la
    // cible n'est plus où le défilement visait. À l'arrivée, on rattrape sans animation.
    var rattraper = function () {
      var r = cible.getBoundingClientRect();
      if (r.top < 40 || r.bottom > window.innerHeight - 40) cible.scrollIntoView({ block: 'center' });
    };
    var fini = false, arrivee = function () {
      if (fini) return;
      fini = true;
      window.removeEventListener('scrollend', arrivee);
      rattraper();
      setTimeout(rattraper, 400);                  // une image encore en route
    };
    window.addEventListener('scrollend', arrivee);
    setTimeout(arrivee, 1200);                     // WebKit sans scrollend
    var hote = cible.closest('li') || cible.closest('sup') || cible;
    hote.classList.remove('fn-cible');
    void hote.offsetWidth;                         // relancer l'éclat s'il est déjà posé
    hote.classList.add('fn-cible');
    setTimeout(function () { hote.classList.remove('fn-cible'); }, 1800);
  }

  function montrerApercu(lien, auDoigt) {
    var note = document.getElementById(lien.getAttribute('href').slice(1));
    if (!note) return;
    fermerApercu();
    var boite = document.createElement('div');
    boite.className = 'fn-apercu';
    var texte = note.querySelector('.fn-texte');
    boite.innerHTML = '<span class="fn-apercu-num">' + escapeHtml(lien.textContent) + '</span> ' +
                      (texte ? texte.innerHTML : '');
    if (auDoigt) {
      var aller = document.createElement('a');
      aller.href = '#' + note.id;
      aller.className = 'fn-apercu-aller';
      aller.textContent = TXT('Aller à la note') + ' ↓';
      aller.addEventListener('click', function (e) { e.preventDefault(); allerA(note.id); });
      boite.appendChild(aller);
    }
    boite.addEventListener('mouseenter', function () { clearTimeout(apercuMinuteur); });
    boite.addEventListener('mouseleave', function () { apercuMinuteur = setTimeout(fermerApercu, 200); });
    document.body.appendChild(boite);
    // Sous l'appel, ou au-dessus s'il n'y a plus la place ; jamais hors de l'écran.
    var r = lien.getBoundingClientRect(), b = boite.getBoundingClientRect();
    var gauche = Math.max(12, Math.min(r.left - 24, window.innerWidth - b.width - 12));
    var haut = r.bottom + 8;
    if (haut + b.height > window.innerHeight - 12 && r.top - b.height - 8 > 12) haut = r.top - b.height - 8;
    boite.style.left = (gauche + window.scrollX) + 'px';
    boite.style.top = (haut + window.scrollY) + 'px';
    apercuNote = boite;
  }

  var notesEcoutees = false;
  function attachFootnotes(container) {
    fermerApercu();
    if (!container.querySelector('sup.fn-ref, .footnotes')) return;
    if (notesEcoutees) return;                       // un seul jeu d'écouteurs, sur le document
    notesEcoutees = true;
    var souris = window.matchMedia && window.matchMedia('(hover: hover) and (pointer: fine)').matches;
    document.addEventListener('click', function (e) {
      var lien = e.target.closest && e.target.closest('sup.fn-ref a, a.fn-back');
      if (!lien) {
        if (apercuNote && !apercuNote.contains(e.target)) fermerApercu();
        return;
      }
      e.preventDefault();
      if (lien.classList.contains('fn-back') || souris) allerA(lien.getAttribute('href').slice(1));
      else montrerApercu(lien, true);
    });
    if (souris) {
      document.addEventListener('mouseover', function (e) {
        var lien = e.target.closest && e.target.closest('sup.fn-ref a');
        if (!lien) return;
        clearTimeout(apercuMinuteur);
        apercuMinuteur = setTimeout(function () { montrerApercu(lien, false); }, 250);
      });
      document.addEventListener('mouseout', function (e) {
        var lien = e.target.closest && e.target.closest('sup.fn-ref a');
        if (!lien) return;
        clearTimeout(apercuMinuteur);
        apercuMinuteur = setTimeout(fermerApercu, 200);
      });
    }
    window.addEventListener('scroll', function () { if (apercuNote && souris) fermerApercu(); }, { passive: true });
  }

  /* =========================================================================
     MERMAID rendering
     ========================================================================= */
  // Le toucher qui agrandit est délégué au document (voir « Plein écran », plus bas) : la page
  // de droite du livre est une copie du DOM, sans écouteurs — seul un écouteur sur le document
  // y fonctionne aussi.
  function attachZoom(pre, title) {
    pre.setAttribute('data-rendered', '1');
    pre.setAttribute('data-okia-titre', title || '');
    if (!pre.querySelector(':scope > .okia-agrandir')) pre.appendChild(boutonAgrandir());
  }

  /* Make content images tappable → open full-screen in a native zoom view.
     Linked images keep their link; broken/hidden ones are skipped. */
  function attachImageZoom(container) {
    var imgs = Array.prototype.slice.call(container.querySelectorAll('img'));
    imgs.forEach(function (img) {
      if (img.closest('a')) return;                 // an image that is itself a link
      if (img.closest('.okia-lien')) return;        // l'icône d'une carte de lien (1.7)
      if (img.getAttribute('data-okia-zoom') === '1') return;
      img.setAttribute('data-okia-zoom', '1');
      img.classList.add('okia-zoomable');
    });
  }

  /* 1.7 — Les cases d'une liste de tâches (`- [ ] texte`) se cochent dans le lecteur : la case
     touchée part à l'app avec son rang dans le document et le début du texte de son point, et l'app
     l'écrit dans le fichier (`CasesACocher`). Seulement quand le document a un fichier où écrire
     (`window.okiaCases`), et pas dans l'aperçu de l'éditeur, où le texte s'écrit à la main. */
  function texteDuPoint(li) {
    var t = '';
    Array.prototype.forEach.call(li.childNodes, function (n) {
      if (n.nodeType === 1 && /^(UL|OL)$/.test(n.tagName)) return;
      t += n.textContent;
    });
    return t.replace(/\s+/g, ' ').trim().slice(0, 80);
  }

  function poserCases(container) {
    var cases = container.querySelectorAll('li > input[type="checkbox"], li > p:first-child > input[type="checkbox"]');
    if (!window.okiaCases || window.okiaEdition) return;
    Array.prototype.forEach.call(cases, function (c, rang) {
      c.disabled = false;
      c.removeAttribute('disabled');
      c.classList.add('okia-case');
      c.addEventListener('click', function (e) {
        e.stopPropagation();
        var li = c.closest('li');
        post('caseCochee', { rang: rang, coche: c.checked, texte: li ? texteDuPoint(li) : '' });
      });
    });
  }

  /* 1.7 — Les champs de formulaire (`ChampsFormulaire` dans l'app) : `Libellé:: valeur`, la valeur
     dans la syntaxe classique des « Markdown Forms » — `___`, `AAAA-MM-JJ`, `HH:MM`, un nombre,
     `(x) a ( ) b`, `{a, (b), c}`, `[ ]`. Avant marked, chaque ligne de champ devient un repère
     (`transformChamps`), numéroté dans l'ordre du document sur les mêmes lignes que l'app
     (`lignesDuDocument` = `LignesDuDocument`) ; après, le repère devient un contrôle dans le
     lecteur, ou la réponse en texte ailleurs (aperçu de l'éditeur, exports) — `poserChamps`. */
  var MOTIF_CHAMP = /^([ \t]*(?:>[ \t]?)*[ \t]*(?:(?:[-*+]|\d{1,9}[.)])[ \t]+)?)([^\s:`>\[\-+#|][^:`\n]{0,79}?)::(?:[ \t]+(.*?))?[ \t]*$/;

  function lignesDuDocument(lignes) {
    var r = [], cloture = null, commentaire = false;
    for (var i = 0; i < lignes.length; i++) {
      var ligne = lignes[i];
      var nue = ligne.replace(/^[ \t>]*/, '');
      if (cloture) {
        var n = 0;
        while (nue.charAt(n) === cloture.c) n++;
        if (n >= cloture.n && /^[ \t]*$/.test(nue.slice(n))) cloture = null;
        continue;
      }
      var c = nue.charAt(0);
      if (c === '`' || c === '~') {
        var k = 0;
        while (nue.charAt(k) === c) k++;
        if (k >= 3) { cloture = { c: c, n: k }; continue; }
      }
      if (commentaire) {
        if (ligne.indexOf('-->') !== -1) commentaire = false;
        continue;
      }
      if (nue.indexOf('<!--') === 0) {
        if (ligne.indexOf('-->') === -1) commentaire = true;
        continue;
      }
      r.push(i);
    }
    return r;
  }

  function lireChamp(ligne) {
    var m = MOTIF_CHAMP.exec(ligne);
    if (!m) return null;
    var libelle = m[2].trim();
    if (!libelle || libelle.indexOf('](') !== -1 || /^http/i.test(libelle)) return null;
    return { prefixe: m[1], libelle: libelle, valeur: m[3] || '' };
  }

  function analyserChamp(brute) {
    var v = (brute || '').trim(), c = { sorte: 'texte', valeur: v, options: [], retenu: '' };
    var m;
    if (!v || /^_{2,}$/.test(v)) c.valeur = '';
    else if (/^\[[ xX]\]$/.test(v)) { c.sorte = 'case'; c.valeur = /x/i.test(v) ? 'x' : ''; }
    else if (v.charAt(0) === '(' && (m = boutonsChamp(v)) && m.options.length >= 2) {
      c.sorte = 'choix'; c.options = m.options; c.retenu = m.retenu; c.valeur = m.retenu;
    } else if (v.charAt(0) === '{' && v.charAt(v.length - 1) === '}') {
      c.sorte = 'liste';
      v.slice(1, -1).split(',').forEach(function (brut) {
        var o = brut.trim();
        if (o.length > 2 && o.charAt(0) === '(' && o.charAt(o.length - 1) === ')') {
          o = o.slice(1, -1).trim();
          if (!c.retenu) c.retenu = o;
        }
        if (o) c.options.push(o);
      });
      c.valeur = c.retenu;
    } else if (/^\d{4}-\d{2}-\d{2}$/.test(v)) c.sorte = 'date';
    else if (/^[^\d\s:]{4}-[^\d\s:]{2}-[^\d\s:]{2}$/.test(v)) { c.sorte = 'date'; c.valeur = ''; }
    else if (/^\d{1,2}:\d{2}$/.test(v)) c.sorte = 'heure';
    else if (/^[^\d\s:]{2}:[^\d\s:]{2}$/.test(v)) { c.sorte = 'heure'; c.valeur = ''; }
    else if (/^-?\d+(?:[.,]\d+)?$/.test(v)) c.sorte = 'nombre';
    return c;
  }

  function boutonsChamp(v) {
    var re = /\(([ xX]?)\)[ \t]*([^()]*)/g, m, fin = 0, options = [], retenu = '';
    while ((m = re.exec(v))) {
      if (v.slice(fin, m.index).trim()) return null;
      var o = m[2].trim();
      if (!o) return null;
      options.push(o);
      if (m[1].trim() && !retenu) retenu = o;
      fin = m.index + m[0].length;
    }
    return fin === v.length ? { options: options, retenu: retenu } : null;
  }

  /* 1.7 — Une case vide sans texte (« - [ ] », le point « À faire » du modèle Contact) : marked n'y
     voit pas de case (il lui faut un texte après « [ ] »), la page montrait « [ ] » en clair, et ses
     cases ne se comptaient plus comme celles du fichier (`CasesACocher`, qui la compte). Un espace
     sans largeur en fait une case. */
  function casesVides(body) {
    if (body.indexOf('[') === -1) return body;
    var lignes = body.split('\n');
    lignesDuDocument(lignes).forEach(function (i) {
      lignes[i] = lignes[i].replace(/^(\s*(?:>\s?)*\s*(?:[-*+]|\d{1,9}[.)])[ \t]+\[[ xX]\])[ \t]*$/, '$1 \u200B');
    });
    return lignes.join('\n');
  }

  function transformChamps(body) {
    if (body.indexOf('::') === -1) return body;
    var lignes = body.split('\n'), rang = 0;
    lignesDuDocument(lignes).forEach(function (i) {
      var ch = lireChamp(lignes[i]);
      if (!ch) return;
      lignes[i] = ch.prefixe + '<span class="okia-champ" data-rang="' + rang + '" data-libelle="' +
        encodeURIComponent(ch.libelle) + '" data-valeur="' + encodeURIComponent(ch.valeur) + '">' +
        '<span class="okia-champ-libelle">' + ch.libelle + '</span>' +
        '<span class="okia-champ-valeur"></span></span>';
      rang++;
    });
    return lignes.join('\n');
  }

  var AUJOURDHUI = { fr: 'Aujourd’hui', en: 'Today', de: 'Heute', es: 'Hoy', it: 'Oggi', ja: '今日',
    ko: '오늘', 'zh-Hans': '今天', 'pt-BR': 'Hoje', nl: 'Vandaag', ru: 'Сегодня', uk: 'Сьогодні',
    tr: 'Bugün', vi: 'Hôm nay', hi: 'आज' };

  function texteDateChamp(v) {
    var d = new Date(v + 'T12:00:00');
    if (isNaN(d.getTime())) return v;
    try { return d.toLocaleDateString(window.OKIA_LANG || undefined, { day: 'numeric', month: 'long', year: 'numeric' }); }
    catch (e) { return v; }
  }

  function poserChamps(container) {
    var vivants = window.okiaCases && !window.okiaEdition;
    Array.prototype.forEach.call(container.querySelectorAll('.okia-champ'), function (el) {
      var rang = parseInt(el.getAttribute('data-rang'), 10);
      var libelle = decodeURIComponent(el.getAttribute('data-libelle') || '');
      var c = analyserChamp(decodeURIComponent(el.getAttribute('data-valeur') || ''));
      var place = el.querySelector('.okia-champ-valeur');
      if (!place) return;
      el.classList.add('okia-champ-' + c.sorte);
      function envoyer(reponse) { post('champRempli', { rang: rang, libelle: libelle, reponse: reponse }); }

      if (!vivants) {
        var t = c.valeur;
        if (c.sorte === 'date' && t) t = texteDateChamp(t);
        if (c.sorte === 'case') t = c.valeur ? '☑' : '☐';
        if (c.sorte === 'choix') t = c.options.map(function (o) { return (o === c.retenu ? '◉ ' : '○ ') + o; }).join('   ');
        if (t) place.textContent = t;
        else place.classList.add('okia-champ-vide');
        return;
      }

      var champ;
      if (c.sorte === 'choix') {
        champ = document.createElement('span');
        champ.className = 'okia-champ-boutons';
        c.options.forEach(function (o) {
          var l = document.createElement('label');
          var b = document.createElement('input');
          b.type = 'radio'; b.name = 'okia-champ-' + rang; b.value = o; b.checked = o === c.retenu;
          b.addEventListener('change', function () { if (b.checked) envoyer(o); });
          l.appendChild(b);
          l.appendChild(document.createTextNode(o));
          champ.appendChild(l);
        });
      } else if (c.sorte === 'liste') {
        champ = document.createElement('select');
        var vide = document.createElement('option');
        vide.value = ''; vide.textContent = '—';
        champ.appendChild(vide);
        c.options.forEach(function (o) {
          var e = document.createElement('option');
          e.value = o; e.textContent = o; e.selected = o === c.retenu;
          champ.appendChild(e);
        });
        champ.addEventListener('change', function () { envoyer(champ.value); });
      } else if (c.sorte === 'case') {
        champ = document.createElement('input');
        champ.type = 'checkbox';
        champ.checked = !!c.valeur;
        champ.addEventListener('change', function () { envoyer(champ.checked ? 'x' : ''); });
      } else {
        champ = document.createElement('input');
        champ.type = { date: 'date', heure: 'time', nombre: 'number' }[c.sorte] || 'text';
        if (c.sorte === 'nombre') { champ.inputMode = 'decimal'; champ.step = 'any'; }
        champ.value = c.sorte === 'nombre' ? c.valeur.replace(',', '.') : c.valeur;
        champ.setAttribute('aria-label', libelle.replace(/[*_`]/g, ''));
        // Une date, une heure : écrites quand le calendrier se ferme, pas à chaque molette. iOS
        // y met la date du jour dès qu'il s'ouvre (Patrick, 13/12/2026) : rien ne s'écrivait
        // encore que la date du jour était déjà dans le fichier.
        var ecrite = champ.value;
        if (c.sorte === 'date' || c.sorte === 'heure') {
          var ecrire = function () {
            if (champ.value === ecrite) return;
            ecrite = champ.value;
            envoyer(champ.value);
          };
          champ.addEventListener('blur', ecrire);
          champ.addEventListener('change', function () { if (document.activeElement !== champ) ecrire(); });
        } else {
          champ.addEventListener('change', function () { envoyer(champ.value); });
        }
        if (champ.type === 'text' || champ.type === 'number') {
          champ.addEventListener('keydown', function (e) { if (e.key === 'Enter') champ.blur(); });
        }
      }
      place.appendChild(champ);
      // Une date : le bouton « Aujourd'hui » la remplit d'un toucher (Patrick, 13/12/2026), sans
      // passer par le calendrier du système, qui n'en a pas.
      if (c.sorte === 'date') {
        var auj = document.createElement('button');
        auj.type = 'button';
        auj.className = 'okia-champ-aujourdhui';
        auj.textContent = AUJOURDHUI[LANG] || AUJOURDHUI.en;
        auj.addEventListener('click', function () {
          var d = new Date();
          var v = d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2);
          champ.value = v;
          if (ecrite === v) return;
          ecrite = v;
          envoyer(v);
        });
        place.appendChild(auj);
      }
      el.classList.add('okia-champ-vivant');
    });
  }

  /* Un <svg> écrit sur une seule ligne n'est pas un bloc HTML pour CommonMark : il arrive dans un
     <p>, collé à gauche quand les images sont centrées (vu à l'export PDF, 12/11/2026). Seul dans
     son paragraphe, il est marqué pour se centrer comme une image ; dans une ligne de texte, une
     icône par exemple, il reste à sa place. */
  function svgSeuls(container) {
    Array.prototype.forEach.call(container.querySelectorAll('p > svg[width][viewBox]'), function (svg) {
      var p = svg.parentNode;
      var autres = Array.prototype.filter.call(p.childNodes, function (n) {
        return n !== svg && !(n.nodeType === 3 && !n.textContent.trim()) && n.nodeName !== 'BR';
      });
      if (!autres.length) svg.classList.add('okia-svg-bloc');
    });
  }

  /* Le bouton qui dit qu'un objet s'ouvre en plein écran — diagramme, image, chronologie,
     tableau : une pastille de verre, toujours au même coin, à l'accent du thème. Il ne fait
     que montrer le chemin : toucher l'objet lui-même l'ouvre aussi. */
  var ICONE_AGRANDIR = '<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true" fill="none" ' +
    'stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">' +
    '<path d="M14 4h6v6M20 4l-6.5 6.5M10 20H4v-6M4 20l6.5-6.5"/></svg>';

  // 1.7 — Le code QR d'une carte de lien (Patrick, 14/12/2026 : « une option pour afficher le QR
  // code du lien », « au toucher de la carte ») : une pastille dans son coin ; l'app le montre en grand.
  var ICONE_QR = '<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true" fill="none" ' +
    'stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">' +
    '<rect x="3.5" y="3.5" width="6.5" height="6.5" rx="1"/><rect x="14" y="3.5" width="6.5" height="6.5" rx="1"/>' +
    '<rect x="3.5" y="14" width="6.5" height="6.5" rx="1"/><path d="M14 14h2.5v2.5H14zM20.5 14v.01M14 20.5h.01M17.5 20.5h3v-3"/></svg>';
  function boutonCodeQR() {
    var b = document.createElement('button');
    b.type = 'button';
    b.className = 'okia-lien-qr';
    b.setAttribute('aria-label', TXT('Code QR du lien'));
    b.title = TXT('Code QR du lien');
    b.innerHTML = ICONE_QR;
    return b;
  }

  function boutonAgrandir() {
    var b = document.createElement('button');
    b.type = 'button';
    b.className = 'okia-agrandir';
    b.setAttribute('aria-label', TXT('Plein écran'));
    b.title = TXT('Plein écran');
    b.innerHTML = ICONE_AGRANDIR;
    return b;
  }

  // Un bloc qui défile en largeur (chronologie, tableau) emporterait un bouton posé en lui :
  // le bouton va dans une enveloppe, qui ne défile pas. L'image aussi, pour que le bouton
  // tienne à son coin et non à celui de la page.
  // Les chronologies que fornews écrit en HTML — la frise des mois, le déroulé, l'agenda —
  // s'agrandissent comme un tableau : en entier, avec la largeur de l'écran.
  var FORNEWS_AGRANDIR = '.fornews-frise, .fornews-deroule, .fornews-agenda';

  function poserBoutonsAgrandir(container) {
    Array.prototype.forEach.call(container.querySelectorAll('pre:not(.mermaid), table, img.okia-zoomable, ' + FORNEWS_AGRANDIR), function (el) {
      if (el.parentElement && el.parentElement.classList.contains('okia-agrandissable')) return;
      if (el.closest('.okia-zoom-bloc, .fn-apercu, .okia-map')) return;
      // Ce qui est dans une chronologie s'ouvre avec elle : un seul bouton, le sien.
      if (!el.matches(FORNEWS_AGRANDIR) && el.parentElement && el.parentElement.closest(FORNEWS_AGRANDIR)) return;
      var env = document.createElement(el.tagName === 'IMG' ? 'span' : 'div');
      env.className = 'okia-agrandissable' + (el.tagName === 'IMG' ? ' okia-agrandissable-image' : '');
      el.parentNode.insertBefore(env, el);
      env.appendChild(el);
      env.appendChild(boutonAgrandir());
    });
  }

  // Un tableau plus large que la colonne (l'import d'un PDF : six colonnes de chiffres) défile
  // seul en largeur. Sans cela, toute la page débordait : sur un écran étroit (iPhone, Duo
  // replié), le doigt qui descend la faisait aussi glisser de côté, et le document tremblait
  // (Patrick, 28/10/2026, bilan de législature : 783 points de large pour un écran de 466).
  // Un tableau qui tient garde sa pleine largeur : seul celui qui déborde devient un bloc
  // défilant. Remesuré quand la colonne ou le tableau change (pliage, taille du texte, traduction).
  var observateurTableaux = null, attenteTableaux = 0;
  function tableauxDefilants(container) {
    if (observateurTableaux) { observateurTableaux.disconnect(); observateurTableaux = null; }
    var tables = Array.prototype.slice.call(container.querySelectorAll('table'));
    if (!tables.length) return;
    var mesurer = function () {
      attenteTableaux = 0;
      // Tout retirer, puis tout mesurer : une seule mise en page pour l'ensemble.
      tables.forEach(function (t) { t.classList.remove('okia-tableau-large'); });
      tables.filter(function (t) {
        return t.isConnected && t.parentElement && t.offsetWidth > t.parentElement.clientWidth + 1;
      }).forEach(function (t) { t.classList.add('okia-tableau-large'); });
    };
    mesurer();
    if (!window.ResizeObserver) return;
    observateurTableaux = new ResizeObserver(function () {
      if (!attenteTableaux) attenteTableaux = requestAnimationFrame(mesurer);
    });
    observateurTableaux.observe(container);
    tables.forEach(function (t) { observateurTableaux.observe(t); });
  }

  // L'export PowerPoint lit les blocs du rendu : il les retrouve tels que marked les a faits.
  function retirerBoutonsAgrandir(container) {
    Array.prototype.forEach.call(container.querySelectorAll('.okia-agrandir, .okia-g-bascule, .okia-code-tete'), function (b) { b.remove(); });
    Array.prototype.forEach.call(container.querySelectorAll('.okia-agrandissable'), function (env) {
      while (env.firstChild) env.parentNode.insertBefore(env.firstChild, env);
      env.remove();
    });
  }

  /* Plein écran — un seul écouteur, sur le document : diagrammes, images, et aussi les blocs de
     texte qu'on lit mieux en grand, la chronologie d'un rapport (un bloc de code) et les
     tableaux. Il marche aussi dans la page de droite du livre, copie sans écouteurs. */
  document.addEventListener('click', function (e) {
    var t = e.target;
    if (e.defaultPrevented || !t || !t.closest) return;
    // 1.7 — l'aperçu de l'éditeur : un toucher place le curseur du texte sur ce passage. L'app
    // reçoit le titre de la section et le début du texte touché, et les retrouve dans le Markdown.
    if (window.okiaEdition) {
      if (t.closest('a') || (window.getSelection && String(window.getSelection()).length)) return;
      var contenu = document.getElementById('content');
      var passage = t.closest('h1, h2, h3, h4, h5, h6, li, p, blockquote, pre, table, figure, .okia-map');
      if (!contenu || !passage || !contenu.contains(passage)) passage = null;
      var texteTouche = '', titreTouche = '';
      if (passage && /^H[1-6]$/.test(passage.tagName)) {
        titreTouche = passage.textContent.trim();
      } else {
        if (passage && !passage.closest('pre.mermaid, .okia-map')) {
          // Le texte du passage lui-même, sans ses sous-listes.
          var copiePassage = passage.cloneNode(true);
          Array.prototype.forEach.call(copiePassage.querySelectorAll('ul, ol'), function (l) { l.remove(); });
          texteTouche = copiePassage.textContent.replace(/\s+/g, ' ').trim().slice(0, 80);
        }
        // Le dernier titre avant le passage, dans l'ordre du document (quelle que soit l'enveloppe).
        var repere = passage || t;
        Array.prototype.forEach.call(contenu ? contenu.querySelectorAll('h1, h2, h3, h4, h5, h6') : [], function (h) {
          if (h.compareDocumentPosition(repere) & Node.DOCUMENT_POSITION_FOLLOWING) titreTouche = h.textContent.trim();
        });
      }
      post('blocTouche', { titre: titreTouche, texte: texteTouche });
      return;
    }
    // Une entité colorée : l'app ouvre sa fiche (Patrick, 12/11/2026 : « En cliquant sur les
    // entités on devrait afficher le détail de l'entité »). Pas dans un lien, ni pendant une
    // sélection de texte.
    var entite = t.closest('mark.ner-tag');
    if (entite && !t.closest('a') && !(window.getSelection && String(window.getSelection()).length)) {
      post('entiteTapped', { nom: entite.textContent.trim() });
      return;
    }
    // Un lien d'Obsidian, [[Titre]] (1.6) : l'app ouvre le document du coffre de ce nom, sinon la
    // fiche de l'entité.
    var wiki = t.closest('.wiki-link');
    if (wiki && !(window.getSelection && String(window.getSelection()).length)) {
      post('wikiLien', { nom: wiki.getAttribute('data-wiki') || wiki.textContent.trim() });
      return;
    }
    var qr = t.closest('.okia-lien-qr, .okia-lien-qr-image');
    if (qr) {
      e.preventDefault();
      var carteQR = qr.closest('blockquote.okia-lien');
      var lienQR = carteQR && carteQR.querySelector('.okia-lien-titre a');
      if (lienQR) post('codeQRLien', { url: lienQR.href, titre: lienQR.textContent.trim() });
      return;
    }
    var bouton = t.closest('.okia-agrandir');
    if (bouton) {
      // Le bouton ouvre l'objet de son enveloppe, ou le diagramme qui le porte.
      e.preventDefault();
      var hote = bouton.parentElement;
      t = hote && (hote.matches('pre.mermaid') ? hote : hote.firstElementChild);
      if (!t) return;
    } else if (t.closest('a, button, input, select, textarea, summary, sup.fn-ref, .okia-map, .fn-apercu')) return;
    if (window.getSelection && String(window.getSelection()).length) return;
    var diagramme = t.closest('pre.mermaid[data-rendered="1"]');
    if (diagramme) {
      var svg = diagramme.querySelector('svg');
      if (svg) {
        // Le livre réduit parfois un diagramme pour remplir le bas d'une page (largeur auto,
        // hauteur plafonnée) : copié tel quel, il s'ouvrait vide en plein écran. La copie
        // repart de sa taille d'origine.
        var copie = svg.cloneNode(true);
        if (copie.hasAttribute('data-okia-reduit')) {
          copie.style.maxHeight = ''; copie.style.width = ''; copie.removeAttribute('data-okia-reduit');
        }
        post('diagramTapped', { svg: copie.outerHTML, title: diagramme.getAttribute('data-okia-titre') || '' });
      }
      return;
    }
    var img = t.closest('img.okia-zoomable');
    if (img) {
      if (img.style.display !== 'none') post('imageTapped', { src: img.currentSrc || img.src });
      return;
    }
    var bloc = t.closest(FORNEWS_AGRANDIR) || t.closest('pre:not(.mermaid), table');
    if (bloc) {
      // Le titre de la section : on remonte depuis l'enveloppe du bouton, s'il y en a une.
      var depart = bloc.parentElement && bloc.parentElement.classList.contains('okia-agrandissable') ? bloc.parentElement : bloc;
      var titre = '', avant = depart.previousElementSibling;
      while (avant && !/^H[1-6]$/.test(avant.tagName)) avant = avant.previousElementSibling;
      if (avant) titre = avant.textContent.trim();
      post('diagramTapped', { svg: '<div class="markdown-body okia-zoom-bloc">' + bloc.outerHTML + '</div>',
                              title: titre });
    }
  });

  /* Final contrast guard: after the OK-ia theme/recolor runs, force every node
     and cluster label to contrast with ITS OWN rendered fill. This fixes cases
     where a styled subgraph's white text bled onto child nodes that have a white
     fill (white-on-white → invisible). Uses the actual painted colour, so it is
     correct regardless of how the palette was remapped. */
  function okiaParseColor(str) {
    if (!str) return null;
    str = String(str).trim();
    if (str === 'none' || str === 'transparent') return { r: 255, g: 255, b: 255, a: 0 };
    if (str.charAt(0) === '#') {
      var h = str.slice(1);
      if (h.length === 3) h = h.split('').map(function (c) { return c + c; }).join('');
      if (h.length < 6) return null;
      return { r: parseInt(h.slice(0, 2), 16), g: parseInt(h.slice(2, 4), 16),
               b: parseInt(h.slice(4, 6), 16), a: 1 };
    }
    var m = str.match(/rgba?\(([^)]+)\)/i);
    if (m) {
      var p = m[1].split(',').map(function (s) { return parseFloat(s); });
      return { r: p[0], g: p[1], b: p[2], a: p.length > 3 ? p[3] : 1 };
    }
    return null;
  }

  function okiaContrastFor(fillStr) {
    var c = okiaParseColor(fillStr);
    if (!c) return null;
    // Transparent fill → sits on the light diagram background → dark text.
    var lum = (c.a === 0) ? 1 : (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) / 255;
    return lum < 0.5 ? '#FAFAF8' : NOIR;
  }

  function okiaPaintLabel(scope, color) {
    scope.querySelectorAll('text, tspan').forEach(function (t) {
      t.style.setProperty('fill', color, 'important');
    });
    scope.querySelectorAll('foreignObject span, foreignObject p, foreignObject div, foreignObject label')
      .forEach(function (t) { t.style.setProperty('color', color, 'important'); });
  }

  function enforceMermaidContrast(root) {
    // Nodes: each label contrasts with its own shape fill.
    root.querySelectorAll('.node').forEach(function (node) {
      var shape = node.querySelector('rect, polygon, circle, ellipse, path');
      if (!shape) return;
      var fill = (window.getComputedStyle(shape).fill) || shape.getAttribute('fill');
      var color = okiaContrastFor(fill);
      if (!color) return;
      var label = node.querySelector('.label') || node.querySelector('foreignObject') || node;
      okiaPaintLabel(label, color);
    });
    // Clusters: only the cluster's OWN title (never its child nodes).
    root.querySelectorAll('.cluster').forEach(function (cl) {
      var shape = cl.querySelector(':scope > rect, :scope > polygon, :scope > path');
      if (!shape) return;
      var fill = (window.getComputedStyle(shape).fill) || shape.getAttribute('fill');
      var color = okiaContrastFor(fill);
      if (!color) return;
      var label = cl.querySelector('.cluster-label');
      if (label) okiaPaintLabel(label, color);
    });
  }

  /* Some Mermaid diagrams (notably xychart-beta) draw their bottom axis labels
     a hair past the SVG viewBox, so the labels get clipped. Grow the viewBox to
     enclose the full content (with a small margin). Only ever expands — diagrams
     already within their viewBox are untouched. */
  function unclipMermaidSvg(svg) {
    try {
      if (!svg.viewBox || !svg.viewBox.baseVal || !svg.viewBox.baseVal.width) return;
      var vb = svg.viewBox.baseVal;
      var bb = svg.getBBox();
      if (!bb || !isFinite(bb.width) || bb.width <= 0) return;
      var pad = 6;
      var x1 = Math.min(vb.x, bb.x - pad);
      var y1 = Math.min(vb.y, bb.y - pad);
      var x2 = Math.max(vb.x + vb.width, bb.x + bb.width + pad);
      var y2 = Math.max(vb.y + vb.height, bb.y + bb.height + pad);
      if (x1 < vb.x - 0.5 || y1 < vb.y - 0.5 ||
          x2 > vb.x + vb.width + 0.5 || y2 > vb.y + vb.height + 0.5) {
        svg.setAttribute('viewBox', x1 + ' ' + y1 + ' ' + (x2 - x1) + ' ' + (y2 - y1));
      }
    } catch (e) {}
  }

  /* Le Gantt et sa ligne « aujourd'hui » (26/11/2026, Patrick : « le diagramme de gantt de démo
     est vide »). Mermaid la trace même quand aujourd'hui tombe loin des tâches : un planning de
     juin, lu en novembre, s'étirait sur 21 742 px pour une semaine de barres, et le dessin,
     réduit pour tout tenir, n'était plus qu'un trait. Hors de la période des tâches, la ligne
     ne dit rien : on la retire et le cadre revient aux barres. Dans la période, elle reste. */
  function ganttSansAujourdhuiLointain(svg) {
    try {
      if (svg.getAttribute('aria-roledescription') !== 'gantt') return;
      var ligne = svg.querySelector('line.today');
      if (!ligne) return;
      var x = parseFloat(ligne.getAttribute('x1'));
      var debut = Infinity, fin = -Infinity;
      svg.querySelectorAll('rect.task, rect[class*="task"]').forEach(function (r) {
        var rx = parseFloat(r.getAttribute('x')), rw = parseFloat(r.getAttribute('width'));
        if (isFinite(rx) && isFinite(rw)) { debut = Math.min(debut, rx); fin = Math.max(fin, rx + rw); }
      });
      if (!isFinite(x) || !isFinite(debut) || (x >= debut - 1 && x <= fin + 1)) return;
      var g = ligne.closest('g.today') || ligne;
      g.parentNode.removeChild(g);
      var vb = svg.viewBox && svg.viewBox.baseVal;
      var bb = svg.getBBox();
      if (vb && bb && bb.width > 0) {
        svg.setAttribute('viewBox', (bb.x - 6) + ' ' + vb.y + ' ' + (bb.width + 12) + ' ' + vb.height);
        svg.style.maxWidth = Math.round(Math.min(bb.width + 12, 1000)) + 'px';
      }
    } catch (e) {}
  }

  /* Charts (xychart/pie/quadrant/gantt) use filled areas that turn invisible
     under the dark-theme invert filter; flag them so the slideshow puts them on
     a light card instead of inverting. */
  /* xychart-beta renders bars/line as pale tints (≈#FFF4DD) that are nearly
     invisible on the light plot, and mermaid's base theme ignores the configured
     plotColorPalette. Recolor each plot series to a saturated OK-ia colour by its
     plot index (bars + line markers). No-op on non-xychart diagrams. */
  function recolorXychart(svg) {
    var p = window.OKIA_PALETTES_DIAGRAMMES && paletteDiagrammes !== 'okia' && window.OKIA_PALETTES_DIAGRAMMES[paletteDiagrammes];
    var PALETTE = p ? p.series : ['#E8972E', '#1A3A5C', '#2D5A1B', '#8B0000', '#9A9A90', '#F0A840'];
    function idx(g) {
      var m = (g.getAttribute('class') || '').match(/(?:bar|line)-plot-(\d+)/);
      return m ? parseInt(m[1], 10) : 0;
    }
    svg.querySelectorAll('g[class*="bar-plot-"]').forEach(function (g) {
      var c = PALETTE[idx(g) % PALETTE.length];
      g.querySelectorAll('rect').forEach(function (r) {
        r.style.setProperty('fill', c, 'important');
        r.style.setProperty('stroke', c, 'important');
      });
    });
    svg.querySelectorAll('g[class*="line-plot-"]').forEach(function (g) {
      var c = PALETTE[idx(g) % PALETTE.length];
      g.querySelectorAll('path').forEach(function (p) {
        p.style.setProperty('stroke', c, 'important');
        p.style.setProperty('stroke-width', '3px', 'important');
      });
      g.querySelectorAll('circle').forEach(function (ci) {
        ci.style.setProperty('fill', c, 'important');
      });
    });
  }

  function mermaidKeepsLight(src) {
    var m = (src || '').replace(/^\s*%%[^\n]*\r?\n/, '').match(/^\s*([A-Za-z-]+)/);
    var t = m ? m[1].toLowerCase() : '';
    return /^(xychart|pie|quadrantchart|gantt)/.test(t);
  }

  /* Un xychart dont l'axe x porte des étiquettes sans guillemets — des dates « 29/10 », écrites
     ainsi par une IA (fiche fornews, 12/11/2026) — est refusé par Mermaid : « Lexical error …
     Unrecognized text ». Seuls les mots simples passent sans guillemets. Les étiquettes de
     `x-axis [ … ]` en reçoivent donc, celles qui en ont déjà restant telles quelles ; rien
     d'autre n'est touché, ni un autre type de diagramme. */
  function reparerXychart(src) {
    if (!/^\s*(?:%%[^\n]*\n\s*)*xychart/i.test(src)) return src;
    return src.replace(/^(\s*x-axis\b[^\[\n]*\[)([^\]\n]*)(\])/gm, function (m, avant, liste, apres) {
      // L'espace avant une étiquette entre guillemets en fait partie : sans lui, « "févr, mars" »
      // était coupé à sa virgule.
      var items = liste.match(/\s*"[^"]*"|[^,]+/g);
      if (!items) return m;
      return avant + items.map(function (it) {
        var t = it.trim();
        if (!t || /^".*"$/.test(t)) return t;
        return '"' + t.replace(/"/g, "'") + '"';
      }).filter(function (t) { return t; }).join(', ') + apres;
    });
  }

  /* Le Sankey de Mermaid n'accepte que l'ASCII dans ses noms, même entre guillemets : « Énergie »,
     « Жильё » ou « 住居 » donnent « Parse error » (vu le 08/12/2026 avec la galerie des diagrammes
     traduite). Les noms non ASCII sont donc remplacés par des jetons le temps du rendu, puis remis
     dans le dessin par remettreNomsSankey. Rend null quand il n'y a rien à faire. */
  function reparerSankey(src) {
    if (!/^\s*(?:%%[^\n]*\n\s*)*sankey/i.test(src) || /^[\x00-\x7F]*$/.test(src)) return null;
    var noms = {}, jetons = {}, n = 0, entete = false;
    var lignes = src.split('\n').map(function (ligne) {
      if (!entete) { if (/^\s*sankey/i.test(ligne)) entete = true; return ligne; }
      if (/^\s*(%%|$)/.test(ligne)) return ligne;
      // Découpe CSV : une virgule entre guillemets reste dans le nom.
      var champs = [], cur = '', q = false;
      for (var k = 0; k < ligne.length; k++) {
        var ch = ligne[k];
        if (ch === '"') q = !q;
        if (ch === ',' && !q) { champs.push(cur); cur = ''; } else cur += ch;
      }
      champs.push(cur);
      return champs.map(function (c, i) {
        if (i === champs.length - 1 || /^[\x00-\x7F]*$/.test(c)) return c;
        var nom = c.trim().replace(/^"([\s\S]*)"$/, '$1').replace(/""/g, '"');
        if (!jetons[nom]) { jetons[nom] = 'okiaSk' + (n++) + 'z'; noms[jetons[nom]] = nom; }
        return jetons[nom];
      }).join(',');
    });
    return { src: lignes.join('\n'), noms: noms };
  }

  function remettreNomsSankey(svg, noms) {
    if (!svg || !noms) return;
    var marcheur = document.createTreeWalker(svg, NodeFilter.SHOW_TEXT, null), t;
    while ((t = marcheur.nextNode())) {
      if (t.nodeValue.indexOf('okiaSk') < 0) continue;
      t.nodeValue = t.nodeValue.replace(/okiaSk\d+z/g, function (j) { return noms[j] || j; });
    }
  }

  /* 1.7 — Les couleurs des diagrammes de la page : celles de l'en-tête du document
     (`diagram-colors: ocean`), posées par renderDocument, ou par le diaporama et la galerie de
     l'éditeur (OKIA.paletteDiagrammes). Sans en-tête : OK-ia. */
  var paletteDiagrammes = 'okia';
  function choisirPaletteDiagrammes(nom) {
    paletteDiagrammes = window.okiaPaletteDiagrammes ? window.okiaPaletteDiagrammes(nom) : 'okia';
    return paletteDiagrammes;
  }

  /* Les dessins se suivent : un redessin (la traduction, son retour) attend la fin du dessin en
     cours, au lieu de reprendre un bloc à moitié fait. */
  var mermaidEnCours = Promise.resolve();
  function renderMermaid(container, title) {
    var suite = mermaidEnCours.then(function () { return dessinerMermaid(container, title); });
    mermaidEnCours = suite.catch(function () {});
    return suite;
  }

  function dessinerMermaid(container, title) {
    // Seuls les blocs encore à dessiner : un diagramme déjà dessiné (Mermaid l'a marqué
    // `data-processed`) reste tel quel. Le reprendre faisait de son SVG la source — le texte
    // de son style, « #mermaid-…{font-family… », s'affichait à la place du diagramme dès que la
    // traduction redessinait un autre diagramme de la page (Patrick, 8/12/2026).
    var blocks = Array.prototype.slice.call(container.querySelectorAll('pre.mermaid'))
      .filter(function (pre) { return !pre.hasAttribute('data-processed'); });
    if (!blocks.length) return Promise.resolve();

    // Keep original source for recoloring; normalize palette before run.
    blocks.forEach(function (pre) {
      // Un bloc qui porte déjà un dessin (rendu interrompu) se redessine depuis sa source.
      var src = pre.querySelector('svg') && pre.hasAttribute('data-okia-src')
        ? pre.getAttribute('data-okia-src') : pre.textContent;
      pre.setAttribute('data-okia-src', src);
      var repare = reparerXychart(src);
      var sankey = reparerSankey(repare);
      pre._okiaNomsSankey = sankey ? sankey.noms : null;
      if (sankey) repare = sankey.src;
      var normalized = window.normalizeMermaidPalette ? window.normalizeMermaidPalette(repare) : repare;
      pre.textContent = normalized;
    });

    try {
      mermaid.initialize(window.okiaMermaidConfig ? window.okiaMermaidConfig(paletteDiagrammes) : window.OKIA_MERMAID_CONFIG);
    } catch (e) {}

    return mermaid.run({ nodes: blocks }).then(function () {
      blocks.forEach(function (pre) {
        var src = pre.getAttribute('data-okia-src');
        if (window.applyMermaidTextColors) {
          try { window.applyMermaidTextColors(pre, src); } catch (e) {}
        }
        pre.classList.toggle('mermaid-keeplight', mermaidKeepsLight(src));
        try { enforceMermaidContrast(pre); } catch (e) {}
        var svgEl = pre.querySelector('svg');
        if (svgEl && pre._okiaNomsSankey) remettreNomsSankey(svgEl, pre._okiaNomsSankey);
        if (svgEl) { recolorXychart(svgEl); ganttSansAujourdhuiLointain(svgEl); unclipMermaidSvg(svgEl); attachZoom(pre, title); }
      });
    }).catch(function (err) {
      blocks.forEach(function (pre) {
        if (!pre.querySelector('svg')) {
          pre.classList.add('mermaid-error');
          pre.textContent = TXT('Erreur de rendu Mermaid') + (LANG === 'fr' ? ' : ' : ': ') +
                            (err && err.message ? err.message : err);
        }
      });
    });
  }

  /* =========================================================================
     LEAFLET rendering — instantiate one interactive map per .okia-map div.
     The backgrounds are OpenFreeMap's vector styles (positron / dark), drawn by MapLibre
     inside a Leaflet layer; a raster OpenStreetMap base layer is offered too. Everything
     above the background — markers, popups, the layers control, the fullscreen button that
     expands the map to the viewport — is plain Leaflet and does not know the difference.
     ========================================================================= */
  function leafletMarkerIcon() {
    return L.icon({
      iconUrl:       'vendor/images/marker-icon.png',
      iconRetinaUrl: 'vendor/images/marker-icon-2x.png',
      shadowUrl:     'vendor/images/marker-shadow.png',
      iconSize:    [25, 41], iconAnchor: [12, 41],
      popupAnchor: [1, -34], shadowSize: [41, 41]
    });
  }

  function makeFullscreenControl(mapEl) {
    var Ctl = L.Control.extend({
      options: { position: 'topleft' },
      onAdd: function (map) {
        var box = L.DomUtil.create('div', 'leaflet-bar leaflet-control okia-fs-control');
        var a = L.DomUtil.create('a', '', box);
        a.href = '#';
        a.title = TXT('Plein écran');
        a.setAttribute('role', 'button');
        a.innerHTML = ICONE_AGRANDIR;
        L.DomEvent.disableClickPropagation(box);
        L.DomEvent.on(a, 'click', function (e) {
          L.DomEvent.preventDefault(e);
          // Dans le livre, la page n'est qu'une moitié d'écran : la carte s'ouvre en plein écran
          // natif, comme un diagramme, plutôt que de remplir sa seule page.
          if (document.documentElement.classList.contains('okia-livre') && mapEl.getAttribute('data-okia-map')) {
            post('carteTapped', { cfg: mapEl.getAttribute('data-okia-map') });
            return;
          }
          var full = mapEl.classList.toggle('okia-map-fullscreen');
          document.body.classList.toggle('okia-map-has-fullscreen', full);
          if (mapEl._okiaGestes) mapEl._okiaGestes();
          a.innerHTML = full ? '✕' : ICONE_AGRANDIR;
          a.title = full ? TXT('Quitter le plein écran') : TXT('Plein écran');
          // Let the layout settle, then tell Leaflet its size changed.
          setTimeout(function () { map.invalidateSize(); }, 60);
        });
        return box;
      }
    });
    return new Ctl();
  }

  // Une carte au milieu du texte ne capte pas le défilement de la page (Patrick, 8/12/2026 : en
  // faisant défiler, arrivé sur une carte, le geste zoomait dans la carte au lieu de descendre).
  //  - Au doigt : un doigt fait défiler la page ; deux doigts pincent ET déplacent la carte
  //    (le zoom tactile de Leaflet suit le centre du pincement).
  //  - Molette ou trackpad : la page défile ; un clic sur la carte lui rend la molette, jusqu'à
  //    ce que le pointeur en sorte. Le glisser à la souris reste à la carte : il ne gêne rien.
  // En plein écran, dans la carte seule (plein écran natif, carte des entités) ou sur une
  // diapositive, rien ne défile autour : la carte garde tous ses gestes.
  function carteSansPage(el) {
    return el.classList.contains('okia-map-fullscreen') ||
      document.documentElement.classList.contains('okia-carte-seule') ||
      !!(el.closest && el.closest('.slide-inner')) ||
      !!(document.body && document.body.classList.contains('present-body'));
  }
  function gestesDeCarte(el, map) {
    var tactile = typeof window !== 'undefined' && 'ontouchstart' in window;
    var choisie = false;   // cliquée à la souris : la molette est à elle
    function appliquer() {
      if (!tactile || !map.dragging) return;
      if (carteSansPage(el)) map.dragging.enable(); else map.dragging.disable();
    }
    el._okiaGestes = appliquer;
    appliquer();
    // Capturée sur le cadre, la molette n'atteint pas Leaflet, et la page défile. Un pincement
    // au trackpad (ctrlKey) reste à la carte.
    el.addEventListener('wheel', function (e) {
      if (e.ctrlKey || choisie || carteSansPage(el)) return;
      e.stopPropagation();
    }, { capture: true, passive: true });
    el.addEventListener('mousedown', function () { choisie = true; });
    el.addEventListener('mouseleave', function () { choisie = false; });
  }

  // A map whose tiles never arrive is a mute grey rectangle — the reader cannot tell an
  // empty area from a broken app. Offline, the marker labels are the part that still carries
  // meaning, so they are shown as a list rather than thrown away with the map.
  function leafletOfflineFallback(el, cfg) {
    var labels = (cfg.markers || [])
      .map(function (mk) { return mk.label; })
      .filter(function (label) { return !!label; });
    var list = labels.length
      ? '<ul>' + labels.map(function (label) { return '<li>' + escapeHtml(label) + '</li>'; }).join('') + '</ul>'
      : '';
    el.innerHTML = '<div class="okia-map-offline">' +
      '<span class="okia-map-offline-title">' + escapeHtml(TXT('Carte indisponible hors connexion')) + '</span>' +
      list + '</div>';
    el.setAttribute('data-offline', '1');
  }

  // Un fond vectoriel ne peint rien tant qu'il n'a pas tout reçu — style, index des tuiles,
  // sprites, polices, tuiles — puis apparaît d'un coup. Sur un lien lent, cela fait plusieurs
  // secondes de cadre gris que rien n'explique ; un fond raster, lui, se remplit tuile à tuile
  // et se raconte tout seul. D'où cette mention, retirée à la première image dessinée.
  function mapLoadingNote(el) {
    var note = document.createElement('div');
    note.className = 'okia-map-loading';
    note.textContent = TXT('Chargement de la carte…');
    el.appendChild(note);
    return function () { if (note.parentNode) note.parentNode.removeChild(note); };
  }

  // Une carte Leaflet mesure son cadre à sa création, puis ne suit que la fenêtre
  // (`trackResize`). Or le cadre change aussi sans elle : un thème de lecture à colonne plus
  // étroite (Éditorial : 978 px mesurés, la carte en croyait toujours 978 dans un cadre de
  // 674), la taille du texte, le Split View, et demain le pliage du Duo. La carte gardait sa
  // mesure — tuiles grises, centre décalé. Un observateur par cadre, qui attend la fin du
  // mouvement, puis la carte se remesure en gardant son centre.
  var observateurCartes = null;
  function suivreLeCadre(el) {
    if (!window.ResizeObserver) return;
    if (!observateurCartes) {
      var minuteurs = new WeakMap();
      observateurCartes = new ResizeObserver(function (entrees) {
        entrees.forEach(function (entree) {
          var cadre = entree.target;
          clearTimeout(minuteurs.get(cadre));
          minuteurs.set(cadre, setTimeout(function () {
            var carte = cadre._leafletMap;
            if (!carte || !cadre.offsetWidth) return;
            var taille = carte.getSize();
            if (taille.x === cadre.clientWidth && taille.y === cadre.clientHeight) return;
            try { carte.invalidateSize({ pan: false }); } catch (e) {}
          }, 120));
        });
      });
    }
    observateurCartes.observe(el);
  }

  function renderLeafletMaps(container) {
    if (typeof L === 'undefined') return;
    var maps = Array.prototype.slice.call(container.querySelectorAll('.okia-map'));
    maps.forEach(function (el) {
      if (el.getAttribute('data-rendered') === '1') return;
      var cfg;
      try { cfg = JSON.parse(b64decode(el.getAttribute('data-okia-map') || '')); }
      catch (e) { cfg = null; }
      if (!cfg) return;
      el.setAttribute('data-rendered', '1');
      // Une hauteur déjà posée est gardée : la page de droite du livre reconstruit la carte à la
      // hauteur que le livre lui a donnée, et la config la remettait à 420 px — la carte, plus
      // haute que prévu, était coupée entre deux pages.
      if (!el.style.height) el.style.height = cfg.height || '420px';

      // Known offline (fornews.ai ships an airplane-mode case): say so instead of building
      // a map that can only show grey.
      if (typeof navigator !== 'undefined' && navigator.onLine === false) {
        leafletOfflineFallback(el, cfg);
        return;
      }

      var map = L.map(el, {
        // Floor at 1: MapLibre runs one zoom level below Leaflet (its tiles are 512 px), so
        // a Leaflet zoom of 0 asks the GL map for -1 and the background stops drawing. A
        // document map at zoom 0 is a 256 px world thumbnail anyway.
        minZoom: Math.max(1, cfg.minZoom || 1),
        maxZoom: cfg.maxZoom || 19,
        scrollWheelZoom: true
      });
      el._leafletMap = map;   // expose for the slideshow to re-measure on fit/resize
      suivreLeCadre(el);
      gestesDeCarte(el, map);

      // The backgrounds come from OpenFreeMap: the very "positron" and "dark" styles CARTO
      // withdrew behind an API key, rebuilt from OpenStreetMap data and served without key,
      // quota or account. Vector tiles, so MapLibre draws them — into one WebGL canvas that
      // the maplibre-gl-leaflet binding parks in Leaflet's tile pane. The rest of this
      // function never learns that the ground under its markers is not a grid of <img>.
      var ofmCredit = '<a href="https://openfreemap.org/">OpenFreeMap</a> · ' +
        '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>';
      var osmCredit = '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>';

      // OpenFreeMap's styles print every place twice — "Dongola القندى" — by concatenating
      // the latin and non-latin forms of its name. In a report that is noise: the reader gets
      // one name, in the script the rest of the page is written in.
      function latinLabels(gl) {
        try {
          var style = gl.getStyle();
          if (!style || !style.layers) return;
          style.layers.forEach(function (layer) {
            var field = layer.layout && layer.layout['text-field'];
            if (!field || JSON.stringify(field).indexOf('name:nonlatin') < 0) return;
            gl.setLayoutProperty(layer.id, 'text-field',
              ['coalesce', ['get', 'name:latin'], ['get', 'name']]);
          });
        } catch (e) {}
      }

      function vectorStyle(name) {
        return L.maplibreGL({
          style: 'https://tiles.openfreemap.org/styles/' + name,
          // The style's own sources declare no attribution, and the binding reads them to
          // build the credit — so hand it the wording instead of letting it find none.
          attributionControl: { customAttribution: ofmCredit },
          // WebGL clears its drawing buffer once the frame is composited; without this the
          // export reads back an empty rectangle — markers and credit over nothing, which is
          // exactly what the first PDF came out as. MapLibre 5 moved the flag inside
          // canvasContextAttributes, and silently ignores it at the top level.
          canvasContextAttributes: { preserveDrawingBuffer: true }
        });
      }

      // `crossOrigin` is what lets a raster background be rasterised later: without it WebKit
      // taints the canvas as soon as a remote tile is drawn on it, and toDataURL() throws.
      // Verified in a real WKWebView on iOS, from a file:// page.
      //
      // A `tileserver:` of one's own is almost always OSM-derived; crediting the background
      // this map is not showing would be worse than crediting the data most of them carry.
      var attribution = osmCredit;
      var osm = L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
        { maxZoom: 19, crossOrigin: 'anonymous', attribution: osmCredit });

      // WebGL is not a given — an old device, a simulator without a GPU, a build where the
      // vendored MapLibre did not load. MapLibre only fails when the layer is added, which
      // would take the whole map down with it, so the question is asked before that: no
      // WebGL, no vector styles, and the raster OpenStreetMap layer carries the map alone.
      var canVector = typeof L.maplibreGL === 'function' && (function () {
        try {
          var probe = document.createElement('canvas');
          return !!(probe.getContext('webgl2') || probe.getContext('webgl'));
        } catch (e) { return false; }
      })();
      var light = canVector ? vectorStyle('positron') : null;
      var dark = canVector ? vectorStyle('dark') : null;

      var prefersDark = window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches;
      var custom = !!cfg.defaultTiles;
      function customLayer(withCORS) {
        var opts = { maxZoom: 20, attribution: attribution };
        if (withCORS) opts.crossOrigin = 'anonymous';
        return L.tileLayer(cfg.defaultTiles, opts);
      }
      var base = custom ? customLayer(true)
                       : (canVector ? (prefersDark ? dark : light) : osm);

      // Whether this map's tiles can be drawn on a canvas — read at export time to choose
      // between a real image and the marker list.
      el.setAttribute('data-tiles-exportable', '1');

      var tileErrors = 0, anyTileLoaded = false, corsWithdrawn = false;
      var clearLoadingNote = mapLoadingNote(el);

      function drawnAtLast() { anyTileLoaded = true; clearLoadingNote(); }

      // The map is gone for good: say so with the marker labels, which still mean something.
      function giveUp() {
        map.remove();
        el._leafletMap = null;
        el._okiaGL = null;
        leafletOfflineFallback(el, cfg);
      }

      // A vector background has no tile events to count. MapLibre reports `load` once the
      // style is up and the first frame is drawn, and `error` per failed request — including
      // the one that matters, the style itself. A lone failure before that can be transient,
      // so the first one only arms a delay; what decides is whether anything has loaded when
      // it expires.
      function watchVector(layer) {
        var gl = layer.getMaplibreMap();
        if (!gl) return;
        el._okiaGL = gl;    // read at export time to know when the frame is complete
        // « load » n'est pas fiable comme seul signal : selon la fenêtre et le moment,
        // MapLibre peut dessiner sans jamais l'émettre — vérifié en le prenant sur le fait.
        // « idle » complète, et la question décisive — la carte a-t-elle de quoi s'afficher ?
        // — se pose directement au moteur, avant tout basculement.
        gl.on('load', function () { drawnAtLast(); latinLabels(gl); });
        gl.on('idle', function () { drawnAtLast(); latinLabels(gl); });
        gl.on('error', function () {
          if (anyTileLoaded || corsWithdrawn) return;
          if (tileErrors++) return;               // already armed
          setTimeout(function () {
            if (!anyTileLoaded && el._okiaGL === gl) giveUp();
          }, 3000);
        });
      }

      function watchTiles(layer) {
        if (typeof layer.getMaplibreMap === 'function') { watchVector(layer); return; }
        // A raster background can be a group, a custom one a lone layer; the events live on
        // the tile layers, the removal below on the whole background.
        var parts = typeof layer.getLayers === 'function' ? layer.getLayers() : [layer];
        parts.forEach(function (part) {
          part.on('tileload', drawnAtLast);
          part.on('tileerror', function () {
            tileErrors++;

            // A `tileserver:` that sends no CORS header does not merely block the export: with
            // crossOrigin set, the request is refused outright and the map shows nothing. The
            // display always wins — withdraw the option, keep the map, and give up rasterising
            // this one. Two failures rather than one: a lone tile fails at the edge of the world.
            if (custom && !corsWithdrawn && !anyTileLoaded && tileErrors >= 2) {
              corsWithdrawn = true;
              tileErrors = 0;
              el.setAttribute('data-tiles-exportable', '0');
              map.removeLayer(layer);
              var plain = customLayer(false);
              watchTiles(plain);
              plain.addTo(map);
              return;
            }

            // navigator.onLine only reports a link, not reachability: a captive portal or a dead
            // tile CDN still ends in a grey rectangle. A single failed tile means nothing;
            // several with not one loaded is a verdict.
            if (anyTileLoaded || tileErrors < 4) return;
            giveUp();
          });
        });   // parts.forEach
      }

      // Passé ce délai sans une seule image, impossible de savoir si le fond vectoriel finit
      // par arriver ou ne viendra jamais — et le lecteur, lui, n'a qu'un cadre gris. Le fond
      // raster se remplit tuile à tuile : il montre au moins que quelque chose avance. Ne
      // s'applique qu'au fond initial : un fond choisi à la main dans le sélecteur reste
      // celui qu'on a demandé, lent ou pas.
      function fallBackToRasterIfNothingDrawn(layer) {
        setTimeout(function () {
          if (anyTileLoaded || !el._leafletMap || !map.hasLayer(layer)) return;
          // Le style est chargé et ses tuiles sont là : la carte s'affiche, ou s'affichera
          // dans l'instant. La remplacer serait défaire un travail qui a abouti.
          var gl = el._okiaGL;
          try { if (gl && gl.isStyleLoaded() && gl.areTilesLoaded()) return; } catch (e) {}
          map.removeLayer(layer);
          el._okiaGL = null;
          tileErrors = 0;
          watchTiles(osm);
          osm.addTo(map);
        }, 6000);
      }

      watchTiles(base);
      base.addTo(map);
      if (!cfg.defaultTiles && canVector) fallBackToRasterIfNothingDrawn(base);

      if (!cfg.defaultTiles && canVector) {
        L.control.layers({ 'Clair': light, 'Sombre': dark, 'OpenStreetMap': osm },
                         null, { position: 'topright' }).addTo(map);
        // Each background builds its own GL map when it is added, and drops it when it is
        // removed: the export needs the one that is on screen now, not the one built first.
        map.on('baselayerchange', function (e) {
          el._okiaGL = null;
          tileErrors = 0;
          watchTiles(e.layer);
        });
      }

      var icon = leafletMarkerIcon();
      var pts = [];
      // Gardés pour la traduction : un libellé de marqueur vit dans une bulle qui ne
      // s'ouvre qu'au clic, donc il se réécrit sans que la carte bouge d'un pixel.
      el._okiaMarqueurs = [];
      (cfg.markers || []).forEach(function (mk) {
        var marker = L.marker([mk.lat, mk.lng], { icon: icon }).addTo(map);
        if (mk.label) {
          marker.bindPopup('<strong>' + escapeHtml(mk.label) + '</strong>');
          // Les cartes d'entités (1.4) : le nom à côté du marqueur, sans le toucher (Patrick, 28/10/2026).
          if (cfg.etiquettes) {
            marker.bindTooltip(escapeHtml(mk.label), { permanent: true, direction: 'right',
                                                        offset: [8, -20], className: 'okia-etiquette' });
          }
          el._okiaMarqueurs.push({ marker: marker, label: mk.label });
        }
        if (mk.link) {
          marker.on('click', function () { post('wikiTapped', { target: mk.link }); });
        }
        pts.push([mk.lat, mk.lng]);
      });

      // Les noms, tant qu'ils se lisent : soixante marqueurs dans la vue au plus. Au-delà (le monde
      // entier, trois cents lieux), ils se chevauchent ; on les retrouve en zoomant.
      if (cfg.etiquettes) {
        var lisibles = function () {
          var b = map.getBounds(), n = 0;
          for (var k = 0; k < pts.length; k++) if (b.contains(pts[k])) n++;
          el.classList.toggle('okia-etiquettes-cachees', n > 60);
        };
        map.on('moveend zoomend', lisibles);
        setTimeout(lisibles, 0);
      }

      // View: explicit center/zoom wins; otherwise fit to the markers; else world.
      if (cfg.lat != null && cfg.lng != null && isFinite(cfg.lat) && isFinite(cfg.lng)) {
        map.setView([cfg.lat, cfg.lng], cfg.zoom != null ? cfg.zoom : 5);
      } else if (pts.length === 1) {
        map.setView(pts[0], cfg.zoom != null ? cfg.zoom : 6);
      } else if (pts.length > 1) {
        map.fitBounds(pts, { padding: [40, 40] });
        if (cfg.zoom != null) map.setZoom(cfg.zoom);
      } else {
        map.setView([20, 0], cfg.zoom != null ? cfg.zoom : 2);
      }

      map.addControl(makeFullscreenControl(el));
      setTimeout(function () { map.invalidateSize(); }, 80);
    });
  }

  /* =========================================================================
     POST-PROCESS helpers
     ========================================================================= */
  function dedupeTitle(container, title) {
    var h1s = container.querySelectorAll('h1');
    for (var i = 0; i < h1s.length; i++) {
      if (h1s[i].classList.contains('okia-title')) continue;
      if (h1s[i].textContent.trim().toLowerCase() === title.trim().toLowerCase()) {
        h1s[i].remove();
      }
    }
  }

  // A second image right after the first, in a document that has only those two, is the
  // redundant credit/banner this was written for — the shape of a single article. It used to
  // fire on ANY document with two or more images, which on a briefing of 858 articles simply
  // deleted the second article's photo. Two conditions now hold it back: the document must
  // have exactly two images, and no heading may separate them — a heading means they belong
  // to different sections, so neither is a duplicate of the other.
  function hideRedundantSecondImage(container) {
    var imgs = Array.prototype.filter.call(container.querySelectorAll('.markdown-body img, #content img'),
      function (img) { return !img.closest('.okia-lien'); });
    if (imgs.length !== 2) return;
    var headings = container.querySelectorAll('h1, h2, h3, h4, h5, h6');
    for (var i = 0; i < headings.length; i++) {
      var afterFirst = imgs[0].compareDocumentPosition(headings[i]) & Node.DOCUMENT_POSITION_FOLLOWING;
      var beforeSecond = headings[i].compareDocumentPosition(imgs[1]) & Node.DOCUMENT_POSITION_FOLLOWING;
      if (afterFirst && beforeSecond) return;
    }
    imgs[1].style.display = 'none';
  }

  /* =========================================================================
     ORCHESTRATION
     ========================================================================= */
  // Parsing is linear in document size — measured on this pipeline: ~210 ms per million
  // characters (desktop Safari), 284 ms at 1.4 M and 2 871 ms at 13.5 M. Past this mark the
  // wait is long enough that an empty screen reads as a crash, so it gets a word first.
  // Below it, announcing anything would only add a flash.
  var BIG_DOCUMENT_CHARS = 2000000;

  /* La flèche « Revenir en haut » de l'app : plus d'un écran sous le haut du document. L'app la cache
     à chaque document qu'elle (re)donne ; la page redit donc où elle en est après chaque rendu
     (`force`), sans attendre un défilement. Patrick, 15/12/2026 : « La flèche pour revenir en haut
     du document a disparu » — depuis que le lecteur relit un document changé ailleurs (14/12),
     l'app la cachait à chaque relecture, la page se croyait toujours « loin » et ne la redemandait
     plus tant qu'on ne remontait pas d'abord en haut. */
  var loinDuHaut = false;
  function signalerDefilement(force) {
    var loin = (window.scrollY || 0) > (window.innerHeight || 0);
    if (force || loin !== loinDuHaut) { loinDuHaut = loin; post('defilement', { loin: loin }); }
  }
  function apresRendu(promesse) {
    var redire = function () { setTimeout(function () { signalerDefilement(true); }, 0); };
    if (promesse && typeof promesse.then === 'function') promesse.then(redire, redire);
    else redire();
    return promesse;
  }

  function render(md, filename) {
    return apresRendu(rendre(md, filename));
  }

  function rendre(md, filename) {
    var container = document.getElementById('content');
    if (typeof md === 'string' && md.length > BIG_DOCUMENT_CHARS && container) {
      container.innerHTML = '<div class="okia-rendering">' +
        escapeHtml(TXT('Document volumineux, rendu en cours…')) + '</div>';
      // Yield so the browser can paint the notice before the parse seizes the main thread.
      // setTimeout, never requestAnimationFrame: rAF does not fire while the view is hidden,
      // and a document opened behind a sheet or in a backgrounded app would then never render
      // at all — the very blank screen this is meant to prevent.
      return new Promise(function (resolve, reject) {
        setTimeout(function () { renderDocument(md, filename).then(resolve, reject); }, 16);
      });
    }
    return renderDocument(md, filename);
  }

  // Les images embarquées en définitions de référence (« [img3]: data:image/jpeg;base64,… », l'import
  // d'un Word, d'un PDF ou d'un PowerPoint, 1.4) font l'essentiel d'un document illustré : 7 Mo sur
  // 7,1 pour le bilan de législature de Fribourg (53 figures). Ni les transformations (entités,
  // notes, surlignages, encadrés, liens) ni marked n'ont à les lire : sur l'appareil, sans
  // compilation du JavaScript, le rendu y passait plus d'une minute. Les définitions sont retirées
  // (par découpage de lignes, sans expression régulière), chaque image citée (« ![…][img3] ») reçoit
  // une adresse provisoire, et l'image est posée dans le HTML une fois le texte rendu.
  //
  // 13/12/2026 — Aussi celles que l'app a déjà remplacées par leur clé (« [x]: okia-image-embarquee:g… »,
  // `imagesDeCote`) : laissées à marked, un bloc de code resté ouvert plus haut (un `~~~` après une
  // balise HTML) les avalait, et l'image s'affichait en « ![…][x] ». L'adresse provisoire des
  // références a son propre nom, pour ne pas se confondre avec ces clés.
  var ADRESSE_PROVISOIRE = 'okia-image-reference:';
  var ADRESSE_RETENUE = 'okia-image-embarquee:';
  function definitionImage(l) {
    if (l.charAt(0) !== '[') return -1;
    var d = l.indexOf(']: data:');
    if (d < 0) d = l.indexOf(']: ' + ADRESSE_RETENUE);
    return d > 0 && l.indexOf(']') === d ? d : -1;
  }
  function imagesEmbarquees(texte) {
    var sans = { texte: texte, poser: function (html) { return html; } };
    if (texte.indexOf(']: data:') === -1 && texte.indexOf(']: ' + ADRESSE_RETENUE) === -1) return sans;
    var gardees = [], donnees = {}, n = 0;
    texte.split('\n').forEach(function (l) {
      var d = definitionImage(l);
      if (d > 0) {
        donnees[l.slice(1, d).toLowerCase()] = l.slice(d + 2).trim();
        n++;
      } else {
        gardees.push(l);
      }
    });
    if (!n) return sans;
    var corps = gardees.join('\n').replace(/(!\[[^\]\n]*\])\[([^\]\n]+)\]/g, function (tout, alt, cle) {
      return donnees[cle.toLowerCase()] ? alt + '(' + ADRESSE_PROVISOIRE + encodeURIComponent(cle.toLowerCase()) + ')' : tout;
    });
    return {
      texte: corps,
      poser: function (html) {
        return html.split(ADRESSE_PROVISOIRE).map(function (morceau, k) {
          if (k === 0) return morceau;
          var fin = morceau.indexOf('"');
          var cle = decodeURIComponent(morceau.slice(0, fin));
          return (donnees[cle] || '') + morceau.slice(fin);
        }).join('');
      }
    };
  }

  // Le texte du document en HTML, avant tout DOM : l'en-tête, la légende des entités et le corps.
  // À part pour les tests (1.7, scripts/tests.sh), qui le lisent sans navigateur.
  function htmlDuDocument(md, filename) {
    var fm = parseFrontmatter(md);
    var meta = fm.meta;
    var images = imagesEmbarquees(fm.body);
    var body = images.texte;

    var header = buildHeader(meta, body, filename);
    var ner = extractEntities(body);
    var legend = buildLegend(ner.subtypes, teintesPresentes(body));

    // 2 → 2b → 3c → 3d → 3 → 4 (string transforms before parse)
    var gardes = garderBlocsDeCode(body);                       // le code reste du code (1.7)
    body = gardes.texte;
    body = transformChamps(body);                               // les champs de formulaire (1.7)
    body = casesVides(body);                                    // « - [ ] » sans texte (1.7)
    body = transformTableDesMatieres(body, langueDuDocument(body, meta) || LANG); // [TOC] (1.7)
    body = transformMermaid(body);
    body = transformLeaflet(body);
    body = transformFootnotes(body, langueDuDocument(body, meta)); // 3c, avant les callouts
    body = transformHighlights(body);                           // 3d

    body = transformCallouts(body);                             // 3
    body = transformWikiLinks(body);                            // 4
    body = gardes.rendre(body);

    var html = svgReparesDansHtml(imagesRetenues(images.poser(withLazyImages(marked.parse(body, { breaks: true, gfm: true })))));
    return { header: header, ner: ner, meta: meta, html: header.headerHtml + legend + html };
  }

  // 1.7 — Un SVG dans <img> doit être du XML strict, sinon le navigateur ne l'affiche pas et
  // l'image se retire sans bruit, légende comprise. Les assistants en écrivent qui passent dans une
  // page HTML mais pas seuls : sans `xmlns`, avec « IA & travail », « &nbsp; » ou « < 5 % » (relevé
  // du 11/12/2026 : un document illustré par Codex, aucune des huit images visible). Réparé ici, à la
  // lecture : les documents déjà écrits s'affichent sans être réécrits.
  var ENTITES_HTML = { nbsp: 160, ensp: 8194, emsp: 8195, thinsp: 8201, ndash: 8211, mdash: 8212,
    hellip: 8230, lsquo: 8216, rsquo: 8217, sbquo: 8218, ldquo: 8220, rdquo: 8221, bdquo: 8222,
    laquo: 171, raquo: 187, middot: 183, bull: 8226, deg: 176, times: 215, divide: 247, plusmn: 177,
    minus: 8722, le: 8804, ge: 8805, ne: 8800, asymp: 8776, rarr: 8594, larr: 8592, harr: 8596,
    uarr: 8593, darr: 8595, rArr: 8658, lArr: 8656, hArr: 8660, copy: 169, reg: 174, trade: 8482,
    euro: 8364, pound: 163, yen: 165, cent: 162, sect: 167, para: 182, dagger: 8224, check: 10003,
    agrave: 224, aacute: 225, acirc: 226, auml: 228, ccedil: 231, egrave: 232, eacute: 233,
    ecirc: 234, euml: 235, icirc: 238, iuml: 239, ocirc: 244, ouml: 246, ugrave: 249, ucirc: 251,
    uuml: 252, Agrave: 192, Eacute: 201, Egrave: 200, Ecirc: 202, Ccedil: 199, szlig: 223, oelig: 339 };

  function svgRepare(svg) {
    var morceaux = svg.split(/(<!\[CDATA\[[\s\S]*?\]\]>|<!--[\s\S]*?-->)/);
    for (var i = 0; i < morceaux.length; i += 2) {
      morceaux[i] = morceaux[i]
        .replace(/&(?!(?:amp|lt|gt|quot|apos|#[0-9]+|#x[0-9a-fA-F]+);)(?:([A-Za-z][A-Za-z0-9]*);)?/g, function (t, nom) {
          if (!nom) return '&amp;';
          return ENTITES_HTML.hasOwnProperty(nom) ? '&#' + ENTITES_HTML[nom] + ';' : '&amp;' + nom + ';';
        })
        .replace(/<(?![A-Za-z_:\/!?])/g, '&lt;');
    }
    var s = morceaux.join('');
    return s.replace(/<svg\b([^>]*)>/i, function (t, attrs) {
      var a = attrs;
      if (!/\sxmlns\s*=/.test(a)) a = ' xmlns="http://www.w3.org/2000/svg"' + a;
      if (/\bxlink:/.test(s) && !/\sxmlns:xlink\s*=/.test(a)) a = ' xmlns:xlink="http://www.w3.org/1999/xlink"' + a;
      // Sans largeur ni hauteur en pixels (`viewBox` seul, `width="100%"`), un SVG n'a pas de
      // taille à lui : dans l'enveloppe du bouton ⤢ (`width: fit-content`), il tombait à zéro —
      // la légende et le bouton seuls, l'image invisible, alors que la vignette de la carte (qui
      // lui donne une taille, `RenduSVG.avecTaille`) la montrait (Patrick, 11/12/2026). Il prend
      // celle de son `viewBox`, agrandie à 1 200 px de large ; `max-width: 100%` la ramène à la page.
      var enPixels = function (nom) {
        var m = new RegExp('\\s' + nom + '\\s*=\\s*["\']\\s*([^"\']*)["\']', 'i').exec(a);
        return !!m && /^[0-9.]/.test(m[1]) && !/%\s*$/.test(m[1]);
      };
      if (!(enPixels('width') && enPixels('height'))) {
        var vb = /\sviewBox\s*=\s*["']([^"']*)["']/i.exec(a);
        var n = vb ? vb[1].trim().split(/[\s,]+/).map(Number) : [];
        if (n.length === 4 && n[2] > 0 && n[3] > 0) {
          var k = Math.max(1, 1200 / n[2]);
          a = ' width="' + Math.round(n[2] * k) + '" height="' + Math.round(n[3] * k) + '"' +
            a.replace(/\s(width|height)\s*=\s*["'][^"']*["']/gi, '');
        }
      }
      return '<svg' + a + '>';
    });
  }

  function svgReparesDansHtml(html) {
    if (html.indexOf('data:image/svg+xml') === -1) return html;
    return html.replace(/data:image\/svg\+xml;base64,([A-Za-z0-9+\/=]+)/g, function (tout, b64) {
      var svg = b64decode(b64);
      if (!svg) return tout;
      var repare = svgRepare(svg);
      return repare === svg ? tout : 'data:image/svg+xml;base64,' + b64encode(repare);
    });
  }

  // 1.7 — Les images `data:` que l'app envoie à part (`window.__okiaImages`, clé → adresse), une
  // seule fois par document : le texte ne porte que leur clé (« okia-image-embarquee:g3fa… »). Sans
  // cela, un document illustré de 2 Mo repassait en entier — envoi, analyse, marked — à chaque pause
  // de la frappe dans l'éditeur. Une clé inconnue reste telle quelle (l'image, cassée, se retire).
  function imagesRetenues(html) {
    var retenues = window.__okiaImages;
    if (!retenues || html.indexOf(ADRESSE_RETENUE + 'g') === -1) return html;
    return html.replace(/okia-image-embarquee:(g[0-9a-f]{16})/g, function (tout, cle) {
      return retenues[cle] || tout;
    });
  }

  function renderDocument(md, filename) {
    var container = document.getElementById('content');
    try {
      var doc = htmlDuDocument(md, filename);
      var header = doc.header, ner = doc.ner;
      choisirPaletteDiagrammes(doc.meta['diagram-colors']);
      container.innerHTML = doc.html;

      dedupeTitle(container, header.title);                       // remove duplicate H1
      poserCartesLiens(container);                                // un lien internet en carte (1.7)
      demanderApercusLiens(container);                            // un document du coffre en carte (1.7)
      highlightEntities(container, ner.entities, ner.subtypes);   // 6 (DOM-safe)
      attachFootnotes(container);                                 // 3c aller-retour, aperçu
      hideRedundantSecondImage(container);
      watchImages(container);                                     // 5 drop images that fail
      attachImageZoom(container);                                 // tap image → full-screen
      svgSeuls(container);                                        // un <svg> seul se centre
      poserCases(container);                                      // les cases se cochent (1.7)
      poserChamps(container);                                     // les champs de formulaire (1.7)
      poserBoutonsAgrandir(container);                           // ⤢ sur chaque objet agrandissable
      if (window.OKIA_COLORATION) window.OKIA_COLORATION.poser(container); // le code en couleurs (1.7)
      if (window.OKIA_GRAPHIQUES) window.OKIA_GRAPHIQUES.poser(container); // un tableau devient graphique
      if (window.OKIA_ENTITES_GRAPHE) window.OKIA_ENTITES_GRAPHE.poser(container); // les entités en diagramme
      clearSearch();
      applyFontScale();                                           // keep chosen size across renders
      tableauxDefilants(container);                               // un tableau trop large défile seul
      buildTOC(container);                                        // headings -> ids + TOC
      poserTableDesMatieres(container);                           // [TOC] → les titres, cliquables (1.7)
      renderLeafletMaps(container);                               // 2b interactive maps

      post('docMeta', { title: header.title });

      return renderMermaid(container, header.title).then(function () {
        post('rendered', { title: header.title });
      });
    } catch (err) {
      container.innerHTML = '<div class="callout callout-error" style="--callout-color:#ef5350">' +
        '<div class="callout-title"><span class="callout-icon">⛔</span>' +
        TXT('Erreur de rendu') + '</div>' +
        '<div class="callout-content"><pre>' + escapeHtml(String(err && err.stack || err)) +
        '</pre></div></div>';
      post('renderError', { message: String(err && err.message || err) });
      return Promise.reject(err);
    }
  }

  /* =========================================================================
     RENDER FRAGMENT — run the full transform pipeline (mermaid · leaflet ·
     callouts · wiki-links · images) into an arbitrary container. Used by the
     slideshow to render one slide at a time, identical to the reader.
     ========================================================================= */
  function renderFragment(container, md) {
    var gardes = garderBlocsDeCode(md);
    var body = transformMermaid(gardes.texte);
    body = transformLeaflet(body);
    body = transformHighlights(body);
    body = transformCallouts(body);
    body = transformWikiLinks(body);
    body = gardes.rendre(body);
    container.innerHTML = withLazyImages(marked.parse(body, { breaks: true, gfm: true }));
    renderLeafletMaps(container);
    watchImages(container);
    attachImageZoom(container);
    svgSeuls(container);
    poserBoutonsAgrandir(container);
    if (window.OKIA_COLORATION) window.OKIA_COLORATION.poser(container);
    if (window.OKIA_GRAPHIQUES) window.OKIA_GRAPHIQUES.poser(container);
    // Le diagramme des entités, vivant sur sa diapositive (Patrick, 6/12/2026), d'après ce que le
    // lecteur a gardé du document.
    if (window.OKIA_ENTITES_GRAPHE) window.OKIA_ENTITES_GRAPHE.poser(container);
    return renderMermaid(container, '');
  }

  /* =========================================================================
     FONT SIZE — scale the whole document by adjusting the root font size.
     Most typography is expressed in rem, so it scales proportionally.
     ========================================================================= */
  var BASE_FONT_PX = 17;          // must match :root font-size in style.css
  var currentFontScale = 1;

  function applyFontScale() {
    document.documentElement.style.fontSize = (BASE_FONT_PX * currentFontScale).toFixed(2) + 'px';
  }

  function setFontScale(scale) {
    if (typeof scale === 'number' && isFinite(scale) && scale > 0) {
      currentFontScale = Math.max(0.6, Math.min(2.2, scale));
      applyFontScale();
    }
    return currentFontScale;
  }

  /* =========================================================================
     THÈMES DE LECTURE (1.3) — un attribut sur <html>, que style.css lit
     L'attribut tient sur <html> et non sur le contenu : render() remplace le corps de la
     page, et le thème doit survivre à chaque nouveau document.
     ========================================================================= */
  var THEMES_LECTURE = ['okia', 'administratif', 'editorial', 'lecture', 'contraste'];
  var currentTheme = 'okia';

  // Duo : la colonne que le système garde sur un côté (caméra, heure, réseau) retenait tout
  // le texte, sur toute la hauteur. On ne contourne plus que son haut, où sont la caméra et
  // l'heure : un flottant de la taille de ce coin, en tête de page, du côté de la colonne —
  // à droite déplié, à gauche quand l'écran extérieur est tenu en paysage. (0, 0) rend la marge.
  function setBordsLibres(largeur, hauteur, cote) {
    var racine = document.documentElement;
    if (largeur > 0) {
      racine.classList.add('okia-bords-libres');
      racine.style.setProperty('--okia-coin-l', largeur + 'px');
      racine.style.setProperty('--okia-coin-h', Math.max(0, hauteur) + 'px');
      racine.style.setProperty('--okia-coin-cote', cote === 'gauche' ? 'left' : 'right');
    } else {
      racine.classList.remove('okia-bords-libres');
      racine.style.removeProperty('--okia-coin-l');
      racine.style.removeProperty('--okia-coin-h');
      racine.style.removeProperty('--okia-coin-cote');
    }
  }


  /* =========================================================================
     MODE LIVRE (Duo partiellement replié) — la page de droite est le miroir de celle de
     gauche : le document déjà rendu, traductions comprises, recopié tel quel. Les deux pages
     prennent la même largeur de texte, sans quoi la suite ne tomberait pas juste.
     ========================================================================= */
  var observateurMiroir = null, attenteMiroir = null;

  function instantane() {
    var racine = document.documentElement, contenu = document.getElementById('content');
    // Les cartes partent en coquilles stables (leur config et leur hauteur) : leurs tuiles, qui
    // arrivent sans cesse, changeaient la copie à chaque instant, et le livre se recalculait.
    var html = '';
    if (contenu) {
      var copie = contenu.cloneNode(true);
      var vraies = contenu.querySelectorAll('.okia-map[data-okia-map]');
      Array.prototype.forEach.call(copie.querySelectorAll('.okia-map[data-okia-map]'), function (el, i) {
        var coquille = document.createElement('div');
        coquille.className = 'okia-map';
        coquille.setAttribute('data-okia-map', el.getAttribute('data-okia-map'));
        var h = vraies[i] ? vraies[i].getBoundingClientRect().height : 0;
        if (h > 0) coquille.style.height = Math.round(h) + 'px';
        el.parentNode.replaceChild(coquille, el);
      });
      html = copie.innerHTML;
    }
    return {
      html: html,
      theme: racine.getAttribute('data-okia-theme') || '',
      fontSize: racine.style.fontSize || ''
    };
  }

  // N'envoie que ce qui a changé : les réductions d'images du livre, défaites puis refaites à
  // chaque calcul, reviennent au même — la page de droite n'a pas à se recharger, ni le livre à
  // se recalculer sans fin.
  var dernierMiroir = '';
  function envoyerMiroir() {
    clearTimeout(attenteMiroir);
    attenteMiroir = setTimeout(function () {
      var m = instantane(), cle = m.html + '|' + m.theme + '|' + m.fontSize;
      if (cle === dernierMiroir) return;
      dernierMiroir = cle;
      post('miroir', m);
    }, 250);
  }

  // En livre, toutes les images se chargent tout de suite : une image paresseuse, encore sans
  // hauteur, faussait les coupes de page — le livre s'arrêtait à la deuxième double page.
  function imagesImmediates(racine) {
    Array.prototype.forEach.call((racine || document).querySelectorAll('img[loading="lazy"]'),
                                 function (i) { i.loading = 'eager'; });
  }
  // Une image chargée ne change pas le HTML — la copie, dédoublonnée, ne repartait pas — mais elle
  // prend sa hauteur : les coupes de page se recalculent, sans quoi une image restait tranchée
  // en bas de page.
  var attenteRecoupe = null;
  var imageChargee = function (e) {
    if (!(e.target && e.target.tagName === 'IMG')) return;
    // Les tuiles d'une carte ne changent pas la page : sa hauteur est fixée.
    if (e.target.closest && e.target.closest('.okia-map')) return;
    envoyerMiroir();
    clearTimeout(attenteRecoupe);
    attenteRecoupe = setTimeout(function () { post('recouper', {}); }, 300);
  };

  // Gauche : envoie une copie à chaque changement du document (rendu, traduction, thème).
  function suivreMiroir(actif) {
    if (observateurMiroir) { observateurMiroir.disconnect(); observateurMiroir = null; }
    document.removeEventListener('load', imageChargee, true);
    dernierMiroir = '';
    if (!actif) return;
    imagesImmediates(document.getElementById('content'));
    document.addEventListener('load', imageChargee, true);
    observateurMiroir = new MutationObserver(function (changements) {
      // Ce qui se passe dans une carte (tuiles, marqueurs) ne change pas la page.
      // La hauteur de la carte elle-même, que le livre ajuste, change la page, elle.
      var utile = changements.some(function (m) {
        var el = m.target.nodeType === 1 ? m.target : m.target.parentElement;
        if (el && el.classList && el.classList.contains('okia-map') && m.attributeName === 'style') return true;
        return !(el && el.closest && el.closest('.okia-map'));
      });
      if (utile) envoyerMiroir();
    });
    var contenu = document.getElementById('content');
    if (contenu) observateurMiroir.observe(contenu, { childList: true, subtree: true, characterData: true,
                                                      attributes: true, attributeFilter: ['style'] });
    observateurMiroir.observe(document.documentElement,
                              { attributes: true, attributeFilter: ['data-okia-theme', 'style'] });
    envoyerMiroir();
  }

  // Droite : pose la copie.
  function poserMiroir(m) {
    var racine = document.documentElement, contenu = document.getElementById('content');
    if (!contenu || !m) return;
    contenu.innerHTML = m.html || '';
    imagesImmediates(contenu);
    // Une carte copiée n'est qu'une coquille : son fond se dessine dans un canvas que la copie ne
    // reprend pas. On la remplace par une carte neuve, de la même hauteur, avec la même config.
    Array.prototype.forEach.call(contenu.querySelectorAll('.okia-map[data-okia-map]'), function (el) {
      var neuve = document.createElement('div');
      neuve.className = 'okia-map';
      neuve.setAttribute('data-okia-map', el.getAttribute('data-okia-map'));
      neuve.style.height = el.style.height || (el.getBoundingClientRect().height + 'px');
      el.parentNode.replaceChild(neuve, el);
    });
    try { renderLeafletMaps(contenu); } catch (e) {}
    if (m.theme) racine.setAttribute('data-okia-theme', m.theme);
    else racine.removeAttribute('data-okia-theme');
    if (m.fontSize) racine.style.fontSize = m.fontSize;
  }

  // La largeur que la page donnerait d'elle-même au texte, sans la contrainte du livre.
  // cote « gauche » : mesurée sans les marges latérales du système, que la page de gauche
  // n'applique pas en mode livre.
  function largeurNaturelle(cote) {
    var racine = document.documentElement, contenu = document.getElementById('content');
    var avait = racine.classList.contains('okia-livre');
    racine.classList.remove('okia-livre');
    var classe = cote === 'droite' ? 'okia-livre-droite' : 'okia-livre-gauche';
    var avaitClasse = racine.classList.contains(classe);
    if (cote) racine.classList.add(classe);
    var l = contenu ? contenu.clientWidth : 0;
    if (avait) racine.classList.add('okia-livre');
    if (cote && !avaitClasse) racine.classList.remove(classe);
    return l;
  }

  // cote : « gauche » cale le texte contre la pliure, à droite de sa page ; « droite », à gauche.
  // Le blanc que laisse la page la plus large part vers le bord, pas au milieu du livre.
  // Duo, barre visible : la page passe sous la colonne que le système réserve et n'en garde que
  // la place des boutons de verre — px, du côté de la colonne. 0 rend la marge ordinaire.
  // cote : 'gauche' quand le Duo, tourné dans l'autre sens, range sa colonne à gauche.
  function setMargeOutils(px, cote) {
    var racine = document.documentElement;
    racine.classList.toggle('okia-marge-outils-gauche', px > 0 && cote === 'gauche');
    if (px > 0) {
      racine.classList.add('okia-marge-outils');
      racine.style.setProperty('--okia-marge-outils', px + 'px');
    } else {
      racine.classList.remove('okia-marge-outils');
      racine.style.removeProperty('--okia-marge-outils');
    }
    if (typeof window.scrollTo === 'function') window.scrollTo(0, window.scrollY);
  }

  function setLargeurLivre(px, cote) {
    var racine = document.documentElement;
    racine.classList.remove('okia-livre-gauche', 'okia-livre-droite');
    if (px > 0) {
      racine.classList.add('okia-livre', cote === 'droite' ? 'okia-livre-droite' : 'okia-livre-gauche');
      racine.style.setProperty('--okia-livre-l', px + 'px');
    } else {
      racine.classList.remove('okia-livre');
      racine.style.removeProperty('--okia-livre-l');
    }
  }

  // Les débuts de page du livre, en coordonnées du document, pour des pages de hauteur H. Le
  // moins de blanc possible en bas de page (Patrick) : une coupe ne tranche jamais une ligne ;
  // une image ou un diagramme qui ne tient pas est réduit pour remplir la place, s'il garde au
  // moins la moitié de sa taille — sinon il passe à la page suivante. Un titre ne reste jamais
  // seul en bas de page. Le blanc ne reste donc que devant un titre ou un grand visuel.
  function coupuresLivre(H) {
    var contenu = document.getElementById('content');
    if (!contenu || !(H > 0)) return [0];
    // Les réductions précédentes sont défaites, pour mesurer à neuf. Le résultat final est le
    // même d'une fois à l'autre : la copie envoyée à la page de droite ne change pas.
    Array.prototype.forEach.call(contenu.querySelectorAll('[data-okia-reduit]'), function (e) {
      if (e.classList.contains('okia-map')) e.style.height = e.getAttribute('data-okia-h0') + 'px';
      else { e.style.maxHeight = ''; e.style.width = ''; }
      e.removeAttribute('data-okia-reduit');
    });
    // Aucun élément graphique ne dépasse une page (Patrick) : une image ou un diagramme plus haut
    // qu'elle était coupé en deux. Ils se réduisent, proportions gardées, à 85 % de la page.
    // Le cadre d'un diagramme (marges, bord) compte dans la page : le dessin se réduit d'autant.
    var plafondVisuel = Math.floor(H * 0.85);
    Array.prototype.forEach.call(contenu.querySelectorAll('img, pre.mermaid svg'), function (e) {
      if (e.closest('.okia-map')) return;
      var h = e.getBoundingClientRect().height, cadre = e.closest('pre.mermaid');
      var autour = cadre ? Math.max(0, cadre.getBoundingClientRect().height - h) : 0;
      var plafond = plafondVisuel - autour;
      if (h > plafond) {
        e.style.maxHeight = plafond + 'px'; e.style.width = 'auto';
        e.setAttribute('data-okia-reduit', '1');
      }
    });
    // Une carte ne dépasse jamais une page (Patrick) : plus haute, elle était coupée entre deux
    // pages. On zoome et on se déplace dedans : moins haute, elle ne perd rien.
    Array.prototype.forEach.call(contenu.querySelectorAll('.okia-map'), function (e) {
      if (!e.hasAttribute('data-okia-h0')) e.setAttribute('data-okia-h0', Math.round(e.getBoundingClientRect().height));
      var h0 = parseFloat(e.getAttribute('data-okia-h0')) || 0, plafond = Math.floor(H * 0.8);
      // Hauteur bord compris : sans quoi le cadre de la carte dépassait de deux points la place
      // qu'on lui donnait, et elle repartait toujours à la page suivante.
      e.style.boxSizing = 'border-box';
      e.style.height = Math.min(h0, plafond) + 'px';
    });
    for (var essai = 0; essai < 60; essai++) {
      var r = calculerCoupes(contenu, H);
      if (!r.reduire) return r.coupes;
      if (r.reduire.el.classList.contains('okia-map')) {
        r.reduire.el.style.height = r.reduire.h + 'px';
      } else {
        r.reduire.el.style.maxHeight = r.reduire.h + 'px';
        r.reduire.el.style.width = 'auto';
      }
      r.reduire.el.setAttribute('data-okia-reduit', '1');
    }
    return calculerCoupes(contenu, H).coupes;
  }

  function calculerCoupes(contenu, H) {
    var sy = window.scrollY || 0, lignes = [], visuels = [], blocs = [], titres = [];
    // Le texte d'une carte (attribution, étiquettes, bulles cachées) n'est pas une ligne de la page :
    // placé dans les calques de Leaflet, parfois hors du cadre, il retenait la coupe — la carte,
    // pourtant réduite pour tenir, repartait à la page suivante. La carte compte d'un bloc.
    var marche = document.createTreeWalker(contenu, NodeFilter.SHOW_TEXT, {
      acceptNode: function (t) {
        var p = t.parentElement;
        return p && p.closest('.okia-map') ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT;
      }
    }), r = document.createRange(), n;
    while ((n = marche.nextNode())) {
      if (!n.nodeValue.trim()) continue;
      r.selectNodeContents(n);
      var rs = r.getClientRects();
      for (var i = 0; i < rs.length; i++) if (rs[i].height > 0) lignes.push([rs[i].top + sy, rs[i].bottom + sy]);
    }
    function boite(e) { var b = e.getBoundingClientRect(); return [b.top + sy, b.bottom + sy, e]; }
    // Une carte se réduit aussi pour remplir le bas d'une page, comme une image.
    Array.prototype.forEach.call(contenu.querySelectorAll('img, pre.mermaid svg, .okia-map'), function (e) {
      if (e.tagName === 'IMG' && e.closest('.okia-map')) return;   // les marqueurs de la carte
      var b = boite(e); if (!(b[1] - b[0] > 0)) return;
      // Sous le dessin d'un diagramme, le bas de son cadre : réduit sans lui, le dessin tenait
      // mais le cadre débordait, et le diagramme partait à la page suivante, son titre seul.
      var cadre = e.tagName !== 'IMG' && e.closest ? e.closest('pre.mermaid') : null;
      b.push(cadre ? Math.max(0, cadre.getBoundingClientRect().bottom + sy - b[1]) : 0);
      visuels.push(b);
    });
    // Le cadre d'un diagramme compte aussi : sans lui, la coupe tombait entre le cadre et le dessin.
    // La pastille plein écran déborde au-dessus de son cadre : la coupe ne la tranche pas non plus.
    // Les tuiles de fornews non plus (Patrick) : le contrôle qualité et la frise passent entiers à
    // la page suivante ; s'ils sont trop hauts, chacune de leurs tuiles reste au moins entière —
    // un chiffre, une échéance de l'agenda. De même le bandeau, une échéance lointaine, une
    // coupure de presse et la rangée des médias.
    Array.prototype.forEach.call(contenu.querySelectorAll('.okia-map, tr, pre, hr, .okia-agrandir, ' +
        '.fornews-controle, .fornews-frise, .fornews-chiffre, .fornews-echeance, [data-chiffre], [data-barre], ' +
        '.fornews-bandeau, .fornews-horizon, [data-coupure], .fornews-medias'), function (e) {
      var b = boite(e); if (b[1] - b[0] > 0) blocs.push(b);
    });
    // Un titre reste sur la page de l'élément graphique qui le suit (Patrick) : on retient le haut
    // de ce graphique, s'il y en a un juste après le titre.
    var GRAPHIQUE = '.okia-map, pre, table, img, .okia-agrandissable, .fornews-frise, .fornews-deroule, ' +
      '.fornews-agenda, .fornews-chiffres, .fornews-controle';
    // Ce qui a l'allure d'une carte reste entier (Patrick : les cartes « Dans cette édition » de
    // fornews, en styles en ligne et sans classe, se coupaient entre deux pages) : les éléments
    // d'une grille ou d'une rangée, et tout encadré qui a un fond ou un bord. Trop haut pour une
    // page, il se coupe quand même entre deux lignes (règle 2, plus bas).
    Array.prototype.forEach.call(contenu.querySelectorAll('div, section, figure, aside, li'), function (e) {
      if (e.closest('.okia-map')) return;
      var parent = e.parentElement, cp = parent ? getComputedStyle(parent) : null;
      var dansGrille = cp && /grid|flex/.test(cp.display);
      var cs = getComputedStyle(e);
      var fond = cs.backgroundColor && !/rgba\(0, 0, 0, 0\)|transparent/.test(cs.backgroundColor);
      var bord = parseFloat(cs.borderTopWidth) > 0 || parseFloat(cs.borderLeftWidth) > 0;
      if (!dansGrille && !fond && !bord) return;
      var b = boite(e); if (b[1] - b[0] > 0) blocs.push(b);
    });
    Array.prototype.forEach.call(contenu.querySelectorAll('h1, h2, h3, h4'), function (e) {
      var b = boite(e); if (!(b[1] - b[0] > 0)) return;
      var suivant = e.nextElementSibling;
      while (suivant && !suivant.textContent.trim() && !suivant.querySelector('img, svg, canvas') &&
             !suivant.matches(GRAPHIQUE)) suivant = suivant.nextElementSibling;
      var bg = suivant && (suivant.matches(GRAPHIQUE) || suivant.querySelector(GRAPHIQUE)) ? boite(suivant) : null;
      b.push(bg ? bg[0] : null, bg ? bg[1] : null);
      titres.push(b);
    });
    var cs = getComputedStyle(contenu);
    var ligne = parseFloat(cs.lineHeight) || (parseFloat(cs.fontSize) || 17) * 1.6;
    // Un bloc qui suit de près un titre partira avec lui : il ne tiendra sur la page suivante que
    // si titre et bloc y tiennent ensemble. Sinon, inutile de le pousser — la page suivante ne
    // garderait qu'un titre, et celle-ci un grand blanc (Patrick) : il se coupe entre ses lignes.
    blocs.forEach(function (bl) {
      bl.ancre = bl[0];
      for (var t = 0; t < titres.length; t++) {
        if (titres[t][1] <= bl[0] + 1 && bl[0] - titres[t][1] < ligne * 2) bl.ancre = Math.min(bl.ancre, titres[t][0]);
      }
    });
    var boites = lignes.concat(visuels, blocs);
    // Jusqu'au dernier mot, pas jusqu'au bas du document : le blanc ajouté sous le texte pour
    // laisser défiler la dernière page aurait fait des pages vides. Ni jusqu'au bas du contenu :
    // sa marge du bas faisait parfois une dernière page de gauche toute blanche (Patrick).
    var total = 0;
    for (var f = 0; f < boites.length; f++) if (boites[f][1] > total) total = boites[f][1];
    if (!(total > 0)) total = finDuTexte(contenu);
    // La page [a, b] ne contient-elle que des lignes de titre ?
    function titreSeul(a, b) {
      var vu = false;
      for (var i = 0; i < lignes.length; i++) {
        var l = lignes[i];
        if (l[0] < a - 0.5 || l[0] >= b - 0.5) continue;
        var dansTitre = false;
        for (var t = 0; t < titres.length; t++) if (l[0] >= titres[t][0] - 1 && l[1] <= titres[t][1] + 1) { dansTitre = true; break; }
        if (!dansTitre) return false;
        vu = true;
      }
      for (var v = 0; v < visuels.length; v++) if (visuels[v][0] >= a - 0.5 && visuels[v][0] < b - 0.5) return false;
      return vu;
    }
    var coupes = [0], debut = 0;
    while (debut + H < total && coupes.length < 5000) {
      var cible = debut + H, coupe = cible;
      // 1. Un visuel à cheval sur la coupe : réduit pour tenir, s'il en garde au moins la moitié.
      for (var v = 0; v < visuels.length; v++) {
        var dessous = visuels[v][3] || 0;
        var t = visuels[v][0], b = visuels[v][1], h = b - t, reste = cible - t - 8 - dessous;
        var plancher = visuels[v][2].classList && visuels[v][2].classList.contains('okia-map') ? 200 : 90;
        if (t >= debut && t < cible - 0.5 && b + dessous > cible + 0.5 && reste >= h * 0.5 && reste >= plancher) {
          return { reduire: { el: visuels[v][2], h: Math.floor(reste) } };
        }
      }
      // 2. Rien n'est tranché : la coupe remonte au-dessus de ce qui la chevauche.
      var bouge = true;
      while (bouge) {
        bouge = false;
        for (var j = 0; j < boites.length; j++) {
          var bt = boites[j][0], bb = boites[j][1], ancre = boites[j].ancre != null ? boites[j].ancre : bt;
          if (bt < coupe - 0.5 && bb > coupe + 0.5 && (bb - bt) < H * 0.9 && (bb - ancre) < H * 0.9) { coupe = bt; bouge = true; }
        }
      }
      // 3. Un titre suivi de moins de deux lignes passe à la page suivante.
      bouge = true;
      while (bouge) {
        bouge = false;
        for (var k = 0; k < titres.length; k++) {
          var tt = titres[k][0], tb = titres[k][1], g = titres[k][3], gb = titres[k][4];
          if (tt > debut + H * 0.3 && tt < coupe - 0.5 && tb + ligne * 2 > coupe) { coupe = tt; bouge = true; }
          // Son graphique passe à la page suivante : le titre le suit — s'ils y tiennent ensemble.
          else if (g != null && tt > debut + ligne && tt < coupe - 0.5 && g >= coupe - 0.5 &&
                   (gb == null || gb - tt <= H)) { coupe = tt; bouge = true; }
        }
      }
      // Repli : seule une page qui resterait vide coupe ce qui la chevauche. Avant, une coupe remontée
      // dans le premier tiers de la page retombait sur la cible — et tranchait un graphique.
      if (coupe <= debut + ligne) coupe = cible;
      // 4. Jamais une page qui ne garderait qu'un titre (Patrick) : la coupe redescend vers la
      // cible, en ne respectant plus que les lignes et les visuels — un bloc s'y coupe.
      if (titreSeul(debut, coupe)) {
        coupe = cible;
        var simples = lignes.concat(visuels);
        bouge = true;
        while (bouge) {
          bouge = false;
          for (var q = 0; q < simples.length; q++) {
            if (simples[q][0] < coupe - 0.5 && simples[q][1] > coupe + 0.5 && simples[q][0] > debut + ligne) { coupe = simples[q][0]; bouge = true; }
          }
        }
      }
      coupes.push(Math.floor(coupe));
      debut = coupe;
    }
    return { coupes: coupes };
  }

  // Cache ce qui dépasse la page : le haut de la page suivante, sous la dernière ligne entière.
  // haut, marge : la page commence à `haut`, sous une bande de `marge` points (Patrick : un peu
  // d'air en haut de page). Tout ce qui est au-dessus est caché, et pas seulement la bande : sur
  // iPad, la barre de l'heure reste affichée, et la fin de la page précédente se lisait dessous.
  // sansSeparateur : la page d'à côté en porte déjà un — jamais deux à la suite (Patrick).
  // Le bas du dernier contenu visible, en coordonnées du document : sans la marge du bas du
  // conteneur, ni le blanc qu'on ajoute dessous pour laisser défiler la dernière page.
  function finDuTexte(contenu) {
    var r = document.createRange();
    r.selectNodeContents(contenu);
    var b = r.getBoundingClientRect();
    return (b.height > 0 ? b.bottom : contenu.getBoundingClientRect().bottom) + (window.scrollY || 0);
  }

  function cacheLivre(depuis, H, haut, marge, sansSeparateur) {
    var c = document.getElementById('okia-cache-livre'), t = document.getElementById('okia-cache-haut');
    if (depuis == null) {
      if (c) c.remove(); if (t) t.remove();
      // Hors du livre, cartes et images reprennent leur taille de lecture.
      var tout = document.getElementById('content');
      if (tout) {
        Array.prototype.forEach.call(tout.querySelectorAll('[data-okia-reduit]'), function (e) {
          e.style.maxHeight = ''; e.style.width = ''; e.removeAttribute('data-okia-reduit');
        });
        Array.prototype.forEach.call(tout.querySelectorAll('.okia-map[data-okia-h0]'), function (e) {
          e.style.height = e.getAttribute('data-okia-h0') + 'px'; e.removeAttribute('data-okia-h0');
        });
      }
      return;
    }
    if (haut > 0 && marge > 0) {
      if (!t) { t = document.createElement('div'); t.id = 'okia-cache-haut'; document.body.appendChild(t); }
      var dessus = Math.max(0, haut - marge - 300);
      t.style.cssText = 'position:absolute;left:0;right:0;top:' + dessus + 'px;height:' + (haut - dessus) +
        'px;background:var(--bg);z-index:2147483000;';
    } else if (t) { t.remove(); }
    var contenu = document.getElementById('content');
    // Dernière page : pas de page suivante à cacher, mais le blanc après le texte peut recevoir
    // un séparateur comme les autres.
    var blanc = null;
    if (depuis < 0) {
      if (!contenu || !(haut >= 0)) { if (c) c.remove(); return; }
      depuis = Math.ceil(finDuTexte(contenu));
      // Une page toute blanche, après la fin du texte : son séparateur va au milieu de la page,
      // et non au milieu du blanc compté depuis le dernier mot, qui le faisait monter en haut.
      if (depuis <= haut) { depuis = haut; blanc = H; }
    }
    if (!c) { c = document.createElement('div'); c.id = 'okia-cache-livre'; document.body.appendChild(c); }
    // Au-dessus de tout, et opaque au toucher : une carte de la page suivante, cachée dessous,
    // attrapait sinon le doigt (ses commandes passent au-dessus d'un z-index ordinaire), et la
    // page ne tournait plus.
    c.style.cssText = 'position:absolute;left:0;right:0;top:' + depuis + 'px;height:' + (H + 60) +
      'px;background:var(--bg);z-index:2147483000;';
    poserSeparateur(c, contenu, depuis, haut >= 0 && !sansSeparateur ? (blanc != null ? blanc : haut + H - depuis) : 0, haut);
  }

  /* Un blanc en bas de page — avant un titre ou un grand visuel qui passe à la page suivante —
     reçoit un séparateur de typographe, centré dans le blanc et sur la colonne de texte
     (Patrick) : astérisques espacées, astérisme, feuille aldine ou filet orné. Le choix est au
     hasard, mais tenu par la position de la page : il ne change pas à chaque nouveau calcul. */
  var SEPARATEURS = [
    '<span class="okia-sep-dinkus">*&#8195;*&#8195;*</span>',
    '<span class="okia-sep-asterisme">&#8258;</span>',
    '<span class="okia-sep-hedera">&#10086;</span>',
    '<svg class="okia-sep-filet" viewBox="0 0 240 20" width="240" height="20" aria-hidden="true">' +
      '<line x1="0" y1="10" x2="96" y2="10" stroke="currentColor" stroke-width="1.4"/>' +
      '<circle cx="96" cy="10" r="2.6" class="okia-sep-encre"/>' +
      '<rect x="111" y="1" width="18" height="18" transform="rotate(45 120 10)" class="okia-sep-encre"/>' +
      '<circle cx="144" cy="10" r="2.6" class="okia-sep-encre"/>' +
      '<line x1="144" y1="10" x2="240" y2="10" stroke="currentColor" stroke-width="1.4"/></svg>'
  ];
  var BLANC_POUR_SEPARATEUR = 140;

  function poserSeparateur(c, contenu, depuis, blanc, graine) {
    c.innerHTML = '';
    if (!(blanc >= BLANC_POUR_SEPARATEUR)) return;
    var n = Math.abs(Math.round(graine || 0));
    var i = ((n * 2654435761) >>> 0) % SEPARATEURS.length;
    // Centré sur la colonne de texte, qui n'occupe pas toujours toute la page (pliure, thème).
    var colonne = contenu && (contenu.querySelector('.markdown-body') || contenu);
    var r = colonne ? colonne.getBoundingClientRect() : null;
    var gauche = r ? r.left : 0, largeur = r ? r.width : window.innerWidth;
    var s = document.createElement('div');
    s.className = 'okia-separateur';
    s.style.cssText = 'left:' + gauche + 'px;width:' + largeur + 'px;top:0;height:' + blanc + 'px;';
    s.innerHTML = SEPARATEURS[i];
    c.appendChild(s);
  }

  // Plein écran natif d'une carte : la page ne montre qu'elle, sur toute la hauteur.
  function carteSeule(b64) {
    var c = document.getElementById('content');
    if (!c) return;
    // La carte des entités se redessine chaque fois que Wikidata situe un lieu de plus : la vue
    // choisie à la main (zoom, déplacement) est gardée. Sans quoi le cadrage sur tous les
    // marqueurs la reprenait quelques secondes plus tard (Patrick, 30/10/2026).
    var avant = c.querySelector('.okia-map'), vue = null;
    if (avant && avant._okiaVueChoisie && avant._leafletMap) {
      try { vue = { centre: avant._leafletMap.getCenter(), zoom: avant._leafletMap.getZoom() }; } catch (e) {}
    }
    document.documentElement.classList.add('okia-carte-seule');
    c.innerHTML = '<div class="okia-map" data-okia-map="' + b64 + '"></div>';
    renderLeafletMaps(c);
    var el = c.querySelector('.okia-map');
    if (!el) return;
    if (vue && el._leafletMap) {
      el._leafletMap.setView(vue.centre, vue.zoom, { animate: false });
      el._okiaVueChoisie = true;
    }
    // Un geste sur la carte (pincement, molette, glisser, boutons + et −) : la vue est à l'utilisateur.
    ['pointerdown', 'touchstart', 'wheel', 'keydown'].forEach(function (t) {
      el.addEventListener(t, function () { el._okiaVueChoisie = true; }, { passive: true });
    });
  }

  function setTheme(key) {
    if (THEMES_LECTURE.indexOf(key) === -1) key = 'okia';
    currentTheme = key;
    // « okia » ne pose pas d'attribut : c'est la charte des jetons de :root, et une page sans
    // thème choisi doit rester exactement celle d'avant la 1.3.
    if (key === 'okia') document.documentElement.removeAttribute('data-okia-theme');
    else document.documentElement.setAttribute('data-okia-theme', key);
    return currentTheme;
  }

  /* =========================================================================
     TABLE OF CONTENTS — assign ids to headings, post the outline to native
     ========================================================================= */
  function slugify(text) {
    return text.toLowerCase()
      .normalize('NFD').replace(/[̀-ͯ]/g, '')
      .replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '') || 'section';
  }

  function buildTOC(container) {
    var heads = container.querySelectorAll('h1, h2, h3, h4, h5, h6');
    var items = [], used = {};
    heads.forEach(function (h) {
      if (h.offsetParent === null && h.getClientRects().length === 0) { /* hidden */ }
      var base = 'h-' + slugify(h.textContent);
      var slug = base;
      while (used[slug]) { used[base] = (used[base] || 1) + 1; slug = base + '-' + used[base]; }
      used[slug] = 1;
      h.id = slug;
      items.push({ id: slug, level: parseInt(h.tagName.slice(1), 10), text: h.textContent.trim() });
    });
    post('toc', { items: items });
  }

  function scrollToHeading(id) {
    // Un lien mdviewer://…#section (1.6) écrit l'ancre comme il veut : « h-chiffres-cles »,
    // « chiffres-cles », ou le titre lui-même.
    var brut = String(id || '');
    try { brut = decodeURIComponent(brut); } catch (e) { /* tel quel */ }
    var el = document.getElementById(brut) || document.getElementById('h-' + brut) ||
             document.getElementById('h-' + slugify(brut));
    if (el) el.scrollIntoView({ behavior: 'smooth', block: 'start' });
  }

  /* =========================================================================
     TABLE DES MATIÈRES DANS LE DOCUMENT (1.7) — Patrick, 13/12/2026 : « est-ce qu'on a prévu le code
     markdown pour la table des matières ? », « si je clique sur l'élément de la TM cela pointe sur le
     chapitre ? », « doit faire pour 1.7 ».
     Aucune norme : on lit les marqueurs les plus répandus, seuls sur leur ligne, hors du code —
     `[TOC]` (Python-Markdown, Typora, MacDown, Markdown Here), `[[_TOC_]]` (GitLab, Azure DevOps),
     `[[TOC]]` et `${toc}`. Le fichier reste lisible ailleurs ; ici, la liste des titres qui suivent
     le titre du document, chacun un lien vers son chapitre.
     ========================================================================= */
  var TDM_MARQUEUR = /^[ \t]{0,3}(?:\[toc\]|\[\[_?toc_?\]\]|\$\{toc\})[ \t]*$/gim;
  var TDM_TITRE = { fr: 'Table des matières', en: 'Contents', de: 'Inhalt', es: 'Índice', it: 'Indice',
    ja: '目次', ko: '목차', 'zh-Hans': '目录', 'pt-BR': 'Sumário', nl: 'Inhoud', ru: 'Содержание',
    uk: 'Зміст', tr: 'İçindekiler', vi: 'Mục lục', hi: 'विषय-सूची' };

  function transformTableDesMatieres(md, langue) {
    if (!/toc/i.test(md)) return md;
    var titre = TDM_TITRE[langue] || TDM_TITRE[LANG] || TDM_TITRE.en;
    return md.replace(TDM_MARQUEUR, function () {
      return '\n<nav class="okia-tdm" aria-label="' + escapeHtml(titre) + '"><p class="okia-tdm-titre">' +
        escapeHtml(titre) + '</p></nav>\n';
    });
  }

  /* 1.7 — Une carte de lien (« Insérer › Lien internet… », `LienWeb.markdown`) : une citation qui
     commence par la vignette liée (facultative), puis le titre en gras et lié, le site en italique, et
     le résumé. Le lecteur la pose en carte ; ailleurs, elle reste une citation lisible. */
  function seulEnfant(p, tag) {
    var el = null, ok = true;
    Array.prototype.forEach.call(p.childNodes, function (n) {
      if (n.nodeType === 3) { if (n.textContent.trim()) ok = false; return; }
      if (n.nodeType !== 1) return;
      if (el || n.tagName !== tag) { if (!(el && n.tagName === 'BR')) ok = false; return; }
      el = n;
    });
    return ok ? el : null;
  }

  function poserCartesLiens(container) {
    container.querySelectorAll('blockquote').forEach(function (bq) {
      var p = bq.firstElementChild, vignette = null;
      if (!p || p.tagName !== 'P') return;
      var lienImage = seulEnfant(p, 'A');
      if (lienImage && lienImage.querySelector('img') && !lienImage.textContent.trim()) {
        vignette = p;
        p = p.nextElementSibling;
        if (!p || p.tagName !== 'P') return;
      }
      var gras = p.firstElementChild;
      if (!gras || gras.tagName !== 'STRONG' || (p.firstChild !== gras && p.firstChild.textContent.trim())) return;
      var a = gras.querySelector('a');
      // 1.7 : une carte de lien vers un document du coffre (mdviewer://coffre/…) aussi.
      if (!a || gras.children.length !== 1 || !/^(https?:|mdviewer:\/\/coffre\/)/i.test(a.getAttribute('href') || '')) return;
      if (vignette && lienImage.getAttribute('href') !== a.getAttribute('href')) return;
      bq.classList.add('okia-lien');
      p.classList.add('okia-lien-titre');
      // Une adresse web : son code QR, dans le lecteur (pas dans l'aperçu de l'éditeur).
      if (!window.okiaEdition && /^https?:/i.test(a.getAttribute('href') || '') && !bq.querySelector(':scope > .okia-lien-qr')) {
        bq.classList.add('okia-lien-avec-qr');
        bq.appendChild(boutonCodeQR());
      }
      var site = p.querySelector('em');
      if (site) {
        site.classList.add('okia-lien-site');
        // Un compte Mastodon (« @nom@serveur ») n'est pas une adresse e-mail : pas de lien mailto.
        Array.prototype.forEach.call(site.querySelectorAll('a[href^="mailto:"]'), function (m) {
          m.replaceWith(document.createTextNode(m.textContent));
        });
      }
      // L'icône du site (sa favicon), devant son nom.
      var icone = p.querySelector('img');
      if (icone) icone.classList.add('okia-lien-icone');
      // Une vidéo : un bouton de lecture sur la vignette (le lien ouvre la vidéo chez son service).
      if (/^https?:\/\/(www\.|m\.|music\.)?(youtube\.com|youtu\.be|youtube-nocookie\.com|vimeo\.com)\//i.test(a.getAttribute('href'))) {
        bq.classList.add('okia-lien-video');
      }
      // Un album, un titre ou un épisode qui joue dans md Viewer (Apple Music, Spotify, Deezer, TIDAL) :
      // le même bouton de lecture.
      if (/^https?:\/\/(music\.apple\.com|open\.spotify\.com\/(intl-[a-z-]+\/)?(album|track|playlist|artist|episode|show)\/|(www\.)?deezer\.com\/([a-z]{2}\/)?(album|track|playlist)\/|(listen\.)?tidal\.com\/(browse\/)?(album|track|playlist)\/)/i.test(a.getAttribute('href'))) {
        bq.classList.add('okia-lien-video', 'okia-lien-musique');
      }
      // Un épisode : le lien vers son fichier audio devient un lecteur dans la carte.
      Array.prototype.forEach.call(bq.querySelectorAll(':scope > p > a[href]'), function (l) {
        var h = l.getAttribute('href') || '';
        if (!/^https?:\/\/[^\s]+\.(mp3|m4a|aac|ogg|oga|opus|wav)([?#]|$)/i.test(h)) return;
        var para = l.parentNode;
        if (para === p || para === vignette) return;
        var lecteur = document.createElement('audio');
        lecteur.controls = true;
        lecteur.preload = 'none';
        lecteur.src = h;
        lecteur.setAttribute('aria-label', l.textContent.replace(/^\W+/, '').trim());
        para.classList.add('okia-lien-audio');
        para.textContent = '';
        para.appendChild(lecteur);
        bq.classList.add('okia-lien-podcast');
      });
      if (vignette) {
        bq.classList.add('okia-lien-avec-vignette');
        vignette.classList.add('okia-lien-vignette');
        var img = vignette.querySelector('img');
        // Une vignette qui ne se charge plus : la carte reste, sans elle.
        img.addEventListener('error', function () {
          bq.classList.remove('okia-lien-avec-vignette');
          vignette.remove();
        });
      }
    });
    grouperCartesLiens(container);
    poserCodesQRLiens(container);
  }

  /* 1.7 — Le petit code QR dans chaque carte de lien, si l'option du lecteur le demande (menu Aa,
     « Codes QR des liens dans la page » ; Patrick, 14/12/2026 : « aussi en petit sur le document si
     demandé dans les options »). L'app dessine les codes (message `codesQRLiens`, réponse
     `recevoirCodesQR`) ; ils restent pour les rendus suivants. Imprimés avec la page. */
  var codesQR = {};
  function poserCodesQRLiens(container) {
    if (!window.okiaQRLiens || window.okiaEdition) return;
    var manquants = [];
    container.querySelectorAll('blockquote.okia-lien-avec-qr').forEach(function (bq) {
      var a = bq.querySelector('.okia-lien-titre a');
      if (!a) return;
      if (codesQR[a.href]) mettreCodeQR(bq, codesQR[a.href]);
      else if (manquants.indexOf(a.href) === -1) manquants.push(a.href);
    });
    if (manquants.length) post('codesQRLiens', { liens: manquants.slice(0, 80) });
  }
  function mettreCodeQR(bq, src) {
    if (bq.querySelector(':scope > .okia-lien-qr-image')) return;
    var img = document.createElement('img');
    img.className = 'okia-lien-qr-image';
    img.src = src;
    img.alt = TXT('Code QR du lien');
    bq.appendChild(img);
    bq.classList.add('okia-lien-avec-qr-image');
  }
  function recevoirCodesQR(donnees) {
    Object.keys(donnees || {}).forEach(function (h) { if (donnees[h]) codesQR[h] = donnees[h]; });
    var container = document.getElementById('content');
    if (container) poserCodesQRLiens(container);
  }
  function basculerCodesQR(actif) {
    window.okiaQRLiens = !!actif;
    var container = document.getElementById('content');
    if (!container) return;
    if (actif) { poserCodesQRLiens(container); return; }
    Array.prototype.forEach.call(container.querySelectorAll('.okia-lien-qr-image'), function (img) {
      if (img.parentNode) img.parentNode.classList.remove('okia-lien-avec-qr-image');
      img.remove();
    });
  }

  // Plusieurs cartes qui se suivent : une liste, une ligne par lien — vignette carrée, site,
  // titre, début du résumé (Patrick, 13/12/2026 : « une idée de présentation pour les urls »).
  // Une carte seule reste une carte.
  function grouperCartesLiens(container) {
    container.querySelectorAll('blockquote.okia-lien').forEach(function (bq) {
      if (bq.parentNode && bq.parentNode.classList && bq.parentNode.classList.contains('okia-liens')) return;
      var suite = [bq], n = bq.nextElementSibling;
      while (n && n.tagName === 'BLOCKQUOTE' && n.classList.contains('okia-lien')) { suite.push(n); n = n.nextElementSibling; }
      if (suite.length < 2) return;
      var liste = document.createElement('div');
      liste.className = 'okia-liens';
      bq.parentNode.insertBefore(liste, bq);
      suite.forEach(function (c) {
        c.classList.add('okia-lien-ligne');
        liste.appendChild(c);
        var img = c.querySelector('.okia-lien-vignette img');
        if (!img) return;
        if (img.complete && img.naturalWidth) cadrerVignetteLigne(img);
        else img.addEventListener('load', function () { cadrerVignetteLigne(img); });
      });
    });
  }

  /* 1.7 — Les liens vers un document du coffre (Patrick, 14/12/2026 : « On pourrait afficher la
     vignette du document », puis « A + B »). A : un lien seul dans son paragraphe devient une carte
     (vignette, titre, dossier, premières lignes) ; le fichier garde un lien simple. B : à la souris,
     l'aperçu du document au survol d'un lien pris dans le texte ; au doigt, l'appui long montre la
     même carte (l'app, `MarkdownWebView`). L'app donne les aperçus (message `apercusLiens`, réponse
     `poserApercusLiens`) ; ils restent pour les rendus suivants (l'aperçu de l'éditeur). */
  var apercusCoffre = {};               // lien → { titre, site, extrait, image }, ou null (introuvable)
  var RE_LIEN_COFFRE = /^mdviewer:\/\/coffre\//i;

  function liensCoffreDuTexte(container) {
    return Array.prototype.filter.call(container.querySelectorAll('a[href]'), function (a) {
      return RE_LIEN_COFFRE.test(a.getAttribute('href') || '') && !a.closest('blockquote.okia-lien, #okia-cite-par');
    });
  }

  function demanderApercusLiens(container) {
    var liens = liensCoffreDuTexte(container);
    if (!liens.length) return;
    ecouterSurvolCoffre();
    var manquants = [];
    liens.forEach(function (a) {
      var h = a.getAttribute('href');
      if (!(h in apercusCoffre) && manquants.indexOf(h) === -1) manquants.push(h);
    });
    poserCartesCoffre(container);
    if (manquants.length) post('apercusLiens', { liens: manquants.slice(0, 60) });
  }

  /* Les premières lignes d'un document du coffre, mises en page comme sur sa vignette d'accueil
     (Patrick, 14/12/2026 : « On doit mettre en page le markdown dans les vignettes ») : une ligne
     par élément, le Markdown en ligne rendu (gras, italique, code, cases), un titre en gras, un
     bloc de code en chasse fixe. */
  function formaterExtrait(texte) {
    var sortie = [], code = null;
    var fermer = function () {
      if (code) sortie.push('<span class="okia-extrait-code">' + code.join('<br>') + '</span>');
      code = null;
    };
    String(texte || '').split('\n').forEach(function (l) {
      if (/^\s*(```|~~~)/.test(l)) { if (code) fermer(); else code = []; return; }
      if (code) { code.push(escapeHtml(l).replace(/^ +/, function (e) { return e.replace(/ /g, '&nbsp;'); }) || '&nbsp;'); return; }
      var retrait = l.match(/^\s*/)[0].length, corps = l.trim();
      if (!corps) return;
      corps = corps.replace(/^\[ \] /, '☐ ').replace(/^\[[xX]\] /, '☑ ');
      var titre = /^#{1,6}\s+/.test(corps);
      if (titre) corps = corps.replace(/^#{1,6}\s+/, '');
      var html;
      try { html = window.marked && marked.parseInline ? marked.parseInline(corps) : escapeHtml(corps); }
      catch (e) { html = escapeHtml(corps); }
      if (titre) html = '<strong>' + html + '</strong>';
      sortie.push(new Array(retrait + 1).join('&nbsp;') + html);
    });
    fermer();
    return sortie.join('<br>');
  }

  function poserApercusLiens(donnees) {
    Object.keys(donnees || {}).forEach(function (h) { apercusCoffre[h] = donnees[h]; });
    var container = document.getElementById('content');
    if (container) poserCartesCoffre(container);
  }

  function poserCartesCoffre(container) {
    var posees = false;
    liensCoffreDuTexte(container).forEach(function (a) {
      var p = a.parentNode, h = a.getAttribute('href'), d = apercusCoffre[h];
      if (!d || !p || p.tagName !== 'P' || p.closest('li, blockquote, table, .okia-tdm')) return;
      // Seul dans son paragraphe : rien d'autre que lui, ni texte ni autre lien.
      if (p.textContent.trim() !== a.textContent.trim() || p.querySelectorAll('a, img').length !== 1) return;
      var texte = a.textContent.trim();
      var titre = texte && !RE_LIEN_COFFRE.test(texte) ? texte : d.titre;
      var bq = document.createElement('blockquote');
      bq.className = 'okia-lien okia-lien-coffre okia-lien-avec-vignette';
      var pv = document.createElement('p'), av = document.createElement('a');
      pv.className = 'okia-lien-vignette';
      av.href = h;
      if (d.image) {
        var img = document.createElement('img');
        img.src = d.image;
        img.alt = titre;
        av.appendChild(img);
      } else {
        // Sans image, la vignette d'accueil : le document sur papier, son Markdown rendu.
        var papier = document.createElement('div'), pt0 = document.createElement('div'), pl = document.createElement('div');
        papier.className = 'okia-lien-papier';
        pt0.className = 'okia-lien-papier-titre';
        pt0.textContent = d.titre || titre;
        pl.innerHTML = formaterExtrait(d.extrait);
        papier.appendChild(pt0);
        papier.appendChild(pl);
        av.appendChild(papier);
      }
      pv.appendChild(av);
      bq.appendChild(pv);
      var pt = document.createElement('p'), st = document.createElement('strong'), at = document.createElement('a');
      pt.className = 'okia-lien-titre';
      at.href = h;
      at.textContent = titre;
      st.appendChild(at);
      pt.appendChild(st);
      pt.appendChild(document.createElement('br'));
      var em = document.createElement('em');
      em.className = 'okia-lien-site';
      em.textContent = d.site || '';
      pt.appendChild(em);
      bq.appendChild(pt);
      if (d.extrait && d.image) {
        var pe = document.createElement('p');
        pe.className = 'okia-lien-extrait';
        pe.innerHTML = formaterExtrait(d.extrait);
        bq.appendChild(pe);
      }
      p.parentNode.replaceChild(bq, p);
      posees = true;
    });
    if (posees) grouperCartesLiens(container);
  }

  var apercuCoffre = null, survolCoffreMinuteur = null, survolCoffreEcoute = false;
  function fermerApercuCoffre() {
    if (apercuCoffre) { apercuCoffre.remove(); apercuCoffre = null; }
  }

  function montrerApercuCoffre(a) {
    var d = apercusCoffre[a.getAttribute('href')];
    if (!d || !a.isConnected) return;
    fermerApercuCoffre();
    var boite = document.createElement('div');
    boite.className = 'fn-apercu okia-coffre-apercu';
    if (d.image) {
      var img = document.createElement('img');
      img.src = d.image;
      img.alt = '';
      boite.appendChild(img);
    }
    [['okia-coffre-apercu-titre', d.titre], ['okia-coffre-apercu-site', d.site], ['okia-coffre-apercu-extrait', d.extrait]]
      .forEach(function (x) {
        if (!x[1]) return;
        var e = document.createElement('div');
        e.className = x[0];
        if (x[0] === 'okia-coffre-apercu-extrait') e.innerHTML = formaterExtrait(x[1]);
        else e.textContent = x[1];
        boite.appendChild(e);
      });
    boite.addEventListener('mouseenter', function () { clearTimeout(survolCoffreMinuteur); });
    boite.addEventListener('mouseleave', function () { survolCoffreMinuteur = setTimeout(fermerApercuCoffre, 200); });
    document.body.appendChild(boite);
    var r = a.getBoundingClientRect(), b = boite.getBoundingClientRect();
    var gauche = Math.max(12, Math.min(r.left - 24, window.innerWidth - b.width - 12));
    var haut = r.bottom + 8;
    if (haut + b.height > window.innerHeight - 12 && r.top - b.height - 8 > 12) haut = r.top - b.height - 8;
    boite.style.left = (gauche + window.scrollX) + 'px';
    boite.style.top = (haut + window.scrollY) + 'px';
    apercuCoffre = boite;
  }

  function ecouterSurvolCoffre() {
    if (survolCoffreEcoute) return;
    if (!(window.matchMedia && window.matchMedia('(hover: hover) and (pointer: fine)').matches)) return;
    survolCoffreEcoute = true;
    var lienSous = function (e) {
      var a = e.target.closest && e.target.closest('a[href]');
      return a && RE_LIEN_COFFRE.test(a.getAttribute('href') || '') && !a.closest('blockquote.okia-lien, #okia-cite-par') ? a : null;
    };
    document.addEventListener('mouseover', function (e) {
      var a = lienSous(e);
      if (!a) return;
      clearTimeout(survolCoffreMinuteur);
      survolCoffreMinuteur = setTimeout(function () { montrerApercuCoffre(a); }, 350);
    });
    document.addEventListener('mouseout', function (e) {
      if (!lienSous(e)) return;
      clearTimeout(survolCoffreMinuteur);
      survolCoffreMinuteur = setTimeout(fermerApercuCoffre, 200);
    });
    document.addEventListener('click', fermerApercuCoffre);
    window.addEventListener('scroll', fermerApercuCoffre, { passive: true });
  }

  /** La vignette d'une ligne de liste : toujours entière (Patrick, 13/12/2026 : « Elles doivent être
      entières »), sur la couleur de son bord. Ce fond est l'image elle-même, agrandie jusqu'à ne plus
      montrer que son coin (style.css) : sans canvas, une image d'un autre site va aussi. */
  function cadrerVignetteLigne(img) {
    img.style.backgroundImage = 'url("' + (img.currentSrc || img.src).replace(/"/g, '%22') + '")';
    img.classList.add('okia-lien-bord');
  }

  /** Les titres du document, sous chaque marqueur : trois niveaux, à partir du plus haut. Le titre
      du document (son `#` unique, ou celui de l'en-tête) n'y est pas. */
  function poserTableDesMatieres(container) {
    var navs = container.querySelectorAll('nav.okia-tdm');
    if (!navs.length) return;
    var titres = Array.prototype.filter.call(container.querySelectorAll('h1, h2, h3, h4, h5, h6'), function (h) {
      return h.id && !h.classList.contains('okia-title') && !h.closest('nav.okia-tdm, .footnotes, .okia-entites, #okia-cite-par, header');
    });
    var h1 = titres.filter(function (h) { return h.tagName === 'H1'; });
    if (h1.length === 1 && titres.indexOf(h1[0]) === 0) titres = titres.slice(1);
    var haut = 6;
    titres.forEach(function (h) { haut = Math.min(haut, +h.tagName.charAt(1)); });
    titres = titres.filter(function (h) { return +h.tagName.charAt(1) <= haut + 2; });
    navs.forEach(function (nav) {
      var vieille = nav.querySelector('ol');
      if (vieille) vieille.remove();
      if (!titres.length) return;
      var racine = document.createElement('ol'), piles = [racine], niveaux = [haut];
      titres.forEach(function (h) {
        var n = +h.tagName.charAt(1);
        while (n > niveaux[niveaux.length - 1] && piles[piles.length - 1].lastElementChild) {
          var sous = document.createElement('ol');
          piles[piles.length - 1].lastElementChild.appendChild(sous);
          piles.push(sous); niveaux.push(niveaux[niveaux.length - 1] + 1);
        }
        while (n < niveaux[niveaux.length - 1] && piles.length > 1) { piles.pop(); niveaux.pop(); }
        var li = document.createElement('li'), a = document.createElement('a');
        a.href = '#' + h.id;
        a.textContent = h.textContent.trim();
        li.appendChild(a);
        piles[piles.length - 1].appendChild(li);
      });
      nav.appendChild(racine);
    });
    if (!tdmEcoutee) {
      tdmEcoutee = true;
      document.addEventListener('click', function (e) {
        var a = e.target.closest && e.target.closest('nav.okia-tdm a[href^="#"]');
        if (!a) return;
        e.preventDefault();
        var cible = document.getElementById(a.getAttribute('href').slice(1));
        if (!cible) return;
        cible.scrollIntoView({ behavior: 'smooth', block: 'start' });
        cible.classList.remove('okia-tdm-cible');
        void cible.offsetWidth;
        cible.classList.add('okia-tdm-cible');
        setTimeout(function () { cible.classList.remove('okia-tdm-cible'); }, 1600);
      });
    }
  }
  var tdmEcoutee = false;

  /* « Cité par » (1.6) : au pied du document, les documents du coffre qui le citent. Chaque lien
     est un lien mdviewer://coffre/…, que l'app ouvre. */
  function setCitePar(items, titre) {
    var ancien = document.getElementById('okia-cite-par');
    if (ancien) ancien.parentNode.removeChild(ancien);
    var container = document.getElementById('content');
    if (!container || !items || !items.length) return;
    var s = document.createElement('section');
    s.id = 'okia-cite-par';
    s.className = 'okia-cite-par';
    var h = document.createElement('div');
    h.className = 'okia-cite-par-titre';
    h.textContent = titre;
    s.appendChild(h);
    var ul = document.createElement('ul');
    // 1.7 : avec des vignettes, chaque ligne a la sienne (une case vide sinon), sans puce.
    var vignettes = items.some(function (it) { return it.image; });
    if (vignettes) ul.className = 'okia-cite-par-vignettes';
    items.forEach(function (it) {
      var li = document.createElement('li');
      if (vignettes) {
        var v = document.createElement(it.image ? 'img' : 'span');
        v.className = 'okia-cite-par-vignette';
        if (it.image) { v.src = it.image; v.alt = ''; }
        else v.textContent = (it.titre || '').trim().charAt(0).toUpperCase();   // sans image : son initiale
        li.appendChild(v);
      }
      var a = document.createElement('a');
      a.href = it.lien;
      a.textContent = it.titre;
      li.appendChild(a);
      if (it.mention) {
        var m = document.createElement('span');
        m.className = 'okia-cite-par-mention';
        m.textContent = ' · ' + it.mention;
        li.appendChild(m);
      }
      ul.appendChild(li);
    });
    s.appendChild(ul);
    container.appendChild(s);
  }

  /* L'écoute (1.6) : les blocs à lire, dans l'ordre de la page, et la phrase lue surlignée. Le
     texte d'un bloc est celui de ses nœuds de texte, sans listes imbriquées, formules ni dessins :
     les positions que l'app renvoie (UTF-16) y tombent juste. */
  var blocsLus = [];
  var ECOUTE_HORS = 'ul, ol, .katex, .mermaid, svg, button, script, style, .okia-annot-ui, .okia-graphique';
  function noeudsLecture(el) {
    var w = document.createTreeWalker(el, NodeFilter.SHOW_TEXT, { acceptNode: function (n) {
      var p = n.parentElement;
      while (p && p !== el) { if (p.matches && p.matches(ECOUTE_HORS)) return NodeFilter.FILTER_REJECT; p = p.parentElement; }
      return NodeFilter.FILTER_ACCEPT;
    } });
    var l = [], n;
    while ((n = w.nextNode())) l.push(n);
    return l;
  }
  function blocsLecture() {
    var c = document.getElementById('content');
    blocsLus = [];
    if (!c) return '[]';
    var out = [];
    c.querySelectorAll('h1, h2, h3, h4, h5, h6, p, li, blockquote, pre, table').forEach(function (el) {
      if (el.closest('#okia-cite-par, .mermaid, .okia-map, figure.okia-carte')) return;
      if (el.tagName !== 'PRE' && el.closest('pre')) return;
      if (el.tagName !== 'TABLE' && el.closest('table')) return;
      if (el.tagName === 'P' && el.closest('li, blockquote')) return;
      if (el.tagName === 'LI' && el.closest('blockquote')) return;
      var g = /^H\d$/.test(el.tagName) ? 'titre' : el.tagName === 'PRE' ? 'code' : el.tagName === 'TABLE' ? 'tableau' : 'texte';
      var t = g === 'texte' || g === 'titre' ? noeudsLecture(el).map(function (n) { return n.nodeValue; }).join('') : '';
      if ((g === 'texte' || g === 'titre') && !/[\p{L}\p{N}]/u.test(t)) return;
      var b = { i: blocsLus.length, t: t, g: g };
      if (g === 'tableau') b.n = el.querySelectorAll('tr').length;
      blocsLus.push(el);
      out.push(b);
    });
    return JSON.stringify(out);
  }
  function surlignerLecture(i, debut, fin) {
    effacerLecture();
    var el = blocsLus[i];
    if (!el) return;
    el.classList.add('okia-lecture-bloc');
    if (window.CSS && CSS.highlights && typeof Highlight !== 'undefined' && fin > debut) {
      var noeuds = noeudsLecture(el), pos = 0, r = document.createRange(), debutPose = false;
      for (var k = 0; k < noeuds.length; k++) {
        var n = noeuds[k], len = n.nodeValue.length;
        if (!debutPose && debut <= pos + len) { r.setStart(n, Math.max(0, debut - pos)); debutPose = true; }
        if (debutPose && fin <= pos + len) { r.setEnd(n, Math.max(0, fin - pos)); CSS.highlights.set('okia-lecture', new Highlight(r)); break; }
        pos += len;
      }
    }
    var rect = el.getBoundingClientRect();
    if (rect.top < 90 || rect.bottom > window.innerHeight - 110) el.scrollIntoView({ behavior: 'smooth', block: 'center' });
  }
  function effacerLecture() {
    if (window.CSS && CSS.highlights) CSS.highlights.delete('okia-lecture');
    Array.prototype.forEach.call(document.querySelectorAll('.okia-lecture-bloc'), function (el) {
      el.classList.remove('okia-lecture-bloc');
    });
  }

  /* Ce qui a changé depuis la dernière lecture (1.6) : l'app donne le début de chaque paragraphe
     nouveau ou modifié (texte simple) ; le bloc de la page qui commence ainsi reçoit un trait. */
  function normaliserNouveau(t) {
    return String(t || '').toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '')
      .replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
  }
  function marquerNouveaux(textes, retires) {
    effacerNouveaux();
    var container = document.getElementById('content');
    if (!container || !textes) return 0;
    var n0 = marquerAjoutes(container, textes);
    return n0 + marquerRetires(container, retires || []);
  }
  function blocsDuTexte(container) {
    return Array.prototype.slice.call(container.querySelectorAll(
      'p, li, h1, h2, h3, h4, h5, h6, blockquote, pre, table, figure, .mermaid, .okia-map'));
  }
  /* 1.7 — Un paragraphe retiré reparaît, barré en rouge, après le paragraphe resté qui le
     précédait (`apres`, nil : en tête du document) : le rouge du diff, à côté du vert des ajouts.
     Un fantôme : rien du document, effacé avec les marques. */
  function marquerRetires(container, retires) {
    if (!retires.length) return 0;
    var blocs = blocsDuTexte(container).filter(function (b) { return !b.closest('.okia-retire'); });
    var normaux = blocs.map(function (b) { return normaliserNouveau(b.textContent); });
    var depart = 0, n = 0, derniers = [];
    retires.forEach(function (r) {
      var texte = String(r.texte || '').replace(/\s+/g, ' ').trim();
      if (!texte) return;
      var cible = null;
      if (r.apres != null) {
        var cle = normaliserNouveau(r.apres).slice(0, 60);
        if (cle.length < 1) return;
        for (var k = 0; k < blocs.length && !cible; k++) {
          var i = (depart + k) % blocs.length;
          if (normaux[i] && normaux[i].indexOf(cle) === 0) { cible = blocs[i]; depart = i; }
        }
        if (!cible) return;
      } else if (!blocs.length) {
        return;
      }
      var li = cible ? cible.closest('li') : null;
      if (li && !container.contains(li)) li = null;
      var fantome = document.createElement(li ? 'li' : 'div');
      fantome.className = 'okia-retire';
      fantome.setAttribute('data-okia-fantome', '1');
      fantome.textContent = texte;
      // Plusieurs retirés à la suite : chacun après le précédent.
      var precedent = null;
      for (var d = derniers.length - 1; d >= 0; d--) {
        if (derniers[d].cible === cible) { precedent = derniers[d].el; break; }
      }
      if (precedent) {
        precedent.parentNode.insertBefore(fantome, precedent.nextSibling);
      } else if (!cible) {
        blocs[0].parentNode.insertBefore(fantome, blocs[0]);
      } else {
        var haut = li || cible.closest('blockquote, table, figure, .okia-agrandissable') || cible;
        haut.parentNode.insertBefore(fantome, haut.nextSibling);
      }
      derniers.push({ cible: cible, el: fantome });
      n++;
    });
    return n;
  }
  function marquerAjoutes(container, textes) {
    var blocs = Array.prototype.slice.call(container.querySelectorAll(
      'p, li, h1, h2, h3, h4, h5, h6, blockquote, pre, table, figure, .mermaid, .okia-map'));
    var normaux = blocs.map(function (b) { return normaliserNouveau(b.textContent); });
    var depart = 0, n = 0;
    textes.forEach(function (t) {
      var cle = normaliserNouveau(t).slice(0, 60);
      if (cle.length < 3) return;
      for (var k = 0; k < blocs.length; k++) {
        var i = (depart + k) % blocs.length;
        var b = normaux[i];
        if (b && (b.indexOf(cle) === 0 || (b.length >= 12 && cle.indexOf(b) === 0) || b.indexOf(cle) >= 0)) {
          // Un élément de liste plutôt que la liste entière ; le bloc le plus proche du texte.
          blocs[i].classList.add('okia-nouveau');
          depart = i + 1; n++;
          return;
        }
      }
    });
    return n;
  }
  function allerAuNouveau(i) {
    var m = document.querySelectorAll('.okia-nouveau, .okia-retire');
    if (!m.length) return 0;
    var el = m[Math.max(0, Math.min(i || 0, m.length - 1))];
    el.scrollIntoView({ behavior: 'smooth', block: 'center' });
    el.classList.remove('okia-nouveau-eclat');
    void el.offsetWidth;
    el.classList.add('okia-nouveau-eclat');
    return m.length;
  }
  function effacerNouveaux() {
    Array.prototype.forEach.call(document.querySelectorAll('.okia-nouveau'), function (el) {
      el.classList.remove('okia-nouveau', 'okia-nouveau-eclat');
    });
    Array.prototype.forEach.call(document.querySelectorAll('.okia-retire'), function (el) {
      if (el.parentNode) el.parentNode.removeChild(el);
    });
  }

  /* =========================================================================
     REPRENDRE LA LECTURE (1.7) — Patrick, 13/12/2026 : « Est-ce qu'on peut mémoriser l'emplacement
     de la dernière lecture dans le document … ? », « Cela me permet de continuer une lecture ».
     La position n'est pas un nombre de pixels : la même page n'a pas la même hauteur sur le Duo,
     l'iPad ou le Mac. C'est le paragraphe en haut de l'écran — le début de son texte, son rang en
     secours — et la part de ce paragraphe déjà passée sous la barre. L'app la garde ; à la
     réouverture, la page y revient, sur n'importe quel écran, même si le document a changé.
     ========================================================================= */
  var LECTURE_BLOCS = 'p, li, h1, h2, h3, h4, h5, h6, blockquote, pre, table, figure, .mermaid, .okia-map';
  var lectureSuivi = { actif: false, haut: 0, minuterie: null, touche: false, fin: 0 };
  /* Pas « blocsLecture » : ce nom est celui de l'écoute (1.6), plus haut. Du 13 au 18/12/2026, cette
     fonction-ci le reprenait et la masquait : le bouton « Écouter le document » ne faisait plus rien. */

  function blocsPosition() {
    var c = document.getElementById('content');
    return c ? Array.prototype.slice.call(c.querySelectorAll(LECTURE_BLOCS)) : [];
  }

  /* Où en est la lecture : le premier bloc dont le bas passe sous la barre du haut. */
  function positionLecture() {
    var blocs = blocsPosition();
    if (!blocs.length) return null;
    var y0 = lectureSuivi.haut + 8;
    var doc = document.documentElement;
    var sy = window.scrollY || 0;
    var fin = sy + window.innerHeight >= Math.max(doc.scrollHeight, document.body.scrollHeight) - 24;
    for (var i = 0; i < blocs.length; i++) {
      var r = blocs[i].getBoundingClientRect();
      if (r.height <= 0 || r.bottom <= y0) continue;
      var part = r.top >= y0 ? 0 : Math.min(1, (y0 - r.top) / r.height);
      return {
        texte: normaliserNouveau(blocs[i].textContent).slice(0, 80),
        rang: i,
        part: Math.round(part * 1000) / 1000,
        // Tout en haut : rien à reprendre. Tout en bas : le document est lu jusqu'au bout.
        debut: sy < 60 || (i === 0 && part < 0.3),
        fin: fin
      };
    }
    return { texte: '', rang: blocs.length - 1, part: 0, debut: false, fin: true };
  }

  /* Le bloc d'une position : le même début de texte (le plus proche du rang gardé), sinon le rang. */
  function blocDePosition(p, blocs) {
    if (!p || !blocs.length) return null;
    var rang = Math.max(0, Math.min(p.rang || 0, blocs.length - 1));
    var cle = String(p.texte || '');
    if (cle.length >= 3) {
      var meilleur = null, ecart = Infinity;
      for (var i = 0; i < blocs.length; i++) {
        if (normaliserNouveau(blocs[i].textContent).slice(0, 80) !== cle) continue;
        var d = Math.abs(i - rang);
        if (d < ecart) { ecart = d; meilleur = blocs[i]; }
      }
      if (meilleur) return meilleur;
    }
    return blocs[rang];
  }

  function alignerSur(p) {
    var el = blocDePosition(p, blocsPosition());
    if (!el) return false;
    var r = el.getBoundingClientRect();
    // 40 points plus bas que la ligne de lecture : l'avis « Reprise là où vous en étiez » se pose
    // en haut, et la fin du paragraphe précédent redonne le fil.
    var cible = r.top + (p.part || 0) * r.height - (lectureSuivi.haut + 48);
    if (Math.abs(cible) > 2) window.scrollTo(0, (window.scrollY || 0) + cible);
    return true;
  }

  /* Revenir à une position. Les images et les diagrammes se posent après le texte et poussent la
     page : pendant trois secondes, la page se réaligne sur le même bloc — sauf si l'on a touché. */
  function reprendreLecture(p) {
    if (!alignerSur(p)) return false;
    lectureSuivi.touche = false;
    lectureSuivi.fin = Date.now() + 3000;
    var realigner = function () {
      if (lectureSuivi.touche || Date.now() > lectureSuivi.fin) return;
      alignerSur(p);
      setTimeout(realigner, 250);
    };
    setTimeout(realigner, 250);
    return true;
  }

  /* Plus de réalignement : on part ailleurs (« Revenir au début », un chapitre choisi). */
  function lacherReprise() { lectureSuivi.touche = true; }

  /* `haut` : la hauteur de la barre de verre, en points ; négatif : le suivi s'arrête (un autre
     document s'ouvre). La position part vers l'app quand le défilement s'arrête. */
  function suivreLecture(haut) {
    clearTimeout(lectureSuivi.minuterie);
    lectureSuivi.actif = haut >= 0;
    lectureSuivi.haut = Math.max(0, haut || 0);
  }
  if (typeof window.addEventListener === 'function') {
  ['touchstart', 'wheel', 'keydown', 'mousedown'].forEach(function (t) {
    window.addEventListener(t, function () { lectureSuivi.touche = true; }, { passive: true, capture: true });
  });
  window.addEventListener('scroll', function () {
    if (!lectureSuivi.actif || window.okiaEdition) return;
    // Le défilement de la reprise elle-même ne se garde pas : posé 40 points plus bas que la ligne
    // de lecture, il ferait remonter la position un peu plus à chaque réouverture.
    if (!lectureSuivi.touche && Date.now() < lectureSuivi.fin) return;
    clearTimeout(lectureSuivi.minuterie);
    lectureSuivi.minuterie = setTimeout(function () {
      var p = positionLecture();
      if (p) post('positionLecture', p);
    }, 1200);
  }, { passive: true });
  window.addEventListener('scroll', function () { signalerDefilement(false); }, { passive: true });
  }

  /* =========================================================================
     IN-DOCUMENT SEARCH — highlight matches, navigate between them
     ========================================================================= */
  var searchState = { hits: [], idx: -1 };

  function clearSearch() {
    var container = document.getElementById('content');
    if (!container) return;
    container.querySelectorAll('mark.search-hit').forEach(function (m) {
      var parent = m.parentNode;
      parent.replaceChild(document.createTextNode(m.textContent), m);
      parent.normalize();
    });
    searchState = { hits: [], idx: -1 };
  }

  function isSearchable(node) {
    var p = node.parentNode;
    while (p && p !== document.body) {
      var n = p.nodeName;
      if (n === 'SCRIPT' || n === 'STYLE' || n === 'SVG' || n === 'svg') return false;
      if (p.classList && (p.classList.contains('mermaid') || p.classList.contains('okia-math'))) return false;
      p = p.parentNode;
    }
    return true;
  }

  function search(query) {
    clearSearch();
    var container = document.getElementById('content');
    if (!container || !query) return { count: 0, index: 0 };
    var needle = query.toLowerCase();
    var walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT, null);
    var targets = [], node;
    while ((node = walker.nextNode())) {
      if (node.nodeValue.toLowerCase().indexOf(needle) !== -1 && isSearchable(node)) targets.push(node);
    }
    targets.forEach(function (textNode) {
      var text = textNode.nodeValue, low = text.toLowerCase();
      var frag = document.createDocumentFragment(), last = 0, i;
      while ((i = low.indexOf(needle, last)) !== -1) {
        if (i > last) frag.appendChild(document.createTextNode(text.slice(last, i)));
        var mark = document.createElement('mark');
        mark.className = 'search-hit';
        mark.textContent = text.slice(i, i + needle.length);
        frag.appendChild(mark);
        last = i + needle.length;
      }
      if (last < text.length) frag.appendChild(document.createTextNode(text.slice(last)));
      textNode.parentNode.replaceChild(frag, textNode);
    });
    searchState.hits = Array.prototype.slice.call(container.querySelectorAll('mark.search-hit'));
    if (searchState.hits.length) { setCurrent(0); }
    return { count: searchState.hits.length, index: searchState.hits.length ? 1 : 0 };
  }

  function setCurrent(idx) {
    if (!searchState.hits.length) return 0;
    searchState.hits.forEach(function (h) { h.classList.remove('search-current'); });
    searchState.idx = (idx + searchState.hits.length) % searchState.hits.length;
    var cur = searchState.hits[searchState.idx];
    cur.classList.add('search-current');
    cur.scrollIntoView({ behavior: 'smooth', block: 'center' });
    return searchState.idx + 1;
  }

  function searchNext() { return { count: searchState.hits.length, index: setCurrent(searchState.idx + 1) }; }
  function searchPrev() { return { count: searchState.hits.length, index: setCurrent(searchState.idx - 1) }; }

  /* =========================================================================
     EXPORT MODEL — walk a rendered container into an ordered list of blocks
     (headings, paragraphs, quotes, lists, tables, images) for Word/PowerPoint
     export. Mermaid diagrams are rasterised to PNG; remote images are passed by
     URL (downloaded natively); maps become a labelled marker list.
     ========================================================================= */

  function pushRun(out, text, fmt) {
    if (!text) return;
    // Un séparateur en attente (entre deux blocs d'une carte HTML) se pose devant le texte
    // suivant, jamais à la fin : rien n'est posé si plus rien ne vient.
    if (out._sep && text.trim()) {
      var sep = out._sep;
      out._sep = null;
      var avant = out[out.length - 1];
      if (avant && !avant.note) {
        avant.text = avant.text.replace(/[ \t]+$/, '');
        if (!avant.text) out.pop();
      }
      avant = out[out.length - 1];
      if (avant && !(avant.text && /\n$/.test(avant.text))) pushRun(out, sep, {});
      text = text.replace(/^\s+/, '');
    }
    var last = out[out.length - 1];
    // Un appel de note reste seul dans son run : il deviendra une note de fin.
    if (last && !last.note && !last.formule && !!last.bold === !!fmt.bold && !!last.italic === !!fmt.italic && !!last.code === !!fmt.code
        && (last.lien || '') === (fmt.lien || '')) {
      last.text += text;
    } else {
      var run = { text: text, bold: !!fmt.bold, italic: !!fmt.italic, code: !!fmt.code };
      // L'adresse d'un lien (ePub, 1.5.1) : Word et PowerPoint l'ignorent.
      if (fmt.lien) run.lien = fmt.lien;
      out.push(run);
    }
  }

  /* Les cartes HTML des rapports fornews (bandeau, coupures, échéances, sources) empilent des
     <div> et des <span> mis en page par flex et grid. Lues comme du texte suivi, leurs
     morceaux se collaient (« 36 articles6 sources ») : chaque bloc est donc séparé du
     précédent — par « · » dans une rangée flex ou grid, par une espace dans une pile de
     morceaux courts (« DÉC. 15 mar. »), par un retour à la ligne ailleurs. */
  var EN_LIGNE_SUR = /^(STRONG|B|EM|I|CODE|MARK|SUB|SUP|S|DEL|INS|U|KBD|SMALL|ABBR|TIME|Q|CITE|DFN|VAR|SAMP|BDI|BDO|WBR)$/;

  function enLigne(el) {
    if (EN_LIGNE_SUR.test(el.tagName)) return true;
    var cs = getComputedStyle(el);
    if (cs.position === 'absolute' || cs.position === 'fixed') return false;
    return /^inline/.test(cs.display) || cs.display === 'contents';
  }

  function enRangee(el) {
    if (!el || el.nodeType !== 1) return false;
    var cs = getComputedStyle(el);
    if (/flex$/.test(cs.display)) return !/column/.test(cs.flexDirection);
    return /grid$/.test(cs.display);
  }

  function separateurDans(parent, enfant) {
    // Une grille à plusieurs colonnes (date | fait) se lit ligne par ligne : retour à la
    // ligne au début de chaque rangée, « · » entre ses cellules.
    if (enfant && parent && parent.nodeType === 1) {
      var cs = getComputedStyle(parent);
      if (/grid$/.test(cs.display)) {
        var cols = (cs.gridTemplateColumns || '').replace(/\[[^\]]*\]/g, ' ').split(/\s+/).filter(Boolean).length;
        if (cols > 1) return Array.prototype.indexOf.call(parent.children, enfant) % cols === 0 ? '\n' : ' · ';
      }
    }
    if (enRangee(parent)) return ' · ';
    var kids = parent && parent.children ? Array.prototype.slice.call(parent.children) : [];
    if (kids.length > 1 && kids.every(function (k) { return k.textContent.trim().length <= 6; })) return ' ';
    return '\n';
  }

  // Pas « poserSeparateur » : ce nom est celui du séparateur de typographe du livre, plus haut. Du
  // 19/11 au 18/12/2026, cette fonction-ci le reprenait et le livre n'avait plus ses séparateurs.
  function noterSeparateur(out, sep) {
    if (!out.length) return;
    if (!out._sep || sep === '\n' || (sep === ' · ' && out._sep === ' ')) out._sep = sep;
  }

  // Ce que l'export ne lit pas : ce qui est caché aux lecteurs d'écran, et les pastilles
  // d'initiales des médias (« NC », « VF »), rondes et décoratives — le nom du média suit.
  function horsExport(el) {
    if (el.getAttribute('aria-hidden') === 'true') return true;
    var t = el.textContent.trim();
    if (!t.length || t.length > 3 || EN_LIGNE_SUR.test(el.tagName)) return false;
    var b = el.getBoundingClientRect();
    if (!(b.width > 0 && b.width <= 44 && Math.abs(b.width - b.height) <= 2)) return false;
    var r = getComputedStyle(el).borderTopLeftRadius || '';
    var v = parseFloat(r) || 0;
    return /%$/.test(r) ? v >= 40 : v >= b.width * 0.4;
  }

  function collectRuns(node, fmt, out) { collectNodes(node.childNodes, node, fmt, out); }

  function collectNodes(nodes, node, fmt, out) {
    fmt = fmt || {};
    for (var i = 0; i < nodes.length; i++) {
      var c = nodes[i];
      if (c.nodeType === 3) { pushRun(out, c.nodeValue.replace(/\s+/g, ' '), fmt); continue; }
      if (c.nodeType !== 1) continue;
      var tag = c.tagName;
      if (tag === 'IMG' || tag === 'BR') { if (tag === 'BR') pushRun(out, '\n', fmt); continue; }
      // Une formule rendue (26/11/2026) : Word, PowerPoint et l'ePub en reçoivent la source
      // (`$…$`), pas le MathML lu lettre à lettre.
      if (c.classList && c.classList.contains('katex')) {
        var formuleEl = c.closest('.okia-math');
        var tex = formuleEl ? formuleEl.getAttribute('data-tex') || '' : c.textContent;
        var enBloc = !!(formuleEl && formuleEl.classList.contains('okia-math-bloc'));
        var runFormule = { text: enBloc ? '$$' + tex + '$$' : '$' + tex + '$', bold: false, italic: false, code: true,
                           formule: { bloc: enBloc } };
        var mathEl = c.querySelector('math');
        if (mathEl) {
          var mm = mathEl.cloneNode(true);
          mm.querySelectorAll('annotation').forEach(function (a) { a.remove(); });
          runFormule.formule.mathml = new XMLSerializer().serializeToString(mm);
        }
        out.push(runFormule);
        formulesEnAttente.push(formuleEnImage(c).then(function (res) {
          if (res) { runFormule.formule.png = res.png; runFormule.formule.w = res.w; runFormule.formule.h = res.h;
                     runFormule.formule.prof = res.prof; }
        }));
        continue;
      }
      if (tag !== 'SUP' && horsExport(c)) continue;
      var bloc = !enLigne(c);
      if (bloc && !c.textContent.trim()) {
        // Une barre de graphique sans texte dit sa valeur par son infobulle (« 6 juil. : 8
        // articles ») ; un bloc vide (une jauge, un filet) ne pose rien, pas même un séparateur.
        if (c.getAttribute('title')) {
          noterSeparateur(out, separateurDans(node, c));
          pushRun(out, c.getAttribute('title'), fmt);
          noterSeparateur(out, separateurDans(node));
        }
        continue;
      }
      if (bloc) noterSeparateur(out, separateurDans(node, c));
      // Un appel de note devient une note de fin à l'export : un run à part, qui porte l'id.
      if (tag === 'SUP' && c.classList.contains('fn-ref')) {
        var lienNote = c.querySelector('a');
        if (lienNote) out.push({ text: lienNote.textContent, note: lienNote.getAttribute('data-fn') });
        continue;
      }
      if (tag === 'A' && c.classList.contains('fn-back')) continue;
      var f = { bold: fmt.bold, italic: fmt.italic, code: fmt.code, lien: fmt.lien };
      if (tag === 'A' && /^(https?:|mailto:)/i.test(c.getAttribute('href') || '')) f.lien = c.getAttribute('href');
      if (tag === 'STRONG' || tag === 'B') f.bold = true;
      if (tag === 'EM' || tag === 'I') f.italic = true;
      if (tag === 'CODE' && node.tagName !== 'PRE') f.code = true;
      // Dates et montants balisés par fornews : la couleur ne passe pas dans Word ni
      // PowerPoint, le gras les garde visibles.
      if (tag === 'MARK' && /--ner-rgb:\s*(100,\s*116,\s*139|67,\s*56,\s*202|101,\s*163,\s*13)/
          .test(c.getAttribute('style') || '')) f.bold = true;
      collectRuns(c, f, out);
      if (bloc) noterSeparateur(out, separateurDans(node));
    }
  }
  function runsOf(el) { var o = []; collectRuns(el, {}, o); return o.filter(function (r) { return r.text.trim().length || r.text === '\n'; }); }

  /* Une formule pour Word et PowerPoint (26/11/2026) : son MathML dessiné dans une image, par
     un SVG qui l'embarque (foreignObject), comme les étiquettes des diagrammes. La taille est
     ramenée à celle du texte de Word (11 pt, soit 14,67 px) ; `prof` dit de combien l'image
     descend sous la ligne de base, pour que Word l'y pose juste. Une formule cachée (section
     repliée) ou que le dessin refuse garde sa source, écrite. */
  var formulesEnAttente = [];
  function formuleEnImage(katexEl) {
    return new Promise(function (resolve) {
      try {
        var math = katexEl.querySelector('math');
        if (!math) return resolve(null);
        // Une formule en bloc occupe toute la largeur de la colonne : on la mesure à sa taille.
        var styleAvant = math.getAttribute('style');
        math.style.display = 'inline-block';
        var r = math.getBoundingClientRect();
        var repere = document.createElement('span');
        repere.style.cssText = 'display:inline-block;width:0;height:0;vertical-align:baseline';
        math.parentNode.insertBefore(repere, math.nextSibling);
        var base = repere.getBoundingClientRect().top;
        repere.remove();
        if (styleAvant === null) math.removeAttribute('style'); else math.setAttribute('style', styleAvant);
        if (r.width < 2 || r.height < 2) return resolve(null);
        var w = Math.ceil(r.width) + 4, h = Math.ceil(r.height) + 4;
        var prof = math.getAttribute('display') === 'block' ? 0 : Math.max(0, r.bottom - base) + 2;
        var taille = parseFloat(getComputedStyle(math).fontSize) || 16;
        var clone = math.cloneNode(true);
        clone.setAttribute('xmlns', 'http://www.w3.org/1998/Math/MathML');
        clone.setAttribute('style', 'margin:0;display:inline-block');
        clone.querySelectorAll('annotation').forEach(function (a) { a.remove(); });
        var xml = new XMLSerializer().serializeToString(clone);
        var svg = '<svg xmlns="http://www.w3.org/2000/svg" width="' + w + '" height="' + h + '">' +
          '<foreignObject x="0" y="0" width="' + w + '" height="' + h + '">' +
          '<div xmlns="http://www.w3.org/1999/xhtml" style="margin:0;padding:2px;font-size:' + taille +
          'px;line-height:normal;color:#111111;white-space:nowrap">' + xml + '</div></foreignObject></svg>';
        var img = new Image();
        img.onload = function () {
          try {
            var echelle = 3;
            var cv = document.createElement('canvas');
            cv.width = w * echelle; cv.height = h * echelle;
            cv.getContext('2d').drawImage(img, 0, 0, cv.width, cv.height);
            var mot = 14.67 / taille;
            resolve({ png: cv.toDataURL('image/png').split(',')[1],
                      w: Math.round(w * mot), h: Math.round(h * mot), prof: Math.round(prof * mot * 10) / 10 });
          } catch (e) { resolve(null); }
        };
        img.onerror = function () { resolve(null); };
        img.src = 'data:image/svg+xml;base64,' + b64encode(svg);
      } catch (e) { resolve(null); }
    });
  }

  function svgToPng(svg) {
    return new Promise(function (resolve) {
      try {
        var box = svg.getBoundingClientRect();
        var scale = 2;
        var w = Math.max(1, Math.round(box.width)), h = Math.max(1, Math.round(box.height));
        var clone = svg.cloneNode(true);
        clone.setAttribute('width', w); clone.setAttribute('height', h);
        var xml = new XMLSerializer().serializeToString(clone);
        var url = 'data:image/svg+xml;base64,' + b64encode(xml);
        var img = new Image();
        img.onload = function () {
          var cv = document.createElement('canvas');
          cv.width = w * scale; cv.height = h * scale;
          var ctx = cv.getContext('2d');
          ctx.fillStyle = '#FAFAF8'; ctx.fillRect(0, 0, cv.width, cv.height);
          ctx.drawImage(img, 0, 0, cv.width, cv.height);
          try {
            var data = cv.toDataURL('image/png').split(',')[1];
            resolve({ png: data, w: w * scale, h: h * scale });
          } catch (e) { resolve(null); }
        };
        img.onerror = function () { resolve(null); };
        img.src = url;
      } catch (e) { resolve(null); }
    });
  }

  // Une image SVG (<img src="….svg"> ou data:image/svg+xml) : ni Word, ni PowerPoint, ni
  // UIImage ne la lisent. On la dessine ici, à sa taille d'affichage × 2, comme les diagrammes
  // (1.5 — les illustrations du prompt de présentation disparaissaient de l'export).
  function imgToPng(img) {
    function dessiner() {
      try {
        var box = img.getBoundingClientRect();
        var w = Math.round(box.width) || img.naturalWidth || 0;
        var h = Math.round(box.height) || img.naturalHeight || 0;
        if (!w || !h) return null;
        var scale = 2;
        var cv = document.createElement('canvas');
        cv.width = w * scale; cv.height = h * scale;
        var ctx = cv.getContext('2d');
        ctx.drawImage(img, 0, 0, cv.width, cv.height);
        return { png: cv.toDataURL('image/png').split(',')[1], w: w * scale, h: h * scale };
      } catch (e) { return null; }   // une image d'un autre site salit le canevas
    }
    return new Promise(function (resolve) {
      if (img.complete && img.naturalWidth) return resolve(dessiner());
      // Paresseuse (loading="lazy"), une image hors de l'écran ne se charge jamais : celles des
      // diapositives que l'export rend hors champ, celles du bas d'un long document.
      if (img.getAttribute('loading') === 'lazy') {
        img.setAttribute('loading', 'eager');
        var s = img.getAttribute('src');
        if (s) img.setAttribute('src', s);
      }
      img.addEventListener('load', function () { resolve(dessiner()); }, { once: true });
      img.addEventListener('error', function () { resolve(null); }, { once: true });
      setTimeout(function () { resolve(null); }, 5000);
    });
  }
  function estSVG(src) { return /^data:image\/svg\+xml/i.test(src) || /\.svg(?:[?#]|$)/i.test(src); }

  // Wait for the tiles a map has already asked for. Rasterising before they land produces a
  // half-drawn map, which is worse than the marker list it replaces.
  function tilesSettled(el, timeoutMs) {
    return new Promise(function (resolve) {
      var deadline = Date.now() + (timeoutMs || 5000);
      (function poll() {
        // A vector background answers for itself: loaded() is true once the style is up and
        // every visible tile has been drawn into the frame we are about to copy.
        if (el._okiaGL) {
          if (el._okiaGL.loaded() || Date.now() > deadline) return resolve();
          return setTimeout(poll, 150);
        }
        var tiles = el.querySelectorAll('img.leaflet-tile');
        var pending = 0;
        for (var i = 0; i < tiles.length; i++) if (!tiles[i].complete) pending++;
        if ((tiles.length > 0 && pending === 0) || Date.now() > deadline) return resolve();
        setTimeout(poll, 150);
      })();
    });
  }

  // A teardrop pin in the OK-ia orange, tip at (x, y). Drawn rather than blitted — see the
  // note in mapToImage about local images tainting a file:// canvas.
  function drawPin(ctx, x, y, scale) {
    var r = 7 * scale, cy = y - 18 * scale;
    ctx.beginPath();
    ctx.moveTo(x, y);
    ctx.quadraticCurveTo(x - r * 1.45, cy + r * 0.7, x - r, cy);
    ctx.arc(x, cy, r, Math.PI, 0, false);
    ctx.quadraticCurveTo(x + r * 1.45, cy + r * 0.7, x, y);
    ctx.closePath();
    ctx.fillStyle = '#E8972E';
    ctx.fill();
    ctx.lineWidth = 1.5 * scale;
    ctx.strokeStyle = '#FFFFFF';
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(x, cy, r * 0.42, 0, Math.PI * 2);
    ctx.fillStyle = '#FFFFFF';
    ctx.fill();
  }

  // Draw the map that is on screen onto a canvas: its tiles, then its markers, then the
  // attribution the tile licences require.
  //
  // Positions come from getBoundingClientRect() rather than from Leaflet's CSS transforms.
  // Reading `transform: translate3d(…)` by hand means reimplementing the stack of nested
  // panes, the zoom animation and fractional zoom; a rectangle already carries all of it, and
  // stays correct in the off-screen container the .pptx export renders slides into.
  //
  // Returns null whenever anything is off — offline map, tiles withdrawn from CORS, nothing
  // loaded, tainted canvas. The caller then keeps the marker list, which always works.
  function mapToImage(el) {
    if (el.getAttribute('data-offline') === '1') return Promise.resolve(null);
    if (el.getAttribute('data-tiles-exportable') === '0') return Promise.resolve(null);

    return tilesSettled(el).then(function () {
      // A vector background that still has not finished drawing — an off-screen container
      // where nothing composites, a style that never arrived — would copy as an empty
      // rectangle under the pins. The marker list is the better answer.
      if (el._okiaGL && !el._okiaGL.loaded()) return null;
      try {
        var scale = 2;
        var box = el.getBoundingClientRect();
        var w = Math.max(1, Math.round(box.width)), h = Math.max(1, Math.round(box.height));
        var cv = document.createElement('canvas');
        cv.width = w * scale; cv.height = h * scale;
        var ctx = cv.getContext('2d');
        ctx.fillStyle = '#FAFAF8';
        ctx.fillRect(0, 0, cv.width, cv.height);

        function paint(node) {
          var r = node.getBoundingClientRect();
          if (!r.width || !r.height) return false;
          ctx.drawImage(node, (r.left - box.left) * scale, (r.top - box.top) * scale,
                              r.width * scale, r.height * scale);
          return true;
        }

        // Two shapes of background, one rectangle each way: MapLibre hands over a single
        // WebGL canvas, a raster layer a ring of tiles that reaches past the frame. Either
        // way the export canvas clips what falls outside.
        var drawn = 0;
        var glCanvas = el.querySelector('.leaflet-gl-layer canvas');
        if (glCanvas && paint(glCanvas)) drawn++;
        var tiles = el.querySelectorAll('img.leaflet-tile');
        for (var i = 0; i < tiles.length; i++) {
          if (tiles[i].complete && tiles[i].naturalWidth) { if (paint(tiles[i])) drawn++; }
        }
        if (!drawn) return null;

        // The marker pins are DRAWN, not copied from their <img>. Counter-intuitive but
        // verified on iOS: a page served from file:// gets an opaque origin per file, so
        // drawing the bundled marker-icon.png taints the canvas — while the remote map
        // imagery, fetched with CORS, does not. The local image is the unsafe one here.
        var marks = el.querySelectorAll('img.leaflet-marker-icon');
        for (var j = 0; j < marks.length; j++) {
          var mr = marks[j].getBoundingClientRect();
          if (!mr.width) continue;
          // iconAnchor is the tip of the pin: bottom centre of the icon box.
          drawPin(ctx, (mr.left + mr.width / 2 - box.left) * scale,
                       (mr.bottom - box.top) * scale, scale);
        }

        // OpenStreetMap's licence requires attribution wherever the map is shown — a Word
        // document included. Leaflet already composed the wording; reuse it verbatim.
        var attr = el.querySelector('.leaflet-control-attribution');
        var credit = attr ? attr.textContent.trim().replace(/\s+/g, ' ') : '';
        if (credit) {
          var pad = 4 * scale, size = 10 * scale;
          ctx.font = size + 'px -apple-system, BlinkMacSystemFont, sans-serif';
          var tw = ctx.measureText(credit).width, th = size + pad;
          ctx.fillStyle = 'rgba(255,255,255,0.78)';
          ctx.fillRect(cv.width - tw - pad * 2, cv.height - th, tw + pad * 2, th);
          ctx.fillStyle = '#4a4a44';
          ctx.textBaseline = 'bottom';
          ctx.fillText(credit, cv.width - tw - pad, cv.height - pad / 2);
        }

        // JPEG, not PNG: a map is photographic. Measured on one map at this size —
        // PNG 343 KB against JPEG q0.85 95 KB, for no difference the eye can find.
        // Diagrams keep PNG, which is the right codec for line art.
        return { jpeg: cv.toDataURL('image/jpeg', 0.85).split(',')[1], w: cv.width, h: cv.height };
      } catch (e) {
        return null;   // canvas taint or anything unforeseen → the marker list stands
      }
    });
  }

  // Leaflet computes its tile grid for the width it was built at and does not reflow when
  // the print layout hands it another one: on A4 the map printed as a part-covered box,
  // tiles on the left, white on the right. So each map is frozen to the image mapToImage()
  // already knows how to produce, that image is what prints, and the live map is restored
  // afterwards. A map that cannot be rasterised keeps printing as-is — partial beats absent.
  // `break-after: avoid` on a heading is not honoured by WebKit's paginator — the heading
  // stayed at the foot of the page while its diagram moved to the next one. Wrapping the
  // heading together with the block it introduces works, because `break-inside: avoid` on a
  // container IS honoured. Undone by unfreezeMaps().
  function keepHeadingsWithContent() {
    var heads = Array.prototype.slice.call(
      document.querySelectorAll('#content h1, #content h2, #content h3, #content h4'));
    heads.forEach(function (h) {
      var next = h.nextElementSibling;
      if (!next || h.parentNode.classList.contains('okia-keep')) return;
      var wrap = document.createElement('div');
      wrap.className = 'okia-keep';
      h.parentNode.insertBefore(wrap, h);
      wrap.appendChild(h);
      wrap.appendChild(next);
    });
  }

  function unwrapHeadings() {
    Array.prototype.slice.call(document.querySelectorAll('.okia-keep')).forEach(function (wrap) {
      while (wrap.firstChild) wrap.parentNode.insertBefore(wrap.firstChild, wrap);
      wrap.parentNode.removeChild(wrap);
    });
  }

  // Une image en loading="lazy" n'est chargée qu'à l'approche de l'écran — c'est ce qui
  // rend l'affichage immédiat. Mais l'impression rend le document d'un coup : celles qu'on
  // n'a jamais atteintes en scrollant n'ont aucune donnée et laissent un blanc sous leur
  // légende. Avant de dessiner le PDF, on les force donc à se charger, et on attend.
  function loadAllImagesForPrint(timeoutMs) {
    var imgs = Array.prototype.slice.call(document.querySelectorAll('#content img'));
    var pending = imgs.filter(function (img) { return !img.complete || !img.naturalWidth; });
    if (!pending.length) return Promise.resolve(0);

    pending.forEach(function (img) {
      img.setAttribute('data-okia-lazy', img.getAttribute('loading') || '');
      img.setAttribute('loading', 'eager');
      var src = img.getAttribute('src');
      if (src) img.setAttribute('src', src);   // relance ce que le paresseux avait différé
    });

    var tous = Promise.all(pending.map(function (img) {
      return new Promise(function (res) {
        if (img.complete) return res();
        img.addEventListener('load', function () { res(); }, { once: true });
        img.addEventListener('error', function () { res(); }, { once: true });
      });
    }));
    // Un réseau lent ne doit pas retenir l'export indéfiniment : ce qui manque manquera.
    var delai = new Promise(function (res) { setTimeout(res, timeoutMs || 12000); });
    return Promise.race([tous, delai]).then(function () { return pending.length; });
  }

  function restoreLazyImages() {
    Array.prototype.slice.call(document.querySelectorAll('#content img[data-okia-lazy]'))
      .forEach(function (img) {
        var avant = img.getAttribute('data-okia-lazy');
        if (avant) img.setAttribute('loading', avant); else img.removeAttribute('loading');
        img.removeAttribute('data-okia-lazy');
      });
  }

  function freezeMapsForPrint() {
    keepHeadingsWithContent();
    // Une section repliée (« Autres articles (13) ») ne s'imprimait pas : sur papier, on ne
    // déplie rien. Toutes sont ouvertes le temps de l'export, puis refermées.
    Array.prototype.slice.call(document.querySelectorAll('#content details:not([open])'))
      .forEach(function (d) { d.setAttribute('open', ''); d.setAttribute('data-okia-replie', ''); });
    var maps = Array.prototype.slice.call(document.querySelectorAll('.okia-map'));
    return Promise.all(maps.map(function (el) {
      return mapToImage(el).then(function (res) {
        if (!res) return;
        var img = document.createElement('img');
        img.className = 'okia-map-print';
        img.src = 'data:image/jpeg;base64,' + res.jpeg;
        el.parentNode.insertBefore(img, el.nextSibling);
        // The image must be DECODED before the map is hidden: an <img> that has not been
        // decoded yet lays out at zero height, and the paginator would leave a blank where
        // the map should be — which is exactly the defect this replaces.
        var ready = img.decode ? img.decode().catch(function () {}) : Promise.resolve();
        return ready.then(function () { el.classList.add('okia-map-frozen'); });
      });
    })).then(function () {
      return loadAllImagesForPrint();
    }).then(function () {
      return document.querySelectorAll('.okia-map-print').length;
    });
  }

  // Le moteur d'impression d'iOS ignore break-inside/break-after: avoid (mesuré). Il
  // honore en revanche le saut de page explicite : l'export produit donc un premier PDF,
  // repère les titres restés seuls en bas de page, les marque ici, et recommence.
  // Les titres du document, avec leur id. L'export s'en sert pour reconnaître un titre
  // resté seul en bas d'une page. Lu à la demande plutôt que reçu par message : un export
  // ne doit pas dépendre d'un sommaire arrivé, ou non, plus tôt.
  function headings() {
    return Array.prototype.slice.call(
      document.querySelectorAll('#content h1, #content h2, #content h3, #content h4'))
      .filter(function (h) { return h.id; })
      .map(function (h) { return { id: h.id, text: h.textContent.trim() }; });
  }

  function markBreakBefore(ids) {
    var content = document.getElementById('content');
    (ids || []).forEach(function (id) {
      var el = document.getElementById(id);
      if (!el) return;
      // Le saut doit porter sur l'enfant DIRECT de #content : demandé sur un élément
      // imbriqué (dans le conteneur .okia-keep par exemple), il est ignoré.
      while (el.parentNode && el.parentNode !== content) el = el.parentNode;
      el.classList.add('okia-break-before');
    });
    return document.querySelectorAll('.okia-break-before').length;
  }

  function clearBreakBefore() {
    Array.prototype.slice.call(document.querySelectorAll('.okia-break-before'))
      .forEach(function (el) { el.classList.remove('okia-break-before'); });
  }

  function unfreezeMaps() {
    unwrapHeadings();
    Array.prototype.slice.call(document.querySelectorAll('#content details[data-okia-replie]'))
      .forEach(function (d) { d.removeAttribute('open'); d.removeAttribute('data-okia-replie'); });
    clearBreakBefore();
    restoreLazyImages();
    var imgs = Array.prototype.slice.call(document.querySelectorAll('.okia-map-print'));
    imgs.forEach(function (img) { img.parentNode.removeChild(img); });
    Array.prototype.slice.call(document.querySelectorAll('.okia-map-frozen'))
      .forEach(function (el) { el.classList.remove('okia-map-frozen'); });
    return imgs.length;
  }

  function mapMarkers(el) {
    try {
      var cfg = JSON.parse(b64decode(el.getAttribute('data-okia-map') || ''));
      return (cfg.markers || []).map(function (m) { return m.label || m.link || (m.lat + ',' + m.lng); });
    } catch (e) { return []; }
  }

  function tableModel(table) {
    var rows = [];
    table.querySelectorAll('tr').forEach(function (tr) {
      var cells = [];
      tr.querySelectorAll('th,td').forEach(function (cell) { cells.push(runsOf(cell)); });
      if (cells.length) rows.push(cells);
    });
    return rows;
  }

  // Returns a Promise of an array of block objects.
  function exportModel(container) {
    retirerBoutonsAgrandir(container);
    formulesEnAttente = [];
    var tasks = [];     // async image tasks
    var blocks = [];
    var kids = Array.prototype.slice.call(container.children);
    var BLOC = /^(P|H[1-6]|UL|OL|TABLE|BLOCKQUOTE|PRE|IMG|DIV|SECTION|DETAILS|FIGURE|HR|svg)$/;

    // Une image du document : son adresse pour Swift (http téléchargé, data: décodé), ou, pour
    // un SVG, un PNG dessiné ici.
    function blocImage(img) {
      var src = img.currentSrc || img.src || '';
      var bloc = { t: 'image', src: src, w: img.naturalWidth, h: img.naturalHeight, caption: [],
                   alt: (img.getAttribute('alt') || img.getAttribute('title') || '').trim() };
      if (estSVG(src)) {
        bloc.src = /^https?:/i.test(src) ? src : null;
        tasks.push(imgToPng(img).then(function (res) {
          if (res) { bloc.png = res.png; bloc.w = res.w; bloc.h = res.h; }
        }));
      }
      return bloc;
    }
    // Un <svg> écrit en clair dans le document (réponse d'IA) : rastérisé comme un diagramme.
    function blocSVG(svg) {
      var bloc = { t: 'image', png: null, w: 0, h: 0, caption: [] };
      tasks.push(svgToPng(svg).then(function (res) { if (res) { bloc.png = res.png; bloc.w = res.w; bloc.h = res.h; } }));
      return bloc;
    }

    kids.forEach(function visit(el) {
      var tag = el.tagName;
      if (el.classList && el.classList.contains('okia-meta')) return;
      // Un tableau montré en graphique part en image du graphique (graphiques.js) ; s'il n'est
      // pas montré, sa carte cachée n'exporte rien. L'image manque-t-elle : le tableau revient.
      if (el.classList && el.classList.contains('okia-graphique')) {
        if (el.hidden || !window.OKIA_GRAPHIQUES) return;
        var tabG = el.previousElementSibling && el.previousElementSibling.tagName === 'TABLE' ? el.previousElementSibling : null;
        var blocG = { t: 'image', png: null, w: 0, h: 0, caption: [] };
        blocks.push(blocG);
        tasks.push(window.OKIA_GRAPHIQUES.image(el).then(function (res) {
          if (res) { blocG.png = res.png; blocG.w = res.w; blocG.h = res.h; }
          else if (tabG) { blocG.t = 'table'; blocG.rows = tableModel(tabG); }
        }));
        return;
      }
      if (tag === 'TABLE' && el.classList.contains('okia-g-cache')) return;
      // Le diagramme des entités montré part en image, avec sa légende, à la place de sa liste
      // (cachée dans la page) ; l'image manque-t-elle : les noms, en une ligne. Pas montré, sa
      // carte cachée n'exporte rien et la liste part telle quelle.
      if (el.classList && el.classList.contains('okia-eg-carte')) {
        var EG = window.OKIA_ENTITES_GRAPHE;
        if (el.hidden || !EG || !EG.image) return;
        var legendeE = EG.legende ? EG.legende(el) : '';
        var blocE = { t: 'image', png: null, w: 0, h: 0, caption: legendeE ? [{ text: legendeE }] : [] };
        blocks.push(blocE);
        tasks.push(EG.image(el).then(function (res) {
          if (res) { blocE.png = res.png; blocE.w = res.w; blocE.h = res.h; return; }
          blocE.t = 'paragraph'; blocE.runs = [{ text: EG.noms(el).join(' · ') }];
          delete blocE.png; delete blocE.caption;
        }));
        return;
      }
      if (el.classList && el.classList.contains('okia-eg-cache')) return;
      // La section Notes devient les notes de fin de Word : chaque note avec son texte et
      // l'adresse de l'article, que le lien seul aurait perdue.
      if (el.classList && el.classList.contains('footnotes')) {
        var titreNotes = el.querySelector('h2');
        var notes = [];
        el.querySelectorAll('li[id^="fn-"]').forEach(function (li) {
          var texte = li.querySelector('.fn-texte') || li;
          var r = runsOf(texte);
          var url = texte.querySelector('a[href^="http"]');
          if (url) r.push({ text: ' — ' + url.getAttribute('href') });
          notes.push({ id: li.id.slice(3), label: li.getAttribute('value') || '', runs: r });
        });
        if (notes.length) blocks.push({ t: 'notes', title: titreNotes ? runsOf(titreNotes) : [], items: notes });
        return;
      }
      if (el.classList && el.classList.contains('ner-legend')) return;
      if (el.classList && el.classList.contains('okia-title')) return;   // passed as doc title
      if (/^H[1-6]$/.test(tag)) {
        blocks.push({ t: 'heading', level: parseInt(tag[1], 10), runs: runsOf(el) });
      } else if (tag === 'P') {
        var img = el.querySelector('img');
        var svgP = img ? null : el.querySelector('svg');
        if (img) {
          blocks.push(blocImage(img));
        } else if (svgP && el.textContent.trim() === svgP.textContent.trim()) {   // le svg seul, sans texte autour
          blocks.push(blocSVG(svgP));
        } else {
          var r = runsOf(el); if (r.length) blocks.push({ t: 'paragraph', runs: r });
        }
      } else if (tag === 'UL' || tag === 'OL') {
        var items = [];
        Array.prototype.slice.call(el.children).forEach(function (li) { if (li.tagName === 'LI') items.push(runsOf(li)); });
        if (items.length) blocks.push({ t: 'list', ordered: tag === 'OL', items: items });
      } else if (tag === 'BLOCKQUOTE') {
        blocks.push({ t: 'quote', runs: runsOf(el) });
      } else if (tag === 'TABLE') {
        blocks.push({ t: 'table', rows: tableModel(el) });
      } else if (tag === 'IMG') {
        blocks.push(blocImage(el));
      } else if (tag === 'svg') {
        blocks.push(blocSVG(el));
      } else if (tag === 'PRE' && el.classList.contains('mermaid')) {
        var svg = el.querySelector('svg');
        if (svg) {
          var block = { t: 'image', png: null, w: 0, h: 0, caption: [] };
          blocks.push(block);
          tasks.push(svgToPng(svg).then(function (res) { if (res) { block.png = res.png; block.w = res.w; block.h = res.h; } }));
        }
      } else if (tag === 'PRE') {
        // Un bloc de code (13/12/2026 : il disparaissait du Word et du PowerPoint, trouvé par les
        // tests des exports). Le code seul, sans le badge du langage, ses lignes gardées, en Menlo.
        var source = (el.querySelector('code') || el).textContent.replace(/\n+$/, '');
        if (source.trim()) blocks.push({ t: 'paragraph', runs: [{ text: source, code: true }] });
      } else if (el.classList && el.classList.contains('okia-map')) {
        // Start as the marker list — the form that always works — and upgrade to a real
        // image only if the rasterisation actually succeeds.
        var mapBlock = { t: 'map', markers: mapMarkers(el) };
        blocks.push(mapBlock);
        tasks.push(mapToImage(el).then(function (res) {
          if (!res) return;
          var names = mapBlock.markers || [];
          mapBlock.t = 'image';
          mapBlock.jpeg = res.jpeg;
          mapBlock.w = res.w;
          mapBlock.h = res.h;
          // The place names carry information the picture does not spell out; keep them as
          // the caption rather than losing them with the marker list.
          mapBlock.caption = names.length
            ? [{ text: '🗺 ' + names.join(' · '), italic: true }]
            : [];
        }));
      } else if (el.classList && el.classList.contains('callout')) {
        var titleEl = el.querySelector('.callout-title');
        var contentEl = el.querySelector('.callout-content');
        var runs = [];
        if (titleEl) { var tr = runsOf(titleEl); tr.forEach(function (x) { x.bold = true; }); runs = runs.concat(tr); runs.push({ text: ' — ', bold: false }); }
        if (contentEl) runs = runs.concat(runsOf(contentEl));
        if (runs.length) blocks.push({ t: 'quote', runs: runs });
      } else if (/^(DIV|SECTION|DETAILS|SUMMARY|FIGURE)$/.test(tag)) {
        // Les blocs HTML des rapports fornews (cadres, cartes, coupures, sources repliées).
        if (horsExport(el)) return;
        // Le badge du langage d'un bloc de code : un repère de l'écran, pas du document.
        if (el.classList.contains('okia-code-tete')) return;
        // L'image d'une carte « à la une » est un fond CSS, sans <img>.
        var fond = !el.textContent.trim() && (el.getAttribute('style') || '').match(/url\(\s*['"]?(https?:[^'")\s]+)/i);
        if (fond) { blocks.push({ t: 'image', src: fond[1], w: 0, h: 0, caption: [], alt: '' }); return; }
        // Une carte qui ne porte que du texte (une coupure, une échéance, le bandeau) devient
        // UN paragraphe, ses morceaux séparés : découpée en autant de paragraphes que de <div>,
        // elle se lisait « DÉC. » / « 15 » / « mar. » ligne par ligne.
        var structure = el.querySelector('p,h1,h2,h3,h4,h5,h6,ul,ol,table,blockquote,pre,img,figure,hr,svg,.okia-map,.callout,.footnotes,[style*="url("]');
        if (!structure && el.textContent.replace(/\s+/g, ' ').length <= 1200) {
          var rr = runsOf(el); if (rr.length) blocks.push({ t: 'paragraph', runs: rr });
          return;
        }
        // Sinon on descend : les blocs reconnus sont visités, et le texte qui court entre eux
        // (un lien, un <span>, du texte nu) est gardé en paragraphe. Il était perdu : le titre
        // et le lien des articles d'une revue de presse disparaissaient de l'export.
        var groupe = [];
        var vider = function () {
          if (!groupe.length) return;
          var o = []; collectNodes(groupe, el, {}, o); groupe = [];
          o = o.filter(function (r) { return r.text.trim().length || r.text === '\n'; });
          if (o.length) blocks.push({ t: 'paragraph', runs: o });
        };
        Array.prototype.slice.call(el.childNodes).forEach(function (n) {
          var reconnu = n.nodeType === 1 && (BLOC.test(n.tagName) || /^SUMMARY$/.test(n.tagName) ||
            (n.classList && (n.classList.contains('okia-map') || n.classList.contains('callout') || n.classList.contains('footnotes'))));
          if (reconnu) { vider(); visit(n); } else if (n.nodeType === 1 || n.nodeType === 3) groupe.push(n);
        });
        vider();
      }
    });

    return Promise.all(tasks.concat(formulesEnAttente)).then(function () {
      // drop images that failed to rasterise and have no src
      return blocks.filter(function (b) { return b.t !== 'image' || b.png || b.jpeg || b.src || b.alt; });
    });
  }

  // Render into #content WITHOUT the document header (title + meta bar), then bring the last
  // question into view. Used by the document chat: the sheet already carries the title, so an
  // H1 would waste the top of every conversation, and after each new turn the reader wants to
  // land on the exchange that just appeared rather than back at the beginning.
  function renderPlain(md) {
    var container = document.getElementById('content');
    if (!container) return Promise.resolve();
    clearSearch();
    return renderFragment(container, md).then(function () {
      applyFontScale();
      var questions = container.querySelectorAll('.callout-question');
      if (questions.length > 1) {
        questions[questions.length - 1].scrollIntoView({ block: 'start' });
      }
      post('rendered', {});
    });
  }

  /* =========================================================================
     TRADUCTION — collecte des blocs et réécriture en place.

     Le principe tient en une phrase : on ne reconstruit jamais de HTML. Chaque
     nœud de texte du document est un morceau numéroté ; la traduction revient
     morceau par morceau et se réécrit à sa place exacte. L'arbre n'est pas
     touché, donc rien de ce qui vit dedans ne se perd — ni le gras, ni les
     liens, ni les images, ni les diagrammes.

     Le détour par une chaîne Markdown, lui, ne survivrait pas : mesuré au banc
     (`tools/TranslationBench`), traduire le texte brut retourne la cible d'un
     [[wiki-lien]] en allemand, renomme un identifiant entre accents graves,
     change la casse de `flowchart TD` et mange l'indentation. C'est l'arbre
     qu'il faut traduire, pas la chaîne.

     Ce qui se lit mais ne se traduit pas est signalé `protege` et transmis
     quand même : le modèle a besoin de la phrase entière pour bien traduire ce
     qui l'entoure, et il rend ces morceaux intacts.
     ========================================================================= */

  // Conteneurs dont le texte n'est pas de la prose. Le code et les diagrammes parlent
  // une langue qui n'est celle de personne.
  function trZoneExclue(el) {
    while (el && el.nodeName !== 'BODY') {
      var n = el.nodeName;
      if (n === 'PRE' || n === 'SCRIPT' || n === 'STYLE' || n === 'SVG' || n === 'svg') return true;
      if (el.classList && (el.classList.contains('mermaid') ||
                           el.classList.contains('okia-math') ||
                           el.classList.contains('okia-map') ||
                           el.classList.contains('okia-graphique') ||
                           el.classList.contains('ner-legend'))) return true;
      el = el.parentNode;
    }
    return false;
  }

  // Ce qui se lit sans se traduire. Une cible de wiki-lien traduite casse le coffre,
  // un nom d'entité traduit casse la coloration, une URL traduite casse le lien.
  var TR_URL_RE = /^\s*(?:https?:\/\/|www\.|mailto:)\S+\s*$/i;

  function trProtege(node) {
    var p = node.parentNode;
    if (!p) return true;
    var n = p.nodeName;
    if (n === 'CODE' || n === 'KBD' || n === 'SAMP' || n === 'VAR') return true;
    if (p.classList && (p.classList.contains('wiki-link') ||
                        p.classList.contains('ner-tag'))) return true;
    return TR_URL_RE.test(node.nodeValue);
  }

  // Le bloc d'un nœud : son plus proche ancêtre qui se lit d'un seul tenant. C'est
  // l'unité de traduction — une phrase coupée en deux requêtes se traduit deux fois
  // moins bien — et l'unité d'animation.
  var TR_BLOC_RE = /^(P|LI|H1|H2|H3|H4|H5|H6|TD|TH|DT|DD|FIGCAPTION|CAPTION|BLOCKQUOTE|DIV)$/;

  function trBlocDe(node, racine) {
    var el = node.parentNode;
    while (el && el !== racine) {
      if (el.nodeType === 1 && TR_BLOC_RE.test(el.nodeName)) return el;
      el = el.parentNode;
    }
    return racine;
  }

  /* Les retours à la ligne de rédaction, et pourquoi il faut les effacer avant de traduire.

     `breaks: true` rend chaque retour à la ligne du fichier source par un <br>. Or dans un
     Markdown écrit à la main, une phrase court souvent sur deux ou trois lignes : ces <br>
     ne portent aucun sens, ils viennent de la largeur de l'éditeur.

     Le modèle, lui, voit alors trois morceaux au lieu d'une phrase, et il traduit chacun
     pour lui-même. « wie es das | Gemeindegesetz vorschreibt » revenait en « conformément
     à l'article 3 la | de loi communale » : deux moitiés qui ne se rejoignent pas. Ce
     n'est pas un problème de mise en page — c'est la traduction elle-même qui est fausse.

     On efface donc ces coupures et l'on recolle les nœuds AVANT la collecte : le modèle
     reçoit la phrase entière. Le retour à l'original les remet, avec le <br> d'origine à
     l'endroit exact où il était.

     Un <br> voulu — une adresse, une strophe — n'est pas touché : ses lignes sont courtes
     et se terminent proprement. C'est une règle grossière, mais elle ne se trompe que
     dans un sens : au pire elle laisse une coupure, elle n'en invente jamais. */
  var TR_LIGNE_REDACTION = 60;   // en deçà, la ligne est probablement voulue
  var TR_FINS_DE_PHRASE = '.!?:;…»)]}';

  function trBrDeRedaction(bloc) {
    var res = [], courant = '';
    var enfants = Array.prototype.slice.call(bloc.childNodes);
    for (var i = 0; i < enfants.length; i++) {
      var n = enfants[i];
      if (n.nodeType === 1 && n.nodeName === 'BR') {
        var t = courant.replace(/\s+$/, '');
        if (t.length >= TR_LIGNE_REDACTION &&
            TR_FINS_DE_PHRASE.indexOf(t.slice(-1)) === -1) {
          res.push(n);
        }
        courant = '';
      } else {
        courant += (n.textContent || '');
      }
    }
    return res;
  }

  /* Efface les coupures de rédaction et recolle les nœuds de texte qu'elles séparaient.
     Rend de quoi tout remettre en place. */
  function trAplanir(bloc) {
    var brs = trBrDeRedaction(bloc);
    if (!brs.length) return null;
    var ops = [];
    // Du dernier au premier : fusionner en avançant décalerait les suivants.
    for (var i = brs.length - 1; i >= 0; i--) {
      var br = brs[i];
      var avant = br.previousSibling, apres = br.nextSibling;
      if (!avant || avant.nodeType !== 3 || !apres || apres.nodeType !== 3) continue;
      var coupure = avant.nodeValue.length;
      bloc.removeChild(br);
      avant.nodeValue = avant.nodeValue + ' ' + apres.nodeValue;
      bloc.removeChild(apres);
      ops.push({ noeud: avant, coupure: coupure, br: br });
    }
    return ops.length ? ops : null;
  }

  /* Remet les coupures là où elles étaient. Appliqué après avoir rendu les textes
     d'origine, il redonne le bloc au caractère près. */
  function trDeplier(ops) {
    if (!ops) return;
    for (var i = 0; i < ops.length; i++) {
      var op = ops[i], n = op.noeud;
      if (!n.parentNode) continue;
      var texte = n.nodeValue;
      if (texte.length < op.coupure) continue;
      var suite = texte.slice(op.coupure + 1);   // l'espace posé à la fusion
      n.nodeValue = texte.slice(0, op.coupure);
      var neuf = document.createTextNode(suite);
      n.parentNode.insertBefore(neuf, n.nextSibling);
      n.parentNode.insertBefore(op.br, neuf);
    }
  }

  var trEtat = { blocs: [], actif: false, derniereAnimation: 0, racine: null };

  /* Les deux sens de la traduction, texte à texte. Les nœuds mémorisés suffisent tant
     que personne n'y touche — mais une recherche remplace les nœuds trouvés par un
     <mark> et des nœuds neufs, et nos références deviennent des orphelins. Écrire dedans
     ne fait rien de visible, et le bloc se retrouve moitié dans une langue, moitié dans
     l'autre. Ces tables sont le filet : elles ne dépendent d'aucun nœud. */
  var trTables = { versTraduit: {}, versOriginal: {} };

  /* Cadence minimale entre deux fondus. Elle ne freine que l'animation, jamais la
     disponibilité du texte : un bloc qui arrive trop vite après le précédent est écrit
     immédiatement, simplement sans fondu. Rien n'attend un décompte cosmétique.

     En pratique le modèle rend un bloc par seconde environ — mesuré au banc, 171
     caractères par seconde — donc ce garde-fou ne sert que pour une rafale de blocs
     courts : une ligne de tableau, une suite de titres. */
  var TR_CADENCE_MS = 50;

  /* Numérote les blocs et rend la liste de ce qu'il y a à traduire, dans l'ordre du
     document. `haut` sert à ordonner la vague depuis le premier bloc visible, et
     `signes` à mesurer l'avancement en caractères plutôt qu'en blocs — un titre et un
     paragraphe de trente lignes ne pèsent pas pareil. */
  function trCollecter(racine, garderTables) {
    // Le lecteur travaille sur #content ; le diaporama sur la diapositive courante, et
    // l'export sur un conteneur hors écran. Le mécanisme est le même, seule la racine
    // change.
    var container = racine || document.getElementById('content');
    if (!garderTables) trTables = { versTraduit: {}, versOriginal: {} };
    trEtat = { blocs: [], actif: false, derniereAnimation: 0, racine: container };
    if (!container) return [];

    // Une traduction en place doit être défaite AVANT de recollecter, sinon les textes
    // traduits deviendraient les « originaux » et l'original vrai serait perdu — le
    // retour en arrière ne rendrait plus rien.
    if (trEtat.actif) trRestaurer();

    // Une recherche en cours a remplacé des nœuds de texte par des <mark> : nos
    // références seraient périmées avant d'avoir servi. (Le diaporama n'a pas de
    // recherche ; l'appel est sans effet là-bas.)
    clearSearch();
    container.querySelectorAll('[data-okia-tr]').forEach(function (el) {
      el.removeAttribute('data-okia-tr');
      el.removeAttribute('data-okia-tr-fait');
    });

    // Les coupures de rédaction s'effacent AVANT la collecte : le modèle doit recevoir
    // des phrases entières, pas des tronçons de ligne.
    var aplanis = [];
    container.querySelectorAll('p, li, td, th, dd, figcaption, blockquote').forEach(function (el) {
      var ops = trAplanir(el);
      if (ops) aplanis.push({ el: el, ops: ops });
    });

    var walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT, null);
    var bruts = [], node;
    while ((node = walker.nextNode())) {
      if (!node.nodeValue || !/\S/.test(node.nodeValue)) continue;
      if (trZoneExclue(node.parentNode)) continue;
      var bloc = trBlocDe(node, container);
      var rang = bloc.__okiaTrRang;
      if (rang === undefined) {
        rang = bruts.length;
        bloc.__okiaTrRang = rang;
        bruts.push({ el: bloc, noeuds: [], protege: [], originaux: [] });
      }
      bruts[rang].noeuds.push(node);
      bruts[rang].protege.push(trProtege(node));
      bruts[rang].originaux.push(node.nodeValue);
    }
    bruts.forEach(function (b) { delete b.el.__okiaTrRang; });

    // Un bloc entièrement protégé — une ligne de code, un nom d'entité seul — n'a rien
    // à faire dans la file : il coûterait une requête pour se rendre inchangé.
    trEtat.blocs = bruts.filter(function (b) { return b.protege.indexOf(false) !== -1; });
    trEtat.aplanis = aplanis;

    return trEtat.blocs.map(function (b, i) {
      b.el.setAttribute('data-okia-tr', String(i));
      // L'ordre d'origine, pour pouvoir le rendre : chaque enfant et le voisin devant
      // lequel il se tenait.
      b.ordre = Array.prototype.slice.call(b.el.childNodes).map(function (n) {
        return { noeud: n, suivant: n.nextSibling };
      });
      var rect = b.el.getBoundingClientRect();
      var parts = [];
      for (var j = 0; j < b.noeuds.length; j++) {
        parts.push({ i: j, texte: b.originaux[j], protege: b.protege[j] });
      }
      return {
        id: i,
        haut: Math.round(rect.top + (window.scrollY || 0)),
        signes: b.originaux.join('').length,
        parts: parts
      };
    });
  }

  /* L'unité d'un nœud : son plus haut ancêtre encore à l'intérieur du bloc. Pour un mot
     en gras c'est le <strong>, pour un libellé de lien c'est le <a>. C'est ce qu'on
     déplace — jamais ce qu'on recrée. */
  function trUnite(noeud, bloc) {
    var el = noeud;
    while (el.parentNode && el.parentNode !== bloc) el = el.parentNode;
    return el.parentNode === bloc ? el : null;
  }

  /* Les <br> découpent le bloc en segments qui se lisent séparément : `breaks: true`
     rend chaque retour à la ligne du Markdown, et deux phrases ainsi séparées ne doivent
     jamais échanger leurs morceaux. On réordonne à l'intérieur d'un segment, pas au
     travers. */
  function trSegments(bloc) {
    var segments = [], courant = [];
    var enfants = Array.prototype.slice.call(bloc.childNodes);
    for (var i = 0; i < enfants.length; i++) {
      if (enfants[i].nodeType === 1 && enfants[i].nodeName === 'BR') {
        segments.push(courant); courant = [];
      } else {
        courant.push(enfants[i]);
      }
    }
    segments.push(courant);
    return segments;
  }

  /* Remet les unités dans l'ordre du texte traduit.

     C'est la pièce qui manquait, et elle ne se voyait qu'à l'écran : « Tout est publié
     sur [le site communal]. » devient « Alles wird auf der Gemeindeseite veröffentlicht. »
     — l'allemand rejette le participe à la fin. Les morceaux reviennent chacun juste, mais
     l'ordre des nœuds du DOM est celui du français : replacer chaque morceau chez lui
     rendait « Alles wird auf veröffentlicht der Gemeindeseite. » Chaque mot correct, la
     phrase fausse.

     On ne recrée rien : le <a> et le <strong> sont les mêmes objets, ils changent de
     place. Un segment qui contient autre chose que du texte collecté — une image, une
     puce dessinée — n'est pas réordonné : mieux vaut un ordre d'origine lisible qu'un
     déplacement qui emporterait ce qu'on ne sait pas lire. */
  function trReordonner(b, sequence) {
    var bloc = b.el;
    var uniteDe = [];
    for (var j = 0; j < b.noeuds.length; j++) uniteDe[j] = trUnite(b.noeuds[j], bloc);

    trSegments(bloc).forEach(function (segment) {
      // Les nœuds blancs entre deux éléments ne portent pas de sens : ils ne bloquent pas.
      var utiles = segment.filter(function (n) {
        return !(n.nodeType === 3 && !/\S/.test(n.nodeValue));
      });
      if (utiles.length < 2) return;

      // Chaque unité du segment doit être connue, sinon on ne touche à rien.
      var connues = utiles.every(function (u) { return uniteDe.indexOf(u) !== -1; });
      if (!connues) return;

      var voulu = [];
      for (var k = 0; k < sequence.length; k++) {
        var u = uniteDe[sequence[k].i];
        if (u && utiles.indexOf(u) !== -1 && voulu.indexOf(u) === -1) voulu.push(u);
      }
      if (voulu.length !== utiles.length) return;

      var identique = voulu.every(function (u, i) { return u === utiles[i]; });
      if (identique) return;

      // Réinsérer avant ce qui suit le segment : le <br> reste où il est.
      var ancre = utiles[utiles.length - 1].nextSibling;
      voulu.forEach(function (u) { bloc.insertBefore(u, ancre); });
    });
  }

  /* Le calque de transition, à l'échelle du bloc.

     Trois temps : cloner le bloc et poser le clone exactement par-dessus ; écrire la
     traduction dans le bloc réel, sous le clone, que le lecteur ne voit donc pas
     changer ; animer la hauteur vers sa nouvelle valeur et effacer le clone en fondu.
     Le changement de longueur est absorbé par une transition au lieu d'un saut.

     `aria-hidden` sur le clone, sans quoi un lecteur d'écran lirait tout en double. */
  function trAnimer(bloc, ecrire) {
    // Un lecteur qui a demandé moins d'animations n'en veut pas non plus ici.
    var sobre = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (sobre || !bloc.getBoundingClientRect) { ecrire(); return; }

    var rect = bloc.getBoundingClientRect();
    var hauteurAvant = rect.height;

    var clone = bloc.cloneNode(true);
    clone.className = (clone.className ? clone.className + ' ' : '') + 'okia-tr-clone';
    clone.setAttribute('aria-hidden', 'true');
    clone.removeAttribute('id');
    clone.removeAttribute('data-okia-tr');
    clone.style.left = (bloc.offsetLeft) + 'px';
    clone.style.top = (bloc.offsetTop) + 'px';
    clone.style.width = rect.width + 'px';
    clone.style.height = hauteurAvant + 'px';
    var hote = bloc.offsetParent || bloc.parentNode;
    hote.appendChild(clone);

    ecrire();

    // Mesurer la nouvelle hauteur sans la montrer : on fige l'ancienne, on lit la
    // nouvelle, puis on laisse la transition faire le chemin.
    bloc.setAttribute('data-okia-tr-anime', '1');
    bloc.style.height = hauteurAvant + 'px';
    var hauteurApres = bloc.scrollHeight;
    // Forcer un reflow, sinon le navigateur groupe les deux hauteurs et rien ne bouge.
    void bloc.offsetHeight;
    bloc.style.height = hauteurApres + 'px';
    clone.classList.add('okia-tr-clone-parti');

    window.setTimeout(function () {
      bloc.style.height = '';
      bloc.removeAttribute('data-okia-tr-anime');
      if (clone.parentNode) clone.parentNode.removeChild(clone);
    }, 240);
  }

  /* Réécrit un bloc. `sequence` arrive dans l'ordre du texte traduit, pas dans celui du
     document. Les morceaux protégés y figurent — c'est ainsi qu'on sait où ils ont
     atterri — mais leur texte n'est jamais réécrit : ils sont revenus intacts ou ils sont
     revenus faux, et dans les deux cas l'original est la bonne valeur. */
  function trAppliquer(id, sequence, reordonner, anime) {
    var b = trEtat.blocs[id];
    if (!b || !sequence) return false;
    var ecrire = function () {
      for (var k = 0; k < sequence.length; k++) {
        var j = sequence[k].i;
        if (typeof j !== 'number' || j < 0 || j >= b.noeuds.length) continue;
        if (b.protege[j]) continue;
        b.noeuds[j].nodeValue = String(sequence[k].texte);
      }
      // `reordonner` vaut faux quand un nœud a reçu du texte à deux endroits de la
      // phrase : le DOM ne sait pas le représenter, et l'ordre du français reste alors
      // le moins mauvais — entier, quoique dans la syntaxe de départ.
      if (reordonner !== false) trReordonner(b, sequence);
    };
    var r = b.el.getBoundingClientRect();
    var visible = r.bottom > 0 && r.top < (window.innerHeight || 0);

    if (anime === false || !visible) {
      // Hors de l'écran, l'animation ne dit rien à personne — et au-dessus, elle ferait
      // pire : un bloc qui grandit là pousse tout le reste et le lecteur perd sa ligne.
      // La reprise silencieuse de ce qui précède l'écran est exactement ce cas. On écrit
      // d'un coup et on rend au lecteur les pixels que le texte vient de lui prendre.
      var hautAvant = b.el.getBoundingClientRect().height;
      ecrire();
      var auDessus = b.el.getBoundingClientRect().bottom <= 0;
      var delta = b.el.getBoundingClientRect().height - hautAvant;
      if (auDessus && Math.abs(delta) > 0.5) window.scrollBy(0, delta);
    } else if (Date.now() - trEtat.derniereAnimation < TR_CADENCE_MS) {
      ecrire();
    } else {
      trEtat.derniereAnimation = Date.now();
      trAnimer(b.el, ecrire);
    }
    // Mémorisé pour la bascule : revenir à la traduction ne doit rien recalculer, la
    // traduction a déjà coûté ses secondes.
    b.traduit = { sequence: sequence, reordonner: reordonner !== false };
    for (var m = 0; m < sequence.length; m++) {
      var idx = sequence[m].i;
      if (typeof idx !== 'number' || idx < 0 || idx >= b.originaux.length) continue;
      if (b.protege[idx]) continue;
      trTables.versTraduit[b.originaux[idx]] = String(sequence[m].texte);
      trTables.versOriginal[String(sequence[m].texte)] = b.originaux[idx];
    }
    b.el.setAttribute('data-okia-tr-fait', '1');
    trEtat.actif = true;
    return true;
  }

  /* Bascule entre l'original et la traduction. C'est la contrepartie d'une traduction
     automatique annoncée : l'original reste à un geste, et le geste est instantané —
     les deux versions sont là, rien n'est refait. */
  function trBasculer(traduit) {
    // Les nœuds ont-ils survécu depuis la collecte ? Une recherche en remplace, et
    // écrire dans un orphelin ne fait rien de visible — le bloc resterait à moitié
    // traduit. Dans ce cas on passe par les tables, qui ne dépendent d'aucun nœud.
    if (!trNoeudsIntacts()) {
      var container = trEtat.racine || document.getElementById('content');
      // `clearSearch` refusionne les nœuds qu'elle avait coupés : les textes redeviennent
      // entiers, donc reconnaissables dans la table.
      clearSearch();
      trReecrireParTable(container,
                         traduit ? trTables.versTraduit : trTables.versOriginal,
                         !!traduit);
      trEtat.actif = !!traduit;
      return trEtat.actif;
    }
    if (traduit) {
      // Les coupures de rédaction sont revenues avec l'original : il faut les effacer de
      // nouveau, sinon les nœuds mémorisés ne portent plus que la première moitié de leur
      // texte et la traduction s'écrirait dans un fragment. Refusionner rend aux
      // références leur validité, puisque la fusion se fait dans le nœud de gauche.
      if (!trEtat.aplanis || !trEtat.aplanis.length) {
        var repris = [];
        trEtat.blocs.forEach(function (b) {
          var ops = trAplanir(b.el);
          if (ops) repris.push({ el: b.el, ops: ops });
        });
        trEtat.aplanis = repris;
      }
      trEtat.blocs.forEach(function (b, i) {
        if (b.traduit) trAppliquer(i, b.traduit.sequence, b.traduit.reordonner, false);
      });
      trEtat.actif = true;
    } else if (trEtat.actif) {
      trRestaurer();
    }
    return trEtat.actif;
  }

  /* Réécrit par la table, sans recollecter. Recollecter remplacerait `trEtat` et
     jetterait ce que chaque bloc sait de sa propre traduction — la bascule suivante
     n'aurait plus rien à reposer. On se contente donc de parcourir les nœuds vivants. */
  function trReecrireParTable(container, table, marquer) {
    if (!container || !table) return 0;
    var walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT, null);
    var cibles = [], node;
    while ((node = walker.nextNode())) {
      if (!node.nodeValue || !/\S/.test(node.nodeValue)) continue;
      if (trZoneExclue(node.parentNode)) continue;
      if (Object.prototype.hasOwnProperty.call(table, node.nodeValue)) cibles.push(node);
    }
    cibles.forEach(function (n) {
      n.nodeValue = table[n.nodeValue];
      // La marque suit le texte : un bloc revenu à l'original n'est plus « traduit », et
      // c'est elle que le style et les tests regardent.
      var bloc = n.parentNode;
      while (bloc && bloc !== container && !(bloc.getAttribute && bloc.getAttribute('data-okia-tr'))) {
        bloc = bloc.parentNode;
      }
      if (bloc && bloc.setAttribute) {
        if (marquer) bloc.setAttribute('data-okia-tr-fait', '1');
        else bloc.removeAttribute('data-okia-tr-fait');
      }
    });
    return cibles.length;
  }

  /* Vrai tant que chaque nœud collecté est encore dans le document. */
  function trNoeudsIntacts() {
    for (var i = 0; i < trEtat.blocs.length; i++) {
      var noeuds = trEtat.blocs[i].noeuds;
      for (var j = 0; j < noeuds.length; j++) {
        if (!noeuds[j].isConnected) return false;
      }
    }
    return true;
  }

  /* L'original reste à un geste : c'est la contrepartie d'une traduction automatique
     annoncée. Rien n'est recalculé, les textes d'origine n'ont jamais quitté la page. */
  function trRestaurer() {
    if (!trNoeudsIntacts()) return trBasculer(false) ? 0 : trEtat.blocs.length;
    trEtat.blocs.forEach(function (b) {
      for (var j = 0; j < b.noeuds.length; j++) b.noeuds[j].nodeValue = b.originaux[j];
      // Les unités ont pu changer de place pour suivre la syntaxe de la langue d'arrivée :
      // rendre le texte sans rendre l'ordre laisserait un original en désordre.
      if (b.ordre) {
        for (var k = 0; k < b.ordre.length; k++) {
          b.el.insertBefore(b.ordre[k].noeud, b.ordre[k].suivant);
        }
      }
      b.el.removeAttribute('data-okia-tr-fait');
    });
    // Les textes d'origine sont revenus ; les coupures de rédaction peuvent reprendre
    // leur place, et le bloc redevient ce qu'il était au caractère près.
    (trEtat.aplanis || []).forEach(function (a) { trDeplier(a.ops); });
    trEtat.aplanis = [];
    // `b.traduit` survit : c'est ce qui permet de revenir à la traduction sans la refaire.
    trEtat.actif = false;
    return trEtat.blocs.length;
  }

  /* Où en est le lecteur : de quoi ordonner la vague depuis le premier bloc visible
     plutôt que depuis le début du fichier. */
  function trVue() {
    return {
      defilement: Math.round(window.scrollY || 0),
      hauteur: Math.round(window.innerHeight || 0),
      actif: trEtat.actif,
      blocs: trEtat.blocs.length,
      coupures: (function () {
        var c = document.getElementById('content');
        return c ? c.querySelectorAll('br').length : 0;
      })(),
      aplanis: (trEtat.aplanis || []).length
    };
  }

  /* =========================================================================
     TRADUCTION — les libellés qui ne sont pas dans le texte : Mermaid et cartes.

     Le README prévient : ces deux-là se dessinent en différé, et leurs libellés
     doivent être traduits avant le rendu, sinon il faut redessiner — « et une carte
     qui se redessine, cela se voit ». Chacun s'en tire autrement.

     Une carte ne se redessine pas du tout : le libellé d'un marqueur vit dans une
     bulle qui ne s'ouvre qu'au clic. On réécrit la bulle, la carte ne bouge pas.

     Un diagramme, lui, doit être redessiné — mais c'est un SVG statique, pas une
     carte vivante : le fondu du bloc couvre le remplacement. On traduit les seuls
     libellés, jamais la syntaxe : `flowchart TD` reste `flowchart TD`, et le banc a
     montré qu'une traduction du texte brut le retournait en « Flowchart TD ».
     ========================================================================= */

  /* Les libellés d'une source Mermaid : ce qui est entre crochets, accolades,
     parenthèses ou barres verticales. Le reste — mots-clés, identifiants de nœuds,
     flèches — n'est pas de la langue. */
  var TR_MERMAID_RE = /(\[|\{\{|\{|\(\(|\(|\|)([^\[\]\{\}\(\)\|\n]{2,})(\]|\}\}|\}|\)\)|\)|\|)/g;

  function trLibellesMermaid(src) {
    var libelles = [];
    src.replace(TR_MERMAID_RE, function (tout, ouvre, texte, ferme) {
      var net = texte.trim();
      // Ce qui est entre délimiteurs EST un libellé : les identifiants de nœuds se
      // tiennent devant le crochet, jamais dedans. Écarter ici ce qui « ressemble à un
      // identifiant » coûtait les libellés d'un seul mot — « Oui », « Non » — qui sont
      // précisément ceux des branches d'un organigramme.
      if (net && /[A-Za-zÀ-ÿ]/.test(net)) libelles.push(net);
      return tout;
    });
    return libelles;
  }

  function trRemplacerLibelles(src, table) {
    return src.replace(TR_MERMAID_RE, function (tout, ouvre, texte, ferme) {
      var net = texte.trim();
      if (Object.prototype.hasOwnProperty.call(table, net)) {
        return ouvre + table[net] + ferme;
      }
      return tout;
    });
  }

  /* Rend la liste de ce qui reste à traduire hors du texte courant : un tableau
     d'entrées { genre, cle, texte }. Swift les traite comme des blocs ordinaires. */
  function trCollecterExtras(racine) {
    var container = racine || document.getElementById('content');
    if (!container) return [];
    var extras = [];

    container.querySelectorAll('pre.mermaid').forEach(function (pre, i) {
      var src = pre.getAttribute('data-okia-src') || '';
      var vus = {};
      trLibellesMermaid(src).forEach(function (texte) {
        if (vus[texte]) return;
        vus[texte] = true;
        extras.push({ genre: 'mermaid', cle: 'm' + i, texte: texte });
      });
    });

    container.querySelectorAll('.okia-map').forEach(function (el, i) {
      (el._okiaMarqueurs || []).forEach(function (m, j) {
        extras.push({ genre: 'carte', cle: 'c' + i + '.' + j, texte: m.label });
      });
    });

    return extras;
  }

  /* Réécrit les libellés traduits. `table` associe le texte d'origine à sa traduction. */
  function trAppliquerExtras(table, racine) {
    var container = racine || document.getElementById('content');
    if (!container) return Promise.resolve(0);
    var faits = 0;

    container.querySelectorAll('.okia-map').forEach(function (el) {
      (el._okiaMarqueurs || []).forEach(function (m) {
        var trad = table[m.label];
        if (!trad) return;
        m.marker.setPopupContent('<strong>' + escapeHtml(trad) + '</strong>');
        if (m.marker.getTooltip()) m.marker.setTooltipContent(escapeHtml(trad));
        faits++;
      });
    });

    var diagrammes = [];
    container.querySelectorAll('pre.mermaid').forEach(function (pre) {
      var src = pre.getAttribute('data-okia-src') || '';
      var nouveau = trRemplacerLibelles(src, table);
      if (nouveau === src) return;
      if (!pre.hasAttribute('data-okia-src-fr')) pre.setAttribute('data-okia-src-fr', src);
      pre.setAttribute('data-okia-src', nouveau);
      pre.removeAttribute('data-processed');
      pre.textContent = nouveau;
      diagrammes.push(pre);
      faits++;
    });

    if (!diagrammes.length) return Promise.resolve(faits);
    // Un seul redessin, pour tous les diagrammes à la fois.
    return renderMermaid(container, '').then(function () { return faits; });
  }

  /* Rend aux diagrammes leur source d'origine — pendant du retour à l'original. */
  function trRestaurerExtras(tableInverse, racine) {
    var container = racine || document.getElementById('content');
    if (!container) return Promise.resolve(0);

    container.querySelectorAll('.okia-map').forEach(function (el) {
      (el._okiaMarqueurs || []).forEach(function (m) {
        m.marker.setPopupContent('<strong>' + escapeHtml(m.label) + '</strong>');
        if (m.marker.getTooltip()) m.marker.setTooltipContent(escapeHtml(m.label));
      });
    });

    var diagrammes = [];
    container.querySelectorAll('pre.mermaid[data-okia-src-fr]').forEach(function (pre) {
      var origine = pre.getAttribute('data-okia-src-fr');
      pre.setAttribute('data-okia-src', origine);
      pre.removeAttribute('data-processed');
      pre.textContent = origine;
      diagrammes.push(pre);
    });
    if (!diagrammes.length) return Promise.resolve(0);
    return renderMermaid(container, '').then(function () { return diagrammes.length; });
  }

  /* Applique une table « texte d'origine → traduction » à un conteneur, sans modèle et
     sans aller-retour. C'est ce qui permet à l'export PowerPoint de porter la traduction :
     il rend chaque diapositive hors écran, et l'on y repose ce qui a déjà été traduit. */
  function trAppliquerMemoire(racine, table) {
    // `true` : ne pas vider les tables de bascule, dont on se sert précisément ici.
    var blocs = trCollecter(racine, true);
    var faits = 0;
    blocs.forEach(function (b) {
      var sequence = [];
      var connu = false;
      b.parts.forEach(function (part) {
        var trad = (!part.protege && Object.prototype.hasOwnProperty.call(table, part.texte))
          ? table[part.texte] : part.texte;
        if (trad !== part.texte) connu = true;
        sequence.push({ i: part.i, texte: trad });
      });
      if (!connu) return;
      trAppliquer(b.id, sequence, false, false);
      faits++;
    });
    return faits;
  }

  /* Le titre tel qu'il s'affiche à cet instant. La barre du lecteur montre le titre du
     document : quand le document passe en allemand, elle le suit. Le coffre et les
     Récents, eux, ne bougent pas — ils indexent des fichiers, pas des affichages. */
  function trTitre() {
    var h1 = document.querySelector('#content h1.okia-title') ||
             document.querySelector('#content h1');
    return h1 ? h1.textContent.trim() : '';
  }

  /* Un export circule sans son bandeau : la mention doit voyager avec le document.
     Insérée seulement le temps de l'export — comme les cartes gelées pour l'impression —
     puis retirée, pour ne pas doubler à l'écran le bandeau qui le dit déjà. */
  function trMentionExport(texte) {
    trRetirerMention();
    if (!texte) return false;
    var titre = document.querySelector('#content h1.okia-title');
    if (!titre) return false;
    var note = document.createElement('div');
    note.className = 'okia-tr-mention';
    note.textContent = texte;
    titre.parentNode.insertBefore(note, titre.nextSibling);
    return true;
  }

  function trRetirerMention() {
    var notes = document.querySelectorAll('.okia-tr-mention');
    for (var i = 0; i < notes.length; i++) {
      if (notes[i].parentNode) notes[i].parentNode.removeChild(notes[i]);
    }
  }

  window.OKIA = {
    langue: function () { return LANG; },
    render: render,
    renderPlain: function (md) { return apresRendu(renderPlain(md)); },
    freezeMapsForPrint: freezeMapsForPrint,
    unfreezeMaps: unfreezeMaps,
    markBreakBefore: markBreakBefore,
    headings: headings,
    renderFragment: renderFragment,
    paletteDiagrammes: choisirPaletteDiagrammes,
    exportModel: exportModel,
    setFontScale: setFontScale,
    setTheme: setTheme,
    setBordsLibres: setBordsLibres,
    suivreMiroir: suivreMiroir,
    poserMiroir: poserMiroir,
    largeurNaturelle: largeurNaturelle,
    setLargeurLivre: setLargeurLivre,
    setMargeOutils: setMargeOutils,
    carteSeule: carteSeule,
    coupuresLivre: coupuresLivre,
    cacheLivre: cacheLivre,
    scrollToHeading: scrollToHeading,
    setCitePar: setCitePar,
    poserApercusLiens: poserApercusLiens,
    recevoirCodesQR: recevoirCodesQR,
    basculerCodesQR: basculerCodesQR,
    marquerNouveaux: marquerNouveaux,
    blocsLecture: blocsLecture,
    surlignerLecture: surlignerLecture,
    effacerLecture: effacerLecture,
    allerAuNouveau: allerAuNouveau,
    positionLecture: positionLecture,
    reprendreLecture: reprendreLecture,
    lacherReprise: lacherReprise,
    suivreLecture: suivreLecture,
    effacerNouveaux: effacerNouveaux,
    search: search,
    searchNext: searchNext,
    searchPrev: searchPrev,
    clearSearch: clearSearch,
    translation: {
      collect: trCollecter,
      apply: trAppliquer,
      restore: trRestaurer,
      toggle: trBasculer,
      view: trVue,
      title: trTitre,
      exportNote: trMentionExport,
      clearExportNote: trRetirerMention,
      applyMemory: trAppliquerMemoire,
      collectExtras: trCollecterExtras,
      applyExtras: trAppliquerExtras,
      restoreExtras: trRestaurerExtras
    }
  };
  // 1.7 — Les tests du rendu (Tests/Rendu, Node) : les transformations du texte, sans navigateur.
  // `OKIA_TESTS` n'est posé que par les tests ; l'app ne le voit jamais.
  if (window.OKIA_TESTS) {
    window.OKIA._tests = {
      htmlDuDocument: htmlDuDocument, svgRepare: svgRepare, parseFrontmatter: parseFrontmatter, buildHeader: buildHeader,
      titreParDefaut: titreParDefaut, codeLangue: codeLangue, parseMarkerLine: parseMarkerLine,
      parseLeafletBlock: parseLeafletBlock, b64decode: b64decode, transformCallouts: transformCallouts,
      transformFootnotes: transformFootnotes, transformHighlights: transformHighlights,
      transformWikiLinks: transformWikiLinks, transformMermaid: transformMermaid,
      reparerXychart: reparerXychart, reparerSankey: reparerSankey, imagesEmbarquees: imagesEmbarquees, transformChamps: transformChamps, analyserChamp: analyserChamp, transformTableDesMatieres: transformTableDesMatieres,
      gestesDeCarte: gestesDeCarte
    };
  }

  // Un toucher sur la page elle-même — pas sur un lien, une image, une carte, un diagramme,
  // une note ou un tableau : l'app s'en sert pour montrer ou effacer sa barre en mode livre.
  document.addEventListener('click', function (e) {
    var t = e.target;
    if (e.defaultPrevented || !t || !t.closest) return;
    if (t.closest('a, img, button, input, select, textarea, summary, table, .okia-map, .okia-graphique, ' +
                  'pre, sup.fn-ref, .fn-apercu, .ner-legend, mark.ner-tag, ' + FORNEWS_AGRANDIR)) return;
    if (window.getSelection && String(window.getSelection()).length) return;
    post('tapPage', {});
  });

  post('ready', {});
})();
