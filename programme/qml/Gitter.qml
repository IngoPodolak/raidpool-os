import QtQuick

// Rollende Fläche aus Zeilen mit mehreren Dateien und Überschriften dazwischen. Die Lage jeder Zeile steht fest (Reihen in ordner.cpp), darum sind
// Sprünge über Tausende Dateien sofort da. Es gibt nur so viele Zeilen, wie zu sehen sind, sie wandern beim Rollen von oben nach unten
Flickable {
    id: g
    property var quelle
    property real zelle: 100
    property real kopfH: 38
    property Component zeile                        // bekommt den Halter als Elternteil: parent.kopf, parent.ab, parent.zahl
    readonly property int stand: quelle.stand
    readonly property real ganz: { stand; return quelle.gesamt(zelle, kopfH); }
    readonly property int erste: { stand; return Math.max(0, quelle.zeileBei(contentY - zelle * .6, zelle, kopfH)); }
    readonly property int brauche: Math.ceil(height / Math.max(20, Math.min(zelle, (zelle + kopfH) / 2))) + 3
    property int platz: 0                           // wächst nur, sonst entstünden beim Ziehen am Fenster alle Zeilen neu
    onBrauchePlatzChanged: if (brauche > platz) platz = Math.ceil(brauche / 4) * 4
    readonly property int brauchePlatz: brauche
    Component.onCompleted: if (brauche > platz) platz = Math.ceil(brauche / 4) * 4
    interactive: false
    contentWidth: width
    contentHeight: ganz
    onGanzChanged: if (contentY > Math.max(0, ganz - height)) contentY = Math.max(0, ganz - height)
    Repeater {
        model: g.visible ? g.platz : 0
        Item {
            id: h
            required property int index
            readonly property int nr: g.erste + ((index - g.erste) % g.platz + g.platz) % g.platz
            readonly property var was: { g.stand; return g.quelle.zeile(nr); }
            readonly property bool da: was.ab !== undefined
            readonly property string kopf: was.kopf || ""
            readonly property int ab: da ? was.ab : 0
            readonly property int zahl: da ? was.zahl : 0
            visible: da
            width: g.width
            height: kopf ? g.kopfH : g.zelle
            y: { g.stand; return da ? g.quelle.hoehe(nr, g.zelle, g.kopfH) : 0; }
            Loader { anchors.fill: parent; asynchronous: true; sourceComponent: g.zeile; opacity: status === Loader.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }   // nebenher, damit beim Umschalten nichts stockt
        }
    }
}
