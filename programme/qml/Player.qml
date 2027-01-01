import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

Window {
    id: w
    visible: true
    width: 1180
    height: 664
    minimumWidth: 420
    minimumHeight: 240
    color: "black"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: b.film.titel || "Player"
    onClosing: b.merken()

    property size frei: Qt.size(0, 0)
    readonly property bool voll: visibility === Window.FullScreen
    // RAIDPool OS legt große Fenster selbst über die Leiste, für das Programm gelten sie dann als normal
    readonly property bool fuellt: visibility === Window.Maximized || !voll && width > Screen.width * .96
    function merkGr() { if (!voll && !fuellt) frei = Qt.size(w.width, w.height); }
    function klein() { if (visibility !== Window.Maximized) return w.showMaximized(); w.showNormal(); if (frei.width) { w.width = frei.width; w.height = frei.height; } }
    function bildschirm() { if (voll) w.showNormal(); else { merkGr(); w.showFullScreen(); } }
    function fenster() { if (voll) bildschirm(); else if (fuellt) klein(); else { merkGr(); w.showMaximized(); } }
    function zurueck() { if (voll) bildschirm(); else if (fuellt) klein(); }
    function schliessen() { w.close(); }
    function minimieren() { w.showMinimized(); }
    function schieben() { w.startSystemMove(); }
    function oeffne(p) { if (!p) return; const l = b.film.nachbarn(p), i = l.findIndex(x => x.pfad === p); i < 0 ? b.oeffne([{name: "", pfad: p}], 0) : b.oeffne(l, i); }

    Buehne {
        id: b
        anchors.fill: parent
        focus: true
        wirt: w
        Keys.onPressed: e => { if (e.key === Qt.Key_Q || e.key === Qt.Key_W && e.modifiers & Qt.ControlModifier) w.close(); else if (!taste(e)) return; e.accepted = true; }
        Component.onCompleted: { if (mitgegeben.l) return b.oeffne(mitgegeben.l, mitgegeben.i); if (start) return w.oeffne(start); liste = film.nachbarn(filme); tafel = liste.length ? "liste" : ""; }
    }
    DropArea { anchors.fill: parent; onDropped: d => {
        if (!d.hasUrls) return;
        const l = d.urls.map(u => decodeURIComponent(u.toString().replace(/^file:\/\//, "")));
        w.oeffne(l[0]);
        if (l.length > 1) b.reihe(l.slice(1).map(p => ({name: p.split("/").pop().replace(/\.\w{2,4}$/, ""), pfad: p})), false);
    } }
}
