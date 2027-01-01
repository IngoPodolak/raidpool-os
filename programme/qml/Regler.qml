import QtQuick

// Schieberegler mit ganzen Zahlen. geaendert kommt beim Loslassen, wert läuft beim Ziehen mit
Rectangle {
    id: r
    property string n
    property color farbe: Stil.akzent
    property string t
    property string s
    property string einheit
    property int von: 1
    property int bis: 10
    property int wert: 1
    property int zeigt: wert
    signal geaendert(int w)
    onWertChanged: if (!m.pressed) zeigt = wert
    width: parent ? parent.width : 300
    height: 112; radius: 22; color: Stil.flaeche
    Rectangle { x: 13; y: 13; width: 40; height: 40; radius: 20; color: Qt.rgba(r.farbe.r, r.farbe.g, r.farbe.b, .2); Bild { anchors.centerIn: parent; n: r.n; gr: 22; farbe: r.farbe } }
    Column { x: 66; y: 13; width: parent.width - 180; Wort { width: parent.width; text: r.t; font.weight: 600 } Wort { width: parent.width; text: r.s; font.pixelSize: 13; color: Stil.matt } }
    Wort { anchors { right: parent.right; rightMargin: 18 } y: 20; text: r.zeigt + (r.einheit ? " " + r.einheit : ""); font.pixelSize: 19; font.weight: 700 }
    Item {
        id: b
        x: 22; y: 66; width: parent.width - 44; height: 32
        readonly property real teil: r.bis > r.von ? (r.zeigt - r.von) / (r.bis - r.von) : 0
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 8; radius: 4; color: Qt.rgba(1, 1, 1, .16); Rectangle { height: 8; radius: 4; width: parent.width * b.teil; color: r.farbe } }
        Rectangle { x: b.width * b.teil - 11; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: 11; color: "white"; scale: m.pressed ? 1.2 : 1; Behavior on scale { NumberAnimation { duration: Stil.kurz } } }
        MouseArea { id: m; anchors.fill: parent; preventStealing: true; function hin(x) { r.zeigt = Math.round(r.von + Math.max(0, Math.min(1, x / b.width)) * (r.bis - r.von)); } onPressed: e => hin(e.x); onPositionChanged: e => { if (pressed) hin(e.x); } onReleased: { if (r.zeigt !== r.wert) r.geaendert(r.zeigt); } onWheel: e => e.accepted = false }
    }
}
