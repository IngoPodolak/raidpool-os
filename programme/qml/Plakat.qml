import QtQuick
import "."

// Ein Titel aus Plex als Kachel: Plakat, Standbild oder Cover, darunter Name und Angaben
Item {
    id: p
    property var d: null
    property var haupt
    readonly property string art: d ? d.kind || "" : ""
    property string form: ["album", "artist", "track", "playlist"].includes(art) ? "quadrat" : art === "episode" ? "breit" : "hoch"
    property real bildH: height - 50
    function adresse(key, g) { return key ? dienst.adresse("x/bild", {art: "plex", key, size: g}) : ""; }
    Item {
        id: k
        width: parent.width; height: p.bildH
        scale: m.pressed ? .97 : m.containsMouse ? 1.025 : 1
        Behavior on scale { NumberAnimation { duration: Stil.kurz; easing.type: Easing.OutQuad } }
        Rundbild { anchors.fill: parent; radius: p.art === "artist" ? width / 2 : 16; quelle: p.d ? p.adresse(p.form === "breit" ? p.d.still || p.d.art || p.d.th : p.d.th, p.width > 210 ? 640 : 320) : ""; ersatz: p.art === "episode" || p.art === "movie" ? "movie-open" : p.form === "quadrat" ? "music-note" : "movie-open-outline" }
        Rectangle { anchors.fill: parent; radius: p.art === "artist" ? width / 2 : 16; color: Qt.rgba(0, 0, 0, .35); opacity: m.containsMouse || sp.containsMouse ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Stil.kurz } } }
        Rectangle { visible: !!p.d && p.d.off > 0 && p.d.dur > 0 && !p.d.seen; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 10 } height: 5; radius: 3; color: Qt.rgba(1, 1, 1, .35); Rectangle { height: 5; radius: 3; color: Stil.akzent; width: parent.width * Math.min(1, p.d ? p.d.off / Math.max(1, p.d.dur) : 0) } }
        Rectangle { visible: !!p.d && (!!p.d.seen || p.d.left > 0) && p.form !== "quadrat"; anchors { right: parent.right; top: parent.top; margins: 8 } height: 24; width: Math.max(24, lt.implicitWidth + 14); radius: 12; color: p.d && p.d.seen ? Qt.rgba(0, 0, 0, .6) : Stil.akzent; Bild { visible: !!p.d && !!p.d.seen; anchors.centerIn: parent; n: "check"; gr: 16; farbe: "#5fd08a" } Wort { id: lt; anchors.centerIn: parent; text: p.d && !p.d.seen && p.d.left || ""; font.pixelSize: 12; font.weight: 700; color: Stil.aufAkzent } }
    }
    Column {
        y: p.bildH + 7; width: parent.width
        Wort { width: parent.width; height: 21; text: !p.d ? "" : p.art === "episode" ? p.d.show || p.d.t : p.d.t; font.pixelSize: 14; font.weight: 600; horizontalAlignment: p.art === "artist" ? Text.AlignHCenter : Text.AlignLeft }
        Wort { width: parent.width; height: 19; text: !p.d ? "" : p.art === "episode" ? "S" + p.d.s + " E" + p.d.e + " · " + p.d.t : p.art === "collection" || p.art === "playlist" ? (p.d.n || 0) + " Titel" : p.d.by || p.d.y || ""; font.pixelSize: 12; color: Stil.matt }
    }
    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        enabled: !!p.d
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: e => { const q = m.mapToItem(null, e.x, e.y); e.button === Qt.RightButton ? p.haupt.menueTitel(p.d, q.x, q.y) : p.haupt.oeffne(p.d); }
    }
    Rectangle {
        visible: !["artist", "collection"].includes(p.art)
        opacity: m.containsMouse || sp.containsMouse ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Stil.kurz } }
        x: (p.width - width) / 2; y: (p.bildH - height) / 2
        width: 54; height: 54; radius: 27
        color: sp.containsMouse ? Stil.akzent : Qt.rgba(1, 1, 1, .92)
        Bild { anchors.centerIn: parent; n: "play"; gr: 32; farbe: Stil.aufAkzent }
        MouseArea { id: sp; anchors.fill: parent; hoverEnabled: true; onClicked: p.haupt.spiele(p.d) }
    }
}
