import QtQuick

// Eine Zeile mit Zeichen, Name, Erklärung und Knöpfen rechts. voll (0 bis 100) füllt sie als Anzeige
Rectangle {
    id: k
    property string n
    property color farbe: Stil.akzent
    property string t
    property string s
    property string r
    property real voll: -1
    property string bild                            // Adresse statt Zeichen
    property bool klickbar: false
    default property alias rechts: re.data
    signal klick
    width: parent ? parent.width : 300
    height: Math.max(66, tx.height + 24)
    radius: 22
    color: klickbar && m.containsMouse ? Qt.rgba(1, 1, 1, .14) : Stil.flaeche
    clip: true
    Behavior on color { ColorAnimation { duration: Stil.kurz } }
    Rectangle { visible: k.voll >= 0; height: parent.height; radius: 22; width: Math.max(k.voll > 0 ? 44 : 0, parent.width * Math.min(100, k.voll) / 100); color: Qt.rgba(k.farbe.r, k.farbe.g, k.farbe.b, .2); Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } } }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; enabled: k.klickbar; onClicked: k.klick() }
    Rectangle { visible: !k.bild; x: 13; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; radius: 20; color: Qt.rgba(k.farbe.r, k.farbe.g, k.farbe.b, .2); Bild { anchors.centerIn: parent; n: k.n; gr: 22; farbe: k.farbe } }
    Image { visible: !!k.bild; x: 13; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; source: k.bild; asynchronous: true; sourceSize: Qt.size(80, 80); fillMode: Image.PreserveAspectFit }
    Column {
        id: tx
        x: 66; anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 66 - re.width - (re.width ? 26 : 16) - (rw.text ? rw.implicitWidth + 10 : 0)
        spacing: 1
        Wort { width: parent.width; text: k.t; font.weight: 600 }
        Wort { visible: !!k.s; width: parent.width; text: k.s; font.pixelSize: 13; color: Stil.matt; wrapMode: Text.Wrap; maximumLineCount: 3 }
    }
    Wort { id: rw; anchors { right: re.left; rightMargin: re.width ? 10 : 16; verticalCenter: parent.verticalCenter } text: k.r; font.weight: 600 }
    Row { id: re; anchors { right: parent.right; rightMargin: 13; verticalCenter: parent.verticalCenter } spacing: 7 }
}
