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
    readonly property var farbe: ({ordner: "#f5b84a", bild: "#ff7d86", film: "#ffb13d", musik: "#a98bff", pdf: "#ff6a5f", text: "#5aa2ff", archiv: "#7fc46a", datei: "#9aa4b2"})
}
