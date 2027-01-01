pragma Singleton
import QtQuick

// Farben, Maße und Bewegung an einer Stelle, dieselben Werte wie auf der Startseite
QtObject {
    property color ink: "#ffffff"
    property color matt: "#dcdee5"
    property color akzent: "#6cc0f0"
    property color aufAkzent: "#10131a"
    property color flaeche: Qt.rgba(1, 1, 1, .085)
    property color knopf: Qt.rgba(1, 1, 1, .12)
    property color linie: Qt.rgba(1, 1, 1, .17)
    property color fenster: Qt.rgba(22 / 255, 24 / 255, 28 / 255, .65)
    property color tief: Qt.rgba(16 / 255, 18 / 255, 22 / 255, .55)
    readonly property int kurz: 130
    readonly property int lang: 260
    readonly property var farbe: ({folder: "#f5b84a", image: "#ff7d86", video: "#ffb13d", audio: "#a98bff", pdf: "#ff6a5f", doc: "#5aa2ff", archive: "#7fc46a", code: "#4fd0c0", file: "#9aa4b2"})
    readonly property var art: ({folder: "folder", image: "image", video: "movie-open", audio: "music-note", pdf: "file-pdf-box", doc: "file-document", archive: "folder-zip", code: "file-code", file: "file"})
    function zeichen(a, name) { const e = (name || "").split(".").pop().toLowerCase(); return a === "doc" && ["xls", "xlsx", "ods", "csv"].includes(e) ? "file-table" : a === "doc" && ["ppt", "pptx", "odp"].includes(e) ? "file-presentation-box" : art[a] || "file"; }
    // Was der Betrachter zeigt: als Seiten, als Bild oder als Text
    function dokument(n) { return /\.(pdf|docx?|docm|dotx|odt|rtf|tex|xlsx|xlsm|xlsb|xls|ods|pptx?|ppsx|potx|odp|deckcraft)$/i.test(n); }
    function bild(n) { return /\.(jpe?g|png|gif|webp|bmp|svg|heic|avif|tiff?)$/i.test(n); }
    function schrift(n) { return /\.(txt|md|log|ini|conf|cfg|json|ya?ml|csv|tsv|xml|sh|py|js|ts|css|html?|sql|srt|vtt|nfo|toml|cpp|h|java|bat|ps1)$/i.test(n); }
}
