import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// Schlicht im Aussehen, alles Weitere liegt hinter Zahnrad und Liste. Tasten, Symbole und beide Vollbilder wie in YouTube auf der Startseite
Window {
    id: w
    property bool an: true
    property var liste: []
    property string tafel: ""   // "", "mehr" oder "liste"
    property bool gross: false
    property string hinweis
    readonly property bool voll: visibility === Window.FullScreen
    // RAIDPool OS legt große Fenster selbst über die Leiste, für das Programm gelten sie dann als normal
    readonly property bool fuellt: visibility === Window.Maximized || !voll && width > Screen.width * .96
    readonly property int stelle: liste.findIndex(x => x.pfad === f.quelle)
    readonly property bool da: an || f.pause || f.ende || tafel || !f.quelle
    readonly property var unterTitel: f.spuren.filter(s => s.art === "sub")
    readonly property var ton: f.spuren.filter(s => s.art === "audio")
    readonly property bool untAn: unterTitel.some(s => s.an)
    visible: true
    width: 1180
    height: 664
    minimumWidth: 420
    minimumHeight: 240
    color: "black"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: f.titel || "Player"
    onDaChanged: f.platz(da && f.quelle ? 150 / height : 0)   // Untertitel rutschen über die Leiste
    onClosing: f.merken()

    function zeit(s) { s = Math.max(0, Math.floor(s || 0)); const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, z = n => (n < 10 ? "0" : "") + n; return h ? h + ":" + z(m) + ":" + z(s % 60) : m + ":" + z(s % 60); }
    function zeig() { an = true; ruhe.restart(); }
    function sag(t) { hinweis = t; zettel.restart(); }
    function spiel() { if (!f.quelle) return; if (f.ende) { f.pos = 0; f.pause = false; } else f.pause = !f.pause; zeig(); }
    function oeffne(p) { if (!p) return; f.merken(); meldung.text = ""; f.lade(p); f.pause = false; liste = f.nachbarn(p); }
    function weiter(n) { const x = liste[stelle + n]; if (stelle >= 0 && x) oeffne(x.pfad); return !!x; }
    // Unter Wayland bestimmt das Programm seine Größe nach dem Verkleinern selbst
    property size frei: Qt.size(0, 0)
    function merkGr() { if (!voll && !fuellt) frei = Qt.size(w.width, w.height); }
    function klein() { if (visibility !== Window.Maximized) return w.showMaximized(); w.showNormal(); if (frei.width) { w.width = frei.width; w.height = frei.height; } }
    function bildschirm() { if (voll) { w.showNormal(); } else { merkGr(); w.showFullScreen(); } }
    function fenster() { if (voll) bildschirm(); else if (fuellt) klein(); else { merkGr(); w.showMaximized(); } }
    function lauter(d) { f.stumm = false; f.ton = Math.max(0, Math.min(100, f.ton + d)); sag("Lautstärke " + Math.round(Math.max(0, Math.min(100, f.ton + d))) + " %"); zeig(); }
    function unt() { if (!unterTitel.length) return sag("Keine Untertitel dabei"); f.spur("sub", untAn ? 0 : unterTitel[0].id); sag(untAn ? "Untertitel aus" : "Untertitel an"); }
    function sprache(s) { const n = {de: "Deutsch", ger: "Deutsch", deu: "Deutsch", en: "Englisch", eng: "Englisch", fr: "Französisch", fre: "Französisch", fra: "Französisch", es: "Spanisch", spa: "Spanisch", it: "Italienisch", ita: "Italienisch", tr: "Türkisch", tur: "Türkisch", pl: "Polnisch", pol: "Polnisch", ja: "Japanisch", jpn: "Japanisch"}[s.sprache] || s.sprache; return [n, s.name].filter(Boolean).join(" · ") || "Spur " + s.id; }

    Timer { id: ruhe; interval: 2600; running: true; onTriggered: if (!unten.hovered && !ziehen.pressed) w.an = false; else restart() }
    Timer { id: zettel; interval: 1600; onTriggered: w.hinweis = "" }
    Film {
        id: f
        anchors.fill: parent
        Component.onCompleted: start ? w.oeffne(start) : (w.liste = nachbarn(filme), w.tafel = w.liste.length ? "liste" : "")
        onFehler: t => { meldung.text = t; w.zeig(); }
        onEndeChanged: if (ende && !wiederholen) { if (w.stelle >= 0 && w.stelle < w.liste.length - 1) w.weiter(1); else w.zeig(); }
    }
    MouseArea {
        id: flaeche
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: w.da ? Qt.ArrowCursor : Qt.BlankCursor
        property point p0
        property bool zog
        onPositionChanged: m => { w.zeig(); if (pressed && !w.voll && !zog && Math.hypot(m.x - p0.x, m.y - p0.y) > 8) { zog = true; w.startSystemMove(); } }
        onPressed: m => { p0 = Qt.point(m.x, m.y); zog = false; }
        onClicked: { if (w.tafel && f.quelle) w.tafel = ""; else if (!zog) klick.restart(); }
        onDoubleClicked: { klick.stop(); w.bildschirm(); }
        onWheel: r => w.lauter(r.angleDelta.y > 0 ? 5 : -5)
        Timer { id: klick; interval: 190; onTriggered: w.spiel() }   // sonst hielte ein Doppelklick das Video kurz an
    }
    DropArea { anchors.fill: parent; onDropped: d => { if (d.hasUrls) w.oeffne(decodeURIComponent(d.urls[0].toString().replace(/^file:\/\//, ""))); } }

    Wort { id: meldung; anchors.centerIn: parent; font.pixelSize: 18 }
    Column {
        visible: !f.quelle
        anchors.centerIn: parent
        spacing: 12
        Bild { n: "movie-open-outline"; gr: 54; farbe: Stil.matt; anchors.horizontalCenter: parent.horizontalCenter }
        Wort { text: "Video hierher ziehen"; color: Stil.matt; anchors.horizontalCenter: parent.horizontalCenter }
    }
    Row {   // drei Punkte, solange wirklich geladen wird
        visible: f.wartet && !!f.quelle && !meldung.text
        anchors.centerIn: parent
        spacing: 12
        Repeater { model: 3; Rectangle { width: 13; height: 13; radius: 7; color: "white"; SequentialAnimation on opacity { running: f.wartet; loops: Animation.Infinite; PauseAnimation { duration: index * 140 } NumberAnimation { from: .3; to: 1; duration: 280 } NumberAnimation { to: .3; duration: 280 } PauseAnimation { duration: (2 - index) * 140 } } } }
    }
    Rectangle {
        visible: !!w.hinweis
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * .14
        width: hw.implicitWidth + 40; height: 40; radius: 20; color: Qt.rgba(.07, .08, .11, .86)
        Wort { id: hw; anchors.centerIn: parent; text: w.hinweis; font.weight: 600 }
    }

    Item {
        id: alles
        anchors.fill: parent
        opacity: w.da ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutQuad } }
        Rectangle {
            visible: !!f.quelle
            x: 20; y: 20; height: 40; width: Math.min(titel.implicitWidth + 36, parent.width - 220); radius: 20; color: Qt.rgba(.07, .08, .11, .74)
            Wort { id: titel; x: 18; width: parent.width - 36; height: 40; text: f.titel.replace(/\.\w{2,4}$/, ""); font.weight: 600 }
        }
        Row {
            anchors { right: parent.right; top: parent.top; margins: 20 }
            spacing: 8
            Repeater {
                model: [["minus", () => w.showMinimized()], [w.fuellt ? "window-restore" : "window-maximize", () => w.fenster()], ["close", () => w.close()]]
                Rectangle { visible: !w.voll || index !== 1; width: 40; height: 40; radius: 20; color: Qt.rgba(.07, .08, .11, .74); Knopf { anchors.fill: parent; leer: true; n: modelData[0]; onKlick: modelData[1]() } }
            }
        }

        // ---------- Leiste
        Rectangle {
            id: leiste
            visible: !!f.quelle
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 22 }
            width: Math.min(parent.width - 40, 940)
            height: 104
            radius: 32
            color: Qt.rgba(.07, .08, .11, .8)
            readonly property bool eng: width < 620
            HoverHandler { id: unten }
            MouseArea { anchors.fill: parent; hoverEnabled: true; onPositionChanged: w.zeig(); onWheel: r => w.lauter(r.angleDelta.y > 0 ? 5 : -5) }
            Item {
                id: bahn
                x: 84; y: 14; width: parent.width - 168; height: 24
                readonly property real wo: Math.max(0, Math.min(1, ziehen.mouseX / width))
                readonly property real jetzt: ziehen.pressed ? wo : f.dauer ? Math.min(1, f.pos / f.dauer) : 0
                readonly property bool heiss: ziehen.containsMouse || ziehen.pressed
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: bahn.heiss ? 8 : 5; radius: 4; color: Stil.linie }
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: f.dauer ? parent.width * Math.min(1, f.geladen / f.dauer) : 0; height: bahn.heiss ? 8 : 5; radius: 4; color: Qt.rgba(1, 1, 1, .2) }
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width * bahn.jetzt; height: bahn.heiss ? 8 : 5; radius: 4; color: Stil.akzent }
                Rectangle { x: parent.width * bahn.jetzt - 8; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: "white"; scale: bahn.heiss ? 1.15 : .8; Behavior on scale { NumberAnimation { duration: Stil.kurz } } }
                Rectangle { visible: bahn.heiss && f.dauer > 0; x: parent.width * bahn.wo - width / 2; y: -44; width: 74; height: 30; radius: 15; color: Qt.rgba(.07, .08, .11, .95); Wort { anchors.centerIn: parent; text: w.zeit(bahn.wo * f.dauer); font.pixelSize: 14; font.weight: 600 } }
                MouseArea { id: ziehen; anchors { fill: parent; topMargin: -4; bottomMargin: -4 } hoverEnabled: true; onPositionChanged: w.zeig(); onReleased: { f.pos = bahn.wo * f.dauer; w.zeig(); } }
            }
            Wort { x: 22; y: 14; height: 24; text: w.zeit(bahn.jetzt * f.dauer); font.pixelSize: 13; font.weight: 600 }
            Wort { anchors { right: parent.right; rightMargin: 22 } y: 14; height: 24; text: w.zeit(f.dauer); font.pixelSize: 13; color: Stil.matt }
            Row {
                x: 16; y: 48; spacing: 6
                Knopf { n: f.stumm || !f.ton ? "volume-off" : "volume-high"; leer: true; hoch: 42; onKlick: f.stumm = !f.stumm }
                Item {
                    visible: !leiste.eng
                    width: 92; height: 42
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 5; radius: 3; color: Stil.linie; Rectangle { width: f.stumm ? 0 : parent.width * f.ton / 100; height: 5; radius: 3; color: "white" } }
                    Rectangle { x: (f.stumm ? 0 : parent.width * f.ton / 100) - 6; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: "white" }
                    MouseArea { anchors.fill: parent; function setz(m) { f.stumm = false; f.ton = Math.max(0, Math.min(100, m.x / width * 100)); } onPressed: m => setz(m); onPositionChanged: m => setz(m) }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 41; spacing: 12
                Knopf { n: "rewind-10"; leer: true; hoch: 44; anchors.verticalCenter: parent.verticalCenter; onKlick: f.springe(-10) }
                Rectangle { width: 54; height: 54; radius: 27; color: "white"; scale: mp.pressed ? .94 : 1; Bild { anchors.centerIn: parent; gr: 30; farbe: "#10131a"; n: f.ende ? "replay" : f.pause ? "play" : "pause" } MouseArea { id: mp; anchors.fill: parent; onClicked: w.spiel() } }
                Knopf { n: "fast-forward-10"; leer: true; hoch: 44; anchors.verticalCenter: parent.verticalCenter; onKlick: f.springe(10) }
            }
            Row {
                anchors { right: parent.right; rightMargin: 16 }
                y: 48; spacing: 2
                Knopf { visible: !leiste.eng && w.stelle >= 0 && w.stelle < w.liste.length - 1; n: "skip-next"; leer: true; hoch: 42; onKlick: w.weiter(1) }
                Knopf { visible: !leiste.eng && w.unterTitel.length > 0; n: w.untAn ? "closed-caption" : "closed-caption-outline"; leer: true; hoch: 42; onKlick: w.unt() }
                Knopf { n: "cog-outline"; leer: w.tafel !== "mehr"; hoch: 42; onKlick: w.tafel = w.tafel === "mehr" ? "" : "mehr" }
                Knopf { visible: !leiste.eng; n: w.fuellt ? "arrow-collapse-all" : "fit-to-page-outline"; leer: true; hoch: 42; onKlick: w.fenster() }
                Knopf { n: w.voll ? "fullscreen-exit" : "fullscreen"; leer: true; hoch: 42; onKlick: w.bildschirm() }
            }
        }
    }

    // ---------- Zahnrad: Spuren, Tempo, Wiederholen
    Rectangle {
        visible: opacity > 0
        opacity: w.tafel === "mehr" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Stil.kurz } }
        x: leiste.x + leiste.width - width
        y: leiste.y - height - 10
        width: 300
        height: Math.min(spalte.height + 24, leiste.y - 90)
        radius: 26
        color: Qt.rgba(.07, .08, .11, .95)
        border.color: Qt.rgba(1, 1, 1, .1)
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: {} }
        Flickable {
            anchors { fill: parent; margins: 12 }
            contentHeight: spalte.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: spalte
                width: parent.width
                spacing: 2
                component Zeile: Rectangle {
                    property string text
                    property bool da
                    signal klick
                    width: spalte.width; height: 36; radius: 18
                    color: mz.containsMouse ? Qt.rgba(1, 1, 1, .1) : "transparent"
                    Bild { visible: parent.da; x: 10; anchors.verticalCenter: parent.verticalCenter; n: "check"; gr: 18; farbe: Stil.akzent }
                    Wort { x: 38; width: parent.width - 48; height: 36; text: parent.text; font.pixelSize: 14; font.weight: parent.da ? 600 : 400 }
                    MouseArea { id: mz; anchors.fill: parent; hoverEnabled: true; onClicked: parent.klick() }
                }
                component Titel: Wort { width: spalte.width; height: 30; leftPadding: 12; font.pixelSize: 12; color: Stil.matt }
                Titel { visible: w.unterTitel.length > 0; text: "Untertitel" }
                Zeile { visible: w.unterTitel.length > 0; text: "Aus"; da: !w.untAn; onKlick: f.spur("sub", 0) }
                Repeater { model: w.unterTitel; Zeile { text: w.sprache(modelData); da: modelData.an; onKlick: f.spur("sub", modelData.id) } }
                Titel { visible: w.ton.length > 1; text: "Tonspur" }
                Repeater { model: w.ton.length > 1 ? w.ton : []; Zeile { text: w.sprache(modelData); da: modelData.an; onKlick: f.spur("audio", modelData.id) } }
                Titel { text: "Tempo" }
                Row {
                    x: 6; spacing: 4
                    Repeater { model: [.75, 1, 1.25, 1.5, 2]; Knopf { hoch: 32; implicitWidth: 49; text: String(modelData).replace(".", ","); an: Math.abs(f.tempo - modelData) < .01; onKlick: f.tempo = modelData } }
                }
                Item { width: 1; height: 8 }
                Zeile { text: "Wiederholen"; da: f.wiederholen; onKlick: f.wiederholen = !f.wiederholen }
                Zeile { visible: w.liste.length > 1; text: "Videos in diesem Ordner"; onKlick: w.tafel = "liste" }
                Titel { text: f.technik }
            }
        }
    }
    // ---------- Liste: die übrigen Videos im Ordner, sonst eingeklappt
    Rectangle {
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right; topMargin: 72; bottomMargin: f.quelle ? 138 : 20; rightMargin: w.tafel === "liste" ? 20 : -width - 10 }
        Behavior on anchors.rightMargin { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutCubic } }
        width: Math.min(340, parent.width - 40)
        radius: 26
        color: Qt.rgba(.07, .08, .11, .93)
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: {} }
        ListView {
            anchors { fill: parent; margins: 10 }
            clip: true
            model: w.liste
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: w.stelle
            delegate: Rectangle {
                width: ListView.view.width; height: 44; radius: 18
                color: index === w.stelle ? Qt.rgba(1, 1, 1, .16) : ml.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"
                Bild { x: 12; anchors.verticalCenter: parent.verticalCenter; n: index === w.stelle ? "play" : "movie-open-outline"; gr: 20; farbe: index === w.stelle ? Stil.akzent : Stil.matt }
                Wort { x: 44; width: parent.width - 56; height: 44; text: modelData.name; font.pixelSize: 14; font.weight: index === w.stelle ? 600 : 400 }
                MouseArea { id: ml; anchors.fill: parent; hoverEnabled: true; onClicked: w.oeffne(modelData.pfad) }
            }
        }
    }

    component Taste: Shortcut { context: Qt.ApplicationShortcut }
    Taste { sequences: ["Space", "K"]; onActivated: w.spiel() }
    Taste { sequence: "Left"; onActivated: { f.springe(-5); w.zeig(); } }
    Taste { sequence: "Right"; onActivated: { f.springe(5); w.zeig(); } }
    Taste { sequence: "J"; onActivated: { f.springe(-10); w.zeig(); } }
    Taste { sequence: "L"; onActivated: { f.springe(10); w.zeig(); } }
    Taste { sequence: "Up"; onActivated: w.lauter(5) }
    Taste { sequence: "Down"; onActivated: w.lauter(-5) }
    Taste { sequence: "M"; onActivated: f.stumm = !f.stumm }
    Taste { sequences: ["C", "S"]; onActivated: w.unt() }
    Taste { sequence: "F"; onActivated: w.fenster() }
    Taste { sequence: "B"; onActivated: w.tafel = w.tafel === "liste" ? "" : "liste" }
    Taste { sequence: "Shift+N"; onActivated: w.weiter(1) }
    Taste { sequence: "Shift+P"; onActivated: w.weiter(-1) }
    Taste { sequence: "Escape"; onActivated: { if (w.tafel) w.tafel = ""; else if (w.voll) w.bildschirm(); else if (w.fuellt) w.klein(); } }
    Taste { sequences: ["Q", "Ctrl+W"]; onActivated: w.close() }
}
