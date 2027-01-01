import QtQuick
import RAIDPool 1.0
import "."

// Die Bühne: Video mit Bedienung. Der Player zeigt sie als Fenster, der Dateimanager eingebettet, überall gleich im Aussehen und Verhalten.
// wirt ist, wer sie zeigt: {voll, fuellt, bildschirm(), fenster(), zurueck(), schliessen(), minimieren(), schieben()}
Item {
    id: w
    property var wirt
    property bool eingebettet: false
    property Item fremd: null       // ein anderes Bild mit denselben Eigenschaften wie Film, etwa das von YouTube
    readonly property Item f: fremd || eigen.item || nichts
    property var rad: null          // function(richtung): Das Mausrad tut etwas anderes als lauter und leiser
    property var extra: []          // weitere Zeilen im Zahnrad: {t, da, f}
    readonly property Item film: f
    readonly property string quelle: f ? f.quelle : ""
    property var marken: []         // {a, b, farbe} in Sekunden, auf dem Balken
    property var kapitel: []        // {a, t}
    readonly property int kapitelNr: { if (!kapitel.length || !f.dauer) return -1; let n = -1; for (let i = 0; i < kapitel.length; i++) if (kapitel[i].a <= f.pos + .3) n = i; return n; }
    property alias drauf: drauf.data
    property bool an: true
    property var liste: []          // {name, pfad, merk}, merk ist ein fester Name für die Stelle im Video
    property int stelle: -1
    property var schlange: []       // kommt vor dem Rest des Ordners dran, wie die Warteschlange in YouTube
    property bool mini: false       // kleines Bild unten rechts, daneben geht alles weiter
    readonly property bool folgt: schlange.length > 0 || stelle >= 0 && stelle < liste.length - 1
    property string tafel: ""       // "", "mehr" oder "liste"
    property string hinweis
    property bool offen: false      // der Film gehört zum Eintrag in der Liste. Solange ein Titel aus Plex noch nachgeschlagen wird, tut er das nicht
    signal gemeldet(var x, real pos, real dauer, bool fertig)   // Stand eines Titels aus Plex (er hat rk)
    readonly property string name: stelle >= 0 && liste[stelle].name || f.titel.replace(/\.\w{2,4}$/, "")
    readonly property bool da: an || f.pause || f.ende || tafel || !f.quelle
    readonly property var unterTitel: f.spuren.filter(s => s.art === "sub")
    readonly property var ton: f.spuren.filter(s => s.art === "audio")
    readonly property bool untAn: unterTitel.some(s => s.an)
    readonly property bool nurTon: f.bereit && !f.spuren.some(s => s.art === "video")
    onDaChanged: f.platz(da && f.quelle && !mini ? 104 / Math.max(1, height) : 0)   // Untertitel rutschen über die Leiste

    function zeit(s) { s = Math.max(0, Math.floor(s || 0)); const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, z = n => (n < 10 ? "0" : "") + n; return h ? h + ":" + z(m) + ":" + z(s % 60) : m + ":" + z(s % 60); }
    function zeig() { an = true; ruhe.restart(); }
    function sag(t) { hinweis = t; zettel.restart(); }
    function spiel() { if (!f.quelle) return; if (f.ende) { f.pos = 0; f.pause = false; } else f.pause = !f.pause; zeig(); }
    function merken() {
        const x = liste[stelle];
        if (!x || !f.bereit || !offen) return;
        if (x.rk) return gemeldet(x, f.pos, f.dauer, f.ende || f.pos > f.dauer * .92);
        if (!x.merk) return void (eingebettet || f.merken());
        dienst.stelle("stelle/" + Qt.md5(x.merk), f.ende || f.pos < 20 || f.pos > f.dauer * .96 ? undefined : Math.floor(f.pos));
    }
    function oeffne(l, i) {
        merken();
        meldung.text = "";
        liste = l;
        stelle = i;
        const x = l[i];
        offen = !!x.pfad;
        if (!offen) return x.hole(y => {   // der Ort der Datei kommt erst jetzt, sonst müsste vorab jede Folge einzeln gefragt werden
            if (w.liste[w.stelle] !== x) return;
            if (!y) return void (meldung.text = "Dieser Titel lässt sich nicht abspielen");
            const n = w.liste.slice();
            n[w.stelle] = Object.assign({}, x, y);
            oeffne(n, w.stelle);
        });
        f.lade(x.pfad, x.ab !== undefined ? x.ab : x.merk ? Number(dienst.einstellung("stelle/" + Qt.md5(x.merk), 0)) || 0 : eingebettet ? 0 : -1);
        f.pause = false;
        zeig();
    }
    function aus() { merken(); tafel = ""; f.halt(); stelle = -1; liste = schlange = []; }
    function weiter(n) {
        if (n > 0 && schlange.length) { const q = schlange.slice(), x = q.shift(), l = liste.slice(); l.splice(stelle + 1, 0, x); schlange = q; oeffne(l, stelle + 1); return true; }
        if (stelle < 0 || !liste[stelle + n]) return false;
        oeffne(liste, stelle + n);
        return true;
    }
    /** In die Warteschlange, vorn heißt: als Nächstes. */
    function reihe(l, vorn) { schlange = vorn ? l.concat(schlange) : schlange.concat(l); sag((l.length === 1 ? "„" + l[0].name + "“" : l.length + " Titel") + (vorn ? " kommt als Nächstes" : " in der Warteschlange")); zeig(); }
    function ruecke(von, nach) { const q = schlange.slice(); q.splice(Math.max(0, Math.min(q.length - 1, nach)), 0, q.splice(von, 1)[0]); schlange = q; }
    function streiche(i) { const q = schlange.slice(); q.splice(i, 1); schlange = q; }
    /** Jetzt gleich. Was davor in der Schlange steht, bleibt liegen. */
    function zieheVor(i) { const q = schlange.slice(), x = q.splice(i, 1)[0]; schlange = [x].concat(q); weiter(1); }
    function lauter(d) { const t = Math.max(0, Math.min(100, f.ton + d)); f.stumm = false; f.ton = t; sag("Lautstärke " + Math.round(t) + " %"); zeig(); }
    function unt() { if (!unterTitel.length) return sag("Keine Untertitel dabei"); sag(untAn ? "Untertitel aus" : "Untertitel an"); f.spur("sub", untAn ? 0 : unterTitel[0].id); }
    function sprache(s) { const n = {de: "Deutsch", ger: "Deutsch", deu: "Deutsch", en: "Englisch", eng: "Englisch", fr: "Französisch", fre: "Französisch", fra: "Französisch", es: "Spanisch", spa: "Spanisch", it: "Italienisch", ita: "Italienisch", tr: "Türkisch", tur: "Türkisch", pl: "Polnisch", pol: "Polnisch", ja: "Japanisch", jpn: "Japanisch"}[s.sprache] || s.sprache; return [n, s.name].filter(Boolean).join(" · ") || "Spur " + s.id; }
    /** Tasten wie in YouTube. Gibt zurück, ob die Taste gegolten hat. */
    function taste(e) {
        const k = e.key, um = e.modifiers & Qt.ShiftModifier;
        if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier)) return false;
        if (k === Qt.Key_Space || k === Qt.Key_K) spiel();
        else if (k === Qt.Key_Left || k === Qt.Key_Right) { f.springe(k === Qt.Key_Left ? -5 : 5); zeig(); }
        else if (k === Qt.Key_J || k === Qt.Key_L) { f.springe(k === Qt.Key_J ? -10 : 10); zeig(); }
        else if (k === Qt.Key_Up || k === Qt.Key_Down) lauter(k === Qt.Key_Up ? 5 : -5);
        else if (k === Qt.Key_M) f.stumm = !f.stumm;
        else if (k === Qt.Key_C || k === Qt.Key_S) unt();
        else if (k === Qt.Key_F) wirt.fenster();
        else if (k === Qt.Key_B) tafel = tafel === "liste" ? "" : "liste";
        else if (k === Qt.Key_N && um) weiter(1);
        else if (k === Qt.Key_P && um) weiter(-1);
        else if (k === Qt.Key_Escape) { if (tafel) tafel = ""; else wirt.zurueck(); }
        else return false;
        return true;
    }

    Timer { id: ruhe; interval: 2600; running: true; onTriggered: if (!unten.hovered && !ziehen.pressed) w.an = false; else restart() }
    Timer { interval: 15000; repeat: true; running: w.offen && f.bereit && !f.pause && !f.ende && w.stelle >= 0 && !!(w.liste[w.stelle] || {}).rk; onTriggered: w.merken() }
    Timer { id: zettel; interval: 1600; onTriggered: w.hinweis = "" }
    Item { id: nichts; visible: false; property real pos: 0; property real dauer: 0; property real geladen: 0; property real ton: 100; property bool pause: true; property bool wartet: false; property bool bereit: false; property bool ende: false; property bool stumm: false; property bool wiederholen: false; property real tempo: 1; property string titel; property string technik; property string quelle; property var spuren: []; signal fehler(string text); function platz(x) {} function merken() {} }
    Loader { id: eigen; active: !w.fremd; anchors.fill: parent; sourceComponent: Film {} }
    Connections {
        target: w.f
        function onFehler(t) { meldung.text = t; w.zeig(); }
        function onEndeChanged() { if (w.f.ende && !w.f.wiederholen) { w.merken(); if (!w.weiter(1)) w.zeig(); } }
    }
    MouseArea {
        id: flaeche
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: w.da ? Qt.ArrowCursor : Qt.BlankCursor
        property point p0
        property bool zog
        onPositionChanged: m => { w.zeig(); if (pressed && !w.wirt.voll && !w.eingebettet && !zog && Math.hypot(m.x - p0.x, m.y - p0.y) > 8) { zog = true; w.wirt.schieben(); } }
        onPressed: m => { p0 = Qt.point(m.x, m.y); zog = false; }
        onClicked: { if (w.mini) return w.wirt.gross_(); if (w.tafel && f.quelle) w.tafel = ""; else if (!zog) klick.restart(); }
        onDoubleClicked: { klick.stop(); if (!w.mini) w.wirt.bildschirm(); }
        onWheel: r => w.rad ? w.rad(r.angleDelta.y > 0 ? -1 : 1) : w.lauter(r.angleDelta.y > 0 ? 5 : -5)
        Timer { id: klick; interval: 190; onTriggered: w.spiel() }   // sonst hielte ein Doppelklick das Video kurz an
    }

    Rectangle { visible: w.nurTon; anchors.centerIn: parent; anchors.verticalCenterOffset: -40; width: 150; height: 150; radius: 75; gradient: Gradient { GradientStop { position: 0; color: "#a98bff" } GradientStop { position: 1; color: "#6f4fd8" } } Bild { anchors.centerIn: parent; n: "music-note"; gr: 74 } }
    Wort { id: meldung; anchors.centerIn: parent; font.pixelSize: 18 }
    Column {
        visible: !f.quelle
        anchors.centerIn: parent
        spacing: 12
        Bild { n: "movie-open-outline"; gr: 54; farbe: Stil.matt; anchors.horizontalCenter: parent.horizontalCenter }
        Wort { text: w.eingebettet ? "" : "Video hierher ziehen"; color: Stil.matt; anchors.horizontalCenter: parent.horizontalCenter }
    }
    Row {   // drei Punkte, solange wirklich geladen wird
        visible: f.wartet && !!f.quelle && !meldung.text
        anchors.centerIn: parent
        spacing: 12
        Repeater { model: 3; Rectangle { width: 13; height: 13; radius: 7; color: "white"; SequentialAnimation on opacity { running: f.wartet && !!f.quelle && w.visible; loops: Animation.Infinite; PauseAnimation { duration: index * 140 } NumberAnimation { from: .3; to: 1; duration: 280 } NumberAnimation { to: .3; duration: 280 } PauseAnimation { duration: (2 - index) * 140 } } } }
    }
    Rectangle {
        visible: !!w.hinweis && !w.mini
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * .14
        width: hw.implicitWidth + 40; height: 40; radius: 20; color: Qt.rgba(.07, .08, .11, .86)
        Wort { id: hw; anchors.centerIn: parent; text: w.hinweis; font.weight: 600 }
    }

    Item {
        id: alles
        anchors.fill: parent
        opacity: w.da && !w.mini ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutQuad } }
        // Kein Kasten, nur ein weicher Schatten, damit die Zeichen auch auf hellen Bildern lesbar sind
        Rectangle { visible: !!f.quelle; width: parent.width; height: 96; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, .5) } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { visible: !!f.quelle; width: parent.width; height: 170; anchors.bottom: parent.bottom; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: .55; color: Qt.rgba(0, 0, 0, .28) } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, .66) } } }
        Wort { visible: !!f.quelle; x: 24; y: 16; height: 40; width: parent.width - fk.width - 60; text: w.name; font.pixelSize: 17; font.weight: 600 }
        Row {
            id: fk
            anchors { right: parent.right; top: parent.top; margins: 16 }
            spacing: 4
            Repeater {
                model: w.eingebettet ? [["close", () => w.wirt.schliessen()]] : [["minus", () => w.wirt.minimieren()], [w.wirt.fuellt ? "window-restore" : "window-maximize", () => w.wirt.fenster()], ["close", () => w.wirt.schliessen()]]
                Knopf { visible: !w.wirt.voll || w.eingebettet || index !== 1; leer: true; hoch: 40; n: modelData[0]; onKlick: modelData[1]() }
            }
        }

        // ---------- Leiste über die ganze Breite
        Item {
            id: leiste
            visible: !!f.quelle
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 84
            readonly property bool eng: width < 720
            readonly property bool zeiten: width >= 480     // vorn die Laufzeit, hinten was noch kommt. Auf ganz kleinen Bildern bleibt der Platz dem Balken
            Wort { id: zv; visible: leiste.zeiten; x: 20; y: 4; height: 24; text: w.zeit(bahn.jetzt * f.dauer); font.pixelSize: 14; font.weight: 500 }
            Wort { id: zr2; visible: leiste.zeiten; anchors { right: parent.right; rightMargin: 20 } y: 4; height: 24; text: "-" + w.zeit(f.dauer - Math.floor(bahn.jetzt * f.dauer)); font.pixelSize: 14; font.weight: 500 }
            HoverHandler { id: unten }
            MouseArea { anchors.fill: parent; hoverEnabled: true; onPositionChanged: w.zeig(); onWheel: r => w.lauter(r.angleDelta.y > 0 ? 5 : -5) }
            Item {
                id: bahn
                readonly property real rand: leiste.zeiten ? 20 + Math.max(zv.implicitWidth, zr2.implicitWidth) + 14 : 20
                x: rand; y: 4; width: parent.width - 2 * rand; height: 24
                readonly property real wo: Math.max(0, Math.min(1, ziehen.mouseX / width))
                readonly property real jetzt: ziehen.pressed ? wo : f.dauer ? Math.min(1, f.pos / f.dauer) : 0
                readonly property bool heiss: ziehen.containsMouse || ziehen.pressed
                readonly property real dick: heiss ? 7 : 4
                // Mit Kapiteln besteht der Balken aus Abschnitten mit kleinen Lücken, der unter der Maus wird dicker
                readonly property var teile: { const d = f.dauer, k = w.kapitel.filter(x => x.a < d); return d > 0 && k.length > 1 ? k.map((x, i) => ({a: i ? x.a / d : 0, b: i + 1 < k.length ? k[i + 1].a / d : 1})) : [{a: 0, b: 1}]; }
                Repeater {
                    model: bahn.teile
                    Item {
                        id: teil
                        readonly property real luecke: index < bahn.teile.length - 1 ? 3 : 0
                        readonly property bool dran: bahn.heiss && bahn.teile.length > 1 && bahn.wo >= modelData.a && bahn.wo < modelData.b
                        function bis(v) { return Math.max(0, Math.min(1, (v - modelData.a) / Math.max(1e-6, modelData.b - modelData.a))) * width; }
                        x: bahn.width * modelData.a; width: Math.max(2, bahn.width * (modelData.b - modelData.a) - luecke)
                        height: dran ? bahn.dick + 4 : bahn.dick
                        Behavior on height { NumberAnimation { duration: 90 } }
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property real ecke: bahn.teile.length > 1 ? 1.5 : height / 2
                        Rectangle { anchors.fill: parent; radius: teil.ecke; color: Qt.rgba(1, 1, 1, .28) }
                        Rectangle { height: parent.height; width: f.dauer ? teil.bis(f.geladen / f.dauer) : 0; radius: teil.ecke; color: Qt.rgba(1, 1, 1, .26) }
                        Rectangle { height: parent.height; width: teil.bis(bahn.jetzt); radius: teil.ecke; color: Stil.akzent }
                    }
                }
                Repeater { model: f.dauer > 0 ? w.marken : []; Rectangle { anchors.verticalCenter: parent.verticalCenter; x: bahn.width * modelData.a / f.dauer; width: Math.max(3, bahn.width * (Math.min(modelData.b, f.dauer) - modelData.a) / f.dauer); height: bahn.dick; color: modelData.farbe } }
                Rectangle { x: parent.width * bahn.jetzt - 8; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; radius: 8; color: "white"; scale: bahn.heiss ? 1 : .7; Behavior on scale { NumberAnimation { duration: Stil.kurz } } }
                Rectangle {   // über der Maus: Kapitel, darunter die Zeit
                    readonly property var k: w.kapitel.filter(x => x.a <= bahn.wo * f.dauer).pop() || null
                    visible: bahn.heiss && f.dauer > 0
                    x: Math.max(-bahn.x + 10, Math.min(leiste.width - bahn.x - width - 10, parent.width * bahn.wo - width / 2)); y: -height - 6
                    width: Math.max(74, Math.min(zk.implicitWidth, 340) + 28, zz.implicitWidth + 28); height: k ? 50 : 30; radius: k ? 18 : 15; color: Qt.rgba(.07, .08, .11, .92)
                    Wort { id: zk; visible: !!parent.k; y: 6; width: parent.width - 28; x: 14; height: 20; horizontalAlignment: Text.AlignHCenter; text: parent.k ? parent.k.t : ""; font.pixelSize: 14; font.weight: 600 }
                    Wort { id: zz; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 5 } height: 20; text: w.zeit(bahn.wo * f.dauer); font.pixelSize: 13; font.weight: 600; color: parent.k ? Stil.matt : Stil.ink }
                }
                MouseArea { id: ziehen; anchors { fill: parent; topMargin: -4; bottomMargin: -4 } hoverEnabled: true; onPositionChanged: w.zeig(); onReleased: { f.pos = bahn.wo * f.dauer; w.zeig(); } }
            }
            Row {
                x: 16; y: 32; spacing: 4
                Knopf { visible: !leiste.eng && w.stelle > 0; n: "skip-previous"; leer: true; hoch: 44; onKlick: w.weiter(-1) }
                Item { width: 46; height: 44; scale: mp.pressed ? .92 : 1; Behavior on scale { NumberAnimation { duration: Stil.kurz } } Rectangle { anchors.centerIn: parent; width: 44; height: 44; radius: 22; color: Qt.rgba(1, 1, 1, mp.containsMouse ? .2 : 0) } Bild { anchors.centerIn: parent; gr: 34; n: f.ende ? "replay" : f.pause ? "play" : "pause" } MouseArea { id: mp; anchors.fill: parent; hoverEnabled: true; onClicked: w.spiel() } }
                Knopf { visible: w.folgt; n: "skip-next"; leer: true; hoch: 44; onKlick: w.weiter(1) }
                Knopf { visible: !leiste.eng; n: "rewind-10"; leer: true; hoch: 44; onKlick: f.springe(-10) }
                Knopf { visible: !leiste.eng; n: "fast-forward-10"; leer: true; hoch: 44; onKlick: f.springe(10) }
                Knopf { n: f.stumm || !f.ton ? "volume-off" : "volume-high"; leer: true; hoch: 44; onKlick: f.stumm = !f.stumm }
                Item {
                    visible: !leiste.eng
                    width: 92; height: 44
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, .3); Rectangle { width: f.stumm ? 0 : parent.width * f.ton / 100; height: 4; radius: 2; color: "white" } }
                    Rectangle { x: (f.stumm ? 0 : parent.width * f.ton / 100) - 6; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: "white" }
                    MouseArea { anchors.fill: parent; function setz(m) { f.stumm = false; f.ton = Math.max(0, Math.min(100, m.x / width * 100)); } onPressed: m => setz(m); onPositionChanged: m => setz(m) }
                }
                Knopf { visible: !leiste.eng && w.kapitelNr >= 0; leer: w.tafel !== "kapitel"; hoch: 36; y: 4; width: Math.min(implicitWidth, Math.max(120, leiste.width - 690)); clip: true; text: w.kapitelNr >= 0 ? w.kapitel[w.kapitelNr].t + "  ›" : ""; onKlick: w.tafel = w.tafel === "kapitel" ? "" : "kapitel" }
            }
            Row {
                anchors { right: parent.right; rightMargin: 16 }
                y: 32; spacing: 4
                Item { visible: w.liste.length > 1 || w.schlange.length > 0; width: 44; height: 44
                    Knopf { anchors.fill: parent; n: "playlist-play"; leer: w.tafel !== "liste"; onKlick: w.tafel = w.tafel === "liste" ? "" : "liste" }
                    Rectangle { visible: w.schlange.length > 0; anchors { right: parent.right; top: parent.top } width: Math.max(18, zl.implicitWidth + 10); height: 18; radius: 9; color: Stil.akzent; Wort { id: zl; anchors.centerIn: parent; text: w.schlange.length; font.pixelSize: 11; font.weight: 700; color: Stil.aufAkzent } } }
                Knopf { visible: !leiste.eng && w.unterTitel.length > 0; n: w.untAn ? "closed-caption" : "closed-caption-outline"; leer: true; hoch: 44; onKlick: w.unt() }
                Knopf { n: "cog-outline"; leer: w.tafel !== "mehr"; hoch: 44; onKlick: w.tafel = w.tafel === "mehr" ? "" : "mehr" }
                Knopf { visible: w.eingebettet; n: "picture-in-picture-bottom-right"; leer: true; hoch: 44; onKlick: w.wirt.klein_() }
                Knopf { visible: !leiste.eng; n: w.wirt.fuellt ? "arrow-collapse-all" : "fit-to-page-outline"; leer: true; hoch: 44; onKlick: w.wirt.fenster() }
                Knopf { n: w.wirt.voll ? "fullscreen-exit" : "fullscreen"; leer: true; hoch: 44; onKlick: w.wirt.bildschirm() }
            }
        }
    }

    Item { id: drauf; anchors.fill: parent; visible: !w.mini }
    // ---------- Kleines Bild: nur das Nötigste
    Item {
        anchors.fill: parent
        visible: w.mini
        HoverHandler { id: mh }
        Item {
            anchors.fill: parent
            opacity: mh.hovered || f.pause || f.ende ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Stil.kurz } }
            Rectangle { anchors.fill: parent; radius: 18; color: Qt.rgba(0, 0, 0, .42) }
            Wort { x: 14; y: 6; height: 36; width: parent.width - 110; text: w.name; font.pixelSize: 13; font.weight: 600 }
            Row { anchors { right: parent.right; top: parent.top; margins: 6 } Knopf { n: "arrow-expand"; leer: true; hoch: 36; onKlick: w.wirt.gross_() } Knopf { n: "close"; leer: true; hoch: 36; onKlick: w.wirt.schliessen() } }
            Row { anchors.centerIn: parent; spacing: 6
                Knopf { visible: w.stelle > 0; n: "skip-previous"; leer: true; hoch: 42; anchors.verticalCenter: parent.verticalCenter; onKlick: w.weiter(-1) }
                Knopf { n: f.ende ? "replay" : f.pause ? "play" : "pause"; leer: true; hoch: 52; anchors.verticalCenter: parent.verticalCenter; onKlick: w.spiel() }
                Knopf { visible: w.folgt; n: "skip-next"; leer: true; hoch: 42; anchors.verticalCenter: parent.verticalCenter; onKlick: w.weiter(1) } }
            Wort { x: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; height: 24; text: w.zeit(f.pos) + " / " + w.zeit(f.dauer); font.pixelSize: 12 }
            Wort { visible: w.schlange.length > 0; anchors { right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: 8 } height: 24; text: w.schlange.length + " in der Warteschlange"; font.pixelSize: 12 }
        }
        Rectangle { anchors.bottom: parent.bottom; x: 12; width: parent.width - 24; height: 3; radius: 2; color: Qt.rgba(1, 1, 1, .26); Rectangle { height: 3; radius: 2; color: Stil.akzent; width: f.dauer ? parent.width * Math.min(1, f.pos / f.dauer) : 0 } }
    }

    // ---------- Zahnrad: Spuren, Tempo, Wiederholen
    Rectangle {
        visible: opacity > 0
        opacity: w.tafel === "mehr" && !w.mini ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Stil.kurz } }
        x: parent.width - width - 20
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
                Zeile { visible: w.liste.length > 1 || w.schlange.length > 0; text: "Warteschlange"; onKlick: w.tafel = "liste" }
                Repeater { model: w.extra; Zeile { text: modelData.t; da: !!modelData.da; onKlick: { w.tafel = ""; modelData.f(); } } }
                Titel { text: f.technik }
            }
        }
    }
    // ---------- Kapitel
    Rectangle {
        id: kap
        visible: !w.mini && anchors.rightMargin > -width
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right; topMargin: 66; bottomMargin: 96; rightMargin: w.tafel === "kapitel" && w.kapitel.length ? 20 : -width - 10 }
        Behavior on anchors.rightMargin { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutCubic } }
        width: Math.min(370, parent.width - 40)
        radius: 26
        color: Qt.rgba(.07, .08, .11, .93)
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: {} }
        Wort { x: 22; y: 10; height: 38; text: "Kapitel"; font.weight: 700 }
        Knopf { anchors { right: parent.right; rightMargin: 10 } y: 10; leer: true; hoch: 38; n: "close"; onKlick: w.tafel = "" }
        ListView {
            id: kl
            anchors { fill: parent; margins: 10; topMargin: 52 }
            clip: true; model: w.kapitel; boundsBehavior: Flickable.StopAtBounds
            currentIndex: w.kapitelNr
            highlightMoveDuration: 250
            delegate: Kapitelzeile { width: kl.width; k: modelData; an: index === w.kapitelNr; zeit: w.zeit(modelData.a); dauer: w.zeit((index + 1 < w.kapitel.length ? w.kapitel[index + 1].a : f.dauer) - modelData.a); onKlick: { f.pos = modelData.a; w.zeig(); } }
        }
    }
    component Kapitelzeile: Rectangle {
        id: kz
        property var k
        property bool an
        property string zeit
        property string dauer
        signal klick
        height: Math.max(48, kt.implicitHeight + 24); radius: 18
        color: an ? Qt.rgba(1, 1, 1, .16) : km.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"
        Rectangle { x: 12; y: 13; width: Math.max(50, kw.implicitWidth + 16); height: 22; radius: 8; color: kz.an ? Stil.akzent : Qt.rgba(.42, .75, .94, .2); Wort { id: kw; anchors.centerIn: parent; text: kz.zeit; font.pixelSize: 12; font.weight: 700; color: kz.an ? Stil.aufAkzent : Stil.akzent } }
        Wort { id: kt; x: 76; y: 12; width: parent.width - 138; text: kz.k ? kz.k.t : ""; wrapMode: Text.Wrap; maximumLineCount: 2; font.pixelSize: 14; font.weight: kz.an ? 700 : 400 }
        Wort { anchors { right: parent.right; rightMargin: 14 } y: 12; height: 24; text: kz.dauer; font.pixelSize: 12; color: Stil.matt }
        MouseArea { id: km; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: kz.klick() }
    }
    // ---------- Warteschlange, darunter der Rest des Ordners. Sonst eingeklappt
    Rectangle {
        id: kasten
        visible: !w.mini && anchors.rightMargin > -width
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right; topMargin: 66; bottomMargin: f.quelle ? 96 : 20; rightMargin: w.tafel === "liste" ? 20 : -width - 10 }
        Behavior on anchors.rightMargin { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutCubic } }
        width: Math.min(370, parent.width - 40)
        radius: 26
        color: Qt.rgba(.07, .08, .11, .93)
        property int griff: -1      // diese Zeile der Warteschlange wird gerade verschoben
        property int ziel: -1
        readonly property var zeilen: {
            const alle = w.liste.map((x, i) => ({name: x.name, i}));
            if (!w.schlange.length || w.stelle < 0) return alle.length ? [{kopf: w.stelle < 0 ? "In diesem Ordner" : "Wiedergabe"}].concat(alle) : [];
            const rest = alle.slice(w.stelle + 1);
            return [{kopf: "Läuft gerade"}, alle[w.stelle], {kopf: "Warteschlange", leeren: true}].concat(w.schlange.map((x, i) => ({name: x.name, q: i})), rest.length ? [{kopf: "Danach"}].concat(rest) : []);
        }
        MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: {} }
        ListView {
            id: lv
            anchors { fill: parent; margins: 10 }
            clip: true
            model: kasten.zeilen
            boundsBehavior: Flickable.StopAtBounds
            interactive: kasten.griff < 0
            delegate: Item {
                id: zl2
                readonly property var d: modelData
                readonly property bool kopf: !!d.kopf
                readonly property bool inQ: d.q !== undefined
                readonly property bool jetzt: !kopf && !inQ && d.i === w.stelle
                width: lv.width; height: kopf ? 38 : 44
                opacity: inQ && kasten.griff === d.q ? .5 : 1
                Wort { visible: zl2.kopf; x: 12; height: 38; text: zl2.d.kopf || ""; font.pixelSize: 13; font.weight: 700; color: Stil.matt }
                Knopf { visible: !!zl2.d.leeren; anchors { right: parent.right; verticalCenter: parent.verticalCenter } leer: true; hoch: 30; text: "Leeren"; onKlick: w.schlange = [] }
                Rectangle {
                    visible: !zl2.kopf
                    anchors.fill: parent; radius: 18
                    color: zl2.jetzt ? Qt.rgba(1, 1, 1, .16) : zh.hovered ? Qt.rgba(1, 1, 1, .08) : "transparent"
                    HoverHandler { id: zh }
                    Bild { x: 12; anchors.verticalCenter: parent.verticalCenter; n: zl2.jetzt ? "play" : zl2.inQ ? "drag-vertical" : "movie-open-outline"; gr: 20; farbe: zl2.jetzt ? Stil.akzent : Stil.matt }
                    Wort { x: 44; width: parent.width - (zh.hovered ? 90 : 56); height: 44; text: zl2.d.name || ""; font.pixelSize: 14; font.weight: zl2.jetzt ? 600 : 400 }
                    MouseArea { anchors.fill: parent; onClicked: zl2.inQ ? w.zieheVor(zl2.d.q) : w.oeffne(w.liste, zl2.d.i) }
                    MouseArea {   // am Griff verschieben
                        enabled: zl2.inQ; visible: enabled; width: 40; height: parent.height; cursorShape: Qt.SizeVerCursor; preventStealing: true
                        onPressed: { kasten.griff = zl2.d.q; kasten.ziel = zl2.d.q; }
                        onPositionChanged: m => { const y = mapToItem(lv.contentItem, 0, m.y).y - 120; kasten.ziel = Math.max(0, Math.min(w.schlange.length - 1, Math.floor(y / 44))); }
                        onReleased: { const a = kasten.griff, b = kasten.ziel; kasten.griff = -1; if (a >= 0 && a !== b) Qt.callLater(w.ruecke, a, b); }
                        onCanceled: kasten.griff = -1
                    }
                    Knopf { visible: zh.hovered && !zl2.jetzt; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } leer: true; hoch: 36; n: zl2.inQ ? "close" : "playlist-plus"; onKlick: zl2.inQ ? Qt.callLater(w.streiche, zl2.d.q) : Qt.callLater(w.reihe, [w.liste[zl2.d.i]], false) }
                }
                Rectangle { visible: zl2.inQ && kasten.griff >= 0 && kasten.ziel === zl2.d.q && kasten.griff !== zl2.d.q; width: parent.width; height: 3; radius: 2; color: Stil.akzent; y: kasten.ziel > kasten.griff ? parent.height - 2 : -1 }
            }
        }
    }
}
