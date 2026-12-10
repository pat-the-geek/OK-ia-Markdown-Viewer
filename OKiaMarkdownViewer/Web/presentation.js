/* ===========================================================================
   OK-ia Markdown Viewer — slideshow ("Diaporama")
   Splits a Markdown document on top-level "---" separators and presents each
   block as a full-screen slide, reusing window.OKIA.renderFragment for the
   exact same rendering (mermaid · leaflet · images · callouts · tables).
   Content is auto-fitted to the viewport so images, diagrams and maps show as
   large as possible. Exposes window.OKIA_PRESENT.
   =========================================================================== */
(function () {
  'use strict';

  // Design canvas with a fixed reference HEIGHT (720) and a width that ADAPTS to
  // the screen's aspect ratio, so the canvas always fills the viewport exactly —
  // on phone (wide), tablet (4:3) and Mac (16:10) alike, with no letterboxing.
  // The canvas is then uniformly scaled to the viewport.
  var CH = 720, PAD_H = 72, PAD_V = 48;
  var CW = 1280;   // current canvas logical width, recomputed per fit

  // App language, injected by the host app in window.OKIA_LANG_APP — fifteen since 1.4 — and,
  // since fornews 1.7.4 taught render.js the same fifteen, in window.OKIA_LANG too.
  var LANGS = ['fr', 'en', 'de', 'es', 'it', 'ja', 'ko', 'zh-Hans', 'pt-BR', 'nl', 'ru', 'uk',
               'tr', 'vi', 'hi'];
  var DEMANDE = window.OKIA_LANG_APP || window.OKIA_LANG;
  var LANG = LANGS.indexOf(DEMANDE) >= 0 ? DEMANDE : 'fr';

  // The French text is the key, so French needs no entry of its own — and an untranslated
  // string degrades to readable French rather than to an identifier.
  var STRINGS = {
    // Transitions
    'Fondu':          { en: 'Dissolve', de: 'Überblenden', es: 'Fundido', it: 'Dissolvenza',
        ja: 'ディゾルブ', ko: '디졸브', 'zh-Hans': '溶解', 'pt-BR': 'Dissolver', nl: 'Vervagen', ru: 'Растворение', uk: 'Розчинення', tr: 'Çözülme', vi: 'Hòa tan', hi: 'डिज़ॉल्व' },
    'Poussée':        { en: 'Push', de: 'Schieben', es: 'Empujar', it: 'Spinta',
        ja: 'プッシュ', ko: '밀어내기', 'zh-Hans': '推移', 'pt-BR': 'Empurrar', nl: 'Duwen', ru: 'Сдвиг', uk: 'Зсув', tr: 'İtme', vi: 'Đẩy', hi: 'पुश' },
    'Entrée':         { en: 'Move In', de: 'Einfahren', es: 'Entrada', it: 'Entrata',
        ja: 'ムーブイン', ko: '이동', 'zh-Hans': '移入', 'pt-BR': 'Mover para Dentro', nl: 'Inschuiven', ru: 'Наплыв', uk: 'Наплив', tr: 'İçeri Taşıma', vi: 'Di chuyển vào', hi: 'मूव इन' },
    'Échelle':        { en: 'Scale', de: 'Skalieren', es: 'Escala', it: 'Scala',
        ja: 'スケール', ko: '크기 조절', 'zh-Hans': '缩放', 'pt-BR': 'Escala', nl: 'Schalen', ru: 'Масштаб', uk: 'Масштаб', tr: 'Ölçekleme', vi: 'Thu phóng', hi: 'स्केल' },
    'Retournement 3D':{ en: '3D Flip', de: '3D-Drehung', es: 'Giro 3D', it: 'Ribaltamento 3D',
        ja: '3Dフリップ', ko: '3D 뒤집기', 'zh-Hans': '3D 翻转', 'pt-BR': 'Virar em 3D', nl: '3D-omslag', ru: '3D-переворот', uk: '3D-перевертання', tr: '3B Çevirme', vi: 'Lật 3D', hi: '3D फ़्लिप' },
    'Balayage':       { en: 'Wipe', de: 'Wischen', es: 'Barrido', it: 'Tendina',
        ja: 'ワイプ', ko: '닦아내기', 'zh-Hans': '擦除', 'pt-BR': 'Varrer', nl: 'Vegen', ru: 'Стирание', uk: 'Витирання', tr: 'Silme', vi: 'Quét', hi: 'वाइप' },
    'Découverte':     { en: 'Reveal', de: 'Aufdecken', es: 'Revelar', it: 'Rivela',
        ja: 'リビール', ko: '드러내기', 'zh-Hans': '显露', 'pt-BR': 'Revelar', nl: 'Onthullen', ru: 'Открытие', uk: 'Відкриття', tr: 'Açığa Çıkarma', vi: 'Hé lộ', hi: 'रिवील' },
    'Cube':           { en: 'Cube', de: 'Würfel', es: 'Cubo', it: 'Cubo',
        ja: 'キューブ', ko: '큐브', 'zh-Hans': '立方体', 'pt-BR': 'Cubo', nl: 'Kubus', ru: 'Куб', uk: 'Куб', tr: 'Küp', vi: 'Khối lập phương', hi: 'क्यूब' },
    'Iris':           { en: 'Iris', de: 'Iris', es: 'Iris', it: 'Iride',
        ja: 'アイリス', ko: '조리개', 'zh-Hans': '光圈', 'pt-BR': 'Íris', nl: 'Iris', ru: 'Диафрагма', uk: 'Діафрагма', tr: 'İris', vi: 'Mống mắt', hi: 'आइरिस' },
    'Fondu au noir':  { en: 'Fade Through Black', de: 'Über Schwarz', es: 'Fundido a negro',
                        it: 'Dissolvenza al nero',
        ja: '黒へフェード', ko: '검정색으로 페이드', 'zh-Hans': '渐隐至黑色', 'pt-BR': 'Esmaecer pelo Preto', nl: 'Vervagen via zwart', ru: 'Через чёрный', uk: 'Через чорне', tr: 'Siyah Üzerinden Geçiş', vi: 'Mờ dần qua màu đen', hi: 'काले रंग से फ़ेड' },
    'Damier':         { en: 'Checkerboard', de: 'Schachbrett', es: 'Damero', it: 'Scacchiera',
        ja: 'チェッカーボード', ko: '바둑판', 'zh-Hans': '棋盘格', 'pt-BR': 'Xadrez', nl: 'Dambord', ru: 'Шахматная доска', uk: 'Шахівниця', tr: 'Dama Tahtası', vi: 'Bàn cờ', hi: 'चेकरबोर्ड' },
    // Thèmes
    'Clair':          { en: 'Light', de: 'Hell', es: 'Claro', it: 'Chiaro',
        ja: 'ライト', ko: '라이트', 'zh-Hans': '浅色', 'pt-BR': 'Claro', nl: 'Licht', ru: 'Светлая', uk: 'Світла', tr: 'Açık', vi: 'Sáng', hi: 'लाइट' },
    'Sombre':         { en: 'Dark', de: 'Dunkel', es: 'Oscuro', it: 'Scuro',
        ja: 'ダーク', ko: '다크', 'zh-Hans': '深色', 'pt-BR': 'Escuro', nl: 'Donker', ru: 'Тёмная', uk: 'Темна', tr: 'Koyu', vi: 'Tối', hi: 'डार्क' },
    'Console':        { en: 'Console', de: 'Konsole', es: 'Consola', it: 'Console',
        ja: 'コンソール', ko: '콘솔', 'zh-Hans': '控制台', 'pt-BR': 'Console', nl: 'Console', ru: 'Консоль', uk: 'Консоль', tr: 'Konsol', vi: 'Console', hi: 'कंसोल' },
    'Sépia':          { en: 'Sepia', de: 'Sepia', es: 'Sepia', it: 'Seppia',
        ja: 'セピア', ko: '세피아', 'zh-Hans': '棕褐色', 'pt-BR': 'Sépia', nl: 'Sepia', ru: 'Сепия', uk: 'Сепія', tr: 'Sepya', vi: 'Sepia', hi: 'सीपिया' },
    'Océan':          { en: 'Ocean', de: 'Ozean', es: 'Océano', it: 'Oceano',
        ja: 'オーシャン', ko: '오션', 'zh-Hans': '海洋', 'pt-BR': 'Oceano', nl: 'Oceaan', ru: 'Океан', uk: 'Океан', tr: 'Okyanus', vi: 'Đại dương', hi: 'महासागर' },
    // Menu et chrome du diaporama
    'Thème':          { en: 'Theme', de: 'Thema', es: 'Tema', it: 'Tema',
        ja: 'テーマ', ko: '테마', 'zh-Hans': '主题', 'pt-BR': 'Tema', nl: 'Thema', ru: 'Тема', uk: 'Тема', tr: 'Tema', vi: 'Chủ đề', hi: 'थीम' },
    'Transition':     { en: 'Transition', de: 'Übergang', es: 'Transición', it: 'Transizione',
        ja: 'トランジション', ko: '전환 효과', 'zh-Hans': '过渡', 'pt-BR': 'Transição', nl: 'Overgang', ru: 'Переход', uk: 'Перехід', tr: 'Geçiş', vi: 'Chuyển tiếp', hi: 'ट्रांज़िशन' },
    'Diapositives':   { en: 'Slides', de: 'Folien', es: 'Diapositivas', it: 'Diapositive',
        ja: 'スライド', ko: '슬라이드', 'zh-Hans': '幻灯片', 'pt-BR': 'Slides', nl: 'Dia\'s', ru: 'Слайды', uk: 'Слайди', tr: 'Slaytlar', vi: 'Trang chiếu', hi: 'स्लाइड' },
    'Diapositive précédente': { en: 'Previous slide', de: 'Vorherige Folie',
                                es: 'Diapositiva anterior', it: 'Diapositiva precedente',
        ja: '前のスライド', ko: '이전 슬라이드', 'zh-Hans': '上一张幻灯片', 'pt-BR': 'Slide anterior', nl: 'Vorige dia', ru: 'Предыдущий слайд', uk: 'Попередній слайд', tr: 'Önceki slayt', vi: 'Trang chiếu trước', hi: 'पिछली स्लाइड' },
    'Diapositive suivante':   { en: 'Next slide', de: 'Nächste Folie',
                                es: 'Diapositiva siguiente', it: 'Diapositiva successiva',
        ja: '次のスライド', ko: '다음 슬라이드', 'zh-Hans': '下一张幻灯片', 'pt-BR': 'Próximo slide', nl: 'Volgende dia', ru: 'Следующий слайд', uk: 'Наступний слайд', tr: 'Sonraki slayt', vi: 'Trang chiếu tiếp theo', hi: 'अगली स्लाइड' },
    'Quitter le diaporama':   { en: 'End slideshow', de: 'Diashow beenden',
                                es: 'Salir de la presentación', it: 'Esci dalla presentazione',
        ja: 'スライドショーを終了', ko: '슬라이드쇼 종료', 'zh-Hans': '结束放映', 'pt-BR': 'Encerrar apresentação', nl: 'Beëindig diavoorstelling', ru: 'Завершить слайд-шоу', uk: 'Завершити слайд-шоу', tr: 'Slayt gösterisinden çık', vi: 'Kết thúc trình chiếu', hi: 'स्लाइडशो से बाहर निकलें' },
    'Transitions':    { en: 'Transitions', de: 'Übergänge', es: 'Transiciones', it: 'Transizioni',
        ja: 'トランジション', ko: '전환 효과', 'zh-Hans': '过渡效果', 'pt-BR': 'Transições', nl: 'Overgangen', ru: 'Переходы', uk: 'Переходи', tr: 'Geçişler', vi: 'Hiệu ứng chuyển tiếp', hi: 'ट्रांज़िशन' },
    'Vue d’ensemble des diapositives': { en: 'Slide overview', de: 'Folienübersicht',
                                         es: 'Vista general de diapositivas',
                                         it: 'Panoramica delle diapositive',
        ja: 'スライドの概要', ko: '슬라이드 개요', 'zh-Hans': '幻灯片概览', 'pt-BR': 'Visão geral dos slides', nl: 'Overzicht van dia\'s', ru: 'Обзор слайдов', uk: 'Огляд слайдів', tr: 'Slayt genel bakışı', vi: 'Tổng quan trang chiếu', hi: 'स्लाइड ओवरव्यू' },
    'Modifier le plan': { en: 'Edit outline', de: 'Gliederung bearbeiten', es: 'Editar el esquema',
        it: 'Modifica la scaletta', ja: '構成を編集', ko: '구성 편집', 'zh-Hans': '编辑大纲',
        'pt-BR': 'Editar a estrutura', nl: 'Overzicht bewerken', ru: 'Изменить план', uk: 'Змінити план',
        tr: 'Planı düzenle', vi: 'Sửa bố cục', hi: 'रूपरेखा बदलें' },
    'Nouvelle diapositive': { en: 'New slide', de: 'Neue Folie', es: 'Nueva diapositiva',
        it: 'Nuova diapositiva', ja: '新しいスライド', ko: '새 슬라이드', 'zh-Hans': '新幻灯片',
        'pt-BR': 'Novo slide', nl: 'Nieuwe dia', ru: 'Новый слайд', uk: 'Новий слайд',
        tr: 'Yeni slayt', vi: 'Trang chiếu mới', hi: 'नई स्लाइड' },
    'Fermer':         { en: 'Close', de: 'Schließen', es: 'Cerrar', it: 'Chiudi',
        ja: '閉じる', ko: '닫기', 'zh-Hans': '关闭', 'pt-BR': 'Fechar', nl: 'Sluit', ru: 'Закрыть', uk: 'Закрити', tr: 'Kapat', vi: 'Đóng', hi: 'बंद करें' },
    'Annoter':        { en: 'Annotate', de: 'Anmerken', es: 'Anotar', it: 'Annota',
        ja: '注釈', ko: '주석 달기', 'zh-Hans': '标注', 'pt-BR': 'Anotar', nl: 'Annoteer', ru: 'Аннотировать', uk: 'Анотувати', tr: 'Not ekle', vi: 'Chú thích', hi: 'एनोटेट करें' },
    'Présenter sur un second écran': { en: 'Present on a second screen', de: 'Auf zweitem Bildschirm präsentieren',
                                       es: 'Presentar en una segunda pantalla', it: 'Presenta su un secondo schermo',
        ja: '2台目の画面で発表', ko: '보조 화면에서 발표', 'zh-Hans': '在第二个屏幕上演示', 'pt-BR': 'Apresentar em uma segunda tela', nl: 'Presenteer op een tweede scherm', ru: 'Показать на втором экране', uk: 'Показати на другому екрані', tr: 'İkinci ekranda sun', vi: 'Trình bày trên màn hình thứ hai', hi: 'दूसरी स्क्रीन पर प्रस्तुत करें' },
    'Masquer la diapositive': { en: 'Hide slide', de: 'Folie ausblenden', es: 'Ocultar diapositiva', it: 'Nascondi diapositiva',
        ja: 'スライドを非表示', ko: '슬라이드 가리기', 'zh-Hans': '隐藏幻灯片', 'pt-BR': 'Ocultar slide', nl: 'Verberg dia', ru: 'Скрыть слайд', uk: 'Приховати слайд', tr: 'Slaytı gizle', vi: 'Ẩn trang chiếu', hi: 'स्लाइड छिपाएँ' },
    'Montrer la diapositive': { en: 'Show slide', de: 'Folie einblenden', es: 'Mostrar diapositiva', it: 'Mostra diapositiva',
        ja: 'スライドを表示', ko: '슬라이드 보이기', 'zh-Hans': '显示幻灯片', 'pt-BR': 'Mostrar slide', nl: 'Toon dia', ru: 'Показать слайд', uk: 'Показати слайд', tr: 'Slaytı göster', vi: 'Hiện trang chiếu', hi: 'स्लाइड दिखाएँ' },
    'Notes de l’orateur': { en: 'Speaker notes', de: 'Sprechernotizen', es: 'Notas del orador', it: 'Note del relatore',
        ja: '発表者ノート', ko: '발표자 노트', 'zh-Hans': '演讲者备注', 'pt-BR': 'Notas do apresentador', nl: 'Sprekersnotities', ru: 'Заметки докладчика', uk: 'Нотатки доповідача', tr: 'Konuşmacı notları', vi: 'Ghi chú của người thuyết trình', hi: 'वक्ता के नोट्स' },
    // Option Analytic (1.6) : présenter.
    'Présenter':      { en: 'Present', de: 'Präsentieren', es: 'Presentar', it: 'Presenta',
        ja: '発表', ko: '발표', 'zh-Hans': '演示', 'pt-BR': 'Apresentar', nl: 'Presenteren', ru: 'Показ', uk: 'Показ', tr: 'Sunum', vi: 'Trình bày', hi: 'प्रस्तुत करें' },
    'Répéter…':       { en: 'Rehearse…', de: 'Proben…', es: 'Ensayar…', it: 'Prova…',
        ja: 'リハーサル…', ko: '리허설…', 'zh-Hans': '排练…', 'pt-BR': 'Ensaiar…', nl: 'Repeteren…', ru: 'Репетиция…', uk: 'Репетиція…', tr: 'Prova…', vi: 'Tập dượt…', hi: 'रिहर्सल…' },
    'Polycopié PDF…': { en: 'Handouts (PDF)…', de: 'Handzettel (PDF)…', es: 'Folletos (PDF)…', it: 'Dispense (PDF)…',
        ja: '配布資料（PDF）…', ko: '유인물(PDF)…', 'zh-Hans': '讲义（PDF）…', 'pt-BR': 'Folhetos (PDF)…', nl: 'Hand-outs (PDF)…', ru: 'Раздаточный материал (PDF)…', uk: 'Роздатковий матеріал (PDF)…', tr: 'Dağıtım notları (PDF)…', vi: 'Tài liệu phát tay (PDF)…', hi: 'हैंडआउट (PDF)…' },
    'Thème à vos couleurs…': { en: 'Theme in your colours…', de: 'Design in Ihren Farben…', es: 'Tema con sus colores…', it: 'Tema con i tuoi colori…',
        ja: '独自カラーのテーマ…', ko: '나만의 색상 테마…', 'zh-Hans': '自定义颜色主题…', 'pt-BR': 'Tema com suas cores…', nl: 'Thema in je eigen kleuren…', ru: 'Тема в ваших цветах…', uk: 'Тема у ваших кольорах…', tr: 'Kendi renklerinizle tema…', vi: 'Chủ đề theo màu của bạn…', hi: 'आपके रंगों में थीम…' },
    'Ma marque':      { en: 'My brand', de: 'Meine Marke', es: 'Mi marca', it: 'Il mio marchio',
        ja: 'マイブランド', ko: '내 브랜드', 'zh-Hans': '我的品牌', 'pt-BR': 'Minha marca', nl: 'Mijn merk', ru: 'Мой бренд', uk: 'Мій бренд', tr: 'Markam', vi: 'Thương hiệu của tôi', hi: 'मेरा ब्रांड' },
    // Les diapositives en images, la durée estimée (25/11/2026).
    'Images (PNG)…':  { en: 'Images (PNG)…', de: 'Bilder (PNG)…', es: 'Imágenes (PNG)…', it: 'Immagini (PNG)…',
        ja: '画像（PNG）…', ko: '이미지(PNG)…', 'zh-Hans': '图像（PNG）…', 'pt-BR': 'Imagens (PNG)…', nl: 'Afbeeldingen (PNG)…', ru: 'Изображения (PNG)…', uk: 'Зображення (PNG)…', tr: 'Görüntüler (PNG)…', vi: 'Hình ảnh (PNG)…', hi: 'चित्र (PNG)…' },
    'Durée estimée':  { en: 'Estimated length', de: 'Geschätzte Dauer', es: 'Duración estimada', it: 'Durata stimata',
        ja: '推定所要時間', ko: '예상 소요 시간', 'zh-Hans': '预计时长', 'pt-BR': 'Duração estimada', nl: 'Geschatte duur', ru: 'Примерная длительность', uk: 'Орієнтовна тривалість', tr: 'Tahmini süre', vi: 'Thời lượng ước tính', hi: 'अनुमानित अवधि' },
    'd’après les notes de l’orateur': { en: 'from the speaker notes', de: 'nach den Sprechernotizen', es: 'según las notas del orador', it: 'in base alle note del relatore',
        ja: '発表者ノートから', ko: '발표자 노트 기준', 'zh-Hans': '根据演讲者备注', 'pt-BR': 'pelas notas do apresentador', nl: 'op basis van de sprekersnotities', ru: 'по заметкам докладчика', uk: 'за нотатками доповідача', tr: 'konuşmacı notlarına göre', vi: 'theo ghi chú của người trình bày', hi: 'वक्ता के नोट्स के आधार पर' },
    // « PowerPoint (.pptx) » reste tel quel : nom de produit + extension.
    'Export':         { en: 'Export', de: 'Export', es: 'Exportar', it: 'Esporta',
        ja: '書き出し', ko: '내보내기', 'zh-Hans': '导出', 'pt-BR': 'Exportar', nl: 'Exporteer', ru: 'Экспорт', uk: 'Експорт', tr: 'Dışa aktar', vi: 'Xuất', hi: 'एक्सपोर्ट करें' }
  };
  function TXT(fr) {
    var entry = STRINGS[fr];
    if (LANG === 'fr' || !entry) return fr;
    // Une langue sans sa traduction lit l'anglais plutôt que le français.
    return entry[LANG] || entry.en || fr;
  }

  function post(name, payload) {
    try {
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers[name]) {
        window.webkit.messageHandlers[name].postMessage(payload || {});
      }
    } catch (e) { /* outside WKWebView */ }
  }

  /* ---- slide splitting ---------------------------------------------------- */

  // Drop a leading YAML frontmatter block, if present.
  function stripFrontmatter(md) {
    var m = md.match(/^﻿?---\r?\n[\s\S]*?\r?\n---\r?\n?/);
    return m ? md.slice(m[0].length) : md;
  }

  // La transition que le document demande dans son en-tête (« transition: push ») : celle d'un
  // PowerPoint importé (1.4). Elle vaut pour ce document seulement ; le choix de l'utilisateur,
  // retenu d'un document à l'autre, reprend la main dès qu'il en change.
  function transitionDuDocument(md) {
    var m = md.match(/^﻿?---\r?\n([\s\S]*?)\r?\n---/);
    var t = m && m[1].match(/^transition:[ \t]*["']?([a-z]+)["']?[ \t]*$/m);
    return t && SPECS[t[1]] ? t[1] : null;
  }

  // Split on lines that are exactly "---" (or more), but never inside a fenced
  // code block (``` or ~~~) — those dashes belong to the content.
  function splitSlides(md) {
    var lines = stripFrontmatter(md).split(/\r?\n/);
    var slides = [], cur = [], fence = null;
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i];
      var f = line.match(/^\s*(```|~~~)/);
      if (f) {
        if (fence && line.trim().indexOf(fence) === 0) fence = null;
        else if (!fence) fence = f[1];
        cur.push(line);
        continue;
      }
      if (!fence && /^\s*-{3,}\s*$/.test(line)) { slides.push(cur.join('\n')); cur = []; continue; }
      cur.push(line);
    }
    slides.push(cur.join('\n'));
    return partagerReferences(slides.map(function (s) { return s.trim(); }).filter(function (s) { return s.length; }));
  }

  // Les définitions de référence (« [img3]: data:image/… ») valent pour tout le document : un
  // PowerPoint importé (1.4) n'écrit qu'une fois une image qui revient sur onze diapositives. Le
  // découpage les laissait à la dernière diapositive seulement : chacune reçoit celles qu'elle cite.
  var DEFINITION = /^ {0,3}\[([^\]\n]+)\]:[ \t]*\S.*$/;
  function partagerReferences(slides) {
    var defs = {}, nettoyees = slides.map(function (s) {
      return s.split('\n').filter(function (l) {
        var m = l.match(DEFINITION);
        if (m) { defs[m[1].toLowerCase()] = l; return false; }
        return true;
      }).join('\n').trim();
    });
    var cles = Object.keys(defs);
    if (!cles.length) return slides;
    return nettoyees.map(function (s) {
      var citees = cles.filter(function (k) { return s.toLowerCase().indexOf('][' + k + ']') !== -1; });
      return citees.length ? s + '\n\n' + citees.map(function (k) { return defs[k]; }).join('\n') : s;
    }).filter(function (s) { return s.length; });
  }

  // Une diapositive masquée (1.4, Patrick, 28/10/2026 : « masquer les slides non désirées ») porte
  // ce commentaire : elle reste dans le fichier, mais le diaporama ne la montre pas — ni à l'écran,
  // ni au public, ni dans la vue d'ensemble, ni dans l'export PowerPoint.
  var MASQUEE = /<!--\s*okia:masquee\s*-->/;

  /* ---- state -------------------------------------------------------------- */

  var deck, progressBar, counter;
  var sections = [];                  // <section.slide> per slide
  var rawSlides = [];
  var rendered = [];                  // bool per slide
  var current = 0;
  var ecoutesPosees = false;          // les écouteurs de `start`, posés une fois

  // Slide transitions — onze classiques : les cinq de départ, puis cinq de plus et le damier,
  // ajoutés en 1.3 à la demande de Patrick. Each spec returns the incoming slide's start state
  // and the outgoing slide's end state (per direction d: +1 = forward / next, -1 = backward /
  // prev). A state may carry `c`, a clip-path, for the transitions that cut rather than move.
  var TRANSITIONS = [
    { key: 'dissolve', label: TXT('Fondu') },
    { key: 'push',     label: TXT('Poussée') },
    { key: 'movein',   label: TXT('Entrée') },
    { key: 'scale',    label: TXT('Échelle') },
    { key: 'flip',     label: TXT('Retournement 3D') },
    { key: 'wipe',     label: TXT('Balayage') },
    { key: 'reveal',   label: TXT('Découverte') },
    { key: 'cube',     label: TXT('Cube') },
    { key: 'iris',     label: TXT('Iris') },
    { key: 'black',    label: TXT('Fondu au noir') },
    { key: 'checker',  label: TXT('Damier') }
  ];
  var SPECS = {
    dissolve: { dur: 450, ease: 'ease',
      enter: function () { return { t: '', o: 0 }; },
      leave: function () { return { t: '', o: 0 }; } },
    push: { dur: 520, ease: 'cubic-bezier(.4,0,.2,1)',
      enter: function (d) { return { t: 'translateX(' + (d * 100) + '%)', o: 1 }; },
      leave: function (d) { return { t: 'translateX(' + (-d * 100) + '%)', o: 1 }; } },
    movein: { dur: 480, ease: 'cubic-bezier(.4,0,.2,1)', incomingOnTop: true,
      enter: function (d) { return { t: 'translateX(' + (d * 100) + '%)', o: 1 }; },
      leave: function () { return { t: '', o: 1 }; } },
    scale: { dur: 480, ease: 'cubic-bezier(.4,0,.2,1)',
      enter: function () { return { t: 'scale(.82)', o: 0 }; },
      leave: function () { return { t: 'scale(1.14)', o: 0 }; } },
    flip: { dur: 640, ease: 'cubic-bezier(.45,0,.25,1)', threeD: true,
      enter: function (d) { return { t: 'rotateY(' + (d * 90) + 'deg)', o: 0 }; },
      leave: function (d) { return { t: 'rotateY(' + (-d * 90) + 'deg)', o: 0 }; } },

    // Balayage — la suivante se dévoile par un bord, du côté d'où elle arrive.
    wipe: { dur: 600, ease: 'cubic-bezier(.4,0,.2,1)', incomingOnTop: true,
      enter: function (d) { return { t: '', o: 1, c: d > 0 ? 'inset(0 0 0 100%)' : 'inset(0 100% 0 0)' }; },
      clipEnd: 'inset(0 0 0 0)',
      leave: function () { return { t: '', o: 1 }; } },
    // Découverte — l'inverse d'« Entrée » : la diapositive courante s'écarte, dessus, et
    // découvre la suivante restée en place.
    reveal: { dur: 520, ease: 'cubic-bezier(.4,0,.2,1)', outgoingOnTop: true,
      enter: function () { return { t: '', o: 1 }; },
      leave: function (d) { return { t: 'translateX(' + (-d * 100) + '%)', o: 1 }; } },
    // Cube — deux faces qui pivotent autour de leur arête commune. Chacune tourne autour du
    // bord qu'elle partage avec l'autre, et cette arête glisse d'un côté de l'écran à l'autre.
    cube: { dur: 720, ease: 'cubic-bezier(.45,0,.25,1)', threeD: true,
      origin: function (d) { return d > 0 ? { to: '0% 50%', from: '100% 50%' }
                                            : { to: '100% 50%', from: '0% 50%' }; },
      enter: function (d) { return { t: 'translateX(' + (d * 100) + '%) rotateY(' + (d * 90) + 'deg)', o: 1 }; },
      leave: function (d) { return { t: 'translateX(' + (-d * 100) + '%) rotateY(' + (-d * 90) + 'deg)', o: 1 }; } },
    // Iris — la suivante s'ouvre en cercle depuis le centre. 75 % du rayon de référence
    // couvre les coins de n'importe quel format d'écran.
    iris: { dur: 650, ease: 'cubic-bezier(.4,0,.2,1)', incomingOnTop: true,
      enter: function () { return { t: '', o: 1, c: 'circle(0% at 50% 50%)' }; },
      clipEnd: 'circle(75% at 50% 50%)',
      leave: function () { return { t: '', o: 1 }; } },
    // Fondu au noir — un voile noir monte puis redescend (`.deck-noir`) ; les diapositives
    // s'échangent à mi-course, sous le voile. Les fondre elles-mêmes ne marcherait pas : elles
    // sont transparentes sur le fond du thème, qui basculerait d'un coup au noir.
    black: { dur: 900, ease: 'linear', throughBlack: true,
      enter: function () { return { t: '', o: 0 }; },
      leave: function () { return { t: '', o: 0 }; } },
    // Damier — la diapositive se découpe en cases, en lignes et en colonnes ; chacune pivote à
    // son tour, dans un ordre tiré au hasard, et montre au dos sa part de la suivante. Demandé
    // ainsi par Patrick : le premier damier, un balayage case par case, ne tournait rien.
    checker: { dur: 1600, ease: 'ease-in-out', cases: true,
      enter: function () { return { t: '', o: 1 }; },
      leave: function () { return { t: '', o: 1 }; } }
  };

  // Chaque case est une carte à deux faces ; chaque face porte une copie de la diapositive,
  // décalée pour n'en laisser voir que sa part. Quatre cases sur le petit côté de l'écran, et
  // ce qu'il faut sur le grand pour qu'elles restent carrées : 4 × 7 en 16:9, soit 56 copies le
  // temps d'une transition — davantage pèserait sur un iPhone quand la diapositive porte une
  // carte ou un grand diagramme.
  var DAMIER_PETIT_COTE = 4, DAMIER_TOUR = 560;
  var damierEl = null;

  function retirerDamier() {
    if (damierEl) { damierEl.remove(); damierEl = null; }
  }

  // Le fond des faces : celui du thème, sans quoi une case laisserait voir ce qui est dessous —
  // les diapositives sont transparentes sur le fond de la page.
  function fondDesCases() {
    var c = getComputedStyle(deck).backgroundColor;
    if (!c || c === 'transparent' || c === 'rgba(0, 0, 0, 0)') c = getComputedStyle(document.body).backgroundColor;
    return c;
  }

  function faceDeCase(slide, x, y, w, h, fond, dos) {
    var f = document.createElement('div');
    f.className = 'damier-face';
    f.style.background = fond;
    if (dos) f.style.transform = dos;
    var copie = slide.cloneNode(true);
    copie.removeAttribute('id');
    copie.classList.add('active');
    copie.style.cssText = 'inset:auto;left:' + (-x) + 'px;top:' + (-y) + 'px;width:' + w + 'px;height:' + h + 'px;'
      + 'opacity:1;transform:none;transition:none;clip-path:none;z-index:auto;pointer-events:none';
    f.appendChild(copie);
    return f;
  }

  function lancerDamier(fromEl, toEl, dur) {
    var w = deck.clientWidth, h = deck.clientHeight;
    var cote = Math.min(w, h) / DAMIER_PETIT_COTE;
    var colonnes = Math.max(1, Math.round(w / cote)), rangees = Math.max(1, Math.round(h / cote));
    var n = colonnes * rangees, fond = fondDesCases();
    // L'ordre de passage, tiré au hasard (Fisher-Yates).
    var ordre = [];
    for (var i = 0; i < n; i++) ordre.push(i);
    for (var j = n - 1; j > 0; j--) {
      var k = Math.floor(Math.random() * (j + 1)), tmp = ordre[j]; ordre[j] = ordre[k]; ordre[k] = tmp;
    }
    var grille = document.createElement('div');
    grille.className = 'damier';
    var cartes = [], fins = [];
    for (var r = 0; r < rangees; r++) {
      for (var c = 0; c < colonnes; c++) {
        // Bords arrondis au pixel sur la grille : deux cases voisines se touchent sans jour.
        var x = Math.round(c * w / colonnes), y = Math.round(r * h / rangees);
        var cw = Math.round((c + 1) * w / colonnes) - x, ch = Math.round((r + 1) * h / rangees) - y;
        // Chaque case tourne sur un axe et dans un sens tirés au hasard ; son dos est retourné
        // sur le même axe, pour arriver à l'endroit.
        var axe = Math.random() < 0.5 ? 'X' : 'Y', sens = Math.random() < 0.5 ? 1 : -1;
        var p = 'perspective(' + Math.round(Math.max(cw, ch) * 4) + 'px) ';
        var carte = document.createElement('div');
        carte.className = 'damier-case';
        carte.style.cssText = 'left:' + x + 'px;top:' + y + 'px;width:' + cw + 'px;height:' + ch + 'px;'
          + 'transform:' + p + 'rotate' + axe + '(0deg)';
        carte.appendChild(faceDeCase(fromEl, x, y, w, h, fond, ''));
        carte.appendChild(faceDeCase(toEl, x, y, w, h, fond, 'rotate' + axe + '(180deg)'));
        var delai = n > 1 ? Math.round(ordre[cartes.length] / (n - 1) * (dur - DAMIER_TOUR)) : 0;
        carte.style.transition = 'transform ' + DAMIER_TOUR + 'ms cubic-bezier(.45,0,.25,1) ' + delai + 'ms';
        cartes.push(carte);
        fins.push(p + 'rotate' + axe + '(' + (sens * 180) + 'deg)');
        grille.appendChild(carte);
      }
    }
    deck.appendChild(grille);
    damierEl = grille;
    void grille.offsetWidth;                     // l'état de départ, posé avant de tourner
    cartes.forEach(function (carte, i) { carte.style.transform = fins[i]; });
  }

  // Moins d'animation quand l'appareil le demande : toute transition devient un fondu. Le
  // cube et le damier, surtout, sont exactement ce que ce réglage veut éviter.
  function transitionSpec() {
    var reduit = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    return reduit ? SPECS.dissolve : (SPECS[transition] || SPECS.dissolve);
  }
  var transition = 'dissolve';
  var animating = false, animTimer = null;

  // Colour themes — applied as a `theme-<key>` class on <body>.
  var THEMES = [
    { key: 'light',   label: TXT('Clair') },
    { key: 'dark',    label: TXT('Sombre') },
    { key: 'console', label: TXT('Console') },
    { key: 'sepia',   label: TXT('Sépia') },
    { key: 'ocean',   label: TXT('Océan') }
  ];
  var theme = 'light';

  function el(id) { return document.getElementById(id); }

  /* ---- auto-fit ----------------------------------------------------------- */

  // Scale the fixed design canvas to fill the screen (grow AND shrink), so each
  // slide uses all available room like a real presentation. Content is only
  // scaled DOWN when it would overflow the canvas. Map slides are full-bleed and
  // never transform-scaled (it would break the interactive Leaflet map).
  // Enlarge a single primary image so it fills the canvas's remaining height,
  // keeping aspect ratio (so small sources are scaled up, like dragging an image
  // to fill a PowerPoint slide). Skipped when there are several images.
  // Les notes manuscrites posées sur une image (annotations.js, `img.okia-encre`) ne comptent pas :
  // avec une note, la diapositive n'avait plus « une seule image », et une image annotée seule
  // dans son paragraphe passait en mosaïque, la note réduite à une case (Patrick, 31/10/2026).
  var IMAGES = 'img:not(.okia-encre)';

  function fitImage(section, inner) {
    var imgs = inner.querySelectorAll(IMAGES);
    if (imgs.length !== 1) return;
    var img = imgs[0];
    img.style.height = '';
    img.style.width = '';
    if (!img.complete || !img.naturalWidth) {
      img.addEventListener('load', function () { fitSlide(section); }, { once: true });
      return;
    }
    var aspect = img.naturalWidth / img.naturalHeight;
    var availH = CH - PAD_V * 2;
    var availW = CW - PAD_H * 2;
    // Measure the surrounding content (title, caption) with the image collapsed.
    img.style.height = '0px';
    var otherH = inner.scrollHeight;
    var leftover = availH - otherH - 24;                 // breathing room
    var targetH = Math.min(leftover, availW / aspect, 600);
    // Peu de place : l'image ne prend plus toute la largeur — le texte, déjà long, aurait fait
    // réduire toute la diapositive, et la colonne avec (Patrick, 31/10/2026). Un tiers de la hauteur.
    if (targetH < 120) targetH = Math.min(Math.max(120, availH / 3), availW / aspect, 600);
    img.style.height = Math.round(targetH) + 'px';
    img.style.width = 'auto';
  }

  // La plus longue liste de la diapositive, sur deux colonnes, si cela la raccourcit vraiment ;
  // l'image seule reprend ensuite la place libérée. Sinon, rien ne change.
  function deuxColonnes(section, inner, availH) {
    // Une liste imbriquée compte aussi : « Les débuts », puis sept points en dessous — c'est la
    // sous-liste qui passe sur deux colonnes. Au moins quatre points à elle.
    var listes = Array.prototype.filter.call(inner.querySelectorAll('ul, ol'), function (l) {
      return l.querySelectorAll(':scope > li').length >= 4 && !l.closest('table');
    });
    if (!listes.length) return;
    var liste = listes.reduce(function (a, b) { return b.offsetHeight > a.offsetHeight ? b : a; });
    var avant = inner.scrollHeight;
    var rangees = Math.ceil(liste.querySelectorAll(':scope > li').length / 2);
    liste.style.gridTemplateRows = 'repeat(' + rangees + ', auto)';
    liste.classList.add('okia-deux-colonnes');
    if (inner.scrollHeight > avant - 40) {
      liste.classList.remove('okia-deux-colonnes');
      liste.style.gridTemplateRows = '';
      return;
    }
    fitImage(section, inner);
  }

  // Des images qui se suivent, seules dans leur paragraphe — la planche d'un Word importé, treize
  // instruments l'un sous l'autre — tombaient en colonne, et la diapositive, réduite pour tenir,
  // n'en montrait plus que des timbres (Patrick, 27/10/2026). Elles passent dans une mosaïque.
  // Une fois par diapositive : la mosaïque posée, l'appel suivant ne trouve plus de suite.
  function seulementDesImages(n) {
    if (n.nodeType !== 1 || n.tagName !== 'P' || n.textContent.trim()) return false;
    var imgs = n.querySelectorAll(IMAGES);
    if (!imgs.length) return false;
    // Chaque enfant est une image, nue ou dans son enveloppe (le lien, l'agrandissement de
    // render.js), ou un saut de ligne.
    for (var i = 0; i < n.children.length; i++) {
      var c = n.children[i];
      if (c.tagName === 'BR' || c.tagName === 'IMG') continue;
      if (c.querySelectorAll(IMAGES).length === 1) continue;
      return false;
    }
    return true;
  }

  function poserMosaiques(inner) {
    var enfants = Array.prototype.slice.call(inner.children);
    var suite = [];
    function fermer() {
      var nombre = suite.reduce(function (t, p) { return t + p.querySelectorAll(IMAGES).length; }, 0);
      if (nombre >= 2) {
        var mosaique = document.createElement('div');
        mosaique.className = 'okia-mosaique';
        inner.insertBefore(mosaique, suite[0]);
        suite.forEach(function (p) {
          Array.prototype.slice.call(p.children).forEach(function (c) {
            if (c.tagName !== 'BR') mosaique.appendChild(c);
          });
          inner.removeChild(p);
        });
      }
      suite = [];
    }
    enfants.forEach(function (n) {
      if (seulementDesImages(n)) suite.push(n); else fermer();
    });
    fermer();
  }

  // Des cases carrées, autant de colonnes qu'il faut pour que chaque image soit la plus grande
  // possible dans la place que laissent le titre et le texte.
  function fitMosaiques(inner) {
    var mosaiques = inner.querySelectorAll('.okia-mosaique');
    if (!mosaiques.length) return;
    var availW = CW - PAD_H * 2, availH = CH - PAD_V * 2, ecart = 12;
    Array.prototype.forEach.call(mosaiques, function (m) { m.style.height = '0px'; m.style.overflow = 'hidden'; });
    var reste = (availH - inner.scrollHeight - 24) / mosaiques.length;
    if (reste < 160) reste = availH * 0.6 / mosaiques.length;   // beaucoup de texte : la réduction suivra
    Array.prototype.forEach.call(mosaiques, function (m) {
      m.style.height = ''; m.style.overflow = '';
      var n = m.children.length, meilleur = { cote: 0, colonnes: 1 };
      for (var c = 1; c <= n; c++) {
        var lignes = Math.ceil(n / c);
        var cote = Math.min((availW - ecart * (c - 1)) / c, (reste - ecart * (lignes - 1)) / lignes);
        if (cote > meilleur.cote) meilleur = { cote: cote, colonnes: c };
      }
      var px = Math.max(40, Math.floor(meilleur.cote)) + 'px';
      m.style.gridTemplateColumns = 'repeat(' + meilleur.colonnes + ', ' + px + ')';
      Array.prototype.forEach.call(m.querySelectorAll(IMAGES), function (img) {
        img.style.width = px; img.style.height = px;
      });
    });
  }

  function fitSlide(section) {
    if (!section) return;
    var canvas = section.querySelector('.slide-canvas');
    var inner = section.querySelector('.slide-inner');
    if (!canvas || !inner) return;

    if (inner.querySelector('.okia-map')) {
      section.classList.add('slide-map');
      canvas.style.width = '';
      canvas.style.height = '';
      canvas.style.transform = '';
      inner.style.transform = '';
      var mapEl = inner.querySelector('.okia-map');
      if (mapEl && mapEl._leafletMap) {
        setTimeout(function () { try { mapEl._leafletMap.invalidateSize(); } catch (e) {} }, 60);
      }
      return;
    }

    section.classList.remove('slide-map');
    inner.style.transform = '';
    canvas.style.transform = '';

    // Adapt the canvas width to the viewport's aspect ratio so it fills exactly
    // (no letterboxing on 4:3 iPad or 16:10 Mac); height stays the 720 reference, except
    // upright (see below).
    var vw = section.clientWidth, vh = section.clientHeight;
    if (vw <= 0 || vh <= 0) return;
    CW = Math.max(640, Math.round(720 * vw / vh));
    // Debout (téléphone tenu droit, Duo replié), la toile, au plancher de 640, prend la hauteur de
    // l'écran au lieu de garder 720 : un texte long y tient sans réduire toute la diapositive, qui
    // le laissait en colonne étroite au milieu de l'écran, du vide tout autour (Patrick, 31/10/2026).
    CH = CW === 640 ? Math.max(720, Math.round(640 * vh / vw)) : 720;
    canvas.style.width = CW + 'px';
    canvas.style.height = CH + 'px';
    var availW = CW - PAD_H * 2, availH = CH - PAD_V * 2;

    // 0. Grow a lone image to fill the canvas's leftover height (PowerPoint-style).
    inner.querySelectorAll('.okia-deux-colonnes').forEach(function (l) {
      l.classList.remove('okia-deux-colonnes');
      l.style.gridTemplateRows = '';
    });
    fitImage(section, inner);
    // 0 bis. Plusieurs images à la suite : une mosaïque à la mesure de la place libre.
    poserMosaiques(inner);
    fitMosaiques(inner);
    // 0 ter. Une longue liste qui déborde, sur une toile large : deux colonnes plutôt qu'un texte
    // réduit (Patrick, 31/10/2026). Pas sur une toile debout : une colonne y ferait quinze signes.
    if (inner.scrollHeight > availH && availW >= 880) deuxColonnes(section, inner, availH);

    // 0 quater. Les images carrées et en portrait (26/11/2026) : une diapositive courte y flottait
    // au milieu d'un grand blanc. On l'agrandit (zoom, qui remet le texte en page) au plus grand
    // des trois paliers qui tient sans déborder ; jamais à l'écran ni en 16:9.
    inner.style.zoom = '';
    if (document.body.classList.contains('okia-capture') &&
        /\bokia-format-(carre|portrait)\b/.test(document.body.className) && inner.scrollHeight <= availH) {
      [1.5, 1.35, 1.2].some(function (f) {
        inner.style.zoom = String(f);
        var r = inner.getBoundingClientRect();
        if (r.height <= availH && inner.scrollWidth <= inner.clientWidth + 1) return true;
        inner.style.zoom = '';
        return false;
      });
    }

    // 1. Shrink content if it overflows the design canvas (never enlarge here).
    var h = inner.scrollHeight, w = inner.scrollWidth;
    if (h > 0 && w > 0) {
      var shrink = Math.min(1, availH / h, availW / w);
      if (shrink < 0.999) inner.style.transform = 'scale(' + shrink.toFixed(4) + ')';
    }

    // 2. Scale the whole canvas to fill the viewport (this is the "fill" step).
    // vh/CH and vw/CW are equal by construction — EXCEPT when the 640 floor above kicks
    // in, which happens on any viewport narrower than 0.89 × its height: a phone held
    // upright. The canvas is then wider than the screen, and scaling by height alone cut
    // the slide off on both sides (measured: 640 wide in a 390 window, 138 px lost each
    // side). Fitting the tighter of the two letterboxes instead of cropping.
    var s = Math.min(vh / CH, vw / CW);
    canvas.style.transform = 'scale(' + s.toFixed(4) + ')';
  }

  /* ---- rendering ---------------------------------------------------------- */

  // 1.7 (1 bis) — Les mises en page prêtes de l'éditeur (MiseEnPageDiapositive.swift), reconnues
  // à leur forme, pour qu'un fichier écrit ailleurs en profite aussi : un titre seul (et son
  // sous-titre), un chiffre en titre, une citation seule ; deux colonnes de part et d'autre du
  // repère `<!-- okia:colonne -->`, le titre de tête au-dessus des deux.
  var COLONNE = /^\s*okia:colonne\s*$/;
  var CHIFFRE = /^[-+\u2212\u00b1~\u2248]?\s*\d[\d\s'\u2019.,]*\s*(%|\u2030|\u00d7|x|k|M|Md|Mrd|CHF|\u20ac|\$|\u00a3|\u00b0C?|h|min|ans?|\+)?\s*$/;
  var MISES_EN_PAGE = ['okia-titre-seul', 'okia-chiffre-cle', 'okia-citation'];
  function miseEnPage(section, inner) {
    MISES_EN_PAGE.forEach(function (c) { section.classList.remove(c); });
    var repere = null;
    for (var n = inner.firstChild; n; n = n.nextSibling) {
      if (n.nodeType === 8 && COLONNE.test(n.data)) { repere = n; break; }
    }
    if (repere) {
      var grille = document.createElement('div'), g = document.createElement('div'), d = document.createElement('div');
      grille.className = 'okia-colonnes';
      g.className = d.className = 'okia-colonne';
      var avant = true, titre = null;
      Array.prototype.slice.call(inner.childNodes).forEach(function (e) {
        if (e === repere) { avant = false; return; }
        if (avant && !titre && e.nodeType === 1 && /^H[12]$/.test(e.tagName) && !g.textContent.trim()) { titre = e; return; }
        (avant ? g : d).appendChild(e);
      });
      inner.removeChild(repere);
      grille.appendChild(g); grille.appendChild(d);
      inner.appendChild(grille);
      return;
    }
    var blocs = Array.prototype.filter.call(inner.children, function (e) {
      return e.textContent.trim() || e.querySelector('img, svg, canvas, iframe, video');
    });
    if (!blocs.length || inner.querySelector('img, svg, canvas, iframe, video, table, ul, ol, pre')) return;
    var premier = blocs[0], texte = premier.textContent.trim();
    var courts = blocs.slice(1).every(function (e) { return e.tagName === 'P' && e.textContent.length <= 200; });
    if (/^H[12]$/.test(premier.tagName) && texte.length <= 16 && CHIFFRE.test(texte) && blocs.length <= 3 && courts) {
      section.classList.add('okia-chiffre-cle');
    } else if (blocs.length === 1 && premier.tagName === 'BLOCKQUOTE') {
      section.classList.add('okia-citation');
      var ps = premier.querySelectorAll('p');
      var der = ps.length > 1 ? ps[ps.length - 1] : null;
      if (der && /^[\u2014\u2013-]\s/.test(der.textContent.trim())) der.classList.add('okia-auteur');
    } else if (premier.tagName === 'H1' && blocs.length <= 2 && courts) {
      section.classList.add('okia-titre-seul');
    }
  }

  function renderSlide(index) {
    if (rendered[index]) return Promise.resolve();
    rendered[index] = true;
    var inner = sections[index].querySelector('.slide-inner');
    return window.OKIA.renderFragment(inner, rawSlides[index])
      .then(function () {
        miseEnPage(sections[index], inner);
        fitSlide(sections[index]);
        // Une diapositive vient d'apparaître : l'hôte peut la traduire. Le rendu est
        // paresseux, la traduction l'est donc aussi — on ne traduit pas six diapositives
        // que personne ne regarde encore.
        demanderTraduction(index, inner);
      })
      .catch(function () { fitSlide(sections[index]); });
  }

  /* ---- traduction --------------------------------------------------------- */

  // Rempli par l'hôte : texte d'origine → traduction. Il sert deux fois — pour reposer
  // une diapositive déjà traduite qu'on rouvre, et pour l'export PowerPoint, qui rend
  // chaque diapositive hors écran et n'a alors plus rien à demander au modèle.
  var memoireTr = {};
  var traductionActive = false;

  function demanderTraduction(index, inner) {
    if (!traductionActive || !inner) return;
    // Ce que l'on connaît déjà se repose tout de suite, sans attendre l'hôte.
    try { window.OKIA.translation.applyMemory(inner, memoireTr); } catch (e) {}
    appliquerExtras(index);
    post('slideRendered', { index: index });
  }

  /* Les libellés qui ne sont pas du texte : nœuds de diagrammes Mermaid, bulles de
     marqueurs. Ils vivent dans le SVG et la collecte de texte les ignore — c'est pourquoi
     le diaporama affichait encore ses diagrammes en italien quand tout le reste était
     traduit. */
  function collectSlideExtras(index) {
    var inner = collectRacine(index);
    if (!inner) return [];
    try {
      return window.OKIA.translation.collectExtras(inner).map(function (e) { return e.texte; });
    } catch (e) { return []; }
  }

  /* Repose les libellés connus sur une diapositive, puis la remet à l'échelle : un
     diagramme redessiné n'a plus la même hauteur. */
  function appliquerExtras(index) {
    var inner = collectRacine(index);
    if (!inner || !traductionActive) return;
    try {
      var r = window.OKIA.translation.applyExtras(memoireTr, inner);
      if (r && typeof r.then === 'function') {
        r.then(function () { if (sections[index]) fitSlide(sections[index]); });
      }
    } catch (e) {}
  }

  function collectRacine(index) {
    var section = sections[index];
    return section ? section.querySelector('.slide-inner') : null;
  }

  /* Collecte de la diapositive courante, pour que l'hôte la traduise. */
  function collectSlide(index) {
    var inner = collectRacine(index);
    return inner ? window.OKIA.translation.collect(inner) : [];
  }

  /* Tous les blocs de toutes les diapositives, y compris celles que personne n'a
     encore ouvertes. L'export PowerPoint les rend toutes hors écran : sans cette passe,
     le fichier sortirait à moitié traduit — les diapositives vues en allemand, les
     autres en français. */
  function collectAllSlides() {
    var tmp = document.createElement('div');
    tmp.className = 'slide-inner markdown-body';
    tmp.style.cssText = 'position:absolute;left:-99999px;top:0;width:1120px;';
    document.body.appendChild(tmp);
    var tous = [];
    var chain = Promise.resolve();
    rawSlides.forEach(function (md) {
      chain = chain.then(function () {
        return window.OKIA.renderFragment(tmp, md).then(function () {
          var blocs = window.OKIA.translation.collect(tmp);
          blocs.forEach(function (b) { tous.push(b); });
        });
      });
    });
    return chain.then(function () {
      try { document.body.removeChild(tmp); } catch (e) {}
      return tous;
    });
  }

  /* Les libellés hors texte de TOUTES les diapositives, y compris celles que personne n'a
     ouvertes. Le rendu du diaporama est paresseux : une diapositive jamais affichée n'a pas
     de diagramme dessiné, donc rien à collecter — et son diagramme serait resté dans la
     langue d'origine jusque dans le PowerPoint exporté. On les rend donc hors écran, comme
     pour le texte. */
  function collectAllSlidesExtras() {
    var tmp = document.createElement('div');
    tmp.className = 'slide-inner markdown-body';
    tmp.style.cssText = 'position:absolute;left:-99999px;top:0;width:1120px;';
    document.body.appendChild(tmp);
    var tous = [];
    var chain = Promise.resolve();
    rawSlides.forEach(function (md) {
      chain = chain.then(function () {
        return window.OKIA.renderFragment(tmp, md).then(function () {
          try {
            window.OKIA.translation.collectExtras(tmp).forEach(function (e) {
              if (tous.indexOf(e.texte) === -1) tous.push(e.texte);
            });
          } catch (e) {}
        });
      });
    });
    return chain.then(function () {
      try { document.body.removeChild(tmp); } catch (e) {}
      return tous;
    });
  }

  /* L'hôte annonce que la traduction est active, et livre au fur et à mesure ce qu'il a
     traduit. Une table plutôt que des blocs : le diaporama rouvre des diapositives, et
     retraduire ce qui l'a déjà été serait payer deux fois. */
  function setTranslation(actif, table) {
    traductionActive = !!actif;
    if (table) {
      for (var k in table) {
        if (Object.prototype.hasOwnProperty.call(table, k)) memoireTr[k] = table[k];
      }
    }
    if (!traductionActive) return 0;
    var faits = 0;
    for (var i = 0; i < sections.length; i++) {
      if (!rendered[i]) continue;
      var inner = collectRacine(i);
      if (!inner) continue;
      try { faits += window.OKIA.translation.applyMemory(inner, memoireTr); } catch (e) {}
      appliquerExtras(i);
    }
    return faits;
  }

  function updateChrome() {
    var total = sections.length || 1;
    progressBar.style.width = ((current + 1) / total * 100).toFixed(2) + '%';
    counter.textContent = (current + 1) + ' / ' + total;
    el('navPrev').disabled = (current === 0);
    el('navNext').disabled = (current === sections.length - 1);
    syncOverviewCurrent();
    majPied();
    // Le mode présentateur (1.4) : l'écran du public et l'aperçu de la suivante suivent.
    post('diapositive', { index: current, total: sections.length });
  }

  function clearAnim(elm) {
    elm.style.transition = '';
    elm.style.transform = '';
    elm.style.opacity = '';
    elm.style.zIndex = '';
    elm.style.clipPath = '';
    elm.style.transformOrigin = '';
  }

  // End any in-flight animation immediately, leaving only `keepEl` visible.
  function finishPending(keepEl) {
    if (animTimer) { clearTimeout(animTimer); animTimer = null; }
    retirerDamier();
    deck.classList.remove('deck-noir');
    sections.forEach(function (s) {
      if (s !== keepEl) { s.classList.remove('active'); clearAnim(s); }
    });
    animating = false;
  }

  function show(index) {
    if (index < 0 || index >= sections.length) return;
    if (index === current) { fitSlide(sections[current]); return; }
    var dir = index > current ? 1 : -1;
    var fromEl = sections[current], toEl = sections[index];
    current = index;
    updateChrome();

    // Ensure the incoming slide is rendered & fitted before/just as it appears.
    renderSlide(index).then(function () { fitSlide(toEl); });
    fitSlide(toEl);
    var ahead = index + dir;
    if (ahead >= 0 && ahead < sections.length) renderSlide(ahead);

    runTransition(fromEl, toEl, dir);
  }

  function runTransition(fromEl, toEl, dir) {
    finishPending(fromEl);                       // settle any previous animation
    var spec = transitionSpec();
    var dur = spec.dur;
    animating = true;

    deck.classList.toggle('deck-3d', !!spec.threeD);

    // Both slides visible during the transition. On top: the incoming slide when it is the
    // one that moves in, the outgoing one when it moves away to reveal the next (Découverte).
    toEl.classList.add('active');
    toEl.style.zIndex = spec.outgoingOnTop ? '2' : (spec.incomingOnTop ? '3' : '2');
    fromEl.style.zIndex = spec.outgoingOnTop ? '3' : '1';

    // Initial states (no animation yet).
    toEl.style.transition = 'none';
    fromEl.style.transition = 'none';
    if (spec.origin) {
      var or = spec.origin(dir);
      toEl.style.transformOrigin = or.to; fromEl.style.transformOrigin = or.from;
    }
    var e = spec.enter(dir);
    toEl.style.transform = e.t; toEl.style.opacity = e.o;
    toEl.style.clipPath = e.c || '';
    fromEl.style.transform = ''; fromEl.style.opacity = 1;

    // Force reflow so the start state is committed before we animate.
    void toEl.offsetWidth;

    var tr = function (ms, delay) {
      return ['transform', 'opacity', 'clip-path'].map(function (p) {
        return p + ' ' + ms + 'ms ' + spec.ease + (delay ? ' ' + delay + 'ms' : '');
      }).join(', ');
    };
    if (spec.cases) {
      // Les cases couvrent tout ; les deux diapositives restent immobiles dessous.
      lancerDamier(fromEl, toEl, dur);
    } else if (spec.throughBlack) {
      // Le voile fait le fondu ; les diapositives s'échangent d'un coup à mi-course, dessous.
      deck.style.setProperty('--noir-dur', dur + 'ms');
      deck.classList.add('deck-noir');
      toEl.style.transition = tr(1, dur / 2);
      fromEl.style.transition = tr(1, dur / 2);
    } else {
      toEl.style.transition = tr(dur);
      fromEl.style.transition = tr(dur);
    }
    toEl.style.transform = ''; toEl.style.opacity = 1;
    if (e.c) toEl.style.clipPath = spec.clipEnd;
    var l = spec.leave(dir);
    fromEl.style.transform = l.t; fromEl.style.opacity = l.o;

    animTimer = setTimeout(function () {
      animTimer = null;
      retirerDamier();
      fromEl.classList.remove('active');
      clearAnim(fromEl);
      clearAnim(toEl);
      deck.classList.remove('deck-3d');
      deck.classList.remove('deck-noir');
      animating = false;
      // Re-fit now that the slide is settled at full size (re-measures maps).
      fitSlide(toEl);
    }, dur + 40);
  }

  function next() { show(current + 1); }
  function prev() { show(current - 1); }
  function exit() { post('presentExit'); }

  /* ---- transition choice -------------------------------------------------- */

  function setTransition(key) {
    if (!SPECS[key]) return;
    transition = key;
    try { localStorage.setItem('okia.transition', key); } catch (e) {}
    syncMenu();
    post('choix', { transition: transition, theme: theme });
  }

  function setTheme(key) {
    if (!THEMES.some(function (t) { return t.key === key; })) return;
    theme = key;
    var b = document.body;
    THEMES.forEach(function (t) { b.classList.remove('theme-' + t.key); });
    b.classList.add('theme-' + key);
    try { localStorage.setItem('okia.theme', key); } catch (e) {}
    syncMenu();
    post('choix', { transition: transition, theme: theme });
  }

  function syncMenu() {
    var menu = el('presentMenu');
    if (!menu) return;
    Array.prototype.forEach.call(menu.querySelectorAll('.present-menu-item'), function (b) {
      var kind = b.getAttribute('data-kind'), key = b.getAttribute('data-key');
      b.classList.toggle('selected', kind === 'theme' ? key === theme : key === transition);
    });
  }

  function menuSection(title, items, kind) {
    var frag = document.createDocumentFragment();
    var h = document.createElement('div');
    h.className = 'present-menu-title';
    h.textContent = title;
    frag.appendChild(h);
    items.forEach(function (it) {
      var b = document.createElement('button');
      b.className = 'present-menu-item';
      b.setAttribute('data-kind', kind);
      b.setAttribute('data-key', it.key);
      b.textContent = it.label;
      b.onclick = function (ev) {
        ev.stopPropagation();
        if (kind === 'theme') setTheme(it.key); else setTransition(it.key);
      };
      frag.appendChild(b);
    });
    return frag;
  }

  function buildMenu() {
    var menu = el('presentMenu');
    if (!menu) return;
    menu.innerHTML = '';
    // Les actions d'abord (26/11/2026) : derrière les douze transitions, « Images (PNG)… » et le
    // menu « Présenter » tombaient sous le bord d'un iPhone, le menu coupé pile sous
    // « PowerPoint » — rien ne disait qu'il défilait. Thème et transition viennent ensuite.
    // Export section.
    var h = document.createElement('div');
    h.className = 'present-menu-title';
    h.textContent = TXT('Export');
    menu.appendChild(h);
    var ex = document.createElement('button');
    ex.className = 'present-menu-item';
    ex.textContent = 'PowerPoint (.pptx)';
    ex.onclick = function (e) { e.stopPropagation(); closeMenu(); post('exportPptx', {}); };
    menu.appendChild(ex);
    // Pour tous (25/11/2026) : une image par diapositive, en 16:9, carrée ou en portrait.
    var im = document.createElement('button');
    im.className = 'present-menu-item';
    im.textContent = TXT('Images (PNG)…');
    im.onclick = function (e) { e.stopPropagation(); closeMenu(); post('images', {}); };
    menu.appendChild(im);
    // Option Analytic (1.6) : répéter, polycopié, thème à vos couleurs.
    if (analytique) {
      var hp = document.createElement('div');
      hp.className = 'present-menu-title';
      hp.textContent = TXT('Présenter');
      menu.appendChild(hp);
      [['Répéter…', 'repeter'], ['Polycopié PDF…', 'polycopie'], ['Thème à vos couleurs…', 'marque']].forEach(function (a) {
        var b = document.createElement('button');
        b.className = 'present-menu-item';
        b.textContent = TXT(a[0]);
        b.onclick = function (e) { e.stopPropagation(); closeMenu(); post(a[1], {}); };
        menu.appendChild(b);
      });
    }
    menu.appendChild(menuSection(TXT('Thème'), THEMES, 'theme'));
    menu.appendChild(menuSection(TXT('Transition'), TRANSITIONS, 'transition'));
    syncMenu();
  }

  /* ---- Option Analytic (1.6) ---------------------------------------------- */
  var analytique = false;
  function permettreAnalytic(oui) { analytique = !!oui; buildMenu(); }

  // Le thème « Ma marque » : un logo, deux couleurs (fond, accent) et une police, choisis dans
  // l'app (`ThemeMarque`). Le texte prend la couleur lisible sur le fond ; le reste s'en déduit.
  var marque = null;
  function setMarque(m) {
    marque = m || null;
    var i = THEMES.map(function (t) { return t.key; }).indexOf('marque');
    if (marque && i < 0) THEMES.unshift({ key: 'marque', label: TXT('Ma marque') });
    if (!marque && i >= 0) THEMES.splice(i, 1);
    var st = el('okiaMarqueStyle');
    if (!st) { st = document.createElement('style'); st.id = 'okiaMarqueStyle'; document.head.appendChild(st); }
    var logo = el('okiaMarqueLogo');
    if (!marque) {
      st.textContent = '';
      if (logo) logo.remove();
      if (theme === 'marque') setTheme('light');
      buildMenu();
      return;
    }
    var police = (marque.police || '').replace(/["\\]/g, '');
    st.textContent =
      'body.present-body.theme-marque{--bg:' + marque.fond + ';--fg:' + marque.texte + ';--noir:' + marque.texte +
      ';--orange:' + marque.accent + ';--muted:color-mix(in srgb,' + marque.texte + ' 68%,' + marque.fond + ')' +
      ';--rule:color-mix(in srgb,' + marque.texte + ' 16%,' + marque.fond + ')' +
      ';--card-bg:color-mix(in srgb,' + marque.texte + ' 4%,' + marque.fond + ')' +
      ';--code-bg:color-mix(in srgb,' + marque.texte + ' 8%,' + marque.fond + ')' +
      ';--gris-clair:color-mix(in srgb,' + marque.texte + ' 11%,' + marque.fond + ')}' +
      (police ? 'body.present-body.theme-marque .slide-inner,body.present-body.theme-marque .slide-inner :is(h1,h2,h3,h4,h5,h6,p,li,td,th,blockquote){font-family:"' + police + '",-apple-system,"Helvetica Neue",sans-serif}' : '') +
      'body.present-body.theme-marque .slide-inner :is(h1,h2){border-color:' + marque.accent + '}';
    if (marque.logo) {
      if (!logo) { logo = document.createElement('img'); logo.id = 'okiaMarqueLogo'; logo.className = 'present-marque-logo'; logo.alt = ''; document.body.appendChild(logo); }
      logo.src = marque.logo;
    } else if (logo) {
      logo.remove();
    }
    if (police) st.textContent += 'body.present-body.theme-marque .present-pied{font-family:"' + police + '",-apple-system,"Helvetica Neue",sans-serif}';
    majPied();
    if (marque.defaut && modeAffichage === 'complet') setTheme('marque');
    buildMenu();
  }

  // Le pied de page du thème « Ma marque » (26/11/2026, repris d'iA Presenter) : un texte libre,
  // la date du jour, le numéro (« 3 / 12 »), chacun s'il est choisi. Jamais sur la première
  // diapositive, celle du titre. Il fait partie de la diapositive : le public le voit, les images
  // et le polycopié le photographient.
  function majPied() {
    var pied = el('okiaPied');
    var p = marque && marque.pied;
    if (!p) { if (pied) pied.remove(); return; }
    if (!pied) {
      pied = document.createElement('div');
      pied.id = 'okiaPied'; pied.className = 'present-pied'; pied.setAttribute('aria-hidden', 'true');
      document.body.appendChild(pied);
    }
    var morceaux = [];
    if (p.texte) morceaux.push(p.texte);
    if (p.date) {
      var d = '';
      try { d = new Intl.DateTimeFormat(LANG, { dateStyle: 'long' }).format(new Date()); }
      catch (e) { d = new Date().toLocaleDateString(); }
      morceaux.push(d);
    }
    if (p.numero) morceaux.push((current + 1) + ' / ' + (sections.length || 1));
    pied.textContent = morceaux.join('\u2002·\u2002');
    pied.hidden = current === 0 || !morceaux.length;
  }

  // Les titres de toutes les diapositives (la répétition, le polycopié).
  function titres() { return sections.map(function (_, i) { return slideTitle(i); }); }

  // Le polycopié photographie chaque diapositive : sans boutons ni barre, sans transition, une fois
  // rendue.
  // `format` : '16:9' (le polycopié, par défaut), 'carre' ou 'portrait' (4:5) pour les images ;
  // la diapositive est remise en page dans ce cadre (`fitSlide` suit sa taille), pas rognée.
  var FORMATS_CAPTURE = ['carre', 'portrait'];
  function preparerCapture(index, format) {
    document.body.classList.add('okia-capture');
    FORMATS_CAPTURE.forEach(function (f) { document.body.classList.toggle('okia-format-' + f, f === format); });
    aller(index, true);
    return renderSlide(index).then(function () {
      fitSlide(sections[index]);
      return new Promise(function (r) { setTimeout(r, 450); });
    }).then(function () {
      // Le cadre de la diapositive, pour rogner la photo (16:9, voir presentation.css).
      var b = sections[index] ? sections[index].getBoundingClientRect() : null;
      return b ? { x: b.left, y: b.top, w: b.width, h: b.height } : null;
    });
  }
  function finirCapture() {
    document.body.classList.remove('okia-capture');
    FORMATS_CAPTURE.forEach(function (f) { document.body.classList.remove('okia-format-' + f); });
    if (sections[current]) fitSlide(sections[current]);
  }

  /* ---- la durée estimée (25/11/2026) ------------------------------------------------------- */
  // Tirée des notes de l'orateur : environ 130 mots par minute ; les écritures sans espaces
  // (japonais, chinois) comptent leurs signes, à peu près 280 par minute. Une diapositive sans
  // notes compte 30 secondes ; la page de suite d'un long tableau, 8 secondes de plus. La durée
  // totale est pour tous, au lancement et dans la vue d'ensemble ; celle de chaque diapositive,
  // dans la vue d'ensemble, avec l'option.
  var MOTS_MINUTE = 130, SIGNES_MINUTE = 280, SANS_NOTES = 30, PAGE_DE_SUITE = 8;
  function secondesDe(texte) {
    if (!texte) return 0;
    var signes = (texte.match(/[\u3040-\u30ff\u3400-\u9fff\uf900-\ufaff]/g) || []).length;
    var mots = texte.replace(/[\u3040-\u30ff\u3400-\u9fff\uf900-\ufaff]/g, ' ').split(/\s+/).filter(Boolean).length;
    return mots * 60 / MOTS_MINUTE + signes * 60 / SIGNES_MINUTE;
  }
  function dureeEstimee() {
    var vues = {}, par = [], avecNotes = false;
    rawSlides.forEach(function (_, i) {
      var o = origineDe[i] != null ? origineDe[i] : i;
      if (vues[o]) { par.push(PAGE_DE_SUITE); return; }
      vues[o] = true;
      var s = secondesDe(notes(i));
      if (s > 0) avecNotes = true;
      par.push(s > 0 ? Math.max(10, Math.round(s)) : SANS_NOTES);
    });
    var total = par.reduce(function (a, b) { return a + b; }, 0);
    return { total: total, parDiapo: par, avecNotes: avecNotes };
  }
  // Pour les assistants (le serveur MCP du coffre, 1.6) : le découpage même du diaporama, sans
  // page — appelé par JavaScriptCore, jamais un second découpage côté Swift. Chaque diapositive :
  // son Markdown, ses notes de l'orateur, masquée ou non, sa durée estimée d'après ses notes.
  // 1.7 (1 bis) — « Présenter depuis cette diapositive » : le rang, dans le diaporama, de la
  // diapositive où est le curseur de l'éditeur (`position`, en unités UTF-16, dans le fichier
  // entier). Le découpage est celui du diaporama : une ligne repère est posée à la ligne du
  // curseur (après elle si c'est un séparateur), puis on cherche la diapositive qui la porte. Une
  // diapositive masquée mène à la suivante ; le curseur dans l'en-tête YAML, à la première.
  var REPERE = '\u2063okia-curseur\u2063';
  function rangDe(md, position) {
    md = String(md || '');
    var p = Math.max(0, Math.min(Number(position) || 0, md.length));
    var entete = md.length - stripFrontmatter(md).length;
    if (p <= entete) return 0;
    var debut = md.lastIndexOf('\n', p - 1) + 1;
    var fin = md.indexOf('\n', p); if (fin < 0) fin = md.length;
    var ligne = md.slice(debut, fin);
    var avec = /^\s*-{3,}\s*$/.test(ligne)
      ? md.slice(0, fin) + '\n' + REPERE + md.slice(fin)
      : md.slice(0, debut) + REPERE + '\n' + md.slice(debut);
    var diapos = splitSlides(avec), rang = 0;
    for (var i = 0; i < diapos.length; i++) {
      if (diapos[i].indexOf(REPERE) !== -1) return rang;
      if (!MASQUEE.test(diapos[i])) rang++;
    }
    return 0;
  }

  // Le diaporama démarré, il va à la diapositive du curseur : `rangDe` compte les diapositives du
  // fichier, le diaporama affiche les pages d'un long tableau coupé (`origineDe`).
  function allerA(md, position) {
    var r = rangDe(md, position), i = origineDe.indexOf(r);
    aller(i >= 0 ? i : Math.min(r, sections.length - 1), true);
  }

  function decoupage(md) {
    return splitSlides(String(md || '')).map(function (s) {
      var n = notesDe(s), sec = secondesDe(n);
      return { texte: s, notes: n, masquee: MASQUEE.test(s),
               secondes: sec > 0 ? Math.max(10, Math.round(sec)) : SANS_NOTES };
    });
  }
  // « 45 s », « 1,5 min », « 12 min », dans la langue de l'app.
  function formatDuree(sec) {
    function unite(v, u, dec) {
      try {
        return new Intl.NumberFormat(LANG, { style: 'unit', unit: u, unitDisplay: 'short',
                                             maximumFractionDigits: dec }).format(v);
      } catch (e) { return v + (u === 'second' ? ' s' : ' min'); }
    }
    if (sec < 60) return unite(Math.max(5, Math.round(sec / 5) * 5), 'second', 0);
    var min = sec / 60;
    return min < 10 ? unite(Math.round(min * 2) / 2, 'minute', 1) : unite(Math.round(min), 'minute', 0);
  }
  // Au lancement, quelques secondes, sur l'écran du présentateur seulement : seulement si le
  // diaporama a des notes, l'estimation n'ayant sinon rien sur quoi s'appuyer.
  function annoncerDuree() {
    if (modeAffichage !== 'complet' || chantierEl || sections.length < 2) return;
    var d = dureeEstimee();
    if (!d.avecNotes) return;
    var p = el('presentDuree');
    if (!p) { p = document.createElement('div'); p.id = 'presentDuree'; p.className = 'present-duree'; document.body.appendChild(p); }
    p.textContent = TXT('Durée estimée') + ' : ≈ ' + formatDuree(d.total);
    p.title = TXT('d’après les notes de l’orateur');
    p.classList.add('visible');
    clearTimeout(annoncerDuree.minuteur);
    annoncerDuree.minuteur = setTimeout(function () { p.classList.remove('visible'); }, 5000);
  }

  // La télécommande : la diapositive affichée seule (son canevas 16:9), sans boutons ni barre, sans
  // changer sa mise en page devant le public. Le cadre rapporté sert à rogner la photo et à poser
  // les dessins de la télécommande au même endroit.
  function cadreTelecommande() {
    document.body.classList.add('okia-capture-ui');
    var s = sections[current];
    var c = s ? (s.querySelector('.slide-canvas') || s) : null;
    var b = c ? c.getBoundingClientRect() : null;
    return b ? { x: b.left, y: b.top, w: b.width, h: b.height, vw: window.innerWidth, vh: window.innerHeight } : null;
  }
  function finirCadreTelecommande() { document.body.classList.remove('okia-capture-ui'); }

  // Build the presentation export model: render each slide off-screen and collect
  // its blocks (the first heading becomes the slide title). Mermaid is rasterised
  // by OKIA.exportModel; maps become a marker list.
  function buildExportModel() {
    var tmp = document.createElement('div');
    tmp.className = 'slide-inner markdown-body';
    tmp.style.cssText = 'position:absolute;left:-99999px;top:0;width:1120px;';
    document.body.appendChild(tmp);
    var out = [];

    // Lire une diapositive rendue et l'ajouter au modèle. Le premier titre devient le
    // titre de la diapositive.
    // Les notes de l'orateur partent avec la diapositive (1.5) : le PowerPoint les montre sous
    // chacune, comme l'import les a lues.
    var noteCourante = '';
    function lireModele() {
      // 1.7 — Deux colonnes : ce qui suit le repère `<!-- okia:colonne -->` part dans la colonne de
      // droite du PowerPoint (`blocksRight`), le reste à gauche, sous le titre.
      var repere = null;
      for (var n = tmp.firstChild; n; n = n.nextSibling) {
        if (n.nodeType === 8 && COLONNE.test(n.data)) { repere = n; break; }
      }
      var droite = null;
      if (repere) {
        droite = document.createElement('div');
        droite.className = tmp.className;
        droite.style.cssText = tmp.style.cssText;
        while (repere.nextSibling) droite.appendChild(repere.nextSibling);
        tmp.removeChild(repere);
        document.body.appendChild(droite);
      }
      return window.OKIA.exportModel(tmp).then(function (blocks) {
        var title = [];
        if (blocks.length && blocks[0].t === 'heading') { title = blocks[0].runs; blocks = blocks.slice(1); }
        if (!droite) { out.push({ title: title, blocks: blocks, notes: noteCourante }); return; }
        return window.OKIA.exportModel(droite).then(function (blocksRight) {
          out.push({ title: title, blocks: blocks, blocksRight: blocksRight, notes: noteCourante });
        }).then(function () { droite.remove(); }, function (e) { droite.remove(); throw e; });
      });
    }

    var chain = Promise.resolve();
    // Les diapositives du document, sans le découpage des longs tableaux propre à cet écran.
    rawSlidesOrigine.forEach(function (md, o) {
      chain = chain.then(function () {
        noteCourante = Object.prototype.hasOwnProperty.call(notesEcrites, o) ? notesEcrites[o] : notesDe(md);
        return window.OKIA.renderFragment(tmp, md).then(function () {
          // Le modèle d'export se lit dans le DOM : on y repose la traduction avant de
          // lire, sinon le fichier PowerPoint sortirait dans la langue d'origine alors
          // que le diaporama, lui, est traduit à l'écran.
          if (!traductionActive) return lireModele();
          try { window.OKIA.translation.applyMemory(tmp, memoireTr); } catch (e) {}
          // Les diagrammes sont rastérisés par exportModel : leurs libellés doivent être
          // traduits ET redessinés avant la lecture, sinon le PowerPoint porte des images
          // restées dans la langue d'origine.
          var pret = null;
          try { pret = window.OKIA.translation.applyExtras(memoireTr, tmp); } catch (e) {}
          return (pret && typeof pret.then === 'function')
            ? pret.then(lireModele)
            : lireModele();
        });
      });
    });
    // La transition choisie voyage avec le modèle : le PowerPoint la rejoue sur chaque
    // diapositive. C'est le choix du présentateur, pas l'éventuel fondu de « Réduire les
    // animations » — ce réglage-là appartient à l'appareil qui projettera le fichier.
    return chain.then(function () { try { document.body.removeChild(tmp); } catch (e) {} return { slides: out, transition: transition, theme: theme }; });
  }

  function openMenu()  { var m = el('presentMenu'); if (m) { m.hidden = false; m.scrollTop = 0; syncMenu(); } }
  function closeMenu() { var m = el('presentMenu'); if (m) m.hidden = true; }
  function toggleMenu(ev) {
    if (ev) ev.stopPropagation();
    var m = el('presentMenu');
    if (m) { if (m.hidden) openMenu(); else closeMenu(); }
  }

  /* ---- overview / slide navigator ----------------------------------------- */

  function slideTitle(index) {
    var el2 = sections[index] && sections[index].querySelector('h1, h2, h3');
    var t = el2 ? el2.textContent.trim() : '';
    if (!t) {
      var m = rawSlides[index].match(/^#{1,3}\s+(.+?)\s*$/m);
      t = m ? m[1].trim() : '';
    }
    return t || ('Diapositive ' + (index + 1));
  }

  // Fill a thumbnail "stage" with a scaled-down clone of the rendered slide.
  function fillThumb(stage, index) {
    var src = sections[index].querySelector('.slide-inner');
    if (!src) return;
    var w = CW || 1280, h = CH;
    stage.style.width = w + 'px';
    stage.style.height = h + 'px';
    stage.innerHTML = '';

    var pad = document.createElement('div');
    pad.className = 'overview-stage-pad';
    var clone = src.cloneNode(true);
    clone.style.transform = '';
    clone.style.maxWidth = 'none';
    clone.style.width = '100%';
    // Interactive maps don't clone — show a placeholder instead.
    clone.querySelectorAll('.okia-map').forEach(function (m) {
      var ph = document.createElement('div');
      ph.className = 'overview-map-ph';
      ph.textContent = '🗺';
      m.parentNode.replaceChild(ph, m);
    });
    pad.appendChild(clone);
    stage.appendChild(pad);

    var frame = stage.parentNode;
    var fw = frame.clientWidth || 260;
    var scale = fw / w;
    stage.style.transform = 'scale(' + scale + ')';
    frame.style.height = (h * scale) + 'px';
  }

  function buildOverview() {
    var grid = el('overviewGrid');
    if (!grid) return;
    grid.innerHTML = '';
    var thumbs = [];
    var duree = dureeEstimee();
    var titreOv = document.querySelector('.overview-title');
    if (titreOv) {
      titreOv.textContent = TXT('Diapositives') + (duree.avecNotes ? ' · ≈ ' + formatDuree(duree.total) : '');
      titreOv.title = duree.avecNotes ? TXT('Durée estimée') + ', ' + TXT('d’après les notes de l’orateur') : '';
    }
    rawSlides.forEach(function (_, i) {
      var item = document.createElement('button');
      item.className = 'overview-item' + (i === current ? ' current' : '');
      item.setAttribute('data-index', i);

      var frame = document.createElement('div');
      frame.className = 'overview-frame';
      var stage = document.createElement('div');
      stage.className = 'overview-stage';
      frame.appendChild(stage);
      var num = document.createElement('span');
      num.className = 'overview-num';
      num.textContent = (i + 1);
      frame.appendChild(num);
      if (analytique && duree.avecNotes) {
        var dd = document.createElement('span');
        dd.className = 'overview-duree';
        dd.textContent = '≈ ' + formatDuree(duree.parDiapo[i]);
        frame.appendChild(dd);
      }
      item.appendChild(frame);

      var label = document.createElement('div');
      label.className = 'overview-label';
      label.textContent = slideTitle(i);
      item.appendChild(label);

      item.onclick = function () { closeOverview(); show(i); };
      grid.appendChild(item);
      thumbs.push({ stage: stage, index: i });
    });

    // Render every slide (sequentially, to avoid concurrent mermaid runs), then
    // fill its thumbnail. Already-rendered slides resolve instantly.
    var chain = Promise.resolve();
    thumbs.forEach(function (t) {
      chain = chain.then(function () {
        return renderSlide(t.index).then(function () { fillThumb(t.stage, t.index); });
      });
    });
  }

  function syncOverviewCurrent() {
    var grid = el('overviewGrid');
    if (!grid) return;
    Array.prototype.forEach.call(grid.querySelectorAll('.overview-item'), function (it) {
      it.classList.toggle('current', +it.getAttribute('data-index') === current);
    });
  }

  function openOverview() {
    var ov = el('presentOverview');
    if (!ov) return;
    closeMenu();
    ov.hidden = false;
    buildOverview();
    var cur = ov.querySelector('.overview-item.current');
    if (cur) cur.scrollIntoView({ block: 'center' });
  }
  function closeOverview() { var ov = el('presentOverview'); if (ov) ov.hidden = true; }
  function toggleOverview(ev) {
    if (ev) ev.stopPropagation();
    var ov = el('presentOverview');
    if (ov) { if (ov.hidden) openOverview(); else closeOverview(); }
  }

  // Escape priority: close overview, then the menu, otherwise leave the show.
  function escape() {
    var ov = el('presentOverview');
    if (ov && !ov.hidden) { closeOverview(); return; }
    var m = el('presentMenu');
    if (m && !m.hidden) { closeMenu(); return; }
    exit();
  }

  /* ---- input -------------------------------------------------------------- */
  // Hardware-keyboard navigation is driven natively (UIKeyCommand) and routed
  // through next()/prev()/exit(); see PresentationWebView. Touch swipe below.

  // Horizontal swipe on touch devices (iPhone/iPad without a keyboard).
  var touchX = null, touchY = null;
  function onTouchStart(e) {
    if (e.touches.length !== 1) { touchX = null; return; }
    touchX = e.touches[0].clientX; touchY = e.touches[0].clientY;
  }
  function onTouchEnd(e) {
    if (touchX === null) return;
    // L'écran du public et l'aperçu ne se pilotent pas : ils suivent le présentateur.
    if (modeAffichage !== 'complet') { touchX = null; return; }
    var t = e.changedTouches[0];
    var dx = t.clientX - touchX, dy = t.clientY - touchY;
    touchX = null;
    if (Math.abs(dx) > 50 && Math.abs(dx) > Math.abs(dy) * 1.5) {
      if (dx < 0) next(); else prev();
    }
  }

  /* ---- un long tableau sur plusieurs pages --------------------------------- */
  // Un tableau trop long pour sa diapositive était réduit jusqu'à l'illisible : la liste des
  // chansons, sur le Duo replié, en colonne de timbres (Patrick, 31/10/2026). Une diapositive faite
  // d'un tableau (avec son titre, un texte court, ses notes ; sans image ni diagramme) est mesurée
  // hors écran, sur une toile de référence ; si elle ne tient pas, ses rangées vont sur
  // plusieurs pages, chacune avec le titre et l'en-tête du tableau. Les notes restent à la
  // première. L'export PowerPoint garde la diapositive entière (`rawSlidesOrigine`).
  var rawSlidesOrigine = [];

  // La diapositive en trois parts autour de son tableau, ou null.
  function autourDuTableau(md) {
    if (/!\[|```|~~~|<(img|svg|iframe)/i.test(md)) return null;
    var lignes = md.split('\n'), debut = -1, fin = -1;
    for (var i = 0; i < lignes.length; i++) {
      var tableau = /^\s*\|.*\|\s*$/.test(lignes[i]);
      if (tableau && debut < 0) debut = i;
      if (!tableau && debut >= 0 && fin < 0) fin = i;
      if (tableau && fin >= 0) return null;                     // deux tableaux : on laisse
    }
    if (debut < 0) return null;
    if (fin < 0) fin = lignes.length;
    if (fin - debut < 4 || !/^\s*\|[\s:|-]+\|\s*$/.test(lignes[debut + 1])) return null;
    return { avant: lignes.slice(0, debut).join('\n'), entete: lignes.slice(debut, debut + 2),
             rangees: lignes.slice(debut + 2, fin), apres: lignes.slice(fin).join('\n') };
  }

  function decouperTableaux() {
    if (!deck || !window.marked) return false;
    // Une toile de référence, debout, la plus étroite : le même découpage sur tous les écrans d'une
    // séance (le présentateur, le public, l'aperçu suivent la même diapositive par son numéro). En
    // paysage, chaque page tient d'autant mieux, le texte y étant plus large.
    var cw = 640, ch = 960;
    var place = (ch - PAD_V * 2) * 0.92;                       // une marge : les polices, les arrondis
    var mesure = document.createElement('section');
    mesure.className = 'slide';
    mesure.style.visibility = 'hidden';
    var toile = document.createElement('div');
    toile.className = 'slide-canvas';
    toile.style.width = cw + 'px';
    toile.style.height = ch + 'px';
    var inner = document.createElement('div');
    inner.className = 'slide-inner markdown-body';
    toile.appendChild(inner);
    mesure.appendChild(toile);
    deck.appendChild(mesure);
    var parse = window.marked.parse || window.marked;
    var change = false, resultat = [], origines = [];
    rawSlides.forEach(function (md, o) {
      function garder() { resultat.push(md); origines.push(o); }
      var t = autourDuTableau(md);
      if (!t) { garder(); return; }
      inner.innerHTML = parse(md, { gfm: true, breaks: true });
      if (inner.scrollHeight <= place) { garder(); return; }
      var trs = inner.querySelectorAll('tbody > tr');
      if (trs.length !== t.rangees.length) { garder(); return; }
      var hauteurs = Array.prototype.map.call(trs, function (tr) { return tr.getBoundingClientRect().height; });
      var fixe = inner.scrollHeight - hauteurs.reduce(function (a, b) { return a + b; }, 0);
      // Des pages remplies tour à tour, une rangée au moins chacune.
      var pages = [[]], h = fixe;
      t.rangees.forEach(function (r, i) {
        if (pages[pages.length - 1].length && h + hauteurs[i] > place) { pages.push([]); h = fixe; }
        pages[pages.length - 1].push(r);
        h += hauteurs[i];
      });
      if (pages.length < 2) { garder(); return; }
      // Les notes (commentaires HTML) restent à la première page ; le texte d'après, à la dernière.
      var notes = (t.apres.match(/<!--[\s\S]*?-->/g) || []).join('\n\n');
      var reste = t.apres.replace(/<!--[\s\S]*?-->/g, '').trim();
      pages.forEach(function (rangees, i) {
        var bloc = [t.avant.trim(), t.entete.concat(rangees).join('\n')];
        if (i === pages.length - 1 && reste) bloc.push(reste);
        if (i === 0 && notes) bloc.push(notes);
        resultat.push(bloc.filter(function (b) { return b; }).join('\n\n'));
        origines.push(o);
      });
      change = true;
    });
    deck.removeChild(mesure);
    if (change) { rawSlides = resultat; origineDe = origines; }
    return change;
  }

  /* ---- lifecycle ---------------------------------------------------------- */

  function build() {
    deck.innerHTML = '';
    sections = []; rendered = [];
    rawSlides.forEach(function (_, i) {
      var section = document.createElement('section');
      section.className = 'slide';
      var canvas = document.createElement('div');
      canvas.className = 'slide-canvas';
      var inner = document.createElement('div');
      inner.className = 'slide-inner markdown-body';
      canvas.appendChild(inner);
      section.appendChild(canvas);
      deck.appendChild(section);
      sections.push(section);
      rendered.push(false);
    });
  }

  var resizeTimer = null;
  function onResize() {
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(function () { fitSlide(sections[current]); }, 120);
  }

  // Localise the static chrome of presentation.html (authored in French).
  function localizeChrome() {
    function setLabel(id, fr) {
      var n = el(id);
      if (n) n.setAttribute('aria-label', TXT(fr));
    }
    setLabel('navPrev', 'Diapositive précédente');
    setLabel('navNext', 'Diapositive suivante');
    setLabel('presentEnd', 'Quitter le diaporama');
    setLabel('presentMenuBtn', 'Transitions');
    setLabel('presentGridBtn', 'Vue d’ensemble des diapositives');
    setLabel('presentAnnotBtn', 'Annoter');
    setLabel('presentDuoBtn', 'Présenter sur un second écran');
    setLabel('presentNotesBtn', 'Notes de l’orateur');
    setLabel('overviewClose', 'Fermer');
    var plan = el('overviewPlan');
    if (plan) plan.textContent = TXT('Modifier le plan');
    var t = document.querySelector('.overview-title');
    if (t) t.textContent = TXT('Diapositives');
  }

  function start(md) {
    deck = el('deck');
    progressBar = el('progressBar');
    counter = el('counter');
    localizeChrome();

    rawSlides = splitSlides(md || '').filter(function (s) { return !MASQUEE.test(s); });
    if (!rawSlides.length) rawSlides = [' '];
    rawSlidesOrigine = rawSlides.slice();
    origineDe = rawSlides.map(function (_, i) { return i; });
    mdSource = md || '';
    notesEcrites = {};
    current = 0;
    build();

    // Restore the saved transition + theme choices.
    try {
      var saved = localStorage.getItem('okia.transition');
      if (saved && SPECS[saved]) transition = saved;
      var savedTheme = localStorage.getItem('okia.theme');
      if (savedTheme && THEMES.some(function (t) { return t.key === savedTheme; })) theme = savedTheme;
    } catch (e) {}
    var demandee = transitionDuDocument(md || '');
    if (demandee) transition = demandee;
    // Les couleurs des diagrammes que le document demande (1.7, « diagram-colors: ocean »).
    var palette = (md || '').match(/^\uFEFF?---\r?\n([\s\S]*?)\r?\n---/);
    palette = palette && palette[1].match(/^diagram-colors:[ \t]*["']?([A-Za-z]+)["']?[ \t]*$/m);
    if (window.OKIA.paletteDiagrammes) window.OKIA.paletteDiagrammes(palette ? palette[1] : null);
    buildMenu();
    setTheme(theme);   // apply the theme class to <body>
    // Les longs tableaux sur plusieurs pages, mesurés avec le thème choisi.
    if (decouperTableaux()) build();

    sections[0].classList.add('active');
    updateChrome();
    renderSlide(0).then(function () { fitSlide(sections[0]); });
    if (sections.length > 1) renderSlide(1);

    el('navPrev').onclick = function (e) { e.stopPropagation(); prev(); };
    el('navNext').onclick = function (e) { e.stopPropagation(); next(); };
    el('presentEnd').onclick = function (e) { e.stopPropagation(); exit(); };
    var menuBtn = el('presentMenuBtn');
    if (menuBtn) menuBtn.onclick = toggleMenu;
    var gridBtn = el('presentGridBtn');
    if (gridBtn) gridBtn.onclick = toggleOverview;
    // Option Analytic (1.4) : le mode « Annoter » est tenu par l'hôte (le calque PencilKit).
    var annotBtn = el('presentAnnotBtn');
    if (annotBtn) annotBtn.onclick = function (e) { e.stopPropagation(); closeMenu(); post('annoter', {}); };
    var duoBtn = el('presentDuoBtn');
    if (duoBtn) duoBtn.onclick = function (e) { e.stopPropagation(); closeMenu(); post('presentateur', {}); };
    // Option Analytic (1.5) : l'hôte ouvre l'éditeur des notes de la diapositive en cours.
    var notesBtn = el('presentNotesBtn');
    if (notesBtn) notesBtn.onclick = function (e) { e.stopPropagation(); closeMenu(); post('notes', { index: current }); };
    var ovClose = el('overviewClose');
    if (ovClose) ovClose.onclick = function (e) { e.stopPropagation(); closeOverview(); };
    // 1.7 (1 bis) : l'hôte ouvre le plan des diapositives (réordonner, dupliquer, masquer…).
    var ovPlan = el('overviewPlan');
    if (ovPlan) ovPlan.onclick = function (e) { e.stopPropagation(); closeOverview(); post('plan', {}); };
    // Une seule fois : le plan modifié (1.7) relance le diaporama, et deux écouteurs du balayage
    // feraient avancer de deux diapositives.
    if (!ecoutesPosees) {
      ecoutesPosees = true;
      // Tap anywhere else closes the transition menu.
      document.addEventListener('click', closeMenu);
      window.addEventListener('resize', onResize);
      window.addEventListener('orientationchange', onResize);
      deck.addEventListener('touchstart', onTouchStart, { passive: true });
      deck.addEventListener('touchend', onTouchEnd, { passive: true });
    }

    try { window.focus(); } catch (e) {}
    post('presentStarted', { count: sections.length });
    // Après le mode (public, aperçu) que l'hôte pose juste après le lancement.
    setTimeout(annoncerDuree, 900);
  }

  /* ---- chantier : la présentation qui se construit -------------------------- */
  // Pendant la conversion d'un rapport, l'app envoie les diapositives prêtes au fur et à
  // mesure. Chacune est rendue par le même moteur que le diaporama — même thème, mêmes
  // images, cartes et diagrammes — dans une vignette, sous la précédente. La dernière à
  // venir est annoncée par une case en attente. Rien ne se rend deux fois : seule une
  // diapositive dont le texte a changé repasse au rendu.
  var chantierEl = null, chantierMd = [], chantierFile = Promise.resolve();
  // La vue suit la dernière diapositive, sauf si le lecteur fait défiler lui-même : remonté voir
  // une diapositive plus ancienne, il n'est pas ramené en bas ; redescendu en bas, il suit de
  // nouveau. Seuls ses gestes comptent — le défilement animé de la vue ne décide de rien.
  var suivreLaFin = true;

  function preparerChantier() {
    if (chantierEl) return;
    document.body.classList.add('present-chantier');
    try {
      var savedTheme = localStorage.getItem('okia.theme');
      if (savedTheme && THEMES.some(function (t) { return t.key === savedTheme; })) theme = savedTheme;
    } catch (e) {}
    setTheme(theme);
    chantierEl = document.createElement('div');
    chantierEl.id = 'chantier';
    chantierEl.className = 'chantier';
    document.body.appendChild(chantierEl);
    var geste = null;
    function aPrisLaMain() {
      clearTimeout(geste);
      geste = setTimeout(function () {
        var bas = chantierEl.scrollHeight - chantierEl.scrollTop - chantierEl.clientHeight;
        suivreLaFin = bas < 150;
      }, 250);
    }
    ['wheel', 'touchmove', 'keydown'].forEach(function (type) {
      chantierEl.addEventListener(type, aPrisLaMain, { passive: true });
    });
    window.addEventListener('resize', function () {
      clearTimeout(resizeTimer);
      resizeTimer = setTimeout(function () {
        Array.prototype.forEach.call(chantierEl.querySelectorAll('.chantier-frame'), echelleVignette);
      }, 120);
    });
  }

  // La diapositive garde sa taille de conception (1280 × 720) ; la vignette la réduit.
  function echelleVignette(frame) {
    var section = frame.querySelector('.slide');
    if (!section) return;
    section.style.transform = 'scale(' + ((frame.clientWidth || 320) / 1280).toFixed(4) + ')';
  }

  function itemChantier(i) {
    var items = chantierEl.querySelectorAll('.chantier-item:not(.chantier-attente)');
    if (items[i]) return items[i];
    var item = document.createElement('div');
    item.className = 'chantier-item chantier-neuve';
    var frame = document.createElement('div');
    frame.className = 'chantier-frame';
    var section = document.createElement('section');
    section.className = 'slide active chantier-slide';
    var canvas = document.createElement('div');
    canvas.className = 'slide-canvas';
    var inner = document.createElement('div');
    inner.className = 'slide-inner markdown-body';
    canvas.appendChild(inner);
    section.appendChild(canvas);
    frame.appendChild(section);
    var num = document.createElement('span');
    num.className = 'overview-num';
    num.textContent = i + 1;
    frame.appendChild(num);
    item.appendChild(frame);
    var attente = chantierEl.querySelector('.chantier-attente');
    chantierEl.insertBefore(item, attente);
    echelleVignette(frame);
    return item;
  }

  function rendreVignette(i, md) {
    var item = itemChantier(i);
    var section = item.querySelector('.slide');
    var inner = item.querySelector('.slide-inner');
    section.classList.remove('slide-map');
    // Une diapositive qui échoue au rendu garde son texte brut ; elle ne bloque pas la file.
    var rendu;
    try { rendu = Promise.resolve(window.OKIA.renderFragment(inner, md)); }
    catch (e) { rendu = Promise.resolve(); }
    return rendu
      .catch(function () {})
      .then(function () {
        fitSlide(section);
        echelleVignette(item.querySelector('.chantier-frame'));
        if (item.classList.contains('chantier-neuve')) {
          void item.offsetWidth;
          item.classList.remove('chantier-neuve');
          if (suivreLaFin) {
            (chantierEl.querySelector('.chantier-attente') || item)
              .scrollIntoView({ behavior: 'smooth', block: 'end' });
          }
        }
      });
  }

  // La case de la prochaine diapositive, tant que la conversion n'est pas finie.
  function caseEnAttente(numero, visible) {
    var attente = chantierEl.querySelector('.chantier-attente');
    if (!visible) { if (attente) attente.remove(); return; }
    if (!attente) {
      attente = document.createElement('div');
      attente.className = 'chantier-item chantier-attente';
      attente.innerHTML = '<div class="chantier-frame"><div class="chantier-lueur"></div>' +
        '<span class="overview-num"></span></div>';
      chantierEl.appendChild(attente);
    }
    attente.querySelector('.overview-num').textContent = numero;
  }

  // payload : { slides: [markdown…] } pendant la conversion, ou { md: "…" } une fois finie ;
  // prevues : le nombre attendu ; fini : plus rien à attendre.
  function chantier(payload) {
    preparerChantier();
    // Les blancs autour d'une diapositive ne comptent pas : la présentation enregistrée, une
    // fois finie, ne doit pas faire repasser au rendu celles déjà montrées en route.
    var slides = (payload.slides || splitSlides(payload.md || ''))
      .map(function (md) { return String(md).trim(); })
      .filter(function (md) { return md.length > 0; });
    slides.forEach(function (md, i) {
      if (chantierMd[i] === md) return;
      chantierMd[i] = md;
      chantierFile = chantierFile
        .then(function () { return rendreVignette(i, md); })
        .catch(function (e) { console.error('chantier', i, e); });
    });
    chantierFile = chantierFile.then(function () {
      var items = chantierEl.querySelectorAll('.chantier-item:not(.chantier-attente)');
      for (var k = items.length - 1; k >= slides.length; k--) items[k].remove();
      chantierMd.length = Math.min(chantierMd.length, slides.length);
      caseEnAttente(slides.length + 1, !payload.fini && slides.length < (payload.prevues || 0));
      poserMasquage(payload.fini, payload.masquees || []);
    });
  }

  // La présentation finie : chaque vignette porte un bouton « Masquer » / « Montrer ». L'app tient
  // la liste et la renvoie ; une vignette masquée est grisée et barrée.
  var OEIL = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>';
  var OEIL_BARRE = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/><path d="M3 3l18 18"/></svg>';
  function poserMasquage(fini, masquees) {
    var items = chantierEl.querySelectorAll('.chantier-item:not(.chantier-attente)');
    Array.prototype.forEach.call(items, function (item, i) {
      var frame = item.querySelector('.chantier-frame');
      var bouton = frame.querySelector('.chantier-masquer');
      if (!fini) { if (bouton) bouton.remove(); item.classList.remove('chantier-masquee'); return; }
      var masquee = masquees.indexOf(i) !== -1;
      item.classList.toggle('chantier-masquee', masquee);
      if (!bouton) {
        bouton = document.createElement('button');
        bouton.className = 'chantier-masquer';
        bouton.onclick = function (e) { e.stopPropagation(); post('masquerDiapo', { index: i }); };
        frame.appendChild(bouton);
      }
      bouton.innerHTML = masquee ? OEIL_BARRE : OEIL;
      bouton.setAttribute('aria-label', TXT(masquee ? 'Montrer la diapositive' : 'Masquer la diapositive'));
      bouton.setAttribute('aria-pressed', masquee ? 'true' : 'false');
    });
  }

  /* ---- mode présentateur (1.4) ------------------------------------------- */

  // « complet » : le diaporama habituel. « public » : la diapositive seule, sans aucun bouton —
  // l'écran externe ou la fenêtre du projecteur. « apercu » : la diapositive suivante, dans la
  // vue du présentateur, sans transition.
  var modeAffichage = 'complet';
  function mode(m) {
    modeAffichage = m;
    document.body.classList.toggle('present-public', m === 'public');
    document.body.classList.toggle('present-apercu', m === 'apercu');
  }

  // Aller à une diapositive, sur ordre de l'hôte. `instantane` : sans transition (l'aperçu, ou
  // l'écran du public qui arrive en cours de séance).
  function aller(index, instantane) {
    if (index < 0 || index >= sections.length) return;
    if (!instantane) { show(index); return; }
    finishPending(sections[index]);
    sections[current].classList.remove('active');
    current = index;
    sections[index].classList.add('active');
    renderSlide(index).then(function () { fitSlide(sections[index]); });
    fitSlide(sections[index]);
    updateChrome();
  }

  // Les notes de l'orateur d'une diapositive : ses commentaires HTML (l'import PowerPoint y range
  // les notes et les commentaires), sans les marques internes de l'app. Une page de suite d'un
  // long tableau a les notes de sa diapositive.
  function notes(index) {
    var o = origineDe[index] != null ? origineDe[index] : index;
    if (Object.prototype.hasOwnProperty.call(notesEcrites, o)) return notesEcrites[o];
    return notesDe(rawSlidesOrigine[o] || rawSlides[index] || '');
  }

  // Un commentaire interne (diapositive masquée, consigne de la conversion, repère des rapports
  // du terminal de fornews), qui n'est pas une note.
  function marqueInterne(t) { return /^(okia|fornews):/.test(t) || /^consigne:\d+$/.test(t); }

  function notesDe(md) {
    var out = [], re = /<!--([\s\S]*?)-->/g, m;
    while ((m = re.exec(md))) {
      var t = m[1].trim();
      // L'en-tête que l'import PowerPoint pose (« Notes de l’orateur : »), dans les cinq langues :
      // la colonne du présentateur a déjà son titre.
      t = t.replace(/^(Notes de l’orateur|Speaker notes|Sprechernotizen|Notas del orador|Note del relatore)\s*:\s*\n/, '').trim();
      if (t && !marqueInterne(t)) out.push(t);
    }
    return out.join('\n\n');
  }

  /* ---- écrire les notes de l'orateur (option Analytic, 1.5) ---------------------------------- */
  // Patrick, 1er novembre 2026 : « Je ne trouve pas comment ajouter les notes de l'orateur ».
  // La note s'écrit dans le fichier même, en commentaire HTML à la fin de sa diapositive : le
  // format reste celui que tout éditeur Markdown lit, et que l'import PowerPoint écrit déjà. Le
  // texte du fichier est retouché ici, avec le découpage même du diaporama (`splitSlides`) : un
  // second découpage, côté Swift, finirait par ne plus désigner la même diapositive.

  var mdSource = '';            // le fichier tel que le diaporama l'a reçu, notes écrites comprises
  var origineDe = [];           // rang affiché → rang de la diapositive du fichier
  var notesEcrites = {};        // rang du fichier → note écrite pendant la séance

  // Les diapositives du fichier, en plages de lignes, dans l'ordre et avec les écarts de
  // `splitSlides` : en-tête YAML à part, séparateurs hors des blocs de code, diapositives vides,
  // masquées ou faites des seules définitions de référence ignorées.
  function plagesDesDiapositives(lignes) {
    var debut = 0, fm = lignes.join('\n').match(/^﻿?---\r?\n[\s\S]*?\r?\n---\r?\n?/);
    if (fm) debut = (fm[0].match(/\n/g) || []).length + (/\n$/.test(fm[0]) ? 0 : 1);
    var plages = [], d = debut, fence = null;
    for (var i = debut; i <= lignes.length; i++) {
      if (i === lignes.length) { plages.push([d, i]); break; }
      var line = lignes[i], f = line.match(/^\s*(```|~~~)/);
      if (f) {
        if (fence && line.trim().indexOf(fence) === 0) fence = null;
        else if (!fence) fence = f[1];
        continue;
      }
      if (!fence && /^\s*-{3,}\s*$/.test(line)) { plages.push([d, i]); d = i + 1; }
    }
    var texte = function (p) { return lignes.slice(p[0], p[1]).join('\n').trim(); };
    plages = plages.filter(function (p) { return texte(p).length; });
    // `splitSlides` découpe sur /\r?\n/ : ses lignes n'ont pas de « \r », que DEFINITION refuse.
    function def(l) { return DEFINITION.test(l.replace(/\r$/, '')); }
    var defs = plages.some(function (p) { return lignes.slice(p[0], p[1]).some(def); });
    if (defs) plages = plages.filter(function (p) {
      return lignes.slice(p[0], p[1]).some(function (l) { return l.trim() && !def(l); });
    });
    return plages.filter(function (p) { return !MASQUEE.test(texte(p)); });
  }

  // ⚠️ Une seule règle pour retirer une note, la même que celle de l'empreinte du document
  // (`IdentiteDocument.sansMarques`, côté Swift) : le commentaire ET les blancs qui le précèdent.
  // Une note s'écrit donc en « \n\n<!--\n…\n--> » juste après le texte de sa diapositive : retirée
  // par cette règle, il ne reste que le fichier d'avant. Écrire, changer ou effacer une note ne
  // change pas l'empreinte, et les annotations du document restent les siennes. Rien d'autre du
  // texte n'est touché — pas même les deux espaces d'un retour à la ligne forcé.
  var NOTE = /\s*<!--([\s\S]*?)-->/g;

  // Le texte d'une diapositive sans ses notes. Les commentaires des blocs de code (un exemple de
  // HTML) et les marques internes restent.
  function sansNotes(texte) {
    var codes = [], re = /^[ \t]*(```|~~~)[^\n]*$/gm, m, ouvert = null;
    while ((m = re.exec(texte))) {
      if (ouvert == null) { ouvert = { debut: m.index, fence: m[1] }; continue; }
      if (m[0].trim().indexOf(ouvert.fence) === 0) { codes.push([ouvert.debut, m.index + m[0].length]); ouvert = null; }
    }
    if (ouvert) codes.push([ouvert.debut, texte.length]);
    return texte.replace(NOTE, function (tout, c, pos) {
      var debut = pos + tout.indexOf('<!--');
      var dansLeCode = codes.some(function (z) { return debut >= z[0] && debut < z[1]; });
      return dansLeCode || marqueInterne(c.trim()) ? tout : '';
    });
  }

  // `--` fermerait le commentaire trop tôt : l'import PowerPoint le remplace déjà ainsi.
  function propre(texte) { return (texte || '').replace(/\r/g, '').replace(/--/g, '—').trim(); }

  // Le fichier avec la note `texte` pour la diapositive `o` du fichier (vide : sans note), ou null.
  function avecNote(md, o, texte) {
    var lignes = md.split('\n'), p = plagesDesDiapositives(lignes)[o];
    if (!p) return null;
    var seg = sansNotes(lignes.slice(p[0], p[1]).join('\n'));
    var note = propre(texte);
    // La note va après la dernière ligne de texte, avant les définitions de référence de la fin
    // (les images d'un document importé) et les lignes vides.
    var l = seg.split('\n'), fin = -1, pos = 0, ici = -1;
    l.forEach(function (x, i) { if (x.trim() && !DEFINITION.test(x.replace(/\r$/, ''))) fin = i; });
    // Avant le « \r » d'une fin de ligne Windows : retirer la note doit rendre la ligne entière.
    for (var i = 0; i <= fin; i++) { ici = pos + l[i].replace(/\r$/, '').length; pos += l[i].length + 1; }
    if (ici < 0) {
      // Plus rien que la note : la diapositive garde un commentaire vide, sans quoi elle
      // disparaîtrait du diaporama et les suivantes changeraient de rang.
      seg = '<!--' + (note ? '\n' + note + '\n' : ' ') + '-->' + seg;
    } else if (note) {
      seg = seg.slice(0, ici) + '\n\n<!--\n' + note + '\n-->' + seg.slice(ici);
    }
    return lignes.slice(0, p[0]).concat(seg.split('\n'), lignes.slice(p[1])).join('\n');
  }

  // 1.7 (1 bis) — L'éditeur d'une diapositive : son texte et ses notes de l'orateur à part, lus
  // comme le diaporama les lit ; puis la diapositive recomposée, la note à sa place habituelle
  // (`avecNote`). Les marques internes (diapositive masquée…) restent dans le texte.
  function diapositiveSeule(md) {
    md = String(md || '');
    // Un commentaire dans un bloc de code reste du code (comme pour `sansNotes`), pas une note.
    var horsCode = md.replace(/^[ \t]*(```|~~~)[^\n]*\n[\s\S]*?^[ \t]*\1[^\n]*$/gm, '');
    return { corps: sansNotes(md).replace(/\n{3,}/g, '\n\n').trim(), notes: notesDe(horsCode) };
  }
  function recomposer(corps, notes) {
    var md = String(corps || '').trim();
    if (!md && !propre(notes)) return '';
    if (!md) return '<!--\n' + propre(notes) + '\n-->';
    // Le découpage d'`avecNote` écarte les masquées : la marque s'ôte le temps d'écrire la note,
    // puis revient en tête, où le plan des diapositives la pose.
    var masquee = MASQUEE.test(md);
    if (masquee) md = md.replace(MASQUEE, '').trim();
    var r = avecNote(md, 0, notes || '');
    r = (r == null ? md : r).trim();
    return masquee ? '<!-- okia:masquee -->\n' + r : r;
  }

  // 1.7 (1 bis) — Le texte suivi : chaque diapositive du fichier, masquées comprises, découpée
  // comme le plan la découpe, son texte (ce qui est montré) et ses notes (ce qui est dit) à part ;
  // puis le fichier réécrit, chaque diapositive changée recomposée à sa place — les autres, les
  // lignes vides du bord, l'en-tête et les définitions de la fin restent tels quels.
  function texteSuivi(md) {
    var lignes = String(md || '').split('\n');
    return plagesDuPlan(lignes).diapos.map(function (z) {
      var d = diapositiveSeule(lignes.slice(z[0], z[1]).join('\n'));
      d.masquee = MASQUEE.test(d.corps);
      return d;
    });
  }
  function deTexteSuivi(md, elements) {
    var lignes = String(md || '').split('\n'), diapos = plagesDuPlan(lignes).diapos;
    if (!elements || elements.length !== diapos.length) return null;
    for (var i = diapos.length - 1; i >= 0; i--) {
      var z = diapos[i], avant = lignes.slice(z[0], z[1]).join('\n'), e = elements[i] || {};
      var d = diapositiveSeule(avant);
      if ((e.corps || '').trim() === d.corps && propre(e.notes) === propre(d.notes)) continue;
      var seg = avant.match(/^\s*/)[0] + recomposer(e.corps, e.notes) + avant.match(/\s*$/)[0];
      Array.prototype.splice.apply(lignes, [z[0], z[1] - z[0]].concat(seg.split('\n')));
    }
    return lignes.join('\n');
  }

  // Écrire la note de la diapositive affichée `index` : rend le fichier entier à enregistrer, ou
  // null si la diapositive ne se retrouve pas dans le fichier. Le diaporama garde la note (la
  // colonne du présentateur, l'export PowerPoint) sans se reconstruire.
  function ecrireNote(index, texte) {
    var o = origineDe[index] != null ? origineDe[index] : index;
    var md = avecNote(mdSource, o, texte);
    if (md == null) return null;
    mdSource = md;
    var note = propre(texte);
    notesEcrites[o] = note;
    rawSlidesOrigine[o] = sansNotes(rawSlidesOrigine[o] || '') + (note ? '\n\n<!--\n' + note + '\n-->' : '');
    return md;
  }

  // 1.7 (1 bis) — Le plan des diapositives, modifiable : toutes les diapositives du fichier,
  // masquées comprises, découpées comme le diaporama les découpe (`plagesDesDiapositives`, sans
  // écarter les masquées). Le fichier se réécrit ici, l'hôte l'enregistre.
  function plagesDuPlan(lignes) {
    var debut = 0, fm = lignes.join('\n').match(/^\uFEFF?---\r?\n[\s\S]*?\r?\n---\r?\n?/);
    if (fm) debut = (fm[0].match(/\n/g) || []).length + (/\n$/.test(fm[0]) ? 0 : 1);
    var plages = [], d = debut, fence = null;
    for (var i = debut; i <= lignes.length; i++) {
      if (i === lignes.length) { plages.push([d, i]); break; }
      var line = lignes[i], f = line.match(/^\s*(```|~~~)/);
      if (f) {
        if (fence && line.trim().indexOf(fence) === 0) fence = null;
        else if (!fence) fence = f[1];
        continue;
      }
      if (!fence && /^\s*-{3,}\s*$/.test(line)) { plages.push([d, i]); d = i + 1; }
    }
    function def(l) { return DEFINITION.test(l.replace(/\r$/, '')); }
    var texte = function (p) { return lignes.slice(p[0], p[1]).join('\n').trim(); };
    var diapos = [], definitions = [];
    plages.forEach(function (p) {
      if (!texte(p).length) return;
      // Une plage faite des seules définitions de référence (les images d'un document importé)
      // n'est pas une diapositive : elle reste à la fin du fichier.
      var contenu = lignes.slice(p[0], p[1]).some(function (l) { return l.trim() && !def(l); });
      (contenu ? diapos : definitions).push(p);
    });
    return { debut: debut, diapos: diapos, definitions: definitions };
  }

  // Le plan pour l'hôte : titre et état masqué de chaque diapositive du fichier, dans l'ordre.
  function plan() { return planDuTexte(mdSource); }

  // 1.7 (1 sexies) — Où commence chaque diapositive du plan dans le fichier (en unités UTF-16) :
  // un assistant lance le diaporama depuis la diapositive n (`mdviewer_present`).
  function debutsDuPlan(md) {
    var lignes = String(md || '').split('\n'), p = plagesDuPlan(lignes), departs = [], pos = 0;
    for (var i = 0; i <= lignes.length; i++) { departs.push(pos); if (i < lignes.length) pos += lignes[i].length + 1; }
    return p.diapos.map(function (z) {
      var i = z[0];
      while (i < z[1] && !lignes[i].trim()) i++;
      return departs[i];
    });
  }

  function planDuTexte(md) {
    var lignes = md.split('\n'), p = plagesDuPlan(lignes);
    return p.diapos.map(function (z) {
      var t = lignes.slice(z[0], z[1]).join('\n').trim();
      var m = sansNotes(t).replace(MASQUEE, '').match(/^\s*#{1,6}\s+(.+?)\s*#*\s*$/m);
      var premiere = sansNotes(t).replace(MASQUEE, '').split('\n').map(function (l) { return l.trim(); })
        .filter(function (l) { return l && !DEFINITION.test(l); })[0] || '';
      return { titre: m ? m[1] : premiere.slice(0, 80), masquee: MASQUEE.test(t) };
    });
  }

  // Le fichier selon le plan `elements` : [{ source: rang du plan ou null (nouvelle), masquee }].
  // L'en-tête YAML et les définitions de fin restent à leur place ; les définitions d'une
  // diapositive supprimée vont à la fin du fichier, pour que ses images restent aux autres. Le
  // diaporama repart du nouveau fichier ; rend ce fichier, ou null.
  function appliquerPlan(elements) {
    var md = texteDuPlan(mdSource, elements);
    if (md == null) return null;
    var position = current;
    start(md);
    aller(Math.max(0, Math.min(position, sections.length - 1)), true);
    return md;
  }

  function texteDuPlan(source, elements) {
    var lignes = source.split('\n'), p = plagesDuPlan(lignes);
    var segments = p.diapos.map(function (z) { return lignes.slice(z[0], z[1]).join('\n').trim(); });
    if (!Array.isArray(elements) || !elements.length) return null;
    var gardees = {};
    var corps = elements.map(function (e) {
      var s = e.source != null && segments[e.source] != null ? segments[e.source]
        : '# ' + TXT('Nouvelle diapositive');
      if (e.source != null) gardees[e.source] = true;
      s = s.replace(/^[ \t]*<!--\s*okia:masquee\s*-->[ \t]*\r?\n?/gm, '').trim();
      return e.masquee ? '<!-- okia:masquee -->\n' + s : s;
    });
    var orphelines = [];
    segments.forEach(function (s, i) {
      if (gardees[i]) return;
      s.split('\n').forEach(function (l) { if (DEFINITION.test(l.replace(/\r$/, ''))) orphelines.push(l); });
    });
    var fin = p.definitions.map(function (z) { return lignes.slice(z[0], z[1]).join('\n').trim(); });
    if (orphelines.length) fin.push(orphelines.join('\n'));
    var tete = lignes.slice(0, p.debut).join('\n');
    return (tete ? tete + '\n\n' : '') + corps.concat(fin).join('\n\n---\n\n') + '\n';
  }

  // L'hôte montre « Modifier le plan » dans la vue d'ensemble, quand le fichier peut s'écrire.
  function permettrePlan(oui) { var b = el('overviewPlan'); if (b) b.hidden = !oui; }

  // L'hôte montre le bouton « Notes » avec l'option, quand le fichier peut s'écrire.
  function permettreNotes(oui) { var b = el('presentNotesBtn'); if (b) b.hidden = !oui; }

  // Le présentateur change de transition ou de thème : le public suit.
  function appliquerChoix(c) {
    if (c && c.transition && SPECS[c.transition]) { transition = c.transition; syncMenu(); }
    if (c && c.theme) {
      var b = document.body;
      THEMES.forEach(function (t) { b.classList.remove('theme-' + t.key); });
      if (THEMES.some(function (t) { return t.key === c.theme; })) { theme = c.theme; b.classList.add('theme-' + theme); }
    }
  }

  // L'hôte montre le bouton « Présentateur » sur Mac, avec l'option.
  function permettrePresentateur(oui) { var b = el('presentDuoBtn'); if (b) b.hidden = !oui; }

  // L'hôte montre le bouton « Annoter » quand l'option est acquise, et le dit actif pendant
  // l'annotation.
  function permettreAnnotation(oui) { var b = el('presentAnnotBtn'); if (b) b.hidden = !oui; }
  function annotationActive(oui) {
    var b = el('presentAnnotBtn');
    if (b) b.classList.toggle('actif', !!oui);
  }

  window.OKIA_PRESENT = { start: start, chantier: chantier, next: next, prev: prev, exit: exit,
                          permettreAnnotation: permettreAnnotation, annotationActive: annotationActive,
                          mode: mode, aller: aller, notes: notes, appliquerChoix: appliquerChoix,
                          ecrireNote: ecrireNote, permettreNotes: permettreNotes,
                          plan: plan, appliquerPlan: appliquerPlan, permettrePlan: permettrePlan,
                          courante: function () { return current; },
                          _avecNote: avecNote, _planDuTexte: planDuTexte, _texteDuPlan: texteDuPlan, _debutsDuPlan: debutsDuPlan,
                          permettrePresentateur: permettrePresentateur,
                          collectSlide: collectSlide, collectAllSlides: collectAllSlides,
                          collectSlideExtras: collectSlideExtras,
                          collectAllSlidesExtras: collectAllSlidesExtras,
                          setTranslation: setTranslation,
                          setTransition: setTransition, setTheme: setTheme, escape: escape,
                          toggleOverview: toggleOverview, exportModel: buildExportModel,
                          permettreAnalytic: permettreAnalytic, setMarque: setMarque, titres: titres,
                          preparerCapture: preparerCapture, finirCapture: finirCapture,
                          dureeEstimee: dureeEstimee, decoupage: decoupage, rangDe: rangDe, allerA: allerA, diapositiveSeule: diapositiveSeule, recomposer: recomposer, texteSuivi: texteSuivi, deTexteSuivi: deTexteSuivi,
                          cadreTelecommande: cadreTelecommande, finirCadreTelecommande: finirCadreTelecommande };
  post('presentReady', {});
})();
