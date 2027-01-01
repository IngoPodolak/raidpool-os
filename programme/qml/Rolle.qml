import QtQuick

// Rollen mit Rad, Berührung und Balken. Die Maus bleibt frei für Auswahl und Ziehen
Item {
    id: r
    property Flickable ziel
    readonly property real weit: ziel ? Math.max(0, ziel.contentHeight - ziel.height) : 0
    property real soll: 0
    function geh(y, sofort) { soll = Math.max(0, Math.min(weit, y)); if (sofort) { lauf.stop(); ziel.contentY = ziel.originY + soll; } else { lauf.to = ziel.originY + soll; lauf.restart(); } }
    function rolle(d, sofort) { if (!lauf.running) soll = ziel.contentY - ziel.originY; geh(soll + d, sofort); }
    NumberAnimation { id: lauf; target: r.ziel; property: "contentY"; duration: 170; easing.type: Easing.OutCubic }
    WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: e => e.pixelDelta.y ? r.rolle(-e.pixelDelta.y, true) : r.rolle(-e.angleDelta.y * .9, false) }
    DragHandler { target: null; acceptedDevices: PointerDevice.TouchScreen; property real y0; onActiveChanged: if (active) y0 = r.ziel.contentY - r.ziel.originY; onTranslationChanged: if (active) r.geh(y0 - translation.y, true) }
    Rectangle {
        visible: r.weit > 1
        anchors.right: parent.right
        width: bm.containsMouse || bm.pressed ? 10 : 6
        radius: width / 2
        height: Math.max(36, r.height * r.height / (r.weit + r.height))
        y: r.weit ? (r.height - height) * Math.min(1, Math.max(0, (r.ziel.contentY - r.ziel.originY) / r.weit)) : 0
        color: Qt.rgba(1, 1, 1, bm.containsMouse || bm.pressed ? .4 : .2)
        MouseArea { id: bm; anchors { fill: parent; leftMargin: -6 } hoverEnabled: true; property real g; onPressed: m => g = m.y; onPositionChanged: m => { if (pressed) r.geh((parent.y + m.y - g) / (r.height - parent.height) * r.weit, true); } }
    }
}
