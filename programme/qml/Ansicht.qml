import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// Bilder, Videos, Musik und Text direkt im Dateimanager. Die drei Größen wie in YouTube: im Fenster neben dem Menü, Fenster füllend, ganzer Bildschirm
Rectangle {
    id: a
    property var haupt
    property string art: ""     // "", "image", "video", "audio", "text", "doc"
    property var liste: []
    property int stelle: 0
    property bool gross: false
    property bool mini: false                       // Film klein unten rechts, während man weiter durch die Ordner geht
    property bool kino: false                       // Filme und Musik haben ihren eigenen Platz, damit daneben ein Bild aufgehen kann
    readonly property var buehne: bl.item
    readonly property bool voll: haupt.visibility === Window.FullScreen
    readonly property bool fuellt: gross
    readonly property bool film: art === "video" || art === "audio"
    property var knoepfe: []                        // weitere Knöpfe über dem Bild: {n, f, an}
    property string unter                           // zweite Zeile am Bild, etwa Datum und Kamera
    property var vorschau: (d, g) => dienst.adresse("thumb", {root: d.root, path: d.path, size: g})   // Fotos holt seine Bilder anders
    property string text
    property string fehler
    property bool laedt: false
    property bool schreibt: false                   // Text wird gerade bearbeitet
    property bool sucht: false
    readonly property var d: liste[stelle] || null
    readonly property var seiten: dl.item
    readonly property bool ungesichert: schreibt && te.text !== text
    property real zoom: 1
    visible: !!art
    color: "black"
    radius: voll ? 0 : mini ? 18 : gross ? 24 : 22
    clip: true
    function film_(d) { return d.film || {name: d.name.replace(/\.\w{2,4}$/, ""), pfad: d.echt || dienst.adresse("raw", {root: d.root, path: d.path}).toString(), merk: d.art === "video" ? d.root + "/" + d.path : ""}; }
    /** Warteschlange füllen. Läuft noch nichts, fängt das Erste klein unten rechts an. */
    function reihe(l, vorn) {
        if (film) return buehne.reihe(l.map(film_), vorn);
        mini = true;
        art = l[0].art;
        liste = [l[0]];
        stelle = 0;
        buehne.oeffne([film_(l[0])], 0);
        if (l.length > 1) buehne.reihe(l.slice(1).map(film_), false);
    }
    function klein_() { if (voll) bildschirm(); gross = false; mini = true; haupt.tasten(); }
    function gross_() { mini = false; forceActiveFocus(); buehne.zeig(); }
    function zeig(x, l, i) {
        mini = false;
        art = x;
        liste = l;
        stelle = i;
        zoom = 1;
        leiste.opacity = 1;
        weg.restart();
        fehler = "";
        schreibt = sucht = false;
        forceActiveFocus();
        if (x === "doc") {
            const y = l[i];
            laedt = true;
            dl.datei = "";
            return dienst.frage("x/seiten", {root: y.root, path: y.path, zeit: y.zeit + "-" + y.groesse}, (r, e) => { if (a.d !== y || a.art !== "doc") return; laedt = false; e ? fehler = e : dl.datei = r.pfad; });
        }
        if (film) return buehne.oeffne(l.map(film_), i);
        if (x === "text") { text = ""; const d = l[i]; dienst.frage("read", {root: d.root, path: d.path}, (r, e) => { text = r.text || ""; if (e) fehler = e; te.text = text; te.cursorPosition = 0; roll.geh(0, true); }); }
    }
    function blaettern(n) { const i = stelle + n; if (i < 0 || i >= liste.length) return; zoom = 1; stelle = i; leiste.opacity = 1; weg.restart(); }
    /** Das gezeigte Bild ist weg (gelöscht): das nächste, sonst zu. */
    function entferne() { const l = liste.slice(), i = stelle; l.splice(i, 1); if (!l.length) return schliessen(); stelle = Math.min(i, l.length - 1); liste = l; }
    function fenster() { if (voll) return bildschirm(); gross = !gross; }
    function bildschirm() { if (voll) { haupt.ausVoll(); gross = vorher; } else { vorher = gross; gross = true; haupt.inVoll(); } }
    property bool vorher: false
    function zurueck() { if (voll) bildschirm(); else if (gross) gross = false; else schliessen(); }
    function schliessen(sicher) { if (schreibt && te.text !== text && !sicher) return frage.frage({t: "Änderungen speichern?", s: d.name, ja: "Speichern", f: () => speichern(() => schliessen(true)), mehr: [{t: "Verwerfen", f: () => schliessen(true)}]}); if (voll) bildschirm(); gross = mini = false; if (film) buehne.aus(); art = ""; text = ""; dl.datei = ""; liste = []; haupt.tasten(); }
    function speichern(danach) { const neu = te.text; dienst.tu("write", {root: d.root, path: d.path, text: neu}, (r, e) => { if (e) return haupt.sag(e); text = neu; haupt.sag("Gespeichert"); danach && danach(); }); }
    function bearbeiten() { if (art === "text") { schreibt = true; te.forceActiveFocus(); } else haupt.extern(d); }
    function oeffneIn(k) { const q = k.mapToItem(null, 0, k.height + 6), y = d; dienst.frage("x/programme", {name: y.name}, (r, e) => menue.zeig(q.x + k.width - 270, q.y, e || !r.programme.length ? [{t: "Kein Programm dafür installiert", n: "apps", aus: true}] : r.programme.map(x => ({t: x.name, n: x.craft ? "pencil" : "application-outline", f: () => haupt.extern(y, x.id)})))); }
    function minimieren() {}
    function schieben() {}
    Keys.onPressed: e => {
        if (film) { if (!mini && buehne.taste(e)) e.accepted = true; return; }
        const k = e.key, strg = e.modifiers & Qt.ControlModifier;
        if (strg && k === Qt.Key_S) { if (schreibt) speichern(); return e.accepted = true; }
        if (art === "doc" && seiten) {
            e.accepted = true;
            if (strg && k === Qt.Key_F) { sucht = true; return sf.forceActiveFocus(); }
            if (strg && k === Qt.Key_C) return void (seiten.kopiere() && haupt.sag("Text kopiert"));
            if (k === Qt.Key_Plus) return seiten.zoom(1.2);
            if (k === Qt.Key_Minus) return seiten.zoom(1 / 1.2);
            if (k === Qt.Key_0) return seiten.ganz();
            if ([Qt.Key_Right, Qt.Key_PageDown, Qt.Key_Space, Qt.Key_Down].includes(k)) return seiten.geh(seiten.seite + 1);
            if ([Qt.Key_Left, Qt.Key_PageUp, Qt.Key_Up].includes(k)) return seiten.geh(seiten.seite - 1);
            if (k === Qt.Key_Home) return seiten.geh(0);
            if (k === Qt.Key_End) return seiten.geh(seiten.anzahl - 1);
            e.accepted = false;
        }
        if (haupt.bildTaste && haupt.bildTaste(e)) return e.accepted = true;
        if (k === Qt.Key_Escape) zurueck();
        else if (k === Qt.Key_F) fenster();
        else if (art === "image" && [Qt.Key_Right, Qt.Key_Space, Qt.Key_PageDown].includes(k)) blaettern(1);
        else if (art === "image" && [Qt.Key_Left, Qt.Key_PageUp].includes(k)) blaettern(-1);
        else if (k === Qt.Key_Plus) zoom = Math.min(8, zoom * 1.25);
        else if (k === Qt.Key_Minus) zoom = Math.max(1, zoom / 1.25);
        else if (k === Qt.Key_0) zoom = 1;
        else return;
        e.accepted = true;
    }
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: {} onClicked: m => { if (m.button === Qt.BackButton) a.zurueck(); } }

    Loader { id: bl; active: a.kino; anchors.fill: parent; sourceComponent: Buehne { visible: a.film; eingebettet: true; mini: a.mini; wirt: a } }

    // ---------- Bilder
    Item {
        anchors.fill: parent
        visible: a.art === "image"
        readonly property var d: a.liste[a.stelle] || null
        Image { id: klein; anchors.fill: bild; visible: bild.status !== Image.Ready; fillMode: Image.PreserveAspectFit; asynchronous: true; source: parent.visible && parent.d ? a.vorschau(parent.d, 320) : "" }
        Image {
            id: bild
            width: parent.width; height: parent.height
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            autoTransform: true
            mipmap: true
            sourceSize: Qt.size(Math.min(4096, Screen.width * Screen.devicePixelRatio * (a.zoom > 1.5 ? 2 : 1)), 0)
            // Was Qt nicht selbst lesen kann (HEIC, RAW), kommt als große Vorschau
            source: parent.visible && parent.d ? /\.(jpe?g|png|gif|webp|bmp|svg)$/i.test(parent.d.name) ? parent.d.echt ? "file://" + parent.d.echt.split("/").map(encodeURIComponent).join("/") : dienst.adresse("raw", {root: parent.d.root, path: parent.d.path}) : a.vorschau(parent.d, 1600) : ""
            scale: a.zoom
            Behavior on scale { NumberAnimation { duration: Stil.kurz } }
            onSourceChanged: { x = 0; y = 0; }
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            drag.target: a.zoom > 1 ? bild : null
            onPositionChanged: { leiste.opacity = 1; weg.restart(); }
            onWheel: w => { if (w.modifiers & Qt.ControlModifier || a.zoom > 1) a.zoom = Math.max(1, Math.min(8, a.zoom * (w.angleDelta.y > 0 ? 1.15 : 1 / 1.15))); else a.blaettern(w.angleDelta.y > 0 ? -1 : 1); if (a.zoom <= 1.01) { bild.x = 0; bild.y = 0; } }
            onDoubleClicked: a.bildschirm()
        }
        Item {
            id: leiste
            anchors.fill: parent
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Stil.lang } }
            Timer { id: weg; interval: 2600; running: a.art === "image"; onTriggered: leiste.opacity = 0 }
            component Rund: Rectangle { id: ru; property string n; property color farbe: Stil.ink; signal klick; width: 44; height: 44; radius: 22; color: Qt.rgba(.07, .08, .11, .74); Knopf { anchors.fill: parent; leer: true; n: ru.n; zeichen: ru.farbe; onKlick: ru.klick() } }
            Rectangle { x: 20; y: 20; height: 40; width: Math.min(bt.implicitWidth + 36, parent.width - 230 - a.knoepfe.length * 52); radius: 20; color: Qt.rgba(.07, .08, .11, .74); Wort { id: bt; x: 18; width: parent.width - 36; height: 40; text: a.liste[a.stelle] ? a.liste[a.stelle].name + (a.liste.length > 1 ? "  ·  " + (a.stelle + 1) + " von " + a.liste.length : "") : ""; font.weight: 600 } }
            Rectangle { visible: !!a.unter; x: 20; y: 66; height: 32; width: ut.implicitWidth + 36; radius: 16; color: Qt.rgba(.07, .08, .11, .74); Wort { id: ut; x: 18; height: 32; text: a.unter; font.pixelSize: 13 } }
            Row { anchors { right: parent.right; top: parent.top; margins: 18 } spacing: 8
                Repeater { model: a.knoepfe; Rund { n: modelData.n; farbe: modelData.farbe || Stil.ink; onKlick: modelData.f() } }
                Rund { id: bi; n: "open-in-new"; onKlick: a.oeffneIn(bi) }
                Rund { n: "pencil"; onKlick: a.bearbeiten() }
                Rund { n: "close"; onKlick: a.schliessen() } }
            Rund { visible: a.stelle > 0; anchors { left: parent.left; verticalCenter: parent.verticalCenter; margins: 18 } n: "chevron-left"; onKlick: a.blaettern(-1) }
            Rund { visible: a.stelle < a.liste.length - 1; anchors { right: parent.right; verticalCenter: parent.verticalCenter; margins: 18 } n: "chevron-right"; onKlick: a.blaettern(1) }
            Row { anchors { right: parent.right; bottom: parent.bottom; margins: 18 } spacing: 8
                Rund { n: a.gross ? "arrow-collapse-all" : "fit-to-page-outline"; onKlick: a.fenster() }
                Rund { n: a.voll ? "fullscreen-exit" : "fullscreen"; onKlick: a.bildschirm() } }
        }
    }
    // ---------- Text und Dokumente
    Rectangle {
        anchors.fill: parent
        visible: a.art === "text" || a.art === "doc"
        color: Qt.rgba(.07, .08, .10, .96)
        radius: a.radius
        Wort { x: 24; y: 16; height: 38; width: parent.width - kopfr.width - 50; text: a.d ? a.d.name : ""; font.pixelSize: 18; font.weight: 700 }
        Row {
            id: kopfr
            anchors { right: parent.right; top: parent.top; margins: 16 }
            spacing: 7
            readonly property bool da: a.art === "doc" && !!a.seiten && a.seiten.fertig
            Wort { visible: parent.da; height: 38; width: implicitWidth + 8; text: parent.da ? "Seite " + (a.seiten.seite + 1) + " von " + a.seiten.anzahl : ""; color: Stil.matt; font.pixelSize: 14 }
            Rectangle {
                visible: a.sucht && parent.da
                width: 210; height: 38; radius: 19; color: Stil.knopf; border.color: sf.activeFocus ? Stil.akzent : "transparent"; border.width: 2
                TextInput { id: sf; anchors { fill: parent; leftMargin: 16; rightMargin: 62 } color: Stil.ink; font.pixelSize: 14; verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; onTextChanged: if (a.seiten) a.seiten.suche = text
                    Keys.onPressed: e => { e.accepted = true; if (e.key === Qt.Key_Escape) { text = ""; a.sucht = false; a.forceActiveFocus(); } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) a.seiten.weiter(e.modifiers & Qt.ShiftModifier ? -1 : 1); else e.accepted = false; } }
                Wort { anchors { right: parent.right; rightMargin: 16 } height: 38; text: sf.text && a.seiten ? a.seiten.treffer : ""; color: Stil.matt; font.pixelSize: 13 }
            }
            Knopf { visible: parent.da; n: "magnify"; an: a.sucht; onKlick: { a.sucht = !a.sucht; a.sucht ? sf.forceActiveFocus() : (sf.text = "", a.forceActiveFocus()); } }
            Knopf { visible: parent.da && a.width > 720; n: "minus"; onKlick: a.seiten.zoom(1 / 1.2) }
            Knopf { visible: parent.da && a.width > 720; n: "plus"; onKlick: a.seiten.zoom(1.2) }
            Knopf { visible: !a.schreibt && (!a.d || a.d.root !== "paperless"); text: a.width > 820 ? "Bearbeiten" : ""; n: "pencil"; onKlick: a.bearbeiten() }
            Knopf { visible: a.schreibt; text: "Speichern"; n: "check"; an: te.text !== a.text; onKlick: a.speichern() }
            Knopf { id: oi; text: a.width > 820 ? "Öffnen in" : ""; n: "open-in-new"; onKlick: a.oeffneIn(oi) }
            Knopf { n: a.gross ? "arrow-collapse-all" : "fit-to-page-outline"; visible: !a.haupt.allein; onKlick: a.fenster() }
            Knopf { n: a.voll ? "fullscreen-exit" : "fullscreen"; onKlick: a.bildschirm() }
            Knopf { n: "close"; visible: !a.haupt.allein || a.voll; onKlick: a.haupt.allein ? a.bildschirm() : a.schliessen() }
        }
        Flickable {
            id: tf
            visible: a.art === "text"
            anchors { fill: parent; topMargin: 64; leftMargin: 24; rightMargin: 16; bottomMargin: 16 }
            interactive: false
            clip: true
            contentHeight: Math.max(height, te.height)
            TextEdit {
                id: te
                width: tf.width - 16; height: Math.max(implicitHeight, tf.height)
                readOnly: !a.schreibt; selectByMouse: true; selectionColor: Stil.akzent; color: Stil.ink; wrapMode: TextEdit.Wrap; font { family: "monospace"; pixelSize: 14 } textFormat: TextEdit.PlainText
                onCursorRectangleChanged: if (a.schreibt) { const c = cursorRectangle; if (c.y < tf.contentY) roll.geh(c.y, true); else if (c.y + c.height > tf.contentY + tf.height) roll.geh(c.y + c.height - tf.height, true); }
                Keys.onPressed: e => { if (e.key === Qt.Key_Escape) { a.forceActiveFocus(); a.zurueck(); e.accepted = true; } else if (e.key === Qt.Key_S && e.modifiers & Qt.ControlModifier) { if (a.schreibt) a.speichern(); e.accepted = true; } }
            }
        }
        Rolle { id: roll; anchors.fill: tf; ziel: tf; visible: tf.visible }
        Loader {
            id: dl
            property string datei
            visible: a.art === "doc"
            anchors { fill: parent; topMargin: 64; leftMargin: 10; rightMargin: 10; bottomMargin: 10 }
            clip: true
            active: !!datei
            source: "Seiten.qml"
            onLoaded: { item.folien = /\.(pptx?|ppsx|potx|odp|deckcraft)$/i.test(a.d.name); item.datei = datei; }
            Connections { target: dl.item; ignoreUnknownSignals: true; function onKennwort() { frage.frage({t: "Kennwort", s: a.d.name + " ist geschützt.", feld: "", geheim: true, ja: "Öffnen", f: k => dl.item.oeffne(k)}); } function onFehlerChanged() { a.fehler = dl.item.fehler; } }
        }
        Column {
            visible: a.laedt || !!a.fehler
            anchors.centerIn: parent
            spacing: 14
            Bild { anchors.horizontalCenter: parent.horizontalCenter; n: a.fehler ? "alert-circle-outline" : a.d ? Stil.zeichen(a.d.art, a.d.name) : ""; gr: 64; farbe: Stil.matt; SequentialAnimation on opacity { running: a.laedt; loops: Animation.Infinite; alwaysRunToEnd: true; NumberAnimation { to: .35; duration: 600 } NumberAnimation { to: 1; duration: 600 } } }
            Wort { anchors.horizontalCenter: parent.horizontalCenter; text: a.fehler || "Wird geöffnet …"; color: Stil.matt }
        }
    }
    Menue { id: menue; parent: a.haupt.contentItem }
    Frage { id: frage; parent: a.haupt.contentItem; onZu: a.forceActiveFocus() }
}
