import QtQuick
import "."

// Eine Reihe mit Überschrift, die seitlich blättert
Item {
    id: r
    property string t
    property var dinge: []
    property var haupt
    property var mehr: null          // Klick auf die Überschrift
    readonly property string form: dinge.length && dinge.every(x => x.kind === "episode") ? "breit" : dinge.length && ["album", "artist", "track", "playlist"].includes(dinge[0].kind) ? "quadrat" : "hoch"
    readonly property real bildH: form === "breit" ? 158 : form === "quadrat" ? 160 : 234
    visible: dinge.length > 0
    height: visible ? 42 + bildH + 56 : 0
    width: parent ? parent.width : 0
    Wort { id: kt; x: 4; height: 36; text: r.t; font.pixelSize: 18; font.weight: 700 }
    Bild { visible: !!r.mehr; anchors { left: kt.right; leftMargin: 4; verticalCenter: kt.verticalCenter } n: "chevron-right"; gr: 22; farbe: Stil.matt }
    MouseArea { enabled: !!r.mehr; width: kt.width + 30; height: 36; cursorShape: r.mehr ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: r.mehr() }
    HoverHandler { id: hh }
    ListView {
        id: l
        y: 42
        width: parent.width; height: r.bildH + 54
        orientation: ListView.Horizontal
        interactive: false
        spacing: 14
        cacheBuffer: 500
        model: r.dinge
        // Platz für die Vergrößerung unter der Maus
        leftMargin: 4; rightMargin: 4
        delegate: Plakat { d: modelData; form: r.form; haupt: r.haupt; height: l.height; bildH: r.bildH; width: r.form === "breit" ? 280 : r.form === "quadrat" ? 160 : 156 }
        function geh(n) { const weit = Math.max(0, contentWidth - width); lauf.to = originX + Math.max(-4, Math.min(weit + 4, contentX - originX + n * width * .85)); lauf.restart(); }
        NumberAnimation { id: lauf; target: l; property: "contentX"; duration: 320; easing.type: Easing.OutCubic }
        WheelHandler { orientation: Qt.Horizontal; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: e => { const weit = Math.max(0, l.contentWidth - l.width); l.contentX = l.originX + Math.max(-4, Math.min(weit + 4, l.contentX - l.originX - (e.pixelDelta.x || e.angleDelta.x))); } }
    }
    Repeater {
        model: [-1, 1]
        Rectangle {
            visible: hh.hovered && (modelData < 0 ? l.contentX - l.originX > 4 : l.contentX - l.originX + l.width < l.contentWidth - 4)
            x: modelData < 0 ? 6 : r.width - width - 6
            y: 42 + r.bildH / 2 - 21
            width: 42; height: 42; radius: 21; color: Qt.rgba(.10, .11, .14, .94); border.color: Stil.linie
            Knopf { anchors.fill: parent; leer: true; n: modelData < 0 ? "chevron-left" : "chevron-right"; onKlick: l.geh(modelData) }
        }
    }
}
