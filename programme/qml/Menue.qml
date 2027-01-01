import QtQuick

// Rechtsklick-Menü: zeig(x, y, [{t, n, k, f, aus, rot, hr, kopf, an, unter}]). an setzt einen Haken, unter öffnet eine zweite Ebene, bleibt lässt das Menü offen (f liefert dann die neue Liste)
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
        const r = e.filter(Boolean);
        l = r.filter((v, i) => !v.hr || i && i < r.length - 1 && !r[i - 1].hr);   // keine Striche am Rand und nicht doppelt
        wo = Qt.point(x, y);
        visible = true;
        roll.geh(0, true);
        auf.restart();
    }
    function nimm(d) {
        if (d.unter) { const alt = l, q = wo; return zeig(q.x, q.y, [{t: d.t, n: "arrow-left", kraeftig: true, f: () => zeig(q.x, q.y, alt)}, {hr: 1}].concat(d.unter)); }
        if (d.bleibt) { l = d.f().filter(Boolean); return; }
        zu();
        d.f && d.f();
    }
    Rectangle {
        id: k
        x: Math.max(8, Math.min(m.wo.x, m.width - width - 8))
        y: Math.max(8, Math.min(m.wo.y, m.height - height - 8))
        width: 286
        height: Math.min(s.height + 16, m.height - 16)
        radius: 22
        color: Qt.rgba(.10, .11, .14, .98)
        border.color: Stil.linie
        ParallelAnimation { id: auf; NumberAnimation { target: k; property: "opacity"; from: 0; to: 1; duration: Stil.kurz } NumberAnimation { target: k; property: "scale"; from: .96; to: 1; duration: Stil.kurz; easing.type: Easing.OutCubic } }
        Flickable {
            id: fl
            anchors { fill: parent; margins: 8 }
            contentHeight: s.height
            interactive: false
            clip: true
            Column {
                id: s
                width: fl.width
                Repeater {
                    model: m.l
                    Item {
                        id: p
                        readonly property bool rd: !!modelData.rot
                        readonly property bool klick: !modelData.hr && !modelData.kopf
                        width: s.width
                        height: modelData.hr ? 11 : modelData.kopf ? 28 : 38
                        Rectangle { visible: !!modelData.hr; x: 12; y: 5; width: parent.width - 24; height: 1; color: Stil.linie }
                        Wort { visible: !!modelData.kopf; x: 12; height: 28; text: modelData.kopf || ""; font.pixelSize: 12; font.weight: 600; color: Stil.matt }
                        Rectangle {
                            visible: p.klick
                            anchors.fill: parent
                            radius: 15
                            color: h.containsMouse && !modelData.aus ? Qt.rgba(1, 1, 1, .11) : "transparent"
                            opacity: modelData.aus ? .4 : 1
                            Bild { x: 12; anchors.verticalCenter: parent.verticalCenter; n: modelData.n || ""; gr: 20; farbe: p.rd ? "#ff7d76" : Stil.ink }
                            Wort { x: 44; width: parent.width - 54 - Math.max(kz.implicitWidth, modelData.an || modelData.unter ? 22 : 0); height: 38; text: modelData.t || ""; color: p.rd ? "#ff7d76" : Stil.ink; font.weight: modelData.kraeftig ? 700 : 400 }
                            Wort { id: kz; anchors { right: parent.right; rightMargin: 12 } height: 38; text: modelData.k || ""; font.pixelSize: 12; color: Stil.matt }
                            Bild { visible: !!modelData.an || !!modelData.unter; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } n: modelData.unter ? "chevron-right" : "check"; gr: 18; farbe: modelData.unter ? Stil.matt : Stil.akzent }
                            MouseArea { id: h; anchors.fill: parent; hoverEnabled: true; enabled: !modelData.aus; onClicked: m.nimm(modelData) }
                        }
                    }
                }
            }
        }
        Rolle { id: roll; anchors.fill: fl; ziel: fl }
    }
}
