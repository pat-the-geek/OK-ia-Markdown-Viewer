import Foundation

// 1.6 — Les textes de `.mdviewer/annotations.md` dans les quinze langues de l'app, comme ceux du
// coffre expliqué (`CoffreExpliqueTextes.swift`). `{A}` : le nombre d'annotations, `{D}` : celui
// des documents, `{N}` : le rang d'un dessin, `{T}` : un texte cité.

extension AnnotationsDuCoffre {

    struct Textes: Sendable {
        let titre: String
        let intro: String
        let surligne: String
        let souligne: String
        let manuscrite: String
        let jaune: String
        let vert: String
        let rose: String
        let bleu: String
        let surDiagramme: String
        let surImage: String
        let surCarte: String
        let presDe: String
        /// Entre la date et le texte cité.
        let sep: String
        let ouvrant: String
        let fermant: String

        func citer(_ texte: String) -> String { ouvrant + texte + fermant }

        /// La langue de l'app (`Localization.code`) ; l'anglais pour une langue inconnue.
        nonisolated static func pour(_ code: String) -> Textes {
            if let t = tous[code] { return t }
            if let t = tous.first(where: { code.hasPrefix($0.key) || $0.key.hasPrefix(code) })?.value { return t }
            return tous["en"]!
        }

        nonisolated private static let tous: [String: Textes] = [
            "fr": Textes(titre: "Les annotations du coffre",
                         intro: "{A} annotations dans {D} documents, le document le plus récent d'abord. Écrit par md Viewer ; ne pas modifier. Une note manuscrite est un dessin : seul l'endroit où elle est posée est indiqué. Le détail pour les programmes est dans `annotations.json`.",
                         surligne: "Surligné", souligne: "Souligné", manuscrite: "Note manuscrite",
                         jaune: "jaune", vert: "vert", rose: "rose", bleu: "bleu",
                         surDiagramme: "sur le diagramme n° {N}", surImage: "sur l'image n° {N}", surCarte: "sur la carte n° {N}",
                         presDe: "près de {T}", sep: " : ", ouvrant: "« ", fermant: " »"),
            "en": Textes(titre: "Annotations in the vault",
                         intro: "{A} annotations in {D} documents, most recent document first. Written by md Viewer; do not edit. A handwritten note is a drawing: only where it sits is given. The details for programs are in `annotations.json`.",
                         surligne: "Highlighted", souligne: "Underlined", manuscrite: "Handwritten note",
                         jaune: "yellow", vert: "green", rose: "pink", bleu: "blue",
                         surDiagramme: "on diagram {N}", surImage: "on image {N}", surCarte: "on map {N}",
                         presDe: "near {T}", sep: ": ", ouvrant: "“", fermant: "”"),
            "de": Textes(titre: "Die Anmerkungen der Ablage",
                         intro: "{A} Anmerkungen in {D} Dokumenten, das neueste Dokument zuerst. Von md Viewer geschrieben; nicht bearbeiten. Eine handschriftliche Notiz ist eine Zeichnung: Angegeben ist nur, wo sie steht. Die Einzelheiten für Programme stehen in `annotations.json`.",
                         surligne: "Markiert", souligne: "Unterstrichen", manuscrite: "Handschriftliche Notiz",
                         jaune: "gelb", vert: "grün", rose: "rosa", bleu: "blau",
                         surDiagramme: "auf Diagramm {N}", surImage: "auf Bild {N}", surCarte: "auf Karte {N}",
                         presDe: "bei {T}", sep: ": ", ouvrant: "„", fermant: "“"),
            "es": Textes(titre: "Las anotaciones del archivo",
                         intro: "{A} anotaciones en {D} documentos, el documento más reciente primero. Escrito por md Viewer; no modificar. Una nota manuscrita es un dibujo: solo se indica dónde está. El detalle para los programas está en `annotations.json`.",
                         surligne: "Resaltado", souligne: "Subrayado", manuscrite: "Nota manuscrita",
                         jaune: "amarillo", vert: "verde", rose: "rosa", bleu: "azul",
                         surDiagramme: "en el diagrama {N}", surImage: "en la imagen {N}", surCarte: "en el mapa {N}",
                         presDe: "junto a {T}", sep: ": ", ouvrant: "«", fermant: "»"),
            "it": Textes(titre: "Le annotazioni dell'archivio",
                         intro: "{A} annotazioni in {D} documenti, il documento più recente per primo. Scritto da md Viewer; non modificare. Una nota a mano è un disegno: si indica solo dove si trova. Il dettaglio per i programmi è in `annotations.json`.",
                         surligne: "Evidenziato", souligne: "Sottolineato", manuscrite: "Nota a mano",
                         jaune: "giallo", vert: "verde", rose: "rosa", bleu: "blu",
                         surDiagramme: "sul diagramma {N}", surImage: "sull'immagine {N}", surCarte: "sulla mappa {N}",
                         presDe: "vicino a {T}", sep: ": ", ouvrant: "«", fermant: "»"),
            "ja": Textes(titre: "保管庫の注釈",
                         intro: "{D}件の書類に{A}件の注釈（新しい書類から順）。md Viewerが書き込みました。編集しないでください。手書きメモは絵なので、置かれた場所だけを示します。プログラム向けの詳細は `annotations.json` にあります。",
                         surligne: "ハイライト", souligne: "下線", manuscrite: "手書きメモ",
                         jaune: "黄", vert: "緑", rose: "ピンク", bleu: "青",
                         surDiagramme: "図 {N} の上", surImage: "画像 {N} の上", surCarte: "地図 {N} の上",
                         presDe: "{T} の近く", sep: "：", ouvrant: "「", fermant: "」"),
            "ko": Textes(titre: "보관함의 주석",
                         intro: "문서 {D}개에 주석 {A}개, 최신 문서부터. md Viewer가 작성했습니다. 수정하지 마세요. 손글씨 메모는 그림이므로 놓인 위치만 표시합니다. 프로그램용 세부 정보는 `annotations.json`에 있습니다.",
                         surligne: "하이라이트", souligne: "밑줄", manuscrite: "손글씨 메모",
                         jaune: "노랑", vert: "초록", rose: "분홍", bleu: "파랑",
                         surDiagramme: "다이어그램 {N} 위", surImage: "이미지 {N} 위", surCarte: "지도 {N} 위",
                         presDe: "{T} 근처", sep: ": ", ouvrant: "“", fermant: "”"),
            "zh-Hans": Textes(titre: "资料库的批注",
                         intro: "{D} 个文档中的 {A} 条批注，最新的文档在前。由 md Viewer 写入，请勿修改。手写笔记是图画：只标出它所在的位置。供程序使用的详细信息见 `annotations.json`。",
                         surligne: "高亮", souligne: "下划线", manuscrite: "手写笔记",
                         jaune: "黄色", vert: "绿色", rose: "粉色", bleu: "蓝色",
                         surDiagramme: "在第 {N} 个图表上", surImage: "在第 {N} 张图片上", surCarte: "在第 {N} 张地图上",
                         presDe: "在{T}附近", sep: "：", ouvrant: "“", fermant: "”"),
            "pt-BR": Textes(titre: "As anotações do cofre",
                         intro: "{A} anotações em {D} documentos, o documento mais recente primeiro. Escrito pelo md Viewer; não modificar. Uma nota manuscrita é um desenho: só se indica onde ela está. O detalhe para programas está em `annotations.json`.",
                         surligne: "Destacado", souligne: "Sublinhado", manuscrite: "Nota manuscrita",
                         jaune: "amarelo", vert: "verde", rose: "rosa", bleu: "azul",
                         surDiagramme: "no diagrama {N}", surImage: "na imagem {N}", surCarte: "no mapa {N}",
                         presDe: "perto de {T}", sep: ": ", ouvrant: "“", fermant: "”"),
            "nl": Textes(titre: "De aantekeningen in de kluis",
                         intro: "{A} aantekeningen in {D} documenten, het nieuwste document eerst. Geschreven door md Viewer; niet bewerken. Een handgeschreven notitie is een tekening: alleen waar ze staat wordt vermeld. De details voor programma's staan in `annotations.json`.",
                         surligne: "Gemarkeerd", souligne: "Onderstreept", manuscrite: "Handgeschreven notitie",
                         jaune: "geel", vert: "groen", rose: "roze", bleu: "blauw",
                         surDiagramme: "op diagram {N}", surImage: "op afbeelding {N}", surCarte: "op kaart {N}",
                         presDe: "bij {T}", sep: ": ", ouvrant: "‘", fermant: "’"),
            "ru": Textes(titre: "Пометки хранилища",
                         intro: "Пометок: {A}, документов: {D}; сначала самый новый документ. Записано md Viewer; не изменяйте. Рукописная заметка — это рисунок: указано только, где она находится. Подробности для программ — в `annotations.json`.",
                         surligne: "Выделено", souligne: "Подчёркнуто", manuscrite: "Рукописная заметка",
                         jaune: "жёлтый", vert: "зелёный", rose: "розовый", bleu: "синий",
                         surDiagramme: "на диаграмме {N}", surImage: "на изображении {N}", surCarte: "на карте {N}",
                         presDe: "рядом с {T}", sep: ": ", ouvrant: "«", fermant: "»"),
            "uk": Textes(titre: "Позначки сховища",
                         intro: "Позначок: {A}, документів: {D}; спершу найновіший документ. Записано md Viewer; не змінюйте. Рукописна нотатка — це малюнок: вказано лише, де вона розташована. Подробиці для програм — у `annotations.json`.",
                         surligne: "Виділено", souligne: "Підкреслено", manuscrite: "Рукописна нотатка",
                         jaune: "жовтий", vert: "зелений", rose: "рожевий", bleu: "синій",
                         surDiagramme: "на діаграмі {N}", surImage: "на зображенні {N}", surCarte: "на карті {N}",
                         presDe: "поруч із {T}", sep: ": ", ouvrant: "«", fermant: "»"),
            "tr": Textes(titre: "Kasadaki notlar",
                         intro: "{D} belgede {A} not, en yeni belge önce. md Viewer tarafından yazıldı; değiştirmeyin. El yazısı not bir çizimdir: yalnızca nerede durduğu belirtilir. Programlar için ayrıntılar `annotations.json` içinde.",
                         surligne: "Vurgulandı", souligne: "Altı çizildi", manuscrite: "El yazısı not",
                         jaune: "sarı", vert: "yeşil", rose: "pembe", bleu: "mavi",
                         surDiagramme: "{N}. diyagramın üzerinde", surImage: "{N}. görselin üzerinde", surCarte: "{N}. haritanın üzerinde",
                         presDe: "{T} yakınında", sep: ": ", ouvrant: "“", fermant: "”"),
            "vi": Textes(titre: "Các chú thích trong kho",
                         intro: "{A} chú thích trong {D} tài liệu, tài liệu mới nhất trước. Do md Viewer viết; đừng chỉnh sửa. Ghi chú viết tay là một hình vẽ: chỉ nêu vị trí của nó. Chi tiết cho các chương trình nằm trong `annotations.json`.",
                         surligne: "Tô sáng", souligne: "Gạch chân", manuscrite: "Ghi chú viết tay",
                         jaune: "vàng", vert: "xanh lá", rose: "hồng", bleu: "xanh dương",
                         surDiagramme: "trên sơ đồ {N}", surImage: "trên hình {N}", surCarte: "trên bản đồ {N}",
                         presDe: "gần {T}", sep: ": ", ouvrant: "“", fermant: "”"),
            "hi": Textes(titre: "वॉल्ट के एनोटेशन",
                         intro: "{D} दस्तावेज़ों में {A} एनोटेशन, सबसे नया दस्तावेज़ पहले। md Viewer ने लिखा है; बदलें नहीं। हाथ से लिखा नोट एक चित्र है: केवल उसकी जगह बताई जाती है। प्रोग्रामों के लिए विवरण `annotations.json` में है।",
                         surligne: "हाइलाइट किया", souligne: "रेखांकित", manuscrite: "हाथ से लिखा नोट",
                         jaune: "पीला", vert: "हरा", rose: "गुलाबी", bleu: "नीला",
                         surDiagramme: "आरेख {N} पर", surImage: "चित्र {N} पर", surCarte: "नक्शा {N} पर",
                         presDe: "{T} के पास", sep: ": ", ouvrant: "“", fermant: "”"),
        ]
    }
}
