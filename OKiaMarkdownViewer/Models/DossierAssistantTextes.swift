import Foundation

// 1.6 — Les textes du dossier « Envoyer à un assistant », dans les quinze langues de l'app.
// `{N}` : le nombre de documents, `{M}` : un nombre de mots, `{DATE}` : la date du jour.

extension DossierAssistant {

    struct Textes: Sendable {
        let introUn: String
        let intro: String
        let consigne: String
        let lesDocuments: String
        let source: String
        let mots: String
        /// Le titre d'un dossier tiré d'une recherche : `{Q}`, la recherche.
        let recherche: String

        nonisolated static func pour(_ code: String) -> Textes {
            if let t = tous[code] { return t }
            if let t = tous.first(where: { code.hasPrefix($0.key) || $0.key.hasPrefix(code) })?.value { return t }
            return tous["en"]!
        }

        nonisolated private static let tous: [String: Textes] = [
            "fr": Textes(introUn: "Un document réuni par md Viewer le {DATE}, environ {M} mots.",
                         intro: "{N} documents réunis par md Viewer le {DATE}, environ {M} mots.",
                         consigne: "**Pour l’assistant :** réponds à partir de ce dossier seulement. Cite chaque document par son titre, et dis quand le dossier ne permet pas de répondre.",
                         lesDocuments: "Les documents", source: "Source", mots: "{M} mots",
                         recherche: "Recherche : {Q}"),
            "en": Textes(introUn: "One document gathered by md Viewer on {DATE}, about {M} words.",
                         intro: "{N} documents gathered by md Viewer on {DATE}, about {M} words.",
                         consigne: "**For the assistant:** answer from this file only. Cite each document by its title, and say when the file does not allow an answer.",
                         lesDocuments: "The documents", source: "Source", mots: "{M} words",
                         recherche: "Search: {Q}"),
            "de": Textes(introUn: "Ein Dokument, von md Viewer am {DATE} zusammengestellt, etwa {M} Wörter.",
                         intro: "{N} Dokumente, von md Viewer am {DATE} zusammengestellt, etwa {M} Wörter.",
                         consigne: "**Für den Assistenten:** Antworte nur anhand dieser Datei. Nenne jedes Dokument mit seinem Titel und sag, wenn die Datei keine Antwort erlaubt.",
                         lesDocuments: "Die Dokumente", source: "Quelle", mots: "{M} Wörter",
                         recherche: "Suche: {Q}"),
            "es": Textes(introUn: "Un documento reunido por md Viewer el {DATE}, unas {M} palabras.",
                         intro: "{N} documentos reunidos por md Viewer el {DATE}, unas {M} palabras.",
                         consigne: "**Para el asistente:** responde solo a partir de este archivo. Cita cada documento por su título y di cuándo el archivo no permite responder.",
                         lesDocuments: "Los documentos", source: "Fuente", mots: "{M} palabras",
                         recherche: "Búsqueda: {Q}"),
            "it": Textes(introUn: "Un documento raccolto da md Viewer il {DATE}, circa {M} parole.",
                         intro: "{N} documenti raccolti da md Viewer il {DATE}, circa {M} parole.",
                         consigne: "**Per l’assistente:** rispondi solo a partire da questo file. Cita ogni documento con il suo titolo e di’ quando il file non permette di rispondere.",
                         lesDocuments: "I documenti", source: "Fonte", mots: "{M} parole",
                         recherche: "Ricerca: {Q}"),
            "ja": Textes(introUn: "md Viewer が {DATE} にまとめた 1 件の書類、約 {M} 語。",
                         intro: "md Viewer が {DATE} にまとめた {N} 件の書類、約 {M} 語。",
                         consigne: "**アシスタントへ：** このファイルだけにもとづいて答えてください。各書類はタイトルで引用し、ファイルから答えられないときはそう伝えてください。",
                         lesDocuments: "書類", source: "出典", mots: "{M} 語",
                         recherche: "検索：{Q}"),
            "ko": Textes(introUn: "md Viewer가 {DATE}에 모은 문서 1개, 약 {M}단어.",
                         intro: "md Viewer가 {DATE}에 모은 문서 {N}개, 약 {M}단어.",
                         consigne: "**어시스턴트에게:** 이 파일만을 바탕으로 답하세요. 각 문서는 제목으로 인용하고, 파일로 답할 수 없으면 그렇다고 말하세요.",
                         lesDocuments: "문서", source: "출처", mots: "{M}단어",
                         recherche: "검색: {Q}"),
            "zh-Hans": Textes(introUn: "md Viewer 于 {DATE} 汇集的 1 份文档，约 {M} 词。",
                              intro: "md Viewer 于 {DATE} 汇集的 {N} 份文档，约 {M} 词。",
                              consigne: "**致助手：** 请仅根据此文件回答。按标题引用每份文档；文件无法回答时请说明。",
                              lesDocuments: "文档", source: "来源", mots: "{M} 词",
                              recherche: "搜索：{Q}"),
            "pt-BR": Textes(introUn: "Um documento reunido pelo md Viewer em {DATE}, cerca de {M} palavras.",
                            intro: "{N} documentos reunidos pelo md Viewer em {DATE}, cerca de {M} palavras.",
                            consigne: "**Para o assistente:** responda apenas com base neste arquivo. Cite cada documento pelo título e diga quando o arquivo não permite responder.",
                            lesDocuments: "Os documentos", source: "Fonte", mots: "{M} palavras",
                            recherche: "Busca: {Q}"),
            "nl": Textes(introUn: "Eén document, door md Viewer verzameld op {DATE}, ongeveer {M} woorden.",
                         intro: "{N} documenten, door md Viewer verzameld op {DATE}, ongeveer {M} woorden.",
                         consigne: "**Voor de assistent:** antwoord alleen op basis van dit bestand. Noem elk document bij zijn titel en zeg het als het bestand geen antwoord toelaat.",
                         lesDocuments: "De documenten", source: "Bron", mots: "{M} woorden",
                         recherche: "Zoeken: {Q}"),
            "ru": Textes(introUn: "Один документ, собранный md Viewer {DATE}, около {M} слов.",
                         intro: "Документов: {N}, собраны md Viewer {DATE}, около {M} слов.",
                         consigne: "**Для ассистента:** отвечай только на основе этого файла. Ссылайся на каждый документ по названию и говори, если файл не позволяет ответить.",
                         lesDocuments: "Документы", source: "Источник", mots: "слов: {M}",
                         recherche: "Поиск: {Q}"),
            "uk": Textes(introUn: "Один документ, зібраний md Viewer {DATE}, близько {M} слів.",
                         intro: "Документів: {N}, зібрані md Viewer {DATE}, близько {M} слів.",
                         consigne: "**Для асистента:** відповідай лише на основі цього файлу. Посилайся на кожен документ за назвою і кажи, якщо файл не дозволяє відповісти.",
                         lesDocuments: "Документи", source: "Джерело", mots: "слів: {M}",
                         recherche: "Пошук: {Q}"),
            "tr": Textes(introUn: "md Viewer’ın {DATE} tarihinde topladığı 1 belge, yaklaşık {M} sözcük.",
                         intro: "md Viewer’ın {DATE} tarihinde topladığı {N} belge, yaklaşık {M} sözcük.",
                         consigne: "**Asistan için:** yalnızca bu dosyaya dayanarak yanıtla. Her belgeyi başlığıyla an ve dosya yanıt vermeye yetmediğinde bunu söyle.",
                         lesDocuments: "Belgeler", source: "Kaynak", mots: "{M} sözcük",
                         recherche: "Arama: {Q}"),
            "vi": Textes(introUn: "Một tài liệu do md Viewer tập hợp ngày {DATE}, khoảng {M} từ.",
                         intro: "{N} tài liệu do md Viewer tập hợp ngày {DATE}, khoảng {M} từ.",
                         consigne: "**Gửi trợ lý:** chỉ trả lời dựa trên tệp này. Trích dẫn mỗi tài liệu bằng tiêu đề, và nói rõ khi tệp không đủ để trả lời.",
                         lesDocuments: "Các tài liệu", source: "Nguồn", mots: "{M} từ",
                         recherche: "Tìm kiếm: {Q}"),
            "hi": Textes(introUn: "md Viewer द्वारा {DATE} को इकट्ठा किया गया 1 दस्तावेज़, लगभग {M} शब्द।",
                         intro: "md Viewer द्वारा {DATE} को इकट्ठा किए गए {N} दस्तावेज़, लगभग {M} शब्द।",
                         consigne: "**सहायक के लिए:** केवल इस फ़ाइल के आधार पर उत्तर दें। हर दस्तावेज़ को उसके शीर्षक से उद्धृत करें, और बताएँ जब फ़ाइल से उत्तर न मिल सके।",
                         lesDocuments: "दस्तावेज़", source: "स्रोत", mots: "{M} शब्द",
                         recherche: "खोज: {Q}"),
        ]
    }
}
