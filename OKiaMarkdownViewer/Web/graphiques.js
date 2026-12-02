/* =========================================================================
   md Viewer — un tableau devient un graphique.

   Patrick, 2/12/2026 : « un tableau devient un graphique... avec des options... cela doit être
   spectaculaire ».

   Tout tableau qui porte des nombres reçoit une seconde pastille, à côté de ⤢ : il se change en
   graphique, et revient en tableau. Sept formes — barres, barres couchées, empilées, courbes,
   aires, anneau, radar — et des options : les séries à montrer, les valeurs écrites, le tri,
   les courbes lissées, l'empilement en 100 %, lignes et colonnes inversées. Le graphique se
   dessine en mouvement quand il entre dans l'écran ; un toucher sur une barre ou un point
   ouvre la bulle de ses valeurs.

   - Le tableau reste dans la page, caché : la traduction, la recherche, les annotations et la
     lecture à voix haute le voient toujours. Traduit, il redessine le graphique.
   - Le choix est gardé par tableau (une empreinte de son contenu), sur l'appareil : le
     tableau revient en graphique à la prochaine ouverture, et dans le diaporama.
   - Word et PowerPoint reçoivent l'image du graphique, sur fond clair, avec sa légende.
   - Aucune bibliothèque : du SVG écrit ici, aux couleurs du thème de lecture.
   - Option Analytic (Patrick, 2/12/2026 : « cette fonction est bien entendu dans la version
     analytique ») : l'app pose window.okiaAnalytic, et appelle permettre() quand l'achat
     change. Sans l'option, aucune pastille ; le tableau reste un tableau.

   Fichier à part de render.js, que fornews copie mot pour mot : render.js ne fait que
   l'appeler s'il est là (window.OKIA_GRAPHIQUES).
   ========================================================================= */
(function () {
  'use strict';

  /* ---- Langue et libellés --------------------------------------------------- */

  function langue() {
    try { return (window.OKIA && window.OKIA.langue && window.OKIA.langue()) || 'fr'; } catch (e) { return 'fr'; }
  }
  var LOCALE = { fr: 'fr-CH', en: 'en-GB', de: 'de-CH', es: 'es-ES', it: 'it-CH', ja: 'ja-JP',
                 ko: 'ko-KR', 'zh-Hans': 'zh-Hans-CN', 'pt-BR': 'pt-BR', nl: 'nl-NL', ru: 'ru-RU',
                 uk: 'uk-UA', tr: 'tr-TR', vi: 'vi-VN', hi: 'hi-IN' };

  var STRINGS = {
    'Afficher en graphique': { en: 'Show as chart', de: 'Als Diagramm anzeigen', es: 'Mostrar como gráfico',
      it: 'Mostra come grafico', ja: 'グラフで表示', ko: '차트로 보기', 'zh-Hans': '以图表显示',
      'pt-BR': 'Mostrar como gráfico', nl: 'Als grafiek tonen', ru: 'Показать диаграммой',
      uk: 'Показати діаграмою', tr: 'Grafik olarak göster', vi: 'Hiển thị dạng biểu đồ', hi: 'चार्ट के रूप में दिखाएँ' },
    'Revenir au tableau': { en: 'Back to table', de: 'Zurück zur Tabelle', es: 'Volver a la tabla',
      it: 'Torna alla tabella', ja: '表に戻る', ko: '표로 돌아가기', 'zh-Hans': '返回表格',
      'pt-BR': 'Voltar à tabela', nl: 'Terug naar tabel', ru: 'Вернуться к таблице',
      uk: 'Повернутися до таблиці', tr: 'Tabloya dön', vi: 'Quay lại bảng', hi: 'तालिका पर वापस जाएँ' },
    'Forme du graphique': { en: 'Chart type', de: 'Diagrammtyp', es: 'Tipo de gráfico', it: 'Tipo di grafico',
      ja: 'グラフの種類', ko: '차트 종류', 'zh-Hans': '图表类型', 'pt-BR': 'Tipo de gráfico', nl: 'Grafiektype',
      ru: 'Тип диаграммы', uk: 'Тип діаграми', tr: 'Grafik türü', vi: 'Loại biểu đồ', hi: 'चार्ट का प्रकार' },
    'Barres': { en: 'Bars', de: 'Säulen', es: 'Barras', it: 'Barre', ja: '縦棒', ko: '세로 막대',
      'zh-Hans': '柱形', 'pt-BR': 'Barras', nl: 'Staven', ru: 'Столбцы', uk: 'Стовпці', tr: 'Sütun',
      vi: 'Cột', hi: 'स्तंभ' },
    'Barres couchées': { en: 'Horizontal bars', de: 'Balken', es: 'Barras horizontales',
      it: 'Barre orizzontali', ja: '横棒', ko: '가로 막대', 'zh-Hans': '条形', 'pt-BR': 'Barras horizontais',
      nl: 'Liggende staven', ru: 'Полосы', uk: 'Смуги', tr: 'Yatay çubuk', vi: 'Thanh ngang', hi: 'क्षैतिज बार' },
    'Empilées': { en: 'Stacked', de: 'Gestapelt', es: 'Apiladas', it: 'Impilate', ja: '積み上げ', ko: '누적',
      'zh-Hans': '堆积', 'pt-BR': 'Empilhadas', nl: 'Gestapeld', ru: 'С накоплением', uk: 'З накопиченням',
      tr: 'Yığılmış', vi: 'Xếp chồng', hi: 'स्टैक्ड' },
    'Courbes': { en: 'Lines', de: 'Linien', es: 'Líneas', it: 'Linee', ja: '折れ線', ko: '꺾은선',
      'zh-Hans': '折线', 'pt-BR': 'Linhas', nl: 'Lijnen', ru: 'Линии', uk: 'Лінії', tr: 'Çizgi',
      vi: 'Đường', hi: 'रेखा' },
    'Aires': { en: 'Areas', de: 'Flächen', es: 'Áreas', it: 'Aree', ja: '面', ko: '영역', 'zh-Hans': '面积',
      'pt-BR': 'Áreas', nl: 'Vlakken', ru: 'Области', uk: 'Області', tr: 'Alan', vi: 'Vùng', hi: 'क्षेत्र' },
    'Anneau': { en: 'Donut', de: 'Ring', es: 'Anillo', it: 'Ciambella', ja: 'ドーナツ', ko: '도넛',
      'zh-Hans': '环形', 'pt-BR': 'Rosca', nl: 'Ring', ru: 'Кольцо', uk: 'Кільце', tr: 'Halka',
      vi: 'Vành khuyên', hi: 'डोनट' },
    'Radar': { en: 'Radar', de: 'Netz', es: 'Radar', it: 'Radar', ja: 'レーダー', ko: '방사형',
      'zh-Hans': '雷达', 'pt-BR': 'Radar', nl: 'Radar', ru: 'Радар', uk: 'Радар', tr: 'Radar',
      vi: 'Radar', hi: 'रडार' },
    'Valeurs': { en: 'Values', de: 'Werte', es: 'Valores', it: 'Valori', ja: '値', ko: '값', 'zh-Hans': '数值',
      'pt-BR': 'Valores', nl: 'Waarden', ru: 'Значения', uk: 'Значення', tr: 'Değerler', vi: 'Giá trị', hi: 'मान' },
    'Trier': { en: 'Sort', de: 'Sortieren', es: 'Ordenar', it: 'Ordina', ja: '並べ替え', ko: '정렬',
      'zh-Hans': '排序', 'pt-BR': 'Ordenar', nl: 'Sorteren', ru: 'Сортировка', uk: 'Сортування',
      tr: 'Sırala', vi: 'Sắp xếp', hi: 'क्रमबद्ध' },
    'Lisser': { en: 'Smooth', de: 'Glätten', es: 'Suavizar', it: 'Smussa', ja: '滑らか', ko: '부드럽게',
      'zh-Hans': '平滑', 'pt-BR': 'Suavizar', nl: 'Vloeiend', ru: 'Сгладить', uk: 'Згладити', tr: 'Yumuşat',
      vi: 'Làm mượt', hi: 'स्मूद' },
    'Inverser': { en: 'Swap', de: 'Tauschen', es: 'Invertir', it: 'Inverti', ja: '行列を入替', ko: '행/열 전환',
      'zh-Hans': '行列互换', 'pt-BR': 'Inverter', nl: 'Omwisselen', ru: 'Поменять оси', uk: 'Поміняти осі',
      tr: 'Satır/sütun', vi: 'Đổi hàng/cột', hi: 'पंक्ति/स्तंभ बदलें' },
    'Inverser lignes et colonnes': { en: 'Swap rows and columns', de: 'Zeilen und Spalten tauschen',
      es: 'Intercambiar filas y columnas', it: 'Scambia righe e colonne', ja: '行と列を入れ替える',
      ko: '행과 열 바꾸기', 'zh-Hans': '交换行和列', 'pt-BR': 'Trocar linhas e colunas',
      nl: 'Rijen en kolommen omwisselen', ru: 'Поменять строки и столбцы', uk: 'Поміняти рядки й стовпці',
      tr: 'Satırları ve sütunları değiştir', vi: 'Đổi hàng và cột', hi: 'पंक्तियाँ और स्तंभ बदलें' },
    'Total': { en: 'Total', de: 'Gesamt', es: 'Total', it: 'Totale', ja: '合計', ko: '합계', 'zh-Hans': '总计',
      'pt-BR': 'Total', nl: 'Totaal', ru: 'Итого', uk: 'Разом', tr: 'Toplam', vi: 'Tổng', hi: 'कुल' },
    'Autres': { en: 'Other', de: 'Andere', es: 'Otros', it: 'Altri', ja: 'その他', ko: '기타', 'zh-Hans': '其他',
      'pt-BR': 'Outros', nl: 'Overig', ru: 'Прочее', uk: 'Інше', tr: 'Diğer', vi: 'Khác', hi: 'अन्य' },
    'Sans la ligne « %s »': { en: 'Without the “%s” row', de: 'Ohne die Zeile „%s“', es: 'Sin la fila «%s»',
      it: 'Senza la riga «%s»', ja: '「%s」の行を除く', ko: '"%s" 행 제외', 'zh-Hans': '不含“%s”行',
      'pt-BR': 'Sem a linha “%s”', nl: 'Zonder de rij ‘%s’', ru: 'Без строки «%s»', uk: 'Без рядка «%s»',
      tr: '“%s” satırı hariç', vi: 'Không gồm hàng “%s”', hi: '“%s” पंक्ति के बिना' },
    'Plein écran': { en: 'Full screen', de: 'Vollbild', es: 'Pantalla completa', it: 'Schermo intero',
      ja: '全画面表示', ko: '전체 화면', 'zh-Hans': '全屏', 'pt-BR': 'Tela cheia', nl: 'Volledig scherm',
      ru: 'Во весь экран', uk: 'На весь екран', tr: 'Tam ekran', vi: 'Toàn màn hình', hi: 'पूर्ण स्क्रीन' }
  };
  function TXT(fr) {
    var l = langue();
    if (l === 'fr') return fr;
    var e = STRINGS[fr];
    return (e && (e[l] || e.en)) || fr;
  }

  function esc(s) {
    return String(s).replace(/[&<>"]/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c];
    });
  }
  function r1(n) { return Math.round(n * 10) / 10; }

  /* ---- Lire le tableau ------------------------------------------------------- */

  function texteCellule(c) { return (c.textContent || '').replace(/\s+/g, ' ').trim(); }

  function lireTableau(table) {
    var lignes = [];
    Array.prototype.forEach.call(table.rows, function (tr) {
      var cells = Array.prototype.map.call(tr.cells, texteCellule);
      if (cells.length) lignes.push({ cells: cells, entete: tr.parentNode && tr.parentNode.nodeName === 'THEAD' ||
        Array.prototype.every.call(tr.cells, function (c) { return c.nodeName === 'TH'; }) });
    });
    if (!lignes.length) return null;
    var tete = lignes[0].entete ? lignes.shift().cells : null;
    // Une seconde ligne d'en-tête (rare) n'est pas une donnée.
    while (lignes.length && lignes[0].entete) lignes.shift();
    return { tete: tete, corps: lignes.map(function (l) { return l.cells; }) };
  }

  // Un nombre dans une cellule, avec ce qui l'entoure : « 12,5 % », « CHF 1'200 », « −3.4 »,
  // « (250) » des comptables. Deux nombres dans la cellule (« 2024-2025 », « 3 sur 5 ») ou du
  // texte autour : ce n'est pas une mesure.
  function jeton(txt) {
    var s = String(txt || '').replace(/[*_`]/g, '').trim();
    if (!s || s.length > 32) return null;
    var neg = false;
    var par = /^\((.*)\)$/.exec(s);
    if (par) { s = par[1].trim(); neg = true; }
    var m = /\d(?:[\d    '’.,]*\d)?/.exec(s);
    if (!m) return null;
    var avant = s.slice(0, m.index), apres = s.slice(m.index + m[0].length);
    if (/\d/.test(avant) || /\d/.test(apres)) return null;
    var signe = /[-−–]\s*$/.exec(avant);
    if (signe) { neg = !neg; avant = avant.slice(0, signe.index); }
    avant = avant.replace(/\+\s*$/, '').replace(/[≈~]/g, '').trim();
    apres = apres.trim();
    if (avant.length > 4 || apres.length > 8) return null;
    if (/\s/.test(apres.replace(/^%/, '').trim()) && apres.length > 4) return null;
    return { brut: m[0].replace(/[    '’]/g, ''), neg: neg, prefixe: avant, suffixe: apres };
  }

  // Virgule ou point décimal, colonne par colonne : « 1.234,5 » et « 1,234.5 » se lisent seuls ;
  // « 1,5 » dit la virgule ; « 1.250.000 » dit le point de milliers. Un « 1,500 » ambigu suit la
  // langue de l'app.
  function modeDecimal(bruts) {
    var v = 0, p = 0;
    bruts.forEach(function (b) {
      var iv = b.lastIndexOf(','), ip = b.lastIndexOf('.');
      var nv = (b.match(/,/g) || []).length, np = (b.match(/\./g) || []).length;
      if (nv && np) { if (iv > ip) v += 5; else p += 5; return; }
      if (nv) { if (nv > 1) p += 3; else if (b.length - iv - 1 !== 3) v += 3; return; }
      if (np) { if (np > 1) v += 3; else if (b.length - ip - 1 !== 3) p += 3; }
    });
    if (v > p) return 'virgule';
    if (p > v) return 'point';
    return /^(en|ja|ko|zh-Hans|hi)$/.test(langue()) ? 'point' : 'virgule';
  }
  function convertir(brut, mode) {
    var s = mode === 'virgule' ? brut.split('.').join('').replace(',', '.') : brut.split(',').join('');
    if ((s.match(/\./g) || []).length > 1) return NaN;
    return parseFloat(s);
  }

  var MOIS = /^(jan|fév|fev|feb|mar|mär|avr|apr|mai|may|juin|jun|juil|jul|aoû|aou|aug|sep|oct|okt|nov|déc|dec|dez|gen|ene|abr|ago|set|dic)/i;
  function temporel(t) {
    t = t.trim();
    return /^(1[5-9]|20|21)\d\d([\/\-–.](\d\d|\d{4}))?$/.test(t) ||       // 2024, 2024-25
           /^(Q|T|S|H|K)[1-4]\b/i.test(t) || /\b(Q|T|S|H)[1-4]\s*(1[5-9]|20)\d\d/i.test(t) ||
           /^\d{1,2}[.\/]\d{1,2}[.\/]\d{2,4}$/.test(t) || /^\d{4}-\d{2}(-\d{2})?$/.test(t) ||
           (MOIS.test(t) && t.length <= 16) || /^\d{1,2}(月|월)/.test(t) || /^(1[5-9]|20)\d\d年/.test(t);
  }

  var TOTAL = /^(total|totale|totaal|totaux|sous-total|subtotal|sub-total|gesamt|insgesamt|summe|somme|ensemble|tous|all|todos|tutti|合計|合计|总计|총계|합계|итого|всего|разом|усього|toplam|tổng|tổng cộng|कुल)\b/i;
  var RANG = /^(#|n°|no\.?|nº|rang|rank|position|pos\.?|platz|puesto|posizione|順位|순위|排名|место|місце|sıra|hạng|क्रम)$/i;

  function analyser(table) {
    var t = lireTableau(table);
    if (!t || t.corps.length < 2) return null;
    var nCol = 0;
    t.corps.forEach(function (l) { nCol = Math.max(nCol, l.length); });
    if (t.tete) nCol = Math.max(nCol, t.tete.length);
    if (nCol < 2 && t.corps.length < 2) return null;

    var cols = [];
    for (var c = 0; c < nCol; c++) {
      var cells = t.corps.map(function (l) { return l[c] || ''; });
      var pleines = cells.filter(function (x) { return x && !/^[—–\-·.…\s]+$/.test(x); });
      var jets = cells.map(jeton);
      var bons = jets.filter(Boolean);
      var mode = modeDecimal(bons.map(function (j) { return j.brut; }));
      var dec = 0;
      var valeurs = jets.map(function (j) {
        if (!j) return null;
        var v = convertir(j.brut, mode);
        if (!isFinite(v)) return null;
        var sep = mode === 'virgule' ? j.brut.lastIndexOf(',') : j.brut.lastIndexOf('.');
        if (sep >= 0) dec = Math.max(dec, Math.min(2, j.brut.length - sep - 1));
        return j.neg ? -v : v;
      });
      var compte = valeurs.filter(function (v) { return v !== null; }).length;
      // L'unité la plus fréquente : « % », « CHF », « Mds ».
      var unites = {};
      bons.forEach(function (j) {
        var u = j.suffixe ? 's:' + j.suffixe : (j.prefixe ? 'p:' + j.prefixe : '');
        unites[u] = (unites[u] || 0) + 1;
      });
      var unite = '', max = 0;
      Object.keys(unites).forEach(function (u) { if (unites[u] > max) { max = unites[u]; unite = u; } });
      cols.push({
        nom: t.tete ? (t.tete[c] || '') : '',
        cells: cells,
        valeurs: valeurs,
        numerique: compte >= 2 && compte >= 0.6 * pleines.length,
        temporel: pleines.length >= 2 && pleines.filter(temporel).length >= 0.7 * pleines.length,
        unite: unite ? { texte: unite.slice(2), prefixe: unite.charAt(0) === 'p' } : null,
        dec: dec
      });
    }

    var lab = -1;
    if (!cols[0].numerique || cols[0].temporel) lab = 0;
    else for (var k = 1; k < cols.length; k++) if (!cols[k].numerique) { lab = k; break; }
    if (lab < 0) lab = 0;

    var series = [];
    cols.forEach(function (col, i) {
      if (i === lab || !col.numerique) return;
      series.push({ col: i, nom: col.nom || ('#' + (i + 1)), valeurs: col.valeurs, unite: col.unite, dec: col.dec });
    });
    if (!series.length) return null;

    // Les lignes de total écrasent les autres : écartées, et dites sous le graphique.
    var categories = [], garde = [], ecartees = [];
    cols[lab].cells.forEach(function (lib, i) {
      var vides = series.every(function (s) { return s.valeurs[i] === null; });
      if (vides) return;
      if (TOTAL.test(lib.trim()) && t.corps.length > 2) { ecartees.push(lib); return; }
      categories.push(lib || ('#' + (i + 1)));
      garde.push(i);
    });
    if (categories.length < 2) return null;
    series.forEach(function (s) { s.valeurs = garde.map(function (i) { return s.valeurs[i]; }); });

    // Masquées d'abord : un rang (1, 2, 3…), une autre unité, ou un ordre de grandeur sans
    // commune mesure avec la première série (une population et son taux de croissance).
    var masque = {};
    var ref = series.filter(function (s) { return !RANG.test(s.nom.trim()); })[0] || series[0];
    var ampl = function (s) {
      var m = 0; s.valeurs.forEach(function (v) { if (v !== null) m = Math.max(m, Math.abs(v)); }); return m;
    };
    var ampRef = ampl(ref) || 1;
    series.forEach(function (s, i) {
      var rangee = RANG.test(s.nom.trim()) || s.valeurs.every(function (v, j) { return v === j + 1; });
      var autreUnite = (s.unite ? s.unite.texte : '') !== (ref.unite ? ref.unite.texte : '');
      var a = ampl(s);
      var horsEchelle = a && (a / ampRef > 40 || ampRef / a > 40);
      if (s !== ref && (rangee || autreUnite || horsEchelle)) masque[i] = true;
      if (s === ref && rangee) masque[i] = true;
    });
    if (series.every(function (s, i) { return masque[i]; })) masque = {};

    var empreinte = (t.tete || []).join('|') + '#' + t.corps.map(function (l) { return l.join('|'); }).join('#');
    return {
      categories: categories,
      series: series,
      temporel: cols[lab].temporel,
      titreCategories: cols[lab].nom,
      ecartees: ecartees,
      masque: masque,
      cle: hash(empreinte)
    };
  }

  function hash(s) {
    var h = 5381;
    for (var i = 0; i < s.length; i++) h = ((h << 5) + h + s.charCodeAt(i)) | 0;
    return (h >>> 0).toString(36) + s.length.toString(36);
  }

  /* ---- Ce qu'on montre : séries visibles, inversion, tri ----------------------- */

  function vue(m, e) {
    var visibles = [];
    m.series.forEach(function (s, i) { if (!e.masque[i]) visibles.push({ s: s, i: i }); });
    if (!visibles.length && m.series.length) visibles = [{ s: m.series[0], i: 0 }];
    var cats, series;
    if (e.inverse) {
      cats = visibles.map(function (v) { return v.s.nom; });
      series = [];
      m.categories.forEach(function (lib, j) {
        if (e.masqueL[j]) return;
        series.push({ nom: lib, couleur: j, valeurs: visibles.map(function (v) { return v.s.valeurs[j]; }),
                      unite: visibles[0].s.unite, dec: Math.max.apply(null, visibles.map(function (v) { return v.s.dec; })) });
      });
      if (!series.length) series = [{ nom: m.categories[0], couleur: 0, valeurs: visibles.map(function (v) { return v.s.valeurs[0]; }), unite: visibles[0].s.unite, dec: 0 }];
    } else {
      cats = m.categories.slice();
      series = visibles.map(function (v) {
        return { nom: v.s.nom, couleur: v.i, valeurs: v.s.valeurs.slice(), unite: v.s.unite, dec: v.s.dec };
      });
    }
    var ordre = cats.map(function (c, i) { return i; });
    if (e.tri) {
      var somme = function (i) {
        var t = 0; series.forEach(function (s) { t += s.valeurs[i] || 0; }); return t;
      };
      ordre.sort(function (a, b) { return e.tri * (somme(b) - somme(a)); });
    }
    return {
      categories: ordre.map(function (i) { return cats[i]; }),
      series: series.map(function (s) {
        return { nom: s.nom, couleur: s.couleur, unite: s.unite, dec: s.dec,
                 valeurs: ordre.map(function (i) { return s.valeurs[i]; }) };
      }),
      temporel: m.temporel && !e.inverse && !e.tri
    };
  }

  /* ---- Couleurs du thème ---------------------------------------------------------- */

  var CLAIRES = ['#3B7DD8', '#2BA58F', '#D9487D', '#8B63E6', '#6DAA3A', '#E0A82E', '#5C7080', '#E8972E', '#1F9BB8'];
  var SOMBRES = ['#6BA4F0', '#3FC9AE', '#F06A9B', '#A98BF5', '#8CC95A', '#F0C850', '#8FA1B0', '#F0A840', '#4CC3E0'];

  function rgb(c) {
    var d = document.createElement('div');
    d.style.color = c; d.style.display = 'none';
    document.body.appendChild(d);
    var v = getComputedStyle(d).color; d.remove();
    var m = /rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)/.exec(v);
    return m ? [+m[1], +m[2], +m[3]] : [128, 128, 128];
  }
  function teinte(c) {
    var r = c[0] / 255, g = c[1] / 255, b = c[2] / 255, mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn;
    if (!d) return { h: 0, s: 0 };
    var h = mx === r ? ((g - b) / d) % 6 : mx === g ? (b - r) / d + 2 : (r - g) / d + 4;
    return { h: (h * 60 + 360) % 360, s: d / (1 - Math.abs(mx + mn - 1) || 1) };
  }
  function hex(c) { return '#' + c.map(function (x) { return ('0' + Math.round(x).toString(16)).slice(-2); }).join(''); }

  // L'accent du thème ouvre la palette ; une couleur trop proche de lui en sort.
  function palette(el, clair) {
    var cs = getComputedStyle(el || document.documentElement);
    var lire = function (n, defaut) { var v = cs.getPropertyValue(n).trim(); return v || defaut; };
    var sombre = !clair && window.matchMedia && matchMedia('(prefers-color-scheme: dark)').matches;
    var accent = rgb(lire('--accent', '#E8972E'));
    var ta = teinte(accent);
    var base = (sombre ? SOMBRES : CLAIRES).filter(function (c) {
      var t = teinte(rgb(c)), dh = Math.abs(t.h - ta.h);
      return Math.min(dh, 360 - dh) > 28 || ta.s < 0.15;
    });
    return {
      series: [hex(accent)].concat(base),
      texte: clair ? '#111111' : hex(rgb(lire('--fg', '#111'))),
      discret: clair ? '#6b6b63' : hex(rgb(lire('--muted', '#6b6b63'))),
      grille: clair ? '#E8E6E0' : hex(rgb(lire('--rule', '#E8E6E0'))),
      fond: clair ? '#FFFFFF' : hex(rgb(lire('--card-bg', '#FFFFFF'))),
      police: (lire('--font-body', '') || '-apple-system, Helvetica, Arial, sans-serif').replace(/"/g, "'"),
      policeTitre: (lire('--font-heading', '') || '-apple-system, Helvetica, Arial, sans-serif').replace(/"/g, "'")
    };
  }
  function couleur(p, i) { return p.series[i % p.series.length]; }

  /* ---- Mesures et nombres ---------------------------------------------------------- */

  var toile = null;
  function largeur(s, taille, gras) {
    if (!toile) toile = document.createElement('canvas').getContext('2d');
    toile.font = (gras ? '600 ' : '') + taille + 'px -apple-system, Helvetica, Arial, sans-serif';
    return toile.measureText(s).width;
  }
  function couper(s, max, taille) {
    if (largeur(s, taille) <= max) return s;
    while (s.length > 1 && largeur(s + '…', taille) > max) s = s.slice(0, -1);
    return s.trim() + '…';
  }

  function format(serie, compact) {
    var u = serie && serie.unite, dec = serie ? serie.dec : 0;
    var opts = compact ? { notation: 'compact', maximumFractionDigits: 1 } : { maximumFractionDigits: dec };
    var nf;
    try { nf = new Intl.NumberFormat(LOCALE[langue()] || 'fr-CH', opts); }
    catch (e) { nf = new Intl.NumberFormat('en-GB', { maximumFractionDigits: dec }); }
    return function (v) {
      if (v === null || v === undefined || !isFinite(v)) return '—';
      var s = nf.format(v);
      if (!u || !u.texte) return s;
      if (u.prefixe) return u.texte + (/^[A-Za-z]/.test(u.texte) ? ' ' : '') + s;
      if (u.texte === '%') return s + (langue() === 'fr' ? ' %' : '%');
      return s + ' ' + u.texte;
    };
  }
  function formatPct(v) {
    return new Intl.NumberFormat(LOCALE[langue()] || 'fr-CH', { maximumFractionDigits: v < 10 ? 1 : 0 }).format(v) +
      (langue() === 'fr' ? ' %' : '%');
  }

  function pasNet(x) {
    var e = Math.pow(10, Math.floor(Math.log(x) / Math.LN10)), f = x / e;
    return (f < 1.5 ? 1 : f < 3 ? 2 : f < 7 ? 5 : 10) * e;
  }
  function graduations(min, max, n) {
    if (min === max) { if (max === 0) max = 1; else if (max > 0) min = 0; else max = 0; }
    var pas = pasNet((max - min) / n);
    var debut = Math.floor(min / pas + 1e-9) * pas, fin = Math.ceil(max / pas - 1e-9) * pas;
    var t = [];
    for (var v = debut; v <= fin + pas / 2; v += pas) t.push(+v.toFixed(10));
    return { min: debut, max: fin, ticks: t };
  }

  // Courbe monotone (Fritsch–Carlson) : lisse, sans dépasser les points ni inventer de creux.
  function trace(pts, lisse) {
    if (!pts.length) return '';
    if (!lisse || pts.length < 3) {
      return 'M' + pts.map(function (p) { return r1(p[0]) + ',' + r1(p[1]); }).join('L');
    }
    var n = pts.length, dx = [], m = [], t = [], i;
    for (i = 0; i < n - 1; i++) { dx[i] = pts[i + 1][0] - pts[i][0]; m[i] = (pts[i + 1][1] - pts[i][1]) / (dx[i] || 1); }
    t[0] = m[0]; t[n - 1] = m[n - 2];
    for (i = 1; i < n - 1; i++) {
      t[i] = m[i - 1] * m[i] <= 0 ? 0 : 3 * (dx[i - 1] + dx[i]) / ((2 * dx[i] + dx[i - 1]) / m[i - 1] + (dx[i] + 2 * dx[i - 1]) / m[i]);
    }
    var d = 'M' + r1(pts[0][0]) + ',' + r1(pts[0][1]);
    for (i = 0; i < n - 1; i++) {
      d += 'C' + r1(pts[i][0] + dx[i] / 3) + ',' + r1(pts[i][1] + t[i] * dx[i] / 3) + ' ' +
           r1(pts[i + 1][0] - dx[i] / 3) + ',' + r1(pts[i + 1][1] - t[i + 1] * dx[i] / 3) + ' ' +
           r1(pts[i + 1][0]) + ',' + r1(pts[i + 1][1]);
    }
    return d;
  }

  // Une barre aux coins du bout arrondis. Verticale : de y0 (la base) à y1 ; couchée : de x0 à x1.
  function barreV(x, w, y0, y1, r) {
    var h = Math.abs(y1 - y0); r = Math.max(0, Math.min(r, w / 2, h));
    if (y1 <= y0) {
      return 'M' + r1(x) + ',' + r1(y0) + 'V' + r1(y1 + r) + 'Q' + r1(x) + ',' + r1(y1) + ' ' + r1(x + r) + ',' + r1(y1) +
             'H' + r1(x + w - r) + 'Q' + r1(x + w) + ',' + r1(y1) + ' ' + r1(x + w) + ',' + r1(y1 + r) + 'V' + r1(y0) + 'Z';
    }
    return 'M' + r1(x) + ',' + r1(y0) + 'V' + r1(y1 - r) + 'Q' + r1(x) + ',' + r1(y1) + ' ' + r1(x + r) + ',' + r1(y1) +
           'H' + r1(x + w - r) + 'Q' + r1(x + w) + ',' + r1(y1) + ' ' + r1(x + w) + ',' + r1(y1 - r) + 'V' + r1(y0) + 'Z';
  }
  function barreH(y, h, x0, x1, r) {
    var w = Math.abs(x1 - x0); r = Math.max(0, Math.min(r, h / 2, w));
    if (x1 >= x0) {
      return 'M' + r1(x0) + ',' + r1(y) + 'H' + r1(x1 - r) + 'Q' + r1(x1) + ',' + r1(y) + ' ' + r1(x1) + ',' + r1(y + r) +
             'V' + r1(y + h - r) + 'Q' + r1(x1) + ',' + r1(y + h) + ' ' + r1(x1 - r) + ',' + r1(y + h) + 'H' + r1(x0) + 'Z';
    }
    return 'M' + r1(x0) + ',' + r1(y) + 'H' + r1(x1 + r) + 'Q' + r1(x1) + ',' + r1(y) + ' ' + r1(x1) + ',' + r1(y + r) +
           'V' + r1(y + h - r) + 'Q' + r1(x1) + ',' + r1(y + h) + ' ' + r1(x1 + r) + ',' + r1(y + h) + 'H' + r1(x0) + 'Z';
  }

  function texte(x, y, s, attrs) {
    return '<text x="' + r1(x) + '" y="' + r1(y) + '"' + (attrs || '') + '>' + esc(s) + '</text>';
  }

  /* ---- Dessin ------------------------------------------------------------------------ */

  // La légende, écrite dans l'image : pour le plein écran, Word et PowerPoint, et toujours pour
  // l'anneau. À l'écran, les puces des séries au-dessus du graphique en tiennent lieu.
  function legende(items, L, y, p) {
    var x = 0, lignes = [[]], larg = [0];
    items.forEach(function (it) {
      var w = 18 + largeur(it.nom, 12) + 18;
      if (larg[larg.length - 1] + w > L - 8 && lignes[lignes.length - 1].length) { lignes.push([]); larg.push(0); }
      lignes[lignes.length - 1].push({ it: it, w: w });
      larg[larg.length - 1] += w;
    });
    var out = '';
    lignes.forEach(function (l, k) {
      x = (L - larg[k]) / 2;
      l.forEach(function (e) {
        out += '<circle cx="' + r1(x + 6) + '" cy="' + r1(y + k * 20 - 4) + '" r="5" fill="' + e.it.couleur + '"/>' +
               texte(x + 16, y + k * 20, couper(e.it.nom, 200, 12), ' font-size="12" fill="' + p.texte + '"');
        x += e.w;
      });
    });
    return { svg: out, h: lignes.length * 20 + 6 };
  }

  function dessinerCartesien(v, e, L, p, opts) {
    var horizontal = e.type === 'couchees';
    var empile = e.type === 'empilees';
    var ligne = e.type === 'courbes' || e.type === 'aires';
    var n = v.categories.length, ns = v.series.length;
    var fmt = format(v.series[0]);
    var uid = opts.uid;
    var out = '', defs = '', donnees = '', valeurs = '', geo = {};

    // Le domaine des valeurs.
    var min = 0, max = 0, tout = [];
    if (empile) {
      for (var i = 0; i < n; i++) {
        var pos = 0, neg = 0, tot = 0;
        v.series.forEach(function (s) { var x = s.valeurs[i] || 0; tot += Math.abs(x); if (x > 0) pos += x; else neg += x; });
        if (e.cent && tot) { pos = pos / tot * 100; neg = neg / tot * 100; }
        max = Math.max(max, pos); min = Math.min(min, neg);
      }
    } else {
      v.series.forEach(function (s) { s.valeurs.forEach(function (x) { if (x !== null) tout.push(x); }); });
      max = Math.max.apply(null, tout.concat([0]));
      min = Math.min.apply(null, tout.concat([0]));
      if (e.type === 'courbes' && tout.length) {
        // Des courbes qui flottent loin de zéro (un indice autour de 100) : l'axe suit les données.
        var dmin = Math.min.apply(null, tout), dmax = Math.max.apply(null, tout);
        if (dmin > 0 && (dmax - dmin) < dmax * 0.5) { min = dmin - (dmax - dmin) * 0.12; max = dmax + (dmax - dmin) * 0.08; }
        if (dmax < 0 && (dmax - dmin) < -dmin * 0.5) { max = dmax + (dmax - dmin) * 0.12; min = dmin - (dmax - dmin) * 0.08; }
      }
    }
    var g = graduations(min, max, horizontal ? (L < 420 ? 3 : 5) : 5);
    var compact = Math.max(Math.abs(g.min), Math.abs(g.max)) >= 10000;
    var fmtAxe = e.cent && empile ? function (x) { return formatPct(x); } : format(v.series[0], compact);

    var haut = 14 + (opts.legendeH || 0), droite = 14;
    var H, gauche, bas, plotW, plotH;

    if (!horizontal) {
      var labTicks = g.ticks.map(fmtAxe);
      gauche = Math.max.apply(null, labTicks.map(function (s) { return largeur(s, 11); })) + 14;
      plotW = L - gauche - droite;
      var bw = plotW / n;
      var maxLab = Math.max.apply(null, v.categories.map(function (c) { return largeur(couper(c, 130, 11.5), 11.5); }));
      var tourne = maxLab + 10 > bw;
      var pasLab = 1;
      if (tourne) { while (bw * pasLab < 15) pasLab++; }
      bas = tourne ? Math.min(110, maxLab * 0.72 + 18) : 28;
      H = opts.hauteur || Math.round(Math.max(230, Math.min(440, L * 0.56)) + (tourne ? bas - 28 : 0));
      H += opts.legendeH || 0;
      plotH = H - haut - bas;
      var y = function (x) { return haut + plotH * (g.max - x) / ((g.max - g.min) || 1); };
      geo = { sens: 'x', debut: gauche, pas: bw, n: n, haut: haut, bas: H - bas };

      // Le quadrillage et ses valeurs.
      g.ticks.forEach(function (t, k) {
        out += '<line class="okia-g-grille" x1="' + r1(gauche) + '" x2="' + r1(L - droite) + '" y1="' + r1(y(t)) + '" y2="' + r1(y(t)) +
               '" stroke="' + p.grille + '" stroke-width="' + (t === 0 ? 1.4 : 1) + '"' + (t === 0 ? '' : ' stroke-dasharray="3 4"') + '/>' +
               texte(gauche - 8, y(t) + 4, labTicks[k], ' class="okia-g-grille" text-anchor="end" font-size="11" fill="' + p.discret + '"');
      });
      // Les noms des catégories.
      v.categories.forEach(function (c, i) {
        if (i % pasLab) return;
        var cx = gauche + bw * (i + 0.5), cy = H - bas + 16;
        var lib = couper(c, tourne ? 130 : bw - 4, 11.5);
        out += tourne
          ? texte(cx, cy - 4, lib, ' text-anchor="end" font-size="11.5" fill="' + p.discret + '" transform="rotate(-38 ' + r1(cx) + ' ' + r1(cy - 4) + ')"')
          : texte(cx, cy, lib, ' text-anchor="middle" font-size="11.5" fill="' + p.discret + '"');
      });

      if (ligne) {
        out += '<line class="okia-g-guide" x1="0" x2="0" y1="' + r1(haut) + '" y2="' + r1(H - bas) + '" stroke="' + p.discret + '" stroke-width="1" stroke-dasharray="2 3" opacity="0"/>';
        v.series.forEach(function (s, k) {
          var col = couleur(p, s.couleur);
          var segs = [[]];
          s.valeurs.forEach(function (x, i) {
            if (x === null) { if (segs[segs.length - 1].length) segs.push([]); return; }
            segs[segs.length - 1].push([gauche + bw * (i + 0.5), y(x), i, x]);
          });
          var gid = uid + 'a' + k;
          defs += '<linearGradient id="' + gid + '" x1="0" y1="0" x2="0" y2="1">' +
                  '<stop offset="0" stop-color="' + col + '" stop-opacity="' + (ns > 1 ? 0.28 : 0.42) + '"/>' +
                  '<stop offset="1" stop-color="' + col + '" stop-opacity="0"/></linearGradient>';
          segs.forEach(function (seg) {
            if (!seg.length) return;
            var d = trace(seg, e.lisse);
            if (e.type === 'aires' && seg.length > 1) {
              var base = y(Math.max(g.min, Math.min(0, g.max)));
              donnees += '<path class="okia-g-anim okia-g-aire" style="--d:' + (k * 120) + 'ms" d="' + d + 'L' + r1(seg[seg.length - 1][0]) + ',' + r1(base) +
                         'L' + r1(seg[0][0]) + ',' + r1(base) + 'Z" fill="url(#' + gid + ')"/>';
            }
            if (seg.length > 1) {
              donnees += '<path class="okia-g-anim okia-g-ligne" style="--d:' + (k * 160) + 'ms" pathLength="1" d="' + d +
                         '" fill="none" stroke="' + col + '" stroke-width="' + (n > 40 ? 2 : 2.8) + '" stroke-linecap="round" stroke-linejoin="round"/>';
            }
          });
          if (n <= 60) {
            segs.forEach(function (seg) {
              seg.forEach(function (pt) {
                donnees += '<circle class="okia-g-anim okia-g-point" data-i="' + pt[2] + '" style="--d:' + Math.round(k * 160 + 1100 * pt[2] / Math.max(1, n - 1)) +
                           'ms" cx="' + r1(pt[0]) + '" cy="' + r1(pt[1]) + '" r="' + (n > 24 ? 2.6 : 4) + '" fill="' + col + '" stroke="' + p.fond + '" stroke-width="2"/>';
                if (e.valeurs && ns === 1) {
                  valeurs += texte(pt[0], pt[1] - 10, fmt(pt[3]), ' class="okia-g-anim okia-g-valeur" style="--d:' + (1100 + k * 100) +
                             'ms" text-anchor="middle" font-size="10.5" font-weight="600" fill="' + p.texte + '"');
                }
              });
            });
          }
        });
      } else {
        var grp = empile ? 1 : ns;
        // Des barres larges comme la page seraient des murs : chacune plafonne à 58 points.
        var bande = Math.min(bw * (n > 30 ? 0.86 : 0.74), grp * (grp > 1 ? 40 : 58));
        var bl = bande / grp;
        var rayon = Math.min(6, bl * 0.3);
        v.series.forEach(function (s, k) {
          var col = couleur(p, s.couleur), gid = uid + 'b' + k;
          defs += '<linearGradient id="' + gid + '" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="' + col +
                  '"/><stop offset="1" stop-color="' + col + '" stop-opacity="0.72"/></linearGradient>';
        });
        for (var ci = 0; ci < n; ci++) {
          var x0 = gauche + bw * ci + (bw - bande) / 2;
          var accP = 0, accN = 0, tot = 0;
          if (empile && e.cent) v.series.forEach(function (s) { tot += Math.abs(s.valeurs[ci] || 0); });
          // Le dernier segment de chaque pile porte les coins arrondis.
          var dernierP = -1, dernierN = -1;
          v.series.forEach(function (s, k) { var x = s.valeurs[ci]; if (x > 0) dernierP = k; else if (x < 0) dernierN = k; });
          v.series.forEach(function (s, k) {
            var x = s.valeurs[ci];
            if (x === null || x === undefined) return;
            var val = empile && e.cent ? (tot ? x / tot * 100 : 0) : x;
            var bx = empile ? x0 : x0 + bl * k + (grp > 1 ? bl * 0.06 : 0);
            var bwi = empile ? bande : bl * (grp > 1 ? 0.88 : 1);
            var y0, y1;
            if (empile) {
              if (val >= 0) { y0 = y(accP); accP += val; y1 = y(accP); } else { y0 = y(accN); accN += val; y1 = y(accN); }
            } else { y0 = y(0 < g.min ? g.min : 0); y1 = y(val); }
            var arrondi = !empile || k === (val >= 0 ? dernierP : dernierN);
            var delai = Math.round(ci * Math.min(70, 700 / n) + k * (empile ? 260 : 90));
            donnees += '<path class="okia-g-anim okia-g-b' + (val < 0 ? ' okia-g-neg' : '') + '" data-i="' + ci + '" style="--d:' + delai + 'ms" d="' +
                       barreV(bx, bwi, y0, y1, arrondi ? rayon : 0) + '" fill="url(#' + uid + 'b' + k + ')"' +
                       (empile ? ' stroke="' + p.fond + '" stroke-width="1"' : '') + '/>';
            if (e.valeurs) {
              var lib = empile && e.cent ? formatPct(val) : fmt(x);
              var lw = largeur(lib, 10.5, true);
              if (empile) {
                if (Math.abs(y1 - y0) >= 15 && lw + 4 <= bwi) {
                  valeurs += texte(bx + bwi / 2, (y0 + y1) / 2 + 4, lib, ' class="okia-g-anim okia-g-valeur" style="--d:' + (delai + 600) +
                             'ms" text-anchor="middle" font-size="10.5" font-weight="600" fill="#FFFFFF"');
                }
              } else if (lw <= bwi + 14 || grp === 1) {
                valeurs += texte(bx + bwi / 2, val >= 0 ? y1 - 6 : y1 + 14, lib, ' class="okia-g-anim okia-g-valeur" style="--d:' + (delai + 650) +
                           'ms" text-anchor="middle" font-size="10.5" font-weight="600" fill="' + p.texte + '"');
              }
            }
          });
          if (empile && e.valeurs && !e.cent && ns > 1) {
            var total = accP + accN;
            valeurs += texte(x0 + bande / 2, y(accP) - 6, fmt(total), ' class="okia-g-anim okia-g-valeur" style="--d:' + (900 + ci * 40) +
                       'ms" text-anchor="middle" font-size="10.5" font-weight="700" fill="' + p.texte + '"');
          }
        }
      }
    } else {
      // Barres couchées : les catégories en lignes, leurs noms en entier ou presque.
      // Sur un écran étroit (iPhone, Duo plié), le nom passe au-dessus de sa barre, qui prend
      // toute la largeur ; les grands nombres s'abrègent (« 2,5 M »).
      var dessus = L < 520;
      var bh = Math.max(26, Math.min(44, 12 + ns * 12)) + (dessus ? 18 : 0);
      var maxNom = Math.max.apply(null, v.categories.map(function (c) { return largeur(c, 12); }));
      if (dessus && Math.max(Math.abs(g.min), Math.abs(g.max)) >= 10000) fmt = format(v.series[0], true);
      // La place des valeurs écrites au bout des barres : à droite des positives, à gauche des
      // négatives (sans quoi « −320 000 » mordait sur le nom de la ligne).
      var resteD = 8, resteG = 0;
      if (e.valeurs) {
        v.series.forEach(function (s) {
          s.valeurs.forEach(function (val) {
            if (val === null || val === undefined) return;
            var w = largeur(fmt(val), 10.5, true) + 10;
            if (val >= 0) resteD = Math.max(resteD, w); else resteG = Math.max(resteG, w);
          });
        });
      }
      var nomL = dessus ? 4 : Math.min(maxNom, L * 0.36) + 14;
      gauche = nomL + resteG;
      bas = 26;
      H = haut + n * bh + bas;
      plotW = L - gauche - droite - resteD;
      var x = function (val) { return gauche + plotW * (val - g.min) / ((g.max - g.min) || 1); };
      geo = { sens: 'y', debut: haut, pas: bh, n: n };
      g.ticks.forEach(function (t) {
        out += '<line class="okia-g-grille" y1="' + r1(haut) + '" y2="' + r1(H - bas) + '" x1="' + r1(x(t)) + '" x2="' + r1(x(t)) +
               '" stroke="' + p.grille + '" stroke-width="' + (t === 0 ? 1.4 : 1) + '"' + (t === 0 ? '' : ' stroke-dasharray="3 4"') + '/>' +
               texte(x(t), H - 8, fmtAxe(t), ' class="okia-g-grille" text-anchor="middle" font-size="11" fill="' + p.discret + '"');
      });
      v.series.forEach(function (s, k) {
        var col = couleur(p, s.couleur), gid = uid + 'h' + k;
        defs += '<linearGradient id="' + gid + '" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="' + col +
                '" stop-opacity="0.72"/><stop offset="1" stop-color="' + col + '"/></linearGradient>';
      });
      var epais = (bh - (dessus ? 28 : 10)) / ns;
      v.categories.forEach(function (c, ci) {
        var yb = haut + ci * bh;
        out += dessus
          ? texte(4, yb + 13, couper(c, L - 8, 12), ' font-size="12" font-weight="600" fill="' + p.texte + '"')
          : texte(nomL - 10, yb + bh / 2 + 4, couper(c, nomL - 16, 12), ' text-anchor="end" font-size="12" fill="' + p.texte + '"');
        v.series.forEach(function (s, k) {
          var val = s.valeurs[ci];
          if (val === null || val === undefined) return;
          var y0 = yb + (dessus ? 21 : 5) + k * epais, h = epais * (ns > 1 ? 0.86 : 1);
          var delai = Math.round(ci * Math.min(70, 700 / n) + k * 90);
          var x0 = x(0 < g.min ? g.min : 0);
          donnees += '<path class="okia-g-anim okia-g-h' + (val < 0 ? ' okia-g-neg' : '') + '" data-i="' + ci + '" style="--d:' + delai + 'ms" d="' +
                     barreH(y0, h, x0, x(val), Math.min(6, h * 0.35)) + '" fill="url(#' + uid + 'h' + k + ')"/>';
          if (e.valeurs) {
            valeurs += texte(val >= 0 ? x(val) + 6 : x(val) - 6, y0 + h / 2 + 4, fmt(val), ' class="okia-g-anim okia-g-valeur" style="--d:' + (delai + 650) +
                       'ms" text-anchor="' + (val >= 0 ? 'start' : 'end') + '" font-size="10.5" font-weight="600" fill="' + p.texte + '"');
          }
        });
      });
    }
    return { H: H, defs: defs, corps: out + '<g class="okia-g-donnees">' + donnees + valeurs + '</g>', geo: geo };
  }

  function dessinerAnneau(v, e, L, p, opts) {
    var s = v.series[0];
    var fmt = format(s, false);
    var parts = [];
    v.categories.forEach(function (c, i) { var x = s.valeurs[i]; if (x > 0) parts.push({ nom: c, val: x, i: i }); });
    if (!e.tri) { /* l'ordre du tableau */ } else parts.sort(function (a, b) { return e.tri * (b.val - a.val); });
    // Plus de huit parts : les plus petites se rangent dans « Autres ».
    if (parts.length > 8) {
      var tri = parts.slice().sort(function (a, b) { return b.val - a.val; });
      var gardees = tri.slice(0, 7), reste = tri.slice(7);
      var autres = { nom: TXT('Autres'), val: reste.reduce(function (t, x) { return t + x.val; }, 0), i: -1, autres: true };
      parts = parts.filter(function (x) { return gardees.indexOf(x) >= 0; }).concat([autres]);
    }
    var total = parts.reduce(function (t, x) { return t + x.val; }, 0) || 1;
    var large = L >= 520;
    var haut = 12 + (opts.legendeH || 0);
    var D = large ? Math.min(300, L * 0.44) : Math.min(260, L - 40);
    var R = D / 2, ep = R * 0.36, rr = R - ep / 2, C = 2 * Math.PI * rr;
    var cx = large ? 20 + R : L / 2, cy = haut + R + 8;
    var out = '', debut = 0;
    var couleurs = parts.map(function (x, k) { return x.autres ? p.discret : couleur(p, k); });
    out += '<circle cx="' + r1(cx) + '" cy="' + r1(cy) + '" r="' + r1(rr) + '" fill="none" stroke="' + p.grille + '" stroke-width="' + r1(ep) + '" opacity="0.5"/>';
    out += '<g class="okia-g-donnees"><g class="okia-g-anim okia-g-anneau" style="transform-origin:' + r1(cx) + 'px ' + r1(cy) + 'px">';
    parts.forEach(function (x, k) {
      var len = C * x.val / total;
      var trait = Math.max(0.5, len - (parts.length > 1 ? 2 : 0));
      out += '<circle class="okia-g-anim okia-g-tranche" data-i="' + (x.i < 0 ? 'autres' : x.i) + '" style="--c:' + r1(C) + 'px;--d:' + Math.round(debut / C * 650) +
             'ms" cx="' + r1(cx) + '" cy="' + r1(cy) + '" r="' + r1(rr) + '" fill="none" stroke="' + couleurs[k] + '" stroke-width="' + r1(ep) +
             '" stroke-dasharray="' + r1(trait) + ' ' + r1(C) + '" stroke-dashoffset="' + r1(-debut) + '" transform="rotate(-90 ' + r1(cx) + ' ' + r1(cy) + ')"/>';
      debut += len;
    });
    out += '</g>';
    // Au centre : le total, ou le nom de la série quand les parts font déjà 100 %.
    var cent = s.unite && s.unite.texte === '%' && Math.abs(total - 100) < 2;
    var centre = cent ? s.nom : fmt(total);
    var tc = Math.min(28, (rr - ep / 2) * 2 * 0.8 / Math.max(1, centre.length * 0.6));
    out += texte(cx, cy + (cent ? 4 : 2), couper(centre, (rr - ep / 2) * 1.8, tc), ' class="okia-g-anim okia-g-centre" style="--d:500ms" text-anchor="middle" font-size="' + r1(Math.max(13, tc)) +
           '" font-weight="800" font-family="' + p.policeTitre + '" fill="' + p.texte + '"');
    if (!cent) out += texte(cx, cy + 20, s.nom || TXT('Total'), ' class="okia-g-anim okia-g-centre" style="--d:600ms" text-anchor="middle" font-size="11" fill="' + p.discret + '"');
    out += '</g>';
    // La légende des parts, avec leur valeur et leur pourcentage.
    var centPct = s.unite && s.unite.texte === '%' && Math.abs(total - 100) < 2;
    var lx = large ? cx + R + 30 : 24, ly = large ? Math.max(haut + 16, cy - parts.length * 13 + 8) : cy + R + 30;
    var lw = large ? Math.min(L - lx - 8, 340) : Math.min(L - 48, 420);
    parts.forEach(function (x, k) {
      var yy = ly + k * 26;
      var pct = formatPct(x.val / total * 100);
      out += '<g class="okia-g-anim okia-g-valeur okia-g-part" data-i="' + (x.i < 0 ? 'autres' : x.i) + '" style="--d:' + (400 + k * 60) + 'ms">' +
             '<rect x="' + r1(lx) + '" y="' + r1(yy - 10) + '" width="12" height="12" rx="3" fill="' + couleurs[k] + '"/>' +
             texte(lx + 20, yy, couper(x.nom, lw - 130, 12.5), ' font-size="12.5" fill="' + p.texte + '"') +
             texte(lx + lw, yy, pct, ' text-anchor="end" font-size="12.5" font-weight="700" fill="' + p.texte + '"') +
             (e.valeurs && !centPct ? texte(lx + lw - 52, yy, fmt(x.val), ' text-anchor="end" font-size="11.5" fill="' + p.discret + '"') : '') +
             '</g>';
    });
    var H = Math.max(cy + R + 16, large ? ly + parts.length * 26 : cy + R + 30 + parts.length * 26);
    return { H: H, defs: '', corps: out, geo: { sens: 'cible' }, parts: parts, total: total };
  }

  function dessinerRadar(v, e, L, p, opts) {
    var n = v.categories.length, ns = v.series.length;
    var fmt = format(v.series[0]);
    var max = 0;
    v.series.forEach(function (s) { s.valeurs.forEach(function (x) { if (x > max) max = x; }); });
    var g = graduations(0, max || 1, 4);
    var haut = 10 + (opts.legendeH || 0);
    var R = Math.min(L / 2 - 70, 170);
    if (L < 420) R = Math.min(L / 2 - 52, 150);
    var cx = L / 2, cy = haut + R + 28;
    var ang = function (i) { return -Math.PI / 2 + 2 * Math.PI * i / n; };
    var pt = function (i, val) { var a = ang(i), r = R * Math.max(0, val) / (g.max || 1); return [cx + r * Math.cos(a), cy + r * Math.sin(a)]; };
    var out = '';
    g.ticks.slice(1).forEach(function (t, k, tous) {
      var pts = [];
      for (var i = 0; i < n; i++) pts.push(pt(i, t));
      out += '<polygon class="okia-g-grille" points="' + pts.map(function (q) { return r1(q[0]) + ',' + r1(q[1]); }).join(' ') +
             '" fill="none" stroke="' + p.grille + '" stroke-width="1"/>';
      // La valeur du dernier anneau toucherait le nom de l'axe du haut.
      if (k < tous.length - 1) out += texte(cx + 4, pt(0, t)[1] - 3, fmt(t), ' class="okia-g-grille" font-size="10" fill="' + p.discret + '"');
    });
    v.categories.forEach(function (c, i) {
      var q = pt(i, g.max), a = ang(i), cos = Math.cos(a);
      out += '<line class="okia-g-grille" x1="' + r1(cx) + '" y1="' + r1(cy) + '" x2="' + r1(q[0]) + '" y2="' + r1(q[1]) + '" stroke="' + p.grille + '"/>';
      var lx = cx + (R + 12) * cos, ly = cy + (R + 12) * Math.sin(a) + 4;
      out += texte(lx, ly, couper(c, L < 420 ? 70 : 110, 11.5), ' data-i="' + i + '" text-anchor="' + (Math.abs(cos) < 0.2 ? 'middle' : cos > 0 ? 'start' : 'end') +
             '" font-size="11.5" fill="' + p.texte + '"');
    });
    var donnees = '';
    v.series.forEach(function (s, k) {
      var col = couleur(p, s.couleur);
      var pts = s.valeurs.map(function (x, i) { return pt(i, x || 0); });
      donnees += '<polygon class="okia-g-anim okia-g-radar-forme" style="--d:' + (k * 160) + 'ms;transform-origin:' + r1(cx) + 'px ' + r1(cy) +
                 'px" points="' + pts.map(function (q) { return r1(q[0]) + ',' + r1(q[1]); }).join(' ') + '" fill="' + col +
                 '" fill-opacity="' + (ns > 1 ? 0.14 : 0.24) + '" stroke="' + col + '" stroke-width="2.4" stroke-linejoin="round"/>';
      pts.forEach(function (q, i) {
        donnees += '<circle class="okia-g-anim okia-g-point" data-i="' + i + '" style="--d:' + (500 + k * 160 + i * 40) + 'ms" cx="' + r1(q[0]) + '" cy="' + r1(q[1]) +
                   '" r="3.5" fill="' + col + '" stroke="' + p.fond + '" stroke-width="1.6"/>';
        if (e.valeurs && ns === 1) {
          donnees += texte(q[0], q[1] - 8, fmt(s.valeurs[i]), ' class="okia-g-anim okia-g-valeur" style="--d:900ms" text-anchor="middle" font-size="10.5" font-weight="600" fill="' + p.texte + '"');
        }
      });
    });
    return { H: cy + R + 40, defs: '', corps: out + '<g class="okia-g-donnees">' + donnees + '</g>',
             geo: { sens: 'angle', cx: cx, cy: cy, n: n } };
  }

  var numero = 0;
  // Le SVG entier, en texte. `opts` : largeur, légende écrite, palette claire (export).
  function svgDe(gr, L, opts) {
    opts = opts || {};
    var e = gr.etat;
    var v = vue(gr.modele, e);
    var p = opts.palette || palette(gr.carte || gr.table, false);
    opts.uid = 'okg' + (++numero);
    var type = typeEffectif(gr);
    var e2 = Object.assign({}, e, { type: type });
    var leg = '';
    if (opts.legende && type !== 'anneau' && v.series.length > 1) {
      var l = legende(v.series.map(function (s) { return { nom: s.nom, couleur: couleur(p, s.couleur) }; }), L, 18, p);
      opts.legendeH = l.h + 6; leg = l.svg;
    }
    var d = type === 'anneau' ? dessinerAnneau(v, e2, L, p, opts)
          : type === 'radar' ? dessinerRadar(v, e2, L, p, opts)
          : dessinerCartesien(v, e2, L, p, opts);
    var H = Math.round(d.H);
    var svg = '<svg xmlns="http://www.w3.org/2000/svg" class="okia-g-svg" viewBox="0 0 ' + Math.round(L) + ' ' + H + '" width="' + Math.round(L) +
              '" height="' + H + '" font-family="' + p.police + '" role="img" aria-label="' + esc(TXT(NOMS[type])) + '">' +
              (opts.fond ? '<rect width="100%" height="100%" fill="' + p.fond + '"/>' : '') +
              (d.defs ? '<defs>' + d.defs + '</defs>' : '') + leg + d.corps + '</svg>';
    return { svg: svg, geo: d.geo, vue: v, palette: p, type: type, parts: d.parts, total: d.total, L: L, H: H };
  }

  /* ---- Les formes possibles ------------------------------------------------------------ */

  var TYPES = ['barres', 'couchees', 'empilees', 'courbes', 'aires', 'anneau', 'radar'];
  var NOMS = { barres: 'Barres', couchees: 'Barres couchées', empilees: 'Empilées', courbes: 'Courbes',
               aires: 'Aires', anneau: 'Anneau', radar: 'Radar' };
  var ICONES = {
    barres: '<path d="M5 20V12M10 20V5M15 20V9M20 20V14" stroke-width="3"/>',
    couchees: '<path d="M4 5h10M4 10h16M4 15h7M4 20h13" stroke-width="3"/>',
    empilees: '<path d="M6 20v-5M6 12.5V9M12 20v-8M12 9.5V4M18 20v-4M18 13.5v-4" stroke-width="3"/>',
    courbes: '<path d="M3 17c3-1 4-8 7-8s3 5 6 5 3-7 5-9" stroke-width="2.2"/>',
    aires: '<path d="M3 20v-4c3-1 4-7 7-7s3 5 6 5 3-6 5-8v14z" fill="currentColor" fill-opacity=".3" stroke-width="2"/>',
    anneau: '<circle cx="12" cy="12" r="7" stroke-width="4" stroke-dasharray="26 18" transform="rotate(-90 12 12)"/>' +
            '<circle cx="12" cy="12" r="7" stroke-width="4" stroke-opacity=".35" stroke-dasharray="17 27" stroke-dashoffset="-27" transform="rotate(-90 12 12)"/>',
    radar: '<path d="M12 3l8.5 6.2-3.3 10H6.8L3.5 9.2z" stroke-width="1.4" stroke-opacity=".45"/><path d="M12 6l6 4.5-3 6.5H9.5L6.5 10z" fill="currentColor" fill-opacity=".3" stroke-width="2"/>'
  };
  var ICONE_GRAPHIQUE = '<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round">' +
    '<path d="M5 20V13M10 20V6M15 20V10M20 20V4" stroke-width="2.8"/></svg>';
  var ICONE_TABLEAU = '<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' +
    '<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><path d="M3.5 9.5h17M3.5 14.5h17M9.5 9.5v10"/></svg>';

  function possibles(m, e) {
    var v = vue(m, Object.assign({}, e, { tri: 0 }));
    var positifs = v.series.length && v.series[0].valeurs.filter(function (x) { return x > 0; }).length >= 2;
    var negatifs = v.series.some(function (s) { return s.valeurs.some(function (x) { return x < 0; }); });
    return {
      barres: true, couchees: true, courbes: true, aires: true,
      empilees: v.series.length >= 2,
      anneau: positifs && !negatifs,
      radar: v.categories.length >= 3 && v.categories.length <= 16 && !negatifs
    };
  }
  function typeEffectif(gr) {
    var ok = possibles(gr.modele, gr.etat);
    return ok[gr.etat.type] ? gr.etat.type : 'barres';
  }

  // La forme qui sied au tableau, au premier passage.
  function formeNaturelle(m) {
    var nVis = m.series.filter(function (s, i) { return !m.masque[i]; });
    var n = m.categories.length;
    var s0 = nVis[0] || m.series[0];
    var positifs = s0.valeurs.every(function (x) { return x === null || x >= 0; });
    var somme = s0.valeurs.reduce(function (t, x) { return t + (x || 0); }, 0);
    if (m.temporel && n >= 3) return nVis.length === 1 ? 'aires' : 'courbes';
    if (nVis.length === 1 && positifs && n >= 2 && n <= 8 &&
        ((s0.unite && s0.unite.texte === '%' && Math.abs(somme - 100) < 3) || /part|share|répartition|anteil|cuota|quota|aandeel|доля|частка|pay|tỷ trọng|हिस्सा/i.test(s0.nom))) return 'anneau';
    var moy = m.categories.reduce(function (t, c) { return t + c.length; }, 0) / n;
    if (moy > 14 || n > 14) return 'couchees';
    return 'barres';
  }

  /* ---- Mémoire, sur l'appareil ------------------------------------------------------------ */

  var PREFIXE = 'okia.graphique.';
  function charger(m) {
    try {
      var s = localStorage.getItem(PREFIXE + m.cle);
      if (!s) return null;
      var e = JSON.parse(s);
      return Object.assign(defaut(m), e);
    } catch (err) { return null; }
  }
  function garder(gr) {
    try { localStorage.setItem(PREFIXE + gr.modele.cle, JSON.stringify(gr.etat)); } catch (err) { /* privé */ }
  }
  function defaut(m) {
    var nVis = m.series.filter(function (s, i) { return !m.masque[i]; }).length || 1;
    var type = formeNaturelle(m);
    var lignes = type === 'courbes' || type === 'aires';
    return { on: false, type: type, masque: Object.assign({}, m.masque), masqueL: {},
             tri: 0, valeurs: lignes ? nVis === 1 && m.categories.length <= 12 : m.categories.length * nVis <= 12,
             inverse: false, lisse: true, cent: false };
  }

  /* ---- La carte du graphique ------------------------------------------------------------ */

  var graphes = {};
  var compteur = 0;

  function bouton(cls, html, titre, attrs) {
    return '<button type="button" class="' + cls + '" title="' + esc(titre) + '" aria-label="' + esc(titre) + '"' + (attrs || '') + '>' + html + '</button>';
  }

  function barreOutils(gr) {
    var e = gr.etat, ok = possibles(gr.modele, e), type = typeEffectif(gr);
    var h = '<div class="okia-g-outils"><div class="okia-g-types" role="radiogroup" aria-label="' + esc(TXT('Forme du graphique')) + '">';
    TYPES.forEach(function (t) {
      h += bouton('okia-g-type', '<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round">' +
                  ICONES[t] + '</svg>', TXT(NOMS[t]),
                  ' role="radio" data-type="' + t + '" aria-checked="' + (t === type) + '"' + (ok[t] ? '' : ' disabled'));
    });
    h += '</div><div class="okia-g-options">';
    var opt = function (cle, lib, actif, titre) {
      return bouton('okia-g-opt', esc(lib), titre || lib, ' data-opt="' + cle + '" aria-pressed="' + !!actif + '"');
    };
    h += opt('valeurs', TXT('Valeurs'), e.valeurs);
    if (type !== 'radar') h += opt('tri', TXT('Trier') + (e.tri > 0 ? ' ↓' : e.tri < 0 ? ' ↑' : ''), e.tri !== 0);
    if (type === 'courbes' || type === 'aires') h += opt('lisse', TXT('Lisser'), e.lisse);
    if (type === 'empilees') h += opt('cent', '100 %', e.cent);
    if (gr.modele.series.length >= 2 && type !== 'anneau') h += opt('inverse', '⇄ ' + TXT('Inverser'), e.inverse, TXT('Inverser lignes et colonnes'));
    h += '</div></div>';
    return h;
  }

  function puces(gr, p) {
    var e = gr.etat, m = gr.modele, type = typeEffectif(gr);
    var h = '';
    if (type === 'anneau') {
      // L'anneau montre une série à la fois : les puces la choisissent.
      if (m.series.length < 2) return '';
      var v = vue(m, e), active = v.series[0] ? v.series[0].nom : '';
      m.series.forEach(function (s, i) {
        h += '<button type="button" class="okia-g-puce" data-serie="' + i + '" data-seule="1" aria-pressed="' + (s.nom === active && !e.inverse) + '">' +
             '<span class="okia-g-pastille" style="background:' + couleur(p, i) + '"></span>' + esc(s.nom) + '</button>';
      });
      return '<div class="okia-g-puces">' + h + '</div>';
    }
    if (e.inverse) {
      m.categories.forEach(function (c, j) {
        h += '<button type="button" class="okia-g-puce" data-ligne="' + j + '" aria-pressed="' + !e.masqueL[j] + '">' +
             '<span class="okia-g-pastille" style="background:' + couleur(p, j) + '"></span>' + esc(c) + '</button>';
      });
    } else {
      if (m.series.length < 2) return '';
      m.series.forEach(function (s, i) {
        h += '<button type="button" class="okia-g-puce" data-serie="' + i + '" aria-pressed="' + !e.masque[i] + '">' +
             '<span class="okia-g-pastille" style="background:' + couleur(p, i) + '"></span>' + esc(s.nom) + '</button>';
      });
    }
    return '<div class="okia-g-puces">' + h + '</div>';
  }

  function note(gr) {
    var m = gr.modele;
    if (!m.ecartees.length) return '';
    return '<div class="okia-g-note">' + esc(TXT('Sans la ligne « %s »').replace('%s', m.ecartees.join(', '))) + '</div>';
  }

  // (Re)dessine la carte. `mode` : 'joue' (en mouvement, tout de suite), 'attente' (en mouvement
  // quand elle entrera dans l'écran), 'fixe' (sans mouvement : taille, thème, traduction).
  function dessiner(gr, mode) {
    var carte = gr.carte;
    if (!carte) return;
    var p = palette(carte, false);
    var L = Math.max(260, Math.floor(carte.clientWidth - 2 * 14));
    if (!carte.clientWidth) L = Math.max(260, Math.floor((gr.env || gr.table.parentElement || document.body).clientWidth - 28));
    var r = svgDe(gr, L, { palette: p });
    gr.dessin = r;
    gr.largeur = L;
    carte.innerHTML = barreOutils(gr) + puces(gr, p) +
      '<div class="okia-g-toile">' + r.svg + '<div class="okia-g-bulle" hidden></div></div>' + note(gr);
    var svg = carte.querySelector('svg.okia-g-svg');
    if (html().classList.contains('okia-livre') || REDUIT()) mode = 'fixe';
    if (mode === 'joue') {
      svg.classList.add('okia-g-attente');
      requestAnimationFrame(function () { requestAnimationFrame(function () { jouer(gr, svg); }); });
    } else if (mode === 'attente') {
      svg.classList.add('okia-g-attente');
      guetter(gr);
    }
  }
  function html() { return document.documentElement; }
  function REDUIT() { return window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches; }

  function jouer(gr, svg) {
    svg = svg || (gr.carte && gr.carte.querySelector('svg.okia-g-svg'));
    if (!svg) return;
    svg.classList.remove('okia-g-attente');
    void svg.getBoundingClientRect();
    svg.classList.add('okia-g-joue');
    // Le total de l'anneau compte jusqu'à sa valeur.
    var centre = svg.querySelector('.okia-g-centre');
    if (centre && gr.dessin && gr.dessin.type === 'anneau' && !(gr.dessin.vue.series[0].unite && gr.dessin.vue.series[0].unite.texte === '%' && Math.abs(gr.dessin.total - 100) < 2)) {
      var fin = gr.dessin.total, fmt = format(gr.dessin.vue.series[0], false), t0 = 0, duree = 1100;
      var pas = function (t) {
        if (!t0) t0 = t;
        var k = Math.min(1, (t - t0) / duree), ease = 1 - Math.pow(1 - k, 3);
        centre.textContent = fmt(k < 1 ? fin * ease : fin);
        if (k < 1 && centre.isConnected) requestAnimationFrame(pas);
      };
      requestAnimationFrame(pas);
    }
  }

  var guetteur = null;
  function guetter(gr) {
    if (!window.IntersectionObserver) { jouer(gr); return; }
    if (!guetteur) {
      guetteur = new IntersectionObserver(function (entrees) {
        entrees.forEach(function (en) {
          if (!en.isIntersecting) return;
          guetteur.unobserve(en.target);
          var g = graphes[en.target.getAttribute('data-okia-g')];
          if (g) jouer(g);
        });
      }, { threshold: 0.3 });
    }
    guetteur.observe(gr.carte);
  }

  function montrer(gr, mode) {
    if (!gr.carte) {
      gr.carte = document.createElement('div');
      gr.carte.className = 'okia-graphique';
      gr.carte.setAttribute('data-okia-g', gr.id);
      gr.carte.setAttribute('translate', 'no');
      gr.table.parentNode.insertBefore(gr.carte, gr.table.nextSibling);
      attacherToile(gr);
      if (observateurTaille) observateurTaille.observe(gr.carte);
    }
    gr.carte.hidden = false;
    gr.table.classList.add('okia-g-cache');
    if (gr.env) gr.env.classList.add('okia-g-actif');
    if (mode === 'joue') {
      gr.carte.classList.remove('okia-g-apparait'); void gr.carte.offsetWidth; gr.carte.classList.add('okia-g-apparait');
    }
    majBascule(gr);
    dessiner(gr, mode);
  }
  function cacher(gr) {
    if (gr.carte) gr.carte.hidden = true;
    gr.table.classList.remove('okia-g-cache');
    if (gr.env) gr.env.classList.remove('okia-g-actif');
    gr.table.classList.remove('okia-g-revient'); void gr.table.offsetWidth; gr.table.classList.add('okia-g-revient');
    majBascule(gr);
  }
  function majBascule(gr) {
    var b = gr.bascule;
    if (!b) return;
    var on = gr.etat.on;
    b.innerHTML = on ? ICONE_TABLEAU : ICONE_GRAPHIQUE;
    b.title = TXT(on ? 'Revenir au tableau' : 'Afficher en graphique');
    b.setAttribute('aria-label', b.title);
    b.setAttribute('aria-pressed', on ? 'true' : 'false');
  }

  /* ---- La bulle ------------------------------------------------------------------------ */

  function attacherToile(gr) {
    var c = gr.carte;
    c.addEventListener('pointermove', function (ev) { if (ev.pointerType === 'mouse') survoler(gr, ev); });
    c.addEventListener('pointerdown', function (ev) { if (ev.target.closest && ev.target.closest('.okia-g-toile')) survoler(gr, ev); });
    c.addEventListener('pointerleave', function (ev) { if (ev.pointerType === 'mouse') quitter(gr); });
  }

  function indice(gr, ev, svg) {
    var d = gr.dessin, geo = d && d.geo;
    if (!geo) return null;
    var b = svg.getBoundingClientRect();
    var k = d.L / (b.width || d.L);
    var x = (ev.clientX - b.left) * k, y = (ev.clientY - b.top) * k;
    if (geo.sens === 'x') {
      if (y < geo.haut - 10 || y > geo.bas + 4) return null;
      var i = Math.floor((x - geo.debut) / geo.pas);
      return i >= 0 && i < geo.n ? i : null;
    }
    if (geo.sens === 'y') {
      var j = Math.floor((y - geo.debut) / geo.pas);
      return j >= 0 && j < geo.n ? j : null;
    }
    if (geo.sens === 'angle') {
      var dx = x - geo.cx, dy = y - geo.cy;
      if (Math.sqrt(dx * dx + dy * dy) < 8) return null;
      var a = (Math.atan2(dy, dx) + Math.PI / 2 + 2 * Math.PI) % (2 * Math.PI);
      return Math.round(a / (2 * Math.PI / geo.n)) % geo.n;
    }
    var cible = ev.target.closest && ev.target.closest('[data-i]');
    return cible ? cible.getAttribute('data-i') : null;
  }

  function survoler(gr, ev) {
    var svg = gr.carte && gr.carte.querySelector('svg.okia-g-svg');
    if (!svg) return;
    var i = indice(gr, ev, svg);
    if (i === null || i === undefined) { quitter(gr); return; }
    if (gr.focus === String(i)) { placerBulle(gr, ev); return; }
    gr.focus = String(i);
    svg.classList.add('okia-g-survol');
    Array.prototype.forEach.call(svg.querySelectorAll('.okia-g-focus'), function (el) { el.classList.remove('okia-g-focus'); });
    Array.prototype.forEach.call(svg.querySelectorAll('[data-i="' + i + '"]'), function (el) { el.classList.add('okia-g-focus'); });
    var d = gr.dessin, v = d.vue, p = d.palette;
    var guide = svg.querySelector('.okia-g-guide');
    if (guide && d.geo.sens === 'x') {
      var gx = d.geo.debut + d.geo.pas * (+i + 0.5);
      guide.setAttribute('x1', gx); guide.setAttribute('x2', gx); guide.setAttribute('opacity', '0.8');
    }
    var h = '';
    if (d.type === 'anneau') {
      var part = d.parts.filter(function (x) { return String(x.i < 0 ? 'autres' : x.i) === String(i); })[0];
      if (!part) { quitter(gr); return; }
      var k = d.parts.indexOf(part);
      h = '<b>' + esc(part.nom) + '</b><div class="okia-g-ligne-bulle"><span class="okia-g-pastille" style="background:' +
          (part.autres ? p.discret : couleur(p, k)) + '"></span>' + esc(format(v.series[0])(part.val)) +
          '<em>' + esc(formatPct(part.val / d.total * 100)) + '</em></div>';
    } else {
      var tot = 0;
      v.series.forEach(function (s) { tot += Math.abs(s.valeurs[i] || 0); });
      h = '<b>' + esc(v.categories[i]) + '</b>';
      v.series.forEach(function (s) {
        var x = s.valeurs[i];
        h += '<div class="okia-g-ligne-bulle"><span class="okia-g-pastille" style="background:' + couleur(p, s.couleur) + '"></span>' +
             (v.series.length > 1 ? '<span class="okia-g-nom">' + esc(s.nom) + '</span>' : '') + esc(format(s)(x)) +
             (d.type === 'empilees' && tot && x !== null ? '<em>' + esc(formatPct(Math.abs(x) / tot * 100)) + '</em>' : '') + '</div>';
      });
    }
    var bulle = gr.carte.querySelector('.okia-g-bulle');
    bulle.innerHTML = h;
    bulle.hidden = false;
    placerBulle(gr, ev);
  }
  function placerBulle(gr, ev) {
    var bulle = gr.carte.querySelector('.okia-g-bulle'), zone = gr.carte.querySelector('.okia-g-toile');
    if (!bulle || bulle.hidden || !zone) return;
    var b = zone.getBoundingClientRect();
    var x = ev.clientX - b.left, y = ev.clientY - b.top;
    var w = bulle.offsetWidth, h = bulle.offsetHeight;
    var gx = x + 14;
    if (gx + w > b.width - 4) gx = x - w - 14;
    if (gx < 4) gx = Math.max(4, Math.min(b.width - w - 4, x - w / 2));
    var gy = y - h - 12;
    if (gy < 2) gy = Math.min(b.height - h - 2, y + 18);
    bulle.style.transform = 'translate(' + Math.round(gx) + 'px,' + Math.round(gy) + 'px)';
  }
  function quitter(gr) {
    gr.focus = null;
    if (!gr.carte) return;
    var svg = gr.carte.querySelector('svg.okia-g-svg');
    if (svg) {
      svg.classList.remove('okia-g-survol');
      Array.prototype.forEach.call(svg.querySelectorAll('.okia-g-focus'), function (el) { el.classList.remove('okia-g-focus'); });
      var guide = svg.querySelector('.okia-g-guide');
      if (guide) guide.setAttribute('opacity', '0');
    }
    var bulle = gr.carte.querySelector('.okia-g-bulle');
    if (bulle) bulle.hidden = true;
  }
  // Un toucher ailleurs ferme la bulle.
  document.addEventListener('pointerdown', function (ev) {
    Object.keys(graphes).forEach(function (id) {
      var g = graphes[id];
      if (g.focus !== null && g.focus !== undefined && g.carte && !g.carte.contains(ev.target)) quitter(g);
    });
  }, true);

  /* ---- Les gestes ------------------------------------------------------------------------ */

  function grDe(el) {
    var hote = el.closest('[data-okia-g]');
    return hote ? graphes[hote.getAttribute('data-okia-g')] : null;
  }

  function titreAvant(el) {
    var avant = el.previousElementSibling;
    while (avant && !/^H[1-6]$/.test(avant.tagName)) avant = avant.previousElementSibling;
    return avant ? avant.textContent.trim() : '';
  }

  // En capture : avant l'écouteur de render.js, qui ouvrirait le tableau caché en plein écran.
  window.addEventListener('click', function (ev) {
    var t = ev.target;
    if (!t || !t.closest) return;
    var gr;
    var bascule = t.closest('.okia-g-bascule');
    if (bascule) {
      ev.preventDefault(); ev.stopPropagation();
      gr = graphes[bascule.getAttribute('data-okia-g')];
      if (!gr) return;
      gr.etat.on = !gr.etat.on;
      garder(gr);
      if (gr.etat.on) montrer(gr, 'joue'); else cacher(gr);
      return;
    }
    var agrandir = t.closest('.okia-agrandir');
    if (agrandir && agrandir.parentElement && agrandir.parentElement.classList.contains('okia-g-actif')) {
      var tab = agrandir.parentElement.querySelector('table[data-okia-g]');
      gr = tab && graphes[tab.getAttribute('data-okia-g')];
      if (gr && gr.etat.on) {
        ev.preventDefault(); ev.stopPropagation();
        // La vue plein écran pose le SVG sur le cadre clair des diagrammes, même en mode
        // sombre : la palette claire, sinon la légende et les axes s'y perdent.
        var L = Math.max(720, Math.min(1100, (gr.largeur || 700) * 1.4));
        var r = svgDe(gr, L, { legende: true, fond: false, palette: palette(gr.carte || gr.table, true) });
        try {
          window.webkit.messageHandlers.diagramTapped.postMessage({
            svg: r.svg.replace('class="okia-g-svg"', 'class="okia-g-svg okia-g-plein"'),
            title: titreAvant(gr.env || gr.table)
          });
        } catch (err) { /* navigateur */ }
        return;
      }
    }
    var carte = t.closest('.okia-graphique');
    if (!carte) return;
    gr = graphes[carte.getAttribute('data-okia-g')];
    if (!gr) return;
    var e = gr.etat, b;
    if ((b = t.closest('.okia-g-type'))) {
      if (b.disabled) return;
      e.type = b.getAttribute('data-type');
    } else if ((b = t.closest('.okia-g-opt'))) {
      var o = b.getAttribute('data-opt');
      if (o === 'tri') e.tri = e.tri === 0 ? 1 : e.tri === 1 ? -1 : 0;
      else e[o] = !e[o];
    } else if ((b = t.closest('.okia-g-puce'))) {
      if (b.hasAttribute('data-seule')) {
        // L'anneau : cette série seule.
        var k = +b.getAttribute('data-serie');
        e.inverse = false;
        gr.modele.series.forEach(function (s, i) { e.masque[i] = i !== k; });
      } else if (b.hasAttribute('data-ligne')) {
        var j = +b.getAttribute('data-ligne');
        e.masqueL[j] = !e.masqueL[j];
        if (gr.modele.categories.every(function (c, x) { return e.masqueL[x]; })) e.masqueL[j] = false;
      } else {
        var s = +b.getAttribute('data-serie');
        e.masque[s] = !e.masque[s];
        if (gr.modele.series.every(function (c, x) { return e.masque[x]; })) e.masque[s] = false;
      }
    } else return;
    ev.preventDefault();
    garder(gr);
    dessiner(gr, 'joue');
  }, true);

  /* ---- Poser sur les tableaux d'une page ------------------------------------------------ */

  var observateurTaille = null;
  function surveiller(gr) {
    if (!window.ResizeObserver) return;
    if (!observateurTaille) {
      observateurTaille = new ResizeObserver(function (entrees) {
        entrees.forEach(function (en) {
          var g = graphes[en.target.getAttribute('data-okia-g')];
          if (!g || !g.etat.on || !g.carte || g.carte.hidden) return;
          var L = Math.max(260, Math.floor(g.carte.clientWidth - 28));
          if (Math.abs(L - (g.largeur || 0)) < 4) return;
          clearTimeout(g.attente);
          g.attente = setTimeout(function () { dessiner(g, 'fixe'); }, 120);
        });
      });
    }
    // La carte est observée dès qu'elle existe (montrer).
    if (gr.carte) observateurTaille.observe(gr.carte);
  }

  // Le tableau traduit (ou réécrit) : le graphique suit, sans rejouer son entrée.
  function suivreTexte(gr) {
    if (!window.MutationObserver) return;
    var mo = new MutationObserver(function () {
      clearTimeout(gr.attenteTexte);
      gr.attenteTexte = setTimeout(function () {
        var m = analyser(gr.table);
        if (!m) return;
        // Même forme de tableau : on garde les réglages, seuls les libellés et nombres changent.
        m.cle = gr.modele.cle;
        gr.modele = m;
        if (gr.etat.on && gr.carte && !gr.carte.hidden) dessiner(gr, 'fixe');
      }, 160);
    });
    mo.observe(gr.table, { characterData: true, childList: true, subtree: true });
    gr.mo = mo;
  }

  function permis() { return window.okiaAnalytic === true; }

  function poser(container) {
    if (!container || !container.querySelectorAll || !permis()) return;
    // Les graphiques d'une page qui n'existe plus s'oublient.
    Object.keys(graphes).forEach(function (id) {
      var g = graphes[id];
      if (!g.table.isConnected) { if (g.mo) g.mo.disconnect(); delete graphes[id]; }
    });
    Array.prototype.forEach.call(container.querySelectorAll('table'), function (table) {
      if (table.hasAttribute('data-okia-g')) return;
      if (table.closest('.okia-zoom-bloc, .fn-apercu, .okia-map, .okia-graphique')) return;
      var m;
      try { m = analyser(table); } catch (err) { m = null; }
      if (!m) return;
      var id = 'g' + (++compteur);
      table.setAttribute('data-okia-g', id);
      var env = table.parentElement && table.parentElement.classList.contains('okia-agrandissable') ? table.parentElement : null;
      if (!env) {
        env = document.createElement('div');
        env.className = 'okia-agrandissable';
        table.parentNode.insertBefore(env, table);
        env.appendChild(table);
      }
      env.classList.add('okia-g-hote');
      var gr = { id: id, table: table, env: env, modele: m, etat: charger(m) || defaut(m), focus: null };
      graphes[id] = gr;
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'okia-g-bascule';
      b.setAttribute('data-okia-g', id);
      env.appendChild(b);
      gr.bascule = b;
      majBascule(gr);
      suivreTexte(gr);
      surveiller(gr);
      if (gr.etat.on) montrer(gr, 'attente');
    });
  }

  // Le thème de lecture ou le mode sombre changent : les couleurs suivent.
  function redessinerTout() {
    Object.keys(graphes).forEach(function (id) {
      var g = graphes[id];
      if (g.etat.on && g.carte && !g.carte.hidden && g.table.isConnected) dessiner(g, 'fixe');
    });
  }
  if (window.MutationObserver) {
    new MutationObserver(redessinerTout).observe(document.documentElement, { attributes: true, attributeFilter: ['data-okia-theme'] });
  }
  if (window.matchMedia) {
    var mq = matchMedia('(prefers-color-scheme: dark)');
    if (mq.addEventListener) mq.addEventListener('change', redessinerTout);
  }

  /* ---- L'export : une image sur fond clair, avec sa légende ------------------------------- */

  function image(carte) {
    return new Promise(function (resolve) {
      var gr = carte && graphes[carte.getAttribute('data-okia-g')];
      if (!gr) { resolve(null); return; }
      try {
        var L = 720, echelle = 2.5;
        var r = svgDe(gr, L, { legende: true, fond: true, palette: palette(carte, true) });
        var img = new Image();
        img.onload = function () {
          try {
            var cv = document.createElement('canvas');
            cv.width = r.L * echelle; cv.height = r.H * echelle;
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

  // L'option achetée (ou rendue) pendant la lecture : les pastilles viennent ou s'en vont. Les
  // choix gardés sur l'appareil restent, pour le jour où l'option revient.
  function permettre(oui) {
    oui = !!oui;
    if (oui === permis()) return;
    window.okiaAnalytic = oui;
    var racine = document.getElementById('content') || document.getElementById('deck');
    if (oui) { poser(racine); return; }
    Object.keys(graphes).forEach(function (id) {
      var g = graphes[id];
      if (g.mo) g.mo.disconnect();
      g.table.classList.remove('okia-g-cache');
      g.table.removeAttribute('data-okia-g');
      if (g.env) g.env.classList.remove('okia-g-actif', 'okia-g-hote');
      if (g.bascule) g.bascule.remove();
      if (g.carte) g.carte.remove();
      delete graphes[id];
    });
  }

  window.OKIA_GRAPHIQUES = {
    permettre: permettre,
    poser: poser,
    image: image,
    // Pour les essais : l'analyse d'un tableau, sans rien poser.
    analyser: analyser
  };
})();
