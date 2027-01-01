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
    readonly property bool pflege: !!haupt && !!haupt.darf && !!d && !!d.rk
    readonly property bool liste: art === "collection" || art === "playlist"
    readonly property bool gewaehlt: pflege && !!haupt.auswahl[d.rk]
    readonly property bool waehlt: pflege && haupt.gewaehlt > 0
    readonly property bool drauf: m.containsMouse || sp.containsMouse || ecken.hovered
    function adresse(key, g) { return key ? dienst.adresse("x/bild", {art: "plex", key, size: g}) : ""; }
    Item {
        id: k
        width: parent.width; height: p.bildH
        scale: p.gewaehlt ? .95 : m.pressed ? .97 : p.drauf ? 1.025 : 1
        Behavior on scale { NumberAnimation { duration: Stil.kurz; easing.type: Easing.OutQuad } }
        Rundbild { anchors.fill: parent; radius: p.art === "artist" ? width / 2 : 16; quelle: p.d ? p.adresse(p.form === "breit" ? p.d.still || p.d.art || p.d.th : p.d.th, p.width > 210 ? 640 : 320) : ""; ersatz: p.art === "episode" || p.art === "movie" ? "movie-open" : p.form === "quadrat" ? "music-note" : "movie-open-outline" }
        Rectangle { anchors.fill: parent; radius: p.art === "artist" ? width / 2 : 16; color: Qt.rgba(0, 0, 0, .35); opacity: p.drauf ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Stil.kurz } } }
        Rectangle { visible: p.gewaehlt; anchors.fill: parent; radius: 16; color: "transparent"; border.width: 3; border.color: Stil.akzent }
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
        onClicked: e => { const q = m.mapToItem(null, e.x, e.y); e.button === Qt.RightButton ? p.haupt.menueTitel(p.d, q.x, q.y) : p.pflege && !p.liste && (p.waehlt || e.modifiers & Qt.ControlModifier) ? p.haupt.waehle(p.d) : p.haupt.oeffne(p.d); }
    }
    Rectangle {
        visible: !!p.d && !!p.d.rk && !["artist", "collection"].includes(p.art) && !p.waehlt
        opacity: p.drauf ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Stil.kurz } }
        x: (p.width - width) / 2; y: (p.bildH - height) / 2
        width: 54; height: 54; radius: 27
        color: sp.containsMouse ? Stil.akzent : Qt.rgba(1, 1, 1, .92)
        Bild { anchors.centerIn: parent; n: "play"; gr: 32; farbe: Stil.aufAkzent }
        MouseArea { id: sp; anchors.fill: parent; hoverEnabled: true; onClicked: p.haupt.spiele(p.d) }
    }
    Item {   // Auswählen, Bearbeiten und Mehr, wie auf der Startseite
        visible: p.pflege && p.width > 120
        opacity: p.drauf || p.waehlt ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Stil.kurz } }
        width: p.width; height: p.bildH
        HoverHandler { id: ecken }
        component Ecke: Rectangle { id: ec; property string n; signal klick(real x, real y); width: 34; height: 34; radius: 17; color: ecm.containsMouse ? Stil.akzent : Qt.rgba(0, 0, 0, .62); Bild { anchors.centerIn: parent; n: ec.n; gr: 20; farbe: ecm.containsMouse ? Stil.aufAkzent : "white" } MouseArea { id: ecm; anchors.fill: parent; hoverEnabled: true; onClicked: { const q = ec.mapToItem(null, 0, 38); ec.klick(q.x, q.y); } } }
        Rectangle { visible: !p.liste; x: 8; y: 8; width: 28; height: 28; radius: 14; color: p.gewaehlt ? Stil.akzent : Qt.rgba(0, 0, 0, .5); border.width: 2; border.color: p.gewaehlt ? Stil.akzent : "white"; Bild { visible: p.gewaehlt; anchors.centerIn: parent; n: "check"; gr: 18; farbe: Stil.aufAkzent } MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: p.haupt.waehle(p.d) } }
        Ecke { visible: !p.waehlt; x: 8; y: p.bildH - 42; n: "pencil"; onKlick: p.haupt.werk.bearbeite(p.d, "main") }
        Ecke { visible: !p.waehlt; x: p.width - 42; y: p.bildH - 42; n: "dots-vertical"; onKlick: (x, y) => p.haupt.menueTitel(p.d, x, y) }
    }
}
