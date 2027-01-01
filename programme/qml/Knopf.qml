import QtQuick

Rectangle {
    id: k
    property string n
    property string text
    property bool an: false
    property bool leer: false
    property color zeichen: an ? Stil.aufAkzent : Stil.ink
    property real hoch: 38
    signal klick
    implicitHeight: hoch
    implicitWidth: text ? reihe.width + 28 : hoch
    radius: height / 2
    color: an ? Stil.akzent : m.containsMouse ? Qt.rgba(1, 1, 1, .2) : leer ? "transparent" : Stil.knopf
    opacity: enabled ? 1 : .4
    scale: m.pressed ? .94 : 1
    Behavior on color { ColorAnimation { duration: Stil.kurz } }
    Behavior on scale { NumberAnimation { duration: Stil.kurz; easing.type: Easing.OutQuad } }
    Accessible.role: Accessible.Button
    Accessible.name: text || n
    Row {
        id: reihe
        anchors.centerIn: parent
        spacing: 8
        Bild { visible: k.n; n: k.n; gr: 20; farbe: k.zeichen; anchors.verticalCenter: parent.verticalCenter }
        Wort { visible: k.text; text: k.text; color: k.zeichen; font.weight: 600; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onClicked: k.klick() }
}
