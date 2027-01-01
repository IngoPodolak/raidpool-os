import QtQuick
import RAIDPool 1.0

// Bild mit runden Ecken, füllt seine Fläche
Item {
    id: r
    property alias quelle: b.quelle
    property alias radius: b.radius
    property alias oben: b.oben
    property string ersatz
    property color grund: Stil.flaeche
    readonly property bool da: b.da
    Rectangle { visible: b.opacity < 1; anchors.fill: parent; radius: r.radius; color: r.grund; Bild { visible: !!r.ersatz; anchors.centerIn: parent; n: r.ersatz; gr: Math.min(54, parent.height * .4); farbe: Stil.matt } }
    Ecken { id: b; anchors.fill: parent; opacity: da ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Stil.lang } } }
}
