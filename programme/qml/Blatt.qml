import QtQuick

// Karte über dem Fenster mit Überschrift, Inhalt und Knöpfen. Grundlage für Ordnerauswahl, Teilen und Packen
Rectangle {
    id: r
    property string titel
    property string ja: "Gut"
    property string nein: "Abbrechen"
    property var halt: null                         // liefert wahr, wenn noch etwas offen ist und das Blatt stehen bleiben soll
    property bool geht: true
    property string fehler
    property real breit: 520
    property alias links: lk.data
    default property alias inhalt: sp.data
    signal fertig
    signal zu
    visible: false
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, .45)
    radius: 24
    z: 94
    function auf() { fehler = ""; visible = true; karte.forceActiveFocus(); kommt.restart(); }
    function weg() { if (halt && halt()) return; visible = false; zu(); }
    function nimm() { if (geht) fertig(); }
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: {} }
    Rectangle {
        id: karte
        anchors.centerIn: parent
        width: Math.min(r.breit, parent.width - 40)
        height: Math.min(sp.height + 142 + (fe.visible ? fe.height + 10 : 0), parent.height - 24)
        radius: 30
        color: Qt.rgba(.10, .11, .14, .99)
        border.color: Stil.linie
        NumberAnimation { id: kommt; target: karte; property: "scale"; from: .96; to: 1; duration: Stil.lang; easing.type: Easing.OutCubic }
        Keys.onPressed: k => { if (k.key === Qt.Key_Escape) r.weg(); else if (k.key === Qt.Key_Return || k.key === Qt.Key_Enter) r.nimm(); k.accepted = true; }
        Wort { x: 26; y: 22; width: parent.width - 52; text: r.titel; font.pixelSize: 20; font.weight: 700 }
        Column { id: sp; x: 26; y: 64; width: parent.width - 52; spacing: 14 }
        Wort { id: fe; visible: !!r.fehler; x: 26; anchors { bottom: kn.top; bottomMargin: 12 } width: parent.width - 52; text: r.fehler; color: "#ff7d76"; font.pixelSize: 14; wrapMode: Text.Wrap; maximumLineCount: 3 }
        Row { id: lk; x: 26; anchors { bottom: parent.bottom; bottomMargin: 20 } spacing: 8 }
        Row {
            id: kn
            anchors { right: parent.right; bottom: parent.bottom; rightMargin: 22; bottomMargin: 20 }
            spacing: 8
            Knopf { text: r.nein; hoch: 42; onKlick: r.weg() }
            Knopf { visible: !!r.ja; text: r.ja; hoch: 42; an: true; enabled: r.geht; onKlick: r.nimm() }
        }
    }
}
