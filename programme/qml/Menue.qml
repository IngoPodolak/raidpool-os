import QtQuick

// Rechtsklick-Menü: zeig(x, y, [{t, n, k, f, aus, rot, hr}])
MouseArea {
    id: m
    property var l: []
    property point wo
    visible: false
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    z: 90
    onPressed: e => { zu(); e.accepted = e.button !== Qt.RightButton; }   // ein Rechtsklick daneben öffnet gleich das nächste Menü
    onWheel: {}
    function zu() { visible = false; l = []; }
    function zeig(x, y, e) {
        l = e.filter(Boolean);
        wo = Qt.point(x, y);
        visible = true;
        auf.restart();
    }
    Rectangle {
        id: k
        x: Math.max(8, Math.min(m.wo.x, m.width - width - 8))
        y: Math.max(8, Math.min(m.wo.y, m.height - height - 8))
        width: 270
        height: s.height + 16
        radius: 22
        color: Qt.rgba(.10, .11, .14, .98)
        border.color: Stil.linie
        ParallelAnimation { id: auf; NumberAnimation { target: k; property: "opacity"; from: 0; to: 1; duration: Stil.kurz } NumberAnimation { target: k; property: "scale"; from: .96; to: 1; duration: Stil.kurz; easing.type: Easing.OutCubic } }
        Column {
            id: s
            x: 8; y: 8; width: parent.width - 16
            Repeater {
                model: m.l
                Item {
                    width: s.width
                    height: modelData.hr ? 11 : 38
                    Rectangle { visible: !!modelData.hr; x: 12; y: 5; width: parent.width - 24; height: 1; color: Stil.linie }
                    Rectangle {
                        visible: !modelData.hr
                        anchors.fill: parent
                        radius: 15
                        color: h.containsMouse && !modelData.aus ? Qt.rgba(1, 1, 1, .11) : "transparent"
                        opacity: modelData.aus ? .4 : 1
                        Bild { x: 12; anchors.verticalCenter: parent.verticalCenter; n: modelData.n || ""; gr: 20; farbe: modelData.rot ? "#ff7d76" : Stil.ink }
                        Wort { x: 44; width: parent.width - 54 - kz.implicitWidth; height: 38; text: modelData.t || ""; color: modelData.rot ? "#ff7d76" : Stil.ink }
                        Wort { id: kz; anchors { right: parent.right; rightMargin: 12 } height: 38; text: modelData.k || ""; font.pixelSize: 12; color: Stil.matt }
                        MouseArea { id: h; anchors.fill: parent; hoverEnabled: true; enabled: !modelData.aus; onClicked: { const f = modelData.f; m.zu(); f && f(); } }
                    }
                }
            }
        }
    }
}
