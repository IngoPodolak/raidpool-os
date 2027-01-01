import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// Ein Dokument in einem eigenen Fenster, wenn es aus einem anderen Programm heraus geöffnet wird
Fenster {
    id: w
    readonly property bool allein: true
    property var ersatz: ""
    zeichen: "file-document"
    farbe: "#5aa2ff"
    kopf: "Dokumente"
    unter: an.d ? an.d.name : ""
    title: an.d ? an.d.name : "Dokumente"
    width: 1120
    height: 860
    nurInhalt: an.voll
    function tasten() { w.close(); }
    function sag(t) { zt.text = t; zettel.opacity = 1; ruhe.restart(); }
    function ausVoll() { ersatz ? showMaximized() : showNormal(); }
    function inVoll() { ersatz = visibility === Window.Maximized; showFullScreen(); }
    function extern(d, app) { dienst.tu("x/oeffnen", {cmd: "open", app: app || "", root: d.root, path: d.path, name: d.name, size: Math.max(0, d.groesse)}, (r, e) => { if (e) sag(e); }); }
    property bool begonnen: false
    function beginn() {
        if (begonnen || !dienst.da || !start) return;
        begonnen = true;
        dienst.frage("x/wo", {pfad: start}, (r, e) => {
            if (e || !r.wahl) return sag(e || "Diese Datei gibt es nicht");
            const n = r.wahl, p = (r.path ? r.path + "/" : "") + n, d = {root: r.root, path: p, name: n, echt: start, groesse: 0, zeit: 0, art: Stil.bild(n) ? "image" : "document"};
            an.zeig(Stil.bild(n) ? "image" : Stil.dokument(n) ? "doc" : "text", [d], 0);
        });
    }
    Component.onCompleted: beginn()
    Connections { target: dienst; function onStand() { w.beginn(); } }
    onClosing: c => { if (an.schreibt && an.ungesichert) { c.accepted = false; an.schliessen(); } }
    darueber: [
        Ansicht { id: an; haupt: w; x: voll ? 0 : 22; y: voll ? 0 : 78; width: w.width - 2 * x; height: w.height - y - (voll ? 0 : 22) },
        Rectangle { id: zettel; z: 80; opacity: 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Stil.lang } } Timer { id: ruhe; interval: 2600; onTriggered: zettel.opacity = 0 } anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 34 } width: zt.implicitWidth + 40; height: 46; radius: 23; color: Qt.rgba(.10, .11, .14, .97); border.color: Stil.linie; Wort { id: zt; anchors.centerIn: parent } }
    ]
}
