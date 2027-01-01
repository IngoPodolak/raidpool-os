import QtQuick
import QtQuick.Window
import "."

// Grundlage für Fotos und Medien: Menü links, Inhalt rechts, Meldungen, Rückfragen und Rechtsklick
Fenster {
    id: w
    property string merkname                        // unter diesem Namen bleibt die Fenstergröße gemerkt
    property var punkte: []                         // {id, t, n} oder {kopf}
    property string ort
    property alias mitte: platz.data
    property alias menue: menue
    property alias frage: frage
    readonly property bool zettelDa: zettel.visible && !!zettel.knopf   // unten steht etwas zum Anklicken
    property bool zu: false                         // Betrachter oder Player füllt das Fenster
    readonly property bool allein: false
    readonly property bool klein: width < 900
    readonly property real menueBreit: klein ? 60 : 220
    property var ersatz: ""
    signal gehe(string id)
    signal rechts_(string id, real x, real y)       // Rechtsklick auf einen Eintrag im Menü
    property alias menueOben: mo.data               // eigener Inhalt über den Einträgen
    nurInhalt: zu
    width: Number(dienst.einstellung(merkname + "Breite", 1320))
    height: Number(dienst.einstellung(merkname + "Hoehe", 860))
    onClosing: if (!gross && visibility !== Window.FullScreen) { dienst.stelle(merkname + "Breite", width); dienst.stelle(merkname + "Hoehe", height); }
    function sag(t, knopf, f) { zt.text = t; zettel.knopf = knopf || ""; zettel.f = f || null; zettel.opacity = 1; ruhe.restart(); }
    function ausVoll() { ersatz ? showMaximized() : showNormal(); }
    function inVoll() { ersatz = visibility === Window.Maximized; showFullScreen(); }
    function extern(d, app) { dienst.tu("x/oeffnen", {cmd: "open", app: app || "", root: d.root, path: d.path, name: d.name, size: Math.max(0, d.groesse)}, (r, e) => { if (e) sag(e); }); }
    Flickable {
        id: leiste
        width: w.menueBreit
        height: parent.height
        contentHeight: sp.height
        interactive: false
        clip: true
        Column {
            id: sp
            width: parent.width
            spacing: 2
            Item { id: mo; width: parent.width; height: childrenRect.height }
            Repeater {
                model: w.punkte
                Item {
                    width: sp.width
                    height: modelData.kopf !== undefined ? w.klein ? 15 : 34 : 42
                    Rectangle { visible: modelData.kopf !== undefined && w.klein; x: 12; y: 7; width: parent.width - 24; height: 1; color: Stil.linie }
                    Wort { visible: modelData.kopf !== undefined && !w.klein; x: 14; height: 36; verticalAlignment: Text.AlignBottom; bottomPadding: 6; text: modelData.kopf || ""; font.pixelSize: 12; font.weight: 600; color: Stil.matt }
                    Rectangle {
                        visible: modelData.kopf === undefined
                        readonly property bool an: w.ort === modelData.id
                        anchors.fill: parent
                        radius: 21
                        color: an ? Qt.rgba(1, 1, 1, .17) : pm.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"
                        Behavior on color { ColorAnimation { duration: Stil.kurz } }
                        Rundbild { visible: !!modelData.bild; x: w.klein ? (parent.width - 26) / 2 : 12; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; radius: 13; quelle: modelData.bild || "" }
                        Bild { visible: !modelData.bild; x: w.klein ? (parent.width - 22) / 2 : 14; anchors.verticalCenter: parent.verticalCenter; n: modelData.n || ""; gr: 22; farbe: modelData.farbe ? modelData.farbe : parent.an ? Stil.akzent : Stil.ink }
                        Wort { id: pz; visible: !w.klein && !!modelData.zahl; anchors { right: parent.right; rightMargin: 14 } height: 42; text: modelData.zahl || ""; font.pixelSize: 13; font.weight: 700; color: Stil.akzent }
                        Wort { visible: !w.klein; x: 48; width: parent.width - 60 - (pz.visible ? pz.implicitWidth + 8 : 0); height: 42; text: modelData.t || ""; font.weight: parent.an ? 700 : 400 }
                        MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: e => { if (e.button === Qt.LeftButton) return w.gehe(modelData.id); const q = pm.mapToItem(null, e.x, e.y); w.rechts_(modelData.id, q.x, q.y); } }
                    }
                }
            }
        }
    }
    Rolle { anchors.fill: leiste; ziel: leiste }
    Rectangle { id: platz; anchors { fill: parent; leftMargin: w.menueBreit + 12 } radius: 22; color: Stil.tief; clip: true }
    Item {
        anchors.fill: parent
        parent: w.contentItem
        z: 80
        Rectangle {
            id: zettel
            property string knopf
            property var f: null
            opacity: 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Stil.lang } }
            Timer { id: ruhe; interval: zettel.knopf ? 6000 : 2600; onTriggered: zettel.opacity = 0 }
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 34 }
            width: zr.width + 40; height: 46; radius: 23; color: Qt.rgba(.10, .11, .14, .97); border.color: Stil.linie
            Row { id: zr; anchors.centerIn: parent; spacing: 14; Wort { id: zt; height: 32; width: Math.min(implicitWidth, w.width - 260) } Knopf { visible: !!zettel.knopf; text: zettel.knopf; hoch: 32; onKlick: { zettel.opacity = 0; zettel.f && zettel.f(); } } }
        }
    }
    Menue { id: menue; z: 97; parent: w.contentItem }
    Frage { id: frage; parent: w.contentItem; onZu: w.tasten() }
    function tasten() {}
    Connections { target: dienst; function onMeldung(text) { w.sag(text); } }
}
