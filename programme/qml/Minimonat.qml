import QtQuick
import "."

// Kleiner Monat zum Blättern und Auswählen
Column {
    id: m
    property date gewaehlt: new Date()
    property date zeigt: gewaehlt
    property var punkte: ({})                       // Tage mit Terminen: {"2026-05-04": true}
    signal nimmt(date tag)
    readonly property real feld: width / 7
    readonly property var erster: { const f = new Date(zeigt.getFullYear(), zeigt.getMonth(), 1); return new Date(f.getFullYear(), f.getMonth(), 1 - (f.getDay() + 6) % 7); }
    function gleich(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate(); }
    function iso(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    onGewaehltChanged: zeigt = gewaehlt
    spacing: 2
    Item {
        width: parent.width; height: 34
        Wort { x: 8; height: 34; text: m.zeigt.toLocaleDateString(Qt.locale("de_DE"), "MMMM yyyy"); font.weight: 700; font.pixelSize: 14 }
        Row { anchors.right: parent.right; Knopf { leer: true; hoch: 32; n: "chevron-left"; onKlick: m.zeigt = new Date(m.zeigt.getFullYear(), m.zeigt.getMonth() - 1, 1) } Knopf { leer: true; hoch: 32; n: "chevron-right"; onKlick: m.zeigt = new Date(m.zeigt.getFullYear(), m.zeigt.getMonth() + 1, 1) } }
    }
    Row { Repeater { model: ["M", "D", "M", "D", "F", "S", "S"]; Wort { width: m.feld; height: 22; horizontalAlignment: Text.AlignHCenter; text: modelData; font.pixelSize: 11; color: Stil.matt } } }
    Grid {
        columns: 7
        Repeater {
            model: 42
            Item {
                id: t
                readonly property date d: new Date(m.erster.getFullYear(), m.erster.getMonth(), m.erster.getDate() + index)
                readonly property bool heute: m.gleich(d, new Date())
                readonly property bool an: m.gleich(d, m.gewaehlt)
                width: m.feld; height: 28
                Rectangle { anchors.centerIn: parent; width: 27; height: 27; radius: 14; color: t.an ? Stil.akzent : mm.containsMouse ? Qt.rgba(1, 1, 1, .14) : "transparent"; border.width: t.heute && !t.an ? 2 : 0; border.color: Stil.akzent }
                Wort { anchors.centerIn: parent; text: t.d.getDate(); font.pixelSize: 12; font.weight: t.heute || t.an ? 700 : 400; color: t.an ? Stil.aufAkzent : Stil.ink; opacity: t.d.getMonth() === m.zeigt.getMonth() ? 1 : .4 }
                Rectangle { visible: !!m.punkte[m.iso(t.d)] && !t.an; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } width: 4; height: 4; radius: 2; color: Stil.akzent }
                MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; onClicked: m.nimmt(t.d) }
            }
        }
    }
}
