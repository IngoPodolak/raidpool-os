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
        bildflaeche.einpassen(true);
        dia = false;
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
    function blaettern(n) { geheZu(stelle + n); }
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
        else if (k === Qt.Key_F || k === Qt.Key_W) fenster();
        else if (k === Qt.Key_F11) bildschirm();
        else if (art === "image" && k === Qt.Key_Space) laeuft && kf.spielt ? kf.item.pause = !kf.item.pause : diaUm();
        else if (art === "image" && k === Qt.Key_Q) streifenUm();
        else if (art === "image" && k === Qt.Key_Home) geheZu(0);
        else if (art === "image" && k === Qt.Key_End) geheZu(liste.length - 1);
        else if (art === "image" && [Qt.Key_Right, Qt.Key_PageDown].includes(k)) blaettern(1);
        else if (art === "image" && [Qt.Key_Left, Qt.Key_PageUp].includes(k)) blaettern(-1);
        else if (k === Qt.Key_Plus) bildflaeche.zoome(zoom * 1.25, bildflaeche.width / 2, bildflaeche.height / 2);
        else if (k === Qt.Key_Minus) bildflaeche.zoome(zoom / 1.25, bildflaeche.width / 2, bildflaeche.height / 2);
        else if (k === Qt.Key_0) bildflaeche.einpassen();
        else return;
        e.accepted = true;
    }
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: {} onClicked: m => { if (m.button === Qt.BackButton) a.zurueck(); } }

    Loader { id: bl; active: a.kino; anchors.fill: parent; sourceComponent: Buehne { visible: a.film; eingebettet: true; mini: a.mini; wirt: a } }

    // ---------- Bilder, und beim Durchblättern auch Videos dazwischen
    property bool streifen: !!dienst.einstellung("streifen", true)
    property bool streifenGross: !!dienst.einstellung("streifenGross", false)
    readonly property bool leisteUnten: liste.length > 1 && (gross ? streifenGross : streifen)
    property bool dia: false
    property int diaSek: Number(dienst.einstellung("diaSek", 5))
    property bool roh: false                        // statt des Bildes die RAW-Datei daneben
    readonly property bool laeuft: art === "image" && !!d && d.art === "video"
    onDiaSekChanged: dienst.stelle("diaSek", diaSek)
    onStelleChanged: roh = false
    onArtChanged: if (art !== "image") dia = false
    function streifenUm() { if (gross) { streifenGross = !streifenGross; dienst.stelle("streifenGross", streifenGross); } else { streifen = !streifen; dienst.stelle("streifen", streifen); } zeigLeiste(); }
    function zeigLeiste() { leiste.opacity = 1; weg.restart(); }
    function diaUm() { dia = !dia; if (dia) { bildflaeche.einpassen(); haupt.sag && haupt.sag("Diashow, alle " + diaSek + " Sekunden"); } zeigLeiste(); }
    function diaWeiter() { if (liste.length < 2) return dia = false; geheZu(stelle < liste.length - 1 ? stelle + 1 : 0, true); }
    function geheZu(i, still) { if (i < 0 || i >= liste.length || i === stelle) return; bildflaeche.einpassen(true); stelle = i; still || zeigLeiste(); }
    /** Was Qt nicht selbst lesen kann (HEIC, RAW), kommt als große Vorschau. */
    function bildquelle(y) { return !y ? "" : y.art === "image" && /\.(jpe?g|png|gif|webp|bmp|svg)$/i.test(y.name) ? y.echt ? "file://" + y.echt.split("/").map(encodeURIComponent).join("/") : dienst.adresse("raw", {root: y.root, path: y.path}) : vorschau(y, 1600); }
    Timer { interval: a.diaSek * 1000; repeat: true; running: a.dia && a.art === "image" && (!a.laeuft || !kf.spielt || !kf.item.bereit); onTriggered: a.diaWeiter() }
    Item {
        anchors.fill: parent
        visible: a.art === "image"
        Item {
            id: bildflaeche
            anchors { fill: parent; bottomMargin: a.leisteUnten && !a.gross ? 92 : 0 }
            clip: true
            property real zx: 0
            property real zy: 0
            readonly property var d: a.roh && a.d && a.d.raw ? {root: a.d.root, path: a.d.raw, name: a.d.raw.split("/").pop(), art: "image"} : a.d
            readonly property size ganz: Qt.size(Math.min(4096, Screen.width * Screen.devicePixelRatio), 0)
            readonly property real voll: bild.status === Image.Ready && bild.paintedWidth ? Math.max(2, (a.d && a.d.w || bild.sourceSize.width) / bild.paintedWidth) : 2   // so weit, bis ein Bildpunkt einer ist
            function einpassen(sofort) { glatt.enabled = !sofort; a.zoom = 1; zx = zy = 0; glatt.enabled = true; }
            function halte() { const mx = Math.max(0, (bild.paintedWidth * a.zoom - width) / 2), my = Math.max(0, (bild.paintedHeight * a.zoom - height) / 2); zx = Math.max(-mx, Math.min(mx, zx)); zy = Math.max(-my, Math.min(my, zy)); }
            /** Vergrößern, und der Punkt unter der Maus bleibt, wo er ist. */
            function zoome(z, x, y) { z = Math.max(1, Math.min(16, z)); const px = x - width / 2, py = y - height / 2, k = z / a.zoom; zx = px - (px - zx) * k; zy = py - (py - zy) * k; a.zoom = z; if (z < 1.01) { a.zoom = 1; zx = zy = 0; } halte(); if (a.zoom > 1) a.dia = false; }
            onWidthChanged: if (a.zoom > 1) halte()
            // Das vorige Bild bleibt stehen, bis das nächste da ist, dann blendet es über
            onDChanged: {
                const q = a.visible && a.art === "image" ? a.bildquelle(d) : "";
                if (q == bild.source) return;
                blende.stop();
                alt.source = bild.status === Image.Ready ? bild.source : "";
                alt.opacity = alt.source != "" ? 1 : 0;
                bild.opacity = 0;
                bild.source = q;
                if (bild.status === Image.Ready) blende.restart();
            }
            Image { id: alt; anchors.fill: parent; fillMode: Image.PreserveAspectFit; asynchronous: true; autoTransform: true; mipmap: true; sourceSize: bildflaeche.ganz }
            Image { anchors.fill: parent; visible: bild.status === Image.Loading && alt.opacity < .5 || bild.status === Image.Error; fillMode: Image.PreserveAspectFit; asynchronous: true; source: a.art === "image" && bildflaeche.d ? a.vorschau(bildflaeche.d, 320) : "" }
            Item {
                id: halter
                width: parent.width; height: parent.height
                x: bildflaeche.zx; y: bildflaeche.zy; scale: a.zoom
                Behavior on scale { id: glatt; NumberAnimation { duration: ziehe.pressed ? 0 : 110; easing.type: Easing.OutQuad } }
                Behavior on x { enabled: glatt.enabled && !ziehe.pressed; NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }
                Behavior on y { enabled: glatt.enabled && !ziehe.pressed; NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }
                Image {
                    id: bild
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    autoTransform: true
                    mipmap: true
                    sourceSize: bildflaeche.ganz
                    onStatusChanged: if (status === Image.Ready) blende.restart()
                }
                // Stark vergrößert: das Bild in voller Auflösung darüber, ohne dass es dazwischen verschwindet
                Image { anchors.fill: parent; visible: status === Image.Ready; fillMode: Image.PreserveAspectFit; asynchronous: true; autoTransform: true; cache: false; source: a.zoom > 1.8 && bild.status === Image.Ready && !a.laeuft && bild.implicitWidth >= bildflaeche.ganz.width - 2 ? bild.source : ""; sourceSize: Qt.size(12000, 0) }
            }
            ParallelAnimation { id: blende; NumberAnimation { target: bild; property: "opacity"; to: 1; duration: a.dia ? 900 : 170; easing.type: Easing.InOutQuad } NumberAnimation { target: alt; property: "opacity"; to: 0; duration: a.dia ? 900 : 220; easing.type: Easing.InOutQuad } onStopped: if (bild.opacity > .9) alt.source = "" }
            // Die Nachbarn liegen schon bereit, dann ist das nächste Bild sofort da
            Repeater { model: a.art === "image" ? [1, -1] : []; Image { visible: false; asynchronous: true; autoTransform: true; mipmap: true; sourceSize: bildflaeche.ganz; source: { const y = bild.status === Image.Ready && a.liste[a.stelle + modelData]; return y && y.art === "image" ? a.bildquelle(y) : ""; } } }
            Loader { id: kf; active: false; anchors.fill: parent; sourceComponent: Film { onEndeChanged: if (ende && a.dia) a.diaWeiter(); onFehler: t => a.haupt.sag && a.haupt.sag(t) } visible: active && spielt
                property bool spielt: false
                function los() { spielt = true; active = true; item.lade(a.d.echt || dienst.adresse("raw", {root: a.d.root, path: a.d.path}).toString(), 0); item.pause = false; }
                function aus() { if (spielt) { spielt = false; item.halt(); } }   // das Videobild bleibt geladen, nur der Film ist zu Ende
            }
            Timer { interval: 350; running: a.laeuft && !kf.spielt; onTriggered: kf.los() }   // wer schnell blättert, startet nicht jedes Video
            Connections { target: a; function onStelleChanged() { kf.aus(); } function onArtChanged() { kf.aus(); } }
            MouseArea {
                id: ziehe
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: a.zoom > 1 ? pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor : leiste.opacity > 0 ? Qt.ArrowCursor : Qt.BlankCursor
                property point p0
                property point z0
                onPressed: m => { p0 = Qt.point(m.x, m.y); z0 = Qt.point(bildflaeche.zx, bildflaeche.zy); }
                onPositionChanged: m => { a.zeigLeiste(); if (pressed && a.zoom > 1) { bildflaeche.zx = z0.x + m.x - p0.x; bildflaeche.zy = z0.y + m.y - p0.y; bildflaeche.halte(); } }
                onWheel: w => a.laeuft ? a.blaettern(w.angleDelta.y > 0 ? -1 : 1) : bildflaeche.zoome(a.zoom * Math.exp((w.pixelDelta.y ? w.pixelDelta.y * 2 : w.angleDelta.y) * .0017), w.x, w.y)
                onClicked: if (kf.spielt && !!kf.item && kf.item.bereit) kf.item.ende ? (kf.item.pos = 0, kf.item.pause = false) : kf.item.pause = !kf.item.pause
                onDoubleClicked: m => a.laeuft ? a.imPlayer() : a.zoom > 1 ? bildflaeche.einpassen() : bildflaeche.zoome(bildflaeche.voll, m.x, m.y)
            }
            Rectangle { visible: kf.spielt && !!kf.item && kf.item.bereit && kf.item.pause; anchors.centerIn: parent; width: 84; height: 84; radius: 42; color: Qt.rgba(0, 0, 0, .55); Bild { anchors.centerIn: parent; n: "play"; gr: 48 } }
            Rectangle { visible: kf.spielt && !!kf.item && kf.item.bereit; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 22; leftMargin: 90; rightMargin: 130 } height: 5; radius: 3; color: Qt.rgba(1, 1, 1, .3); opacity: leiste.opacity; Rectangle { height: 5; radius: 3; color: Stil.akzent; width: kf.spielt && !!kf.item && kf.item.dauer ? parent.width * kf.item.pos / kf.item.dauer : 0 } MouseArea { anchors { fill: parent; margins: -10 } onClicked: m => kf.item.pos = Math.max(0, Math.min(1, (m.x - 10) / parent.width)) * kf.item.dauer } }
        }
        Item {
            id: leiste
            anchors.fill: parent
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Stil.lang } }
            Timer { id: weg; interval: 2600; running: a.art === "image"; onTriggered: streifenmaus.hovered ? restart() : leiste.opacity = 0 }
            component Rund: Rectangle { id: ru; property string n; property bool an: false; property color farbe: Stil.ink; signal klick; signal rechts; width: 44; height: 44; radius: 22; color: Qt.rgba(.07, .08, .11, .74); Knopf { anchors.fill: parent; leer: !ru.an; an: ru.an; n: ru.n; zeichen: ru.an ? Stil.aufAkzent : ru.farbe; onKlick: ru.klick() } MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; onClicked: ru.rechts() } }
            Rectangle { x: 20; y: 20; height: 40; width: Math.min(bt.implicitWidth + 36, parent.width - 340 - a.knoepfe.length * 52); radius: 20; color: Qt.rgba(.07, .08, .11, .74); Wort { id: bt; x: 18; width: parent.width - 36; height: 40; text: a.d ? a.d.name + (a.liste.length > 1 ? "  ·  " + (a.stelle + 1) + " von " + a.liste.length : "") : ""; font.weight: 600 } }
            Rectangle { visible: !!a.unter; x: 20; y: 66; height: 32; width: ut.implicitWidth + 36; radius: 16; color: Qt.rgba(.07, .08, .11, .74); Wort { id: ut; x: 18; height: 32; text: a.unter; font.pixelSize: 13 } }
            Rectangle { visible: !!a.d && !!a.d.raw; x: 20; y: a.unter ? 104 : 66; height: 40; width: rr.width + 20; radius: 20; color: Qt.rgba(.07, .08, .11, .74); Row { id: rr; x: 16; height: 40; spacing: 10; Wort { height: 40; text: "RAW-Datei dazu"; font.pixelSize: 13; color: Stil.matt } Knopf { anchors.verticalCenter: parent.verticalCenter; hoch: 30; text: a.roh ? "Bild zeigen" : "RAW ansehen"; onKlick: a.roh = !a.roh } } }
            Row { anchors { right: parent.right; top: parent.top; margins: 18 } spacing: 8
                Repeater { model: a.knoepfe; Rund { n: modelData.n; farbe: modelData.farbe || Stil.ink; onKlick: modelData.f() } }
                Rund { visible: a.laeuft; n: "play-box-multiple"; onKlick: a.imPlayer() }
                Rund { id: dk; visible: a.liste.length > 1; n: a.dia ? "pause" : "play"; an: a.dia; onKlick: a.diaUm(); onRechts: { const q = dk.mapToItem(null, dk.width - 286, 52); menue.zeig(q.x, q.y, [{kopf: "Diashow: jedes Bild"}].concat([3, 5, 8, 15, 30].map(x => ({t: x + " Sekunden", an: a.diaSek === x, f: () => a.diaSek = x})))); } }
                Rund { id: bi; n: "open-in-new"; onKlick: a.oeffneIn(bi) }
                Rund { n: "pencil"; onKlick: a.bearbeiten() }
                Rund { n: "close"; onKlick: a.schliessen() } }
            Rund { visible: a.stelle > 0; anchors { left: parent.left; verticalCenter: parent.verticalCenter; margins: 18 } n: "chevron-left"; onKlick: a.blaettern(-1) }
            Rund { visible: a.stelle < a.liste.length - 1; anchors { right: parent.right; verticalCenter: parent.verticalCenter; margins: 18 } n: "chevron-right"; onKlick: a.blaettern(1) }
            Rectangle { visible: a.zoom > 1.01; anchors { left: parent.left; bottom: parent.bottom; margins: 18; bottomMargin: 18 + streifenband.hoch } height: 40; width: zt.implicitWidth + 36; radius: 20; color: Qt.rgba(.07, .08, .11, .74); Wort { id: zt; x: 18; height: 40; text: Math.round(a.zoom * 100) + " %"; font.weight: 600 } MouseArea { anchors.fill: parent; onClicked: bildflaeche.einpassen() } }
            Row { anchors { right: parent.right; bottom: parent.bottom; margins: 18; bottomMargin: 18 + streifenband.hoch } spacing: 8
                Rund { visible: a.liste.length > 1; n: "filmstrip"; an: a.leisteUnten; onKlick: a.streifenUm() }
                Rund { n: a.gross ? "arrow-collapse-all" : "fit-to-page-outline"; onKlick: a.fenster() }
                Rund { n: a.voll ? "fullscreen-exit" : "fullscreen"; onKlick: a.bildschirm() } }
        }
        // ---------- Filmstreifen: Ein Klick springt hin, das Rad rollt
        Rectangle {
            id: streifenband
            readonly property real hoch: a.leisteUnten ? 92 : 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 92
            visible: opacity > 0
            opacity: !a.leisteUnten ? 0 : a.gross ? leiste.opacity : 1
            Behavior on opacity { NumberAnimation { duration: Stil.lang } }
            color: Qt.rgba(.05, .06, .08, a.gross ? .7 : 1)
            HoverHandler { id: streifenmaus }
            ListView {
                id: sv
                anchors { fill: parent; margins: 8 }
                orientation: ListView.Horizontal
                spacing: 6
                clip: true
                reuseItems: true
                cacheBuffer: 800
                model: streifenband.visible ? a.liste.length : 0
                currentIndex: a.stelle
                preferredHighlightBegin: width / 2 - 55; preferredHighlightEnd: width / 2 + 55
                highlightRangeMode: ListView.ApplyRange
                highlightMoveDuration: 260
                onModelChanged: Qt.callLater(() => positionViewAtIndex(a.stelle, ListView.Center))
                delegate: Item {
                    id: sb
                    required property int index
                    readonly property var ding: a.liste[index] || ({})
                    readonly property bool an: index === a.stelle
                    width: 110; height: 76
                    scale: sm.pressed ? .95 : 1
                    Behavior on scale { NumberAnimation { duration: Stil.kurz } }
                    Ecken { id: se; anchors { fill: parent; margins: sb.an ? 3 : 0 } radius: 10; quelle: sb.ding.name ? a.vorschau(sb.ding, 320) : ""; opacity: sb.an || sm.containsMouse ? 1 : .62; Behavior on opacity { NumberAnimation { duration: Stil.kurz } } }
                    Bild { visible: !se.da; anchors.centerIn: parent; n: Stil.zeichen(sb.ding.art, sb.ding.name); gr: 30; farbe: Stil.farbe[sb.ding.art] || Stil.farbe.file }
                    Bild { visible: sb.ding.art === "video"; anchors.centerIn: parent; n: "play-circle"; gr: 28 }
                    Rectangle { visible: sb.an; anchors.fill: parent; radius: 12; color: "transparent"; border { width: 2; color: Stil.akzent } }
                    MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; onClicked: a.geheZu(sb.index) }
                }
                WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: e => { rollt.stop(); rollt.to = Math.max(sv.originX, Math.min(sv.originX + sv.contentWidth - sv.width, (rollt.running ? rollt.to : sv.contentX) - (e.angleDelta.y || e.angleDelta.x) * 1.6)); rollt.start(); } }
                NumberAnimation { id: rollt; target: sv; property: "contentX"; duration: 180; easing.type: Easing.OutCubic }
            }
        }
    }
    function imPlayer() { const y = d; dia = false; haupt.spieleAb ? haupt.spieleAb(y) : haupt.extern && haupt.extern(y); }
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
