import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// Ein Player für alles: Videos vom Laptop, vom Server, aus Plex und Immich sehen gleich aus und lassen sich gleich bedienen
Window {
    id: w
    property bool an: true
    readonly property bool voll: visibility === Window.FullScreen
    visible: true
    width: 1280
    height: 720
    color: "black"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: f.titel || "Player"
    function zeit(s) { s = Math.max(0, Math.floor(s)); const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, z = n => (n < 10 ? "0" : "") + n; return h ? h + ":" + z(m) + ":" + z(s % 60) : m + ":" + z(s % 60); }
    function zeig() { an = true; ruhe.restart(); }
    function gross() { voll ? w.showNormal() : w.showFullScreen(); }
    Timer { id: ruhe; interval: 2600; running: true; onTriggered: if (!f.pause && !unten.containsMouse) w.an = false }
    Film { id: f; anchors.fill: parent; Component.onCompleted: if (start) lade(start); onFehler: t => { meldung.text = t; w.zeig(); } }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: w.an ? Qt.ArrowCursor : Qt.BlankCursor
        property real x0
        property real y0
        onPositionChanged: m => { w.zeig(); if (pressed && !w.voll && Math.hypot(m.x - x0, m.y - y0) > 8) w.startSystemMove(); }
        onPressed: m => { x0 = m.x; y0 = m.y; }
        onClicked: f.pause = !f.pause
        onDoubleClicked: w.gross()
        onWheel: r => { f.ton = Math.max(0, Math.min(100, f.ton + r.angleDelta.y / 24)); w.zeig(); }
    }
    Wort { id: meldung; anchors.centerIn: parent; font.pixelSize: 18 }
    Rectangle {   // dreht sich nur, wenn wirklich geladen wird
        visible: f.wartet && !meldung.text
        anchors.centerIn: parent
        width: 54; height: 54; radius: 27; color: "transparent"; border { width: 4; color: Stil.linie }
        Rectangle { width: 10; height: 10; radius: 5; x: 22; y: -3; color: Stil.akzent }
        RotationAnimator on rotation { running: f.wartet; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
    }
    Item {
        anchors.fill: parent
        opacity: w.an || f.pause ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutQuad } }
        Rectangle { x: 20; y: 20; height: 40; width: Math.min(titel.implicitWidth + 36, parent.width - 240); radius: 20; color: Qt.rgba(.07, .08, .11, .74); Wort { id: titel; x: 18; width: parent.width - 36; height: 40; text: f.titel; font.weight: 600 } }
        Row { anchors { right: parent.right; top: parent.top; margins: 20 } spacing: 8
            Repeater { model: [["minus", () => w.showMinimized()], [w.voll ? "window-restore" : "window-maximize", () => w.gross()], ["close", () => w.close()]]
                Rectangle { width: 40; height: 40; radius: 20; color: Qt.rgba(.07, .08, .11, .74); Knopf { anchors.fill: parent; leer: true; n: modelData[0]; onKlick: modelData[1]() } } } }
        Rectangle {
            id: tafel
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
            width: Math.min(parent.width - 40, 980)
            height: 108
            radius: 30
            color: Qt.rgba(.07, .08, .11, .78)
            border.color: Qt.rgba(1, 1, 1, .12)
            MouseArea { id: unten; anchors.fill: parent; hoverEnabled: true; onPositionChanged: w.zeig() }
            Item {
                id: bahn
                x: 84; y: 14; width: parent.width - 168; height: 24
                readonly property real da: ziehen.pressed ? Math.max(0, Math.min(1, ziehen.mouseX / width)) : f.dauer ? f.pos / f.dauer : 0
                Rectangle { y: 9; width: parent.width; height: 6; radius: 3; color: Stil.linie }
                Rectangle { y: 9; width: f.dauer ? parent.width * Math.min(1, f.geladen / f.dauer) : 0; height: 6; radius: 3; color: Qt.rgba(1, 1, 1, .2) }
                Rectangle { y: 9; width: parent.width * bahn.da; height: 6; radius: 3; color: Stil.akzent }
                Rectangle { x: parent.width * bahn.da - 8; y: 4; width: 16; height: 16; radius: 8; color: "white"; scale: ziehen.containsMouse || ziehen.pressed ? 1.2 : 1; Behavior on scale { NumberAnimation { duration: Stil.kurz } } }
                MouseArea { id: ziehen; anchors { fill: parent; margins: -6 } hoverEnabled: true; onReleased: f.pos = bahn.da * f.dauer; onPositionChanged: w.zeig() }
            }
            Wort { x: 20; y: 14; height: 24; text: w.zeit(bahn.da * f.dauer); font.pixelSize: 13 }
            Wort { anchors { right: parent.right; rightMargin: 20 } y: 14; height: 24; text: w.zeit(f.dauer); font.pixelSize: 13; color: Stil.matt }
            Row { x: 18; y: 50; spacing: 8
                Knopf { n: f.ton ? "volume-high" : "volume-off"; leer: true; hoch: 42; property real vorher: 100; onKlick: { if (f.ton) { vorher = f.ton; f.ton = 0; } else f.ton = vorher; } }
                Item { width: 96; height: 42; Rectangle { y: 18; width: parent.width; height: 6; radius: 3; color: Stil.linie; Rectangle { width: parent.width * f.ton / 100; height: 6; radius: 3; color: "white" } } MouseArea { anchors.fill: parent; function setz(m) { f.ton = Math.max(0, Math.min(100, m.x)); } onPressed: m => setz(m); onPositionChanged: m => setz(m) } } }
            Row { anchors.horizontalCenter: parent.horizontalCenter; y: 42; spacing: 14
                Knopf { n: "rewind-10"; leer: true; hoch: 46; anchors.verticalCenter: parent.verticalCenter; onKlick: f.springe(-10) }
                Knopf { n: f.pause ? "play" : "pause"; hoch: 56; color: "white"; zeichen: "#10131a"; onKlick: f.pause = !f.pause }
                Knopf { n: "fast-forward-10"; leer: true; hoch: 46; anchors.verticalCenter: parent.verticalCenter; onKlick: f.springe(10) } }
            Row { anchors { right: parent.right; rightMargin: 18 } y: 50; spacing: 8
                Wort { height: 42; text: f.technik; font.pixelSize: 12; color: Stil.matt; visible: tafel.width > 820 }
                Knopf { n: w.voll ? "fullscreen-exit" : "fullscreen"; leer: true; hoch: 42; onKlick: w.gross() } }
        }
    }
    Shortcut { sequence: "Space"; onActivated: { f.pause = !f.pause; w.zeig(); } }
    Shortcut { sequence: "Left"; onActivated: { f.springe(-10); w.zeig(); } }
    Shortcut { sequence: "Right"; onActivated: { f.springe(10); w.zeig(); } }
    Shortcut { sequence: "F"; onActivated: w.gross() }
    Shortcut { sequence: "Escape"; onActivated: w.voll ? w.showNormal() : w.close() }
}
