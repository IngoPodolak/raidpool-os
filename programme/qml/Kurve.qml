import QtQuick
import "."

// Karte mit großem Wert und Verlauf der letzten Minuten
Rectangle {
    id: k
    property string n
    property string t
    property string wert
    property string s
    property color farbe: Stil.akzent
    property var l: []                              // Werte, der neueste zuletzt
    property real bis: 0                            // oberes Ende, 0: nach dem größten Wert
    readonly property int anzahl: 60
    height: 168; radius: 24; color: Stil.flaeche; clip: true
    onLChanged: c.requestPaint()
    Row { x: 18; y: 14; spacing: 9; Bild { n: k.n; gr: 20; farbe: k.farbe; anchors.verticalCenter: parent.verticalCenter } Wort { text: k.t; font.weight: 600; font.pixelSize: 14; color: Stil.matt } }
    Wort { x: 18; y: 40; width: parent.width - 36; text: k.wert; font.pixelSize: 30; font.weight: 700 }
    Wort { x: 18; y: 78; width: parent.width - 36; text: k.s; font.pixelSize: 13; color: Stil.matt }
    Canvas {
        id: c
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 64
        onWidthChanged: requestPaint()
        onPaint: {
            const g = getContext("2d"), l = k.l, W = width, H = height; g.reset(); if (l.length < 2) return;
            const m = k.bis || Math.max(1, Math.max.apply(null, l)) * 1.15, x = i => W - (l.length - 1 - i) * W / (k.anzahl - 1), y = v => H - 3 - Math.min(1, v / m) * (H - 8);
            g.beginPath(); g.moveTo(x(0), y(l[0]));
            for (let i = 1; i < l.length; i++) { const a = (x(i - 1) + x(i)) / 2; g.bezierCurveTo(a, y(l[i - 1]), a, y(l[i]), x(i), y(l[i])); }
            g.strokeStyle = k.farbe; g.lineWidth = 2; g.stroke(); g.lineTo(W, H); g.lineTo(x(0), H); g.closePath();
            const v = g.createLinearGradient(0, 0, 0, H); v.addColorStop(0, Qt.rgba(k.farbe.r, k.farbe.g, k.farbe.b, .42)); v.addColorStop(1, Qt.rgba(k.farbe.r, k.farbe.g, k.farbe.b, .03)); g.fillStyle = v; g.fill();
        }
    }
}
