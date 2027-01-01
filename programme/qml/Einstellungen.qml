import QtQuick
import QtQuick.Window
import "."

// Einstellungen: Aussehen, Hintergrund, Schreibtisch, Leiste, Anmelden, Bildschirme und Konto. Angewendet wird alles sofort.
// Den Stand führt die Startseite, sie schickt ihn über den Dienst dieses Laptops (web/os.js, „stand“)
Programm {
    id: w
    merkname: "einstellungen"
    zeichen: "cog"
    farbe: "#9aa8c4"
    kopf: "Einstellungen"
    title: "Einstellungen"
    unter: (punkte.find(p => p.id === ort) || {}).t || ""
    property var d: ({})                            // Stand der Startseite
    property var h: null                            // Anmelden: Finger, Gesicht
    property var schirme: []
    property var o: null                            // Zustand des Laptops
    property bool sammeln: false
    property real gemeldet: 0
    readonly property var s: d.s || {}
    readonly property var ich: d.ich || {}
    readonly property bool bereit: !!d.s
    ort: "look"
    punkte: [{kopf: "Aussehen"}, {id: "look", t: "Design", n: "palette"}, {id: "paper", t: "Hintergrund", n: "image-outline"}, {id: "home", t: "Schreibtisch", n: "home-outline"}, {id: "dock", t: "Leiste", n: "dock-bottom"}, {id: "lay", t: "Andocken", n: "view-dashboard-variant-outline"}, {kopf: "Laptop"}, {id: "hello", t: "Anmelden", n: "face-recognition"}, {id: "pc", t: "Bildschirme und Geräte", n: "laptop"}, {kopf: "Dienste"}, {id: "find", t: "Suche", n: "magnify"}, {id: "house", t: "Zuhause", n: "home-assistant"}, {id: "me", t: "Konto", n: "account-circle"}]
    onGehe: id => { ort = id; rolle.geh(0, true); betrete(); }
    Component.onCompleted: { const m = /^(?:rp:)?(\w+)$/.exec(start || ""); if (m && punkte.some(p => p.id === m[1])) ort = m[1]; lade(); betrete(); }
    Connections { target: dienst; function onStand() { if (dienst.da && !w.bereit) { w.lade(); w.betrete(); } } }
    onActiveChanged: if (active) { lade(); betrete(); }
    Timer { interval: w.eilig > 0 ? 180 : 2000; repeat: true; running: w.visible && (w.active || w.eilig > 0 || !w.bereit); onTriggered: { if (w.eilig > 0) w.eilig--; w.lade(); if (w.ort === "hello") w.ladeHello(); } }
    property int eilig: 0
    function tasten() { halt.forceActiveFocus(); }
    function lade() {
        if (!dienst.da) return;
        dienst.frage("os/stand", {seit: d.rev || 0}, (r, e) => { if (e || !r.s) { if (!e && !bereit) setz({do: "stand"}, true); return; } const y = rolle.ziel.contentY; d = r; Qt.callLater(() => { rolle.ziel.contentY = Math.min(y, rolle.weit); }); if (r.fehler && r.fehler.n > gemeldet) { if (gemeldet || r.fehler.n > Date.now() - 4000) sag(r.fehler.t); gemeldet = r.fehler.n; } });
    }
    function betrete() {
        if (!dienst.da) return;
        if (ort === "hello") ladeHello();
        if (ort === "pc") { dienst.frage("os/screen", {}, (r, e) => { if (!e) schirme = r.liste || []; }); dienst.frage("os/state", {}, (r, e) => { if (!e) o = r; }); }
        if (ort === "house") setz({do: "bretter"}, true);
        if (ort === "paper" && bereit && !d.fotos.q && !d.fotos.l.length && !d.fotos.busy) setz({do: "suche", q: ""}, true);
        if (ort === "paper" && bereit && d.show.src === "album" && !d.alben) setz({do: "alben"}, true);
    }
    onBereitChanged: if (bereit) betrete()
    function ladeHello() { dienst.frage("os/hello", {}, (r, e) => { if (!e && JSON.stringify(h) !== JSON.stringify(r)) h = r; }); }
    function setz(a, still) { eilig = 14; dienst.tu("x/bereich", {key: "_setz", arg: a}, (r, e) => { if (e && !still) sag(e); }); }
    function setze(k, v) { const x = Object.assign({}, d), n = {}; n[k] = v; x.s = Object.assign({}, s, n); d = x; setz({do: "setze", d: n}); }   // gleich zeigen, nicht erst nach der Antwort
    function tu(was, b, text) { dienst.tu("os/" + was, b, (r, e) => { if (e) return frage.frage({t: "Das hat nicht geklappt", s: e, ja: "Gut"}); if (text) sag(text); betrete(); }); }
    function liste(k, v, um) { const a = (s[k] || []).slice(); const i = a.indexOf(v); if (um) { if (i > 0) { a[i] = a[i - 1]; a[i - 1] = v; } } else if (i >= 0) a.splice(i, 1); else a.push(v); setze(k, a); }
    function verbinden() {
        if (!ich.ha) return frage.frage({t: "Mit deinem Server verbinden", s: "Adresse von Home Assistant, zum Beispiel https://ha.example.com", feld: "https://", ja: "Verbinden", f: u => tu("link", {url: u}, "Wird verbunden")});
        dienst.tu("os/login", {on: true}, (r, e) => { if (e) return sag(e); setz({do: "neu"}); close(); });
    }

    component Wahl: Row { property var l: []; property string k; property bool geht: true; spacing: 7; Repeater { model: parent.l; Knopf { text: modelData[1]; n: modelData[2] || ""; an: w.s[parent.k] === modelData[0]; onKlick: w.setze(parent.k, modelData[0]) } } }
    component Schalter: Kachel { property string k; property bool an: !!w.s[k]; klickbar: true; farbe: an ? Stil.akzent : Stil.matt; onKlick: w.setze(k, !an); Umleger { an: parent.parent.an } }
    component Umleger: Rectangle { property bool an: false; width: 50; height: 30; radius: 15; color: an ? Stil.akzent : Stil.knopf; Behavior on color { ColorAnimation { duration: Stil.kurz } } Rectangle { x: parent.an ? 23 : 3; y: 3; width: 24; height: 24; radius: 12; color: "white"; Behavior on x { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutCubic } } } }
    component Punkt: Kachel { property string k; property var v; property bool an: w.s[k] === v; klickbar: true; farbe: an ? Stil.akzent : Stil.matt; onKlick: w.setze(k, v); Bild { n: parent.parent.an ? "check-circle" : "circle-outline"; gr: 26; farbe: parent.parent.an ? Stil.akzent : Stil.matt } }
    component Reihenfolge: Grid {
        id: rf
        property string k
        property var alle: []                       // [id, Name, Zeichen, Farbe]
        readonly property var l: { const a = w.s[k] || []; return a.map(x => alle.find(y => y[0] === x)).filter(Boolean).concat(alle.filter(y => !a.includes(y[0]))); }
        width: parent.width; columns: width > 760 ? 2 : 1; spacing: 8
        Repeater { model: rf.l.length; Kachel { readonly property var e_: rf.l[index] || ["", ""]; readonly property int pos: (w.s[rf.k] || []).indexOf(e_[0]); width: (rf.width - (rf.columns - 1) * 8) / rf.columns; n: e_[2] || "information-outline"; farbe: pos >= 0 ? e_[3] || Stil.akzent : Stil.matt; t: e_[1]; s: pos >= 0 ? "Sichtbar" : "Ausgeblendet"; klickbar: true; onKlick: w.liste(rf.k, e_[0]); Knopf { visible: parent.parent.pos > 0; n: "arrow-up"; onKlick: w.liste(rf.k, parent.parent.e_[0], true) } Umleger { anchors.verticalCenter: parent.verticalCenter; an: parent.parent.pos >= 0 } } }
    }
    component Teil: Column { width: parent ? parent.width : 300; spacing: 8 }
    component Zeilen: Flow { width: parent ? parent.width : 300; spacing: 7 }

    component Design: Teil {
        Abschnitt { t: "Design" }
        Grid {
            id: dg
            width: parent.width; columns: Math.max(2, Math.floor(width / 220)); spacing: 12
            Repeater {
                model: w.d.designs || []
                Item {
                    readonly property string k: modelData[0]
                    readonly property bool an: w.s.design === k
                    readonly property bool hell: k === "light" || k === "frosted_light"
                    readonly property bool schlicht: ["dark", "light", "oled", "mirror"].includes(k)
                    readonly property color fl: k === "dark" ? "#1d1e22" : k === "light" ? "#ffffff" : k === "oled" ? "#111216" : k === "mirror" ? "#000000" : hell ? Qt.rgba(1, 1, 1, .62) : k === "liquid" ? Qt.rgba(.06, .07, .09, .32) : Qt.rgba(.09, .09, .11, .5)
                    width: (dg.width - (dg.columns - 1) * 12) / dg.columns; height: width * .62 + 32
                    Rectangle {
                        id: vor
                        width: parent.width; height: parent.height - 32; radius: 20; clip: true
                        color: parent.k === "light" ? "#e6eaf0" : parent.k === "dark" ? "#111214" : "#000000"
                        Rundbild { visible: !parent.parent.schlicht; anchors.fill: parent; radius: 20; quelle: !w.d.bilder ? "" : w.d.bilder[parent.parent.hell ? "morning" : w.d.bilder[w.d.paper] ? w.d.paper : "sea"] || "" }
                        Rectangle { x: 14; y: 14; width: parent.width - 28; height: 22; radius: 11; color: parent.parent.fl; border.color: Qt.rgba(1, 1, 1, parent.parent.hell ? .5 : .16) }
                        Row { x: 14; y: 46; spacing: 8; Repeater { model: 3; Rectangle { width: (vor.width - 44) / 3; height: vor.height - 92; radius: 12; color: vor.parent.fl; border.color: Qt.rgba(1, 1, 1, vor.parent.hell ? .5 : .16) } } }
                        Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 } width: 108; height: 26; radius: 13; color: parent.parent.fl; border.color: Qt.rgba(1, 1, 1, .16); Row { anchors.centerIn: parent; spacing: 5; Repeater { model: ["#5aa2ff", "#ff7eb0", "#f5b84a", "#4fd0c0", "#a98bff"]; Rectangle { width: 14; height: 14; radius: w.s.shape === "eckig" ? 4 : 7; color: modelData } } } }
                        Rectangle { anchors.fill: parent; radius: 20; color: "transparent"; border.width: parent.parent.an ? 3 : 1; border.color: parent.parent.an ? Stil.akzent : Stil.linie }
                    }
                    Wort { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } height: 26; text: modelData[1]; font.weight: parent.an ? 700 : 500; color: parent.an ? Stil.akzent : Stil.ink }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: w.setze("design", parent.k) }
                }
            }
        }
        Abschnitt { t: "Aussehen" }
        Regler { n: "opacity"; t: "Durchsicht"; s: "Wie viel vom Hintergrund durch Fenster und Leiste scheint"; einheit: "%"; von: 5; bis: 96; wert: 100 - (w.s.alpha || 0); onGeaendert: v => w.setze("alpha", 100 - v) }
        Regler { n: "blur"; t: "Unschärfe der Flächen"; s: "Milchglas hinter Fenstern, Leiste und Menüs"; einheit: "%"; von: 0; bis: 100; wert: (w.s.blur || 0) * 2; onGeaendert: v => w.setze("blur", Math.round(v / 2)) }
        Regler { n: "image-filter-center-focus"; t: "Hintergrund unscharf"; s: "Solange ein Fenster oder die Suche offen ist"; einheit: "%"; von: 0; bis: 100; wert: w.s.back || 0; onGeaendert: v => w.setze("back", v < 3 ? 0 : v) }
        Kachel { n: "shape-outline"; t: "Symbolform"; Wahl { k: "shape"; l: [["rund", "Rund"], ["eckig", "Eckig"]] } }
        Kachel { n: "palette-swatch"; t: "Farbe"; s: "Für Auswahl, Regler und Knöpfe"; Wahl { k: "accent"; l: [["bild", "Aus dem Bild"], ["blau", "Blau"]] } }
        Abschnitt { t: "Bewegung" }
        Kachel { n: "waveform"; t: "Art"; Wahl { k: "move"; l: [["federnd", "Federnd"], ["ruhig", "Ruhig"]] } }
        Kachel { n: "speedometer"; t: "Tempo"; Wahl { k: "speed"; l: [["gemuetlich", "Gemütlich"], ["normal", "Normal"], ["flott", "Flott"]] } }
        Schalter { k: "anim"; n: "animation-play-outline"; t: "Übergänge"; s: "Fenster wachsen aus dem Symbol heraus" }
        Schalter { visible: !!w.ich.in; k: "sync"; n: "sync"; t: "Auch in Home Assistant"; s: "Dasselbe Design für Rondo und alle Dashboards" }
    }
    component Hintergrund: Teil {
        id: hg
        readonly property var f: w.d.fotos || {l: []}
        readonly property var sh: w.d.show || {l: []}
        readonly property var themen: [["Beliebt", ""], ["Berge", "mountain landscape"], ["Meer", "sea coast sunset"], ["Wald", "forest"], ["Polarlicht", "aurora borealis"], ["Sterne", "milky way night sky"], ["Stadt bei Nacht", "skyline night"], ["Wüste", "desert dunes"], ["Seen", "mountain lake"], ["Winter", "winter snow landscape"], ["Herbst", "autumn landscape"], ["Weltall", "nebula galaxy"], ["Architektur", "modern architecture"]]
        Abschnitt { t: "Diashow" }
        Kachel { n: "play-box-multiple-outline"; farbe: hg.sh.on ? Stil.akzent : Stil.matt; t: "Hintergrund wechselt von selbst"; s: w.d.format ? "Gilt für dieses Bildschirmformat" : "Auf allen Geräten dasselbe Bild"; klickbar: true; onKlick: w.setz({do: "schau", d: {on: !hg.sh.on}}); Knopf { visible: !!hg.sh.on; text: "Nächstes Bild"; n: "skip-next"; onKlick: w.setz({do: "weiter"}) } Umleger { anchors.verticalCenter: parent.verticalCenter; an: !!hg.sh.on } }
        Zeilen { visible: !!hg.sh.on; Repeater { model: [["web", "Thema aus dem Internet"], ["album", "Eigenes Album"], ["own", "Eigene Auswahl" + (hg.sh.l.length ? "  ·  " + hg.sh.l.length : "")]]; Knopf { text: modelData[1]; an: hg.sh.src === modelData[0]; onKlick: { w.sammeln = false; w.setz({do: "schau", d: {src: modelData[0]}}); if (modelData[0] === "album") w.setz({do: "alben"}); } } } }
        Zeilen { visible: !!hg.sh.on && hg.sh.src === "web"; Repeater { model: hg.themen; Knopf { text: modelData[0]; hoch: 34; an: (hg.sh.q || "") === modelData[1]; onKlick: w.setz({do: "schau", d: {q: modelData[1], name: modelData[0], web: hg.f.src === "wallhaven" ? "wallhaven" : "commons"}}) } } }
        Zeilen { visible: !!hg.sh.on && hg.sh.src === "album"; Wort { visible: !w.d.alben || !w.d.alben.length; height: 34; color: Stil.matt; text: w.d.alben ? "Dafür muss Immich in RAIDPool verbunden sein." : "Alben werden geladen …" } Repeater { model: w.d.alben || []; Knopf { text: modelData[1]; hoch: 34; an: hg.sh.album === modelData[0]; onKlick: w.setz({do: "schau", d: {album: modelData[0]}}) } } }
        Zeilen { visible: !!hg.sh.on && hg.sh.src === "own"; Knopf { text: w.sammeln ? "Sammeln beenden" : "Bilder sammeln"; n: w.sammeln ? "check" : "plus"; an: w.sammeln; onKlick: w.sammeln = !w.sammeln } Wort { height: 38; color: Stil.matt; text: w.sammeln ? "Tippe unten Fotos an, um sie aufzunehmen oder herauszunehmen." : "Such dir unten Bilder zusammen, die sich abwechseln sollen." } }
        Zeilen { visible: !!hg.sh.on; Repeater { model: w.d.takte || []; Knopf { text: modelData[1]; hoch: 34; an: hg.sh.every === modelData[0]; onKlick: w.setz({do: "schau", d: {every: modelData[0]}}) } } Knopf { text: "Gemischt"; n: "shuffle-variant"; hoch: 34; an: !!hg.sh.mix; onKlick: w.setz({do: "schau", d: {mix: !hg.sh.mix}}) } }
        Abschnitt { t: "Gezeichnet"; s: w.d.credit ? "Jetzt: " + w.d.credit.t + ", " + w.d.credit.by : "" }
        Zeilen {
            spacing: 12
            Rundbild { visible: !!w.d.jetzt; width: 176; height: 110; radius: 18; quelle: w.d.jetzt || ""; Rectangle { anchors.fill: parent; radius: 18; color: "transparent"; border { width: 3; color: Stil.akzent } } }
            Repeater { model: w.d.papers || []; Rundbild { width: 176; height: 110; radius: 18; quelle: w.d.bilder ? w.d.bilder[modelData[0]] || "" : ""; Rectangle { anchors.fill: parent; radius: 18; color: "transparent"; border { width: w.d.paper === modelData[0] ? 3 : 0; color: Stil.akzent } } Wort { x: 12; anchors.bottom: parent.bottom; height: 30; text: modelData[1]; font.pixelSize: 13; font.weight: 700 } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: w.setz({do: "bild", v: modelData[0]}) } } }
        }
        Abschnitt { t: "Fotos"; s: "Eigene Bilder: in Fotos öffnen und „Als Hintergrund“ wählen" }
        Zeilen {
            Suchfeld { width: 280; leer: "Fotos im Internet suchen"; ruhe: 900; onLos: t => { if (t) w.setz({do: "suche", q: t}); } }
            Repeater { model: hg.themen; Knopf { text: modelData[0]; an: hg.f.q === modelData[1]; onKlick: w.setz({do: "suche", q: modelData[1]}) } }
        }
        Zeilen {
            Repeater { model: [["wallhaven", "Wallhaven", "star-outline"], ["", "Wikimedia", "wikipedia"]]; Knopf { text: modelData[1]; n: modelData[2]; hoch: 34; an: (hg.f.src || "") === modelData[0]; onKlick: w.setz({do: "suche", src: modelData[0]}) } }
            Item { width: 14; height: 1 }
            Repeater { model: [["", "Alle Formate"], ["16:9", "16:9"], ["21:9", "21:9"], ["32:9", "32:9"], ["hoch", "Hochformat"]]; Knopf { text: modelData[1] + (modelData[0] && modelData[0] === w.d.format ? "  ·  dein Bildschirm" : ""); hoch: 34; an: hg.f.f === modelData[0]; onKlick: w.setz({do: "suche", f: modelData[0]}) } }
        }
        Wort { visible: !!hg.f.err || !hg.f.l.length; width: parent.width; height: 50; color: Stil.matt; text: hg.f.err || (hg.f.busy ? "Fotos werden gesucht …" : "Dazu gibt es keine passenden Fotos. Versuche ein anderes Format oder englische Begriffe.") }
        Grid {
            id: fg
            readonly property real v: hg.f.f === "hoch" ? 1.5 : hg.f.f === "32:9" ? .28 : hg.f.f === "21:9" ? .43 : .6
            width: parent.width; columns: Math.max(2, Math.floor(width / (v < .5 ? 380 : 230))); spacing: 10
            Repeater {
                model: hg.f.l.length
                Rundbild {
                    readonly property var e_: hg.f.l[index] || {}
                    readonly property bool an: !!(w.sammeln ? e_.mein : e_.on)
                    width: (fg.width - (fg.columns - 1) * 10) / fg.columns; height: width * fg.v; radius: 18
                    quelle: e_.thumb ? dienst.adresse("os/foto", {u: e_.thumb}) : ""
                    Rectangle { anchors.fill: parent; radius: 18; color: fm.containsMouse ? Qt.rgba(0, 0, 0, .35) : "transparent"; border { width: parent.an ? 4 : 0; color: Stil.akzent } Wort { visible: fm.containsMouse; x: 12; width: parent.width - 24; anchors.bottom: parent.bottom; height: 32; font.pixelSize: 12; text: (parent.parent.e_.by || "Unbekannt") + ", " + (parent.parent.e_.lic || "") } Bild { visible: parent.parent.an; anchors { right: parent.right; top: parent.top; margins: 10 } n: "check-circle"; gr: 26; farbe: Stil.akzent } }
                    MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { w.sag(w.sammeln ? "Auswahl wird geändert" : "Bild wird geladen"); w.eilig = 60; w.setz({do: w.sammeln ? "sammeln" : "foto", i: index}); } }
                }
            }
        }
        Knopf { visible: hg.f.l.length > 0 && !hg.f.end; anchors.horizontalCenter: parent.horizontalCenter; text: hg.f.busy ? "Lädt …" : "Mehr laden"; n: "chevron-down"; enabled: !hg.f.busy; onKlick: w.setz({do: "mehr"}) }
        Wort { visible: hg.f.l.length > 0; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; font.pixelSize: 13; color: Stil.matt; text: hg.f.src === "wallhaven" ? "Bilder von wallhaven.cc. Die Rechte liegen bei den Urhebern, gedacht für deinen eigenen Bildschirm." : "Fotos von Wikimedia Commons, frei nutzbar mit Nennung des Namens." }
    }
    component Tisch: Teil {
        Abschnitt { t: "Aufbau" }
        Punkt { k: "home"; v: "minimal"; n: "clock-outline"; t: "Minimal"; s: "Uhr, Suche und Hinweise" }
        Punkt { k: "home"; v: "widgets"; n: "widgets-outline"; t: "Mit Widgets"; s: "Dazu Speicher, Auslastung und Fotos" }
        Kachel { n: "monitor"; farbe: w.d.tisch ? Stil.akzent : Stil.matt; t: "Uhr und Suche vom System zeichnen"; s: "Schneller und sofort da. Aus zeigt die bisherige Fassung der Startseite"; klickbar: true; onKlick: w.setz({do: "tisch", an: !w.d.tisch}); Umleger { an: !!w.d.tisch } }
        Abschnitt { t: "Hinweise unter der Suche"; s: w.ich.in ? "" : "Die meisten kommen von deinem Server" }
        Reihenfolge { k: "chips"; alle: w.d.chips || [] }
    }
    component Docken: Teil {
        Abschnitt { t: "Aufteilungen beim Andocken"; s: (w.d.lays || []).filter(x => x.on).length + " werden gezeigt" }
        Wort { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3; color: Stil.matt; text: "Sie erscheinen, wenn du ein Fenster an den oberen Rand ziehst. Tippe an, was du sehen willst. " + (w.d.breit ? "Gilt für breite Bildschirme, ein normaler Bildschirm hat seine eigene Auswahl." : "Gilt für normale Bildschirme, ein breiter hat seine eigene Auswahl.") }
        Zeilen {
            spacing: 12
            Repeater {
                model: w.d.lays || []
                Rectangle {
                    id: ly
                    readonly property var e_: modelData
                    width: 190; height: 112; radius: 20; color: lm.containsMouse ? Qt.rgba(1, 1, 1, .14) : Stil.flaeche; border { width: e_.on ? 2 : 0; color: Stil.akzent }
                    Item { x: 16; y: 14; width: 158; height: 62; Repeater { model: ly.e_.l; Rectangle { x: modelData[0] * 158 + 2; y: modelData[1] * 62 + 2; width: modelData[2] * 158 - 4; height: modelData[3] * 62 - 4; radius: 6; color: ly.e_.on ? Stil.akzent : Stil.knopf; opacity: ly.e_.on ? .75 : 1 } } }
                    Bild { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 9 } n: ly.e_.own ? "close" : ly.e_.on ? "check-circle" : "circle-outline"; gr: 20; farbe: ly.e_.on ? Stil.akzent : Stil.matt }
                    MouseArea { id: lm; anchors.fill: parent; hoverEnabled: true; onClicked: w.setz({do: "lay", id: ly.e_.id, own: ly.e_.own}) }
                }
            }
        }
        Kachel { n: "plus"; t: "Eigene Aufteilung"; s: "Breite der Spalten in Prozent, zwei bis sechs Zahlen"; Knopf { an: true; text: "Hinzufügen"; onKlick: w.frage.frage({t: "Eigene Aufteilung", s: "Zwei bis sechs Zahlen, zusammen 100. Zum Beispiel: 30 40 30", feld: "30 40 30", ja: "Hinzufügen", pruefe: t => { const c = (t.match(/\d+/g) || []).map(Number), n = c.reduce((a, b) => a + b, 0); return c.length < 2 || c.length > 6 || c.some(x => x < 10) ? "Bitte zwei bis sechs Zahlen, jede mindestens 10" : Math.abs(n - 100) > 1 ? "Zusammen sind das " + n + " Prozent, es müssen 100 sein" : ""; }, f: t => w.setz({do: "lay", c: t.match(/\d+/g).map(Number)})}) } }
    }
    component Hallo: Teil {
        id: ha_
        readonly property var h: w.h || {cams: [], face: [], readers: [], seen: [], job: {}}
        readonly property var j: h.job || {}
        readonly property var cam: h.cams[0]
        readonly property bool kennt: !!cam && h.face.includes(cam.n)
        readonly property var treiber: h.finger ? null : (h.readers || []).find(x => x.pkg)
        readonly property var fremd: h.finger || treiber ? null : (h.readers || [])[0]
        Abschnitt { t: "Womit du dich anmeldest" }
        Kachel {
            n: "fingerprint"; farbe: "#5fd08a"; t: "Fingerabdruck"
            s: !w.h ? "Wird geprüft …" : ha_.h.driver === "run" ? "Der Treiber wird installiert" : ha_.h.driver === "bad" ? "Der Treiber ließ sich nicht installieren. Bitte noch einmal versuchen" : ha_.treiber ? "Leser gefunden, es fehlt nur der Treiber" : ha_.fremd ? "Leser gefunden, aber noch nicht unterstützt: " + ha_.fremd.n : !ha_.h.finger ? "Es ist kein Leser zu sehen" : ha_.h.fingers ? ha_.h.fingers === 1 ? "1 Finger angelernt" : ha_.h.fingers + " Finger angelernt" : "Bereit, noch kein Finger angelernt"
            Knopf { visible: !!ha_.treiber && ha_.h.driver !== "run"; an: true; text: "Treiber laden"; onKlick: w.frage.frage({t: "Treiber für den Fingerabdruckleser laden?", s: "Er stammt von Broadcom, ist nicht quelloffen und kommt aus der Paketquelle des Ubuntu-Entwicklers, der ihn pflegt. Beim ersten Mal kann er die Firmware des Lesers erneuern, das lässt sich nicht zurücknehmen. Danach bitte einmal neu starten.", ja: "Laden", f: () => w.tu("hello", {do: "driver"})}) }
            Knopf { visible: !!ha_.h.finger; an: !ha_.h.fingers; text: ha_.h.fingers ? "Verwalten" : "Einrichten"; onKlick: w.tu("hello", {do: "finger"}) }
        }
        Kachel {
            n: "face-recognition"; farbe: "#a98bff"; t: "Gesicht"
            voll: ha_.j.state === "run" ? ha_.j.pct || 0 : -1; r: ha_.j.state === "run" ? (ha_.j.pct || 0) + " %" : ""
            s: !w.h ? "Wird geprüft …" : ha_.j.state === "run" || ha_.j.state === "bad" ? ha_.j.text || "" : !ha_.cam ? (ha_.h.face.length ? "Angelernt, aber die Kamera dafür ist gerade nicht angeschlossen" : !ha_.h.seen.length ? "Es ist keine Kamera zu sehen" : ha_.h.seen.every(x => x.roh) ? "Die eingebaute Kamera liefert unter Linux kein Infrarotbild. Mit einer USB-Kamera mit Infrarot geht es" : "Keine Infrarot-Kamera erkannt. Gefunden: " + ha_.h.seen.filter((x, i, l) => l.findIndex(y => y.n === x.n) === i).map(x => x.n).join(", ")) : (ha_.cam.ext ? "Externe" : "Eingebaute") + " Kamera, " + (ha_.kennt ? "angelernt" : ha_.h.face.length ? "hier noch nicht angelernt" : "bereit")
            Knopf { visible: !!ha_.cam && ha_.j.state !== "run"; an: !ha_.kennt; text: ha_.kennt ? "Neu anlernen" : ha_.h.face.length ? "Auch hier anlernen" : "Einrichten"; onKlick: { w.sag("Bestätige gleich mit deinem Passwort und schau dann in die Kamera"); w.tu("hello", {do: "learn"}); } }
            Knopf { visible: ha_.h.face.length > 0 && ha_.j.state !== "run"; text: "Löschen"; onKlick: w.frage.frage({t: "Gesicht löschen?", s: "Es wird für alle Kameras gelöscht. Danach meldest du dich wieder mit Finger oder Passwort an.", ja: "Löschen", rot: true, f: () => w.tu("hello", {do: "forget"})}) }
        }
        Kachel { n: "form-textbox-password"; t: "Passwort"; s: "Funktioniert immer, auch wenn Finger oder Gesicht nicht erkannt werden"; Knopf { text: "Ändern"; onKlick: w.tu("settings", {p: "users"}) } }
        Abschnitt { t: "Was im Gerät steckt"; s: "Hilft, wenn etwas nicht erkannt wird" }
        Repeater { model: ha_.h.readers || []; Kachel { n: "fingerprint"; farbe: "#5fd08a"; t: /^\d+$/.test(modelData.n) ? "Fingerabdruckleser " + modelData.n : modelData.n; s: modelData.id || "" } }
        Repeater { model: ha_.h.seen || []; Kachel { n: modelData.ir ? "cctv" : "webcam"; farbe: modelData.ir ? "#a98bff" : Stil.akzent; t: modelData.n; s: modelData.roh ? "Intel IPU6. Für die Anmeldung mit Gesicht nicht nutzbar" : (modelData.id || "ohne USB") + ", " + modelData.fm.join(" ") + (modelData.ir ? ", Infrarot" : "") } }
        Kachel { n: "content-copy"; t: "Bericht für die Fehlersuche"; s: "Geräte, Bildschirme und Treiber dieses Laptops, ohne Passwörter"; Knopf { text: "Kopieren"; onKlick: dienst.frage("os/report", {}, (r, e) => { if (e) return w.sag(e); dienst.text(r.text); w.sag("Bericht kopiert"); }) } }
    }
    component Geraete: Teil {
        Abschnitt { t: "Größe der Anzeige"; s: w.schirme.length > 1 ? "für jeden Bildschirm einzeln" : "" }
        Repeater { model: w.schirme; Kachel { id: sk; readonly property var m: modelData; n: m.inside ? "laptop" : "monitor"; t: m.inside ? "Bildschirm am Laptop" : m.n; s: "Jetzt " + m.now + " %"; Repeater { model: sk.m.steps; Knopf { text: modelData + " %"; an: Math.abs(sk.m.now - modelData) < 7; onKlick: w.tu("screen", {id: sk.m.id, pct: modelData}) } } } }
        Kachel { visible: !w.schirme.length; n: "monitor"; t: "Bildschirme werden gesucht …" }
        Abschnitt { t: "Geräte und Verbindungen"; s: "öffnet die Einstellungen von GNOME" }
        Grid {
            id: gg
            width: parent.width; columns: width > 760 ? 2 : 1; spacing: 8
            Repeater { model: [["display", "monitor", "Bildschirme anordnen", "Lage, Auflösung, Nachtlicht"], ["wifi", "wifi", "WLAN", "Netze und Passwörter"], ["network", "lan", "Kabel und VPN", "Adressen und Verbindungen"], ["bluetooth", "bluetooth", "Bluetooth", "Kopfhörer, Maus, Tastatur"], ["sound", "volume-high", "Ton", "Ausgänge und Mikrofon"], ["power", "battery", "Energie", "Ruhezustand und Akku"], ["printers", "printer", "Drucker", "Einrichten und Aufträge"], ["keyboard", "keyboard", "Tastatur", "Sprache und Tastenkürzel"], ["mouse", "mouse", "Maus und Touchpad", "Tempo und Gesten"], ["datetime", "clock-outline", "Datum und Uhrzeit", "Zeitzone und Format"], ["region", "translate", "Region und Sprache", "Formate und Anzeige"], ["privacy", "shield-lock", "Datenschutz", "Sperre, Kamera, Mikrofon"]]; Kachel { width: (gg.width - (gg.columns - 1) * 8) / gg.columns; n: modelData[1]; t: modelData[2]; s: modelData[3]; klickbar: true; onKlick: w.tu("settings", {p: modelData[0]}); Bild { n: "chevron-right"; gr: 24; farbe: Stil.matt } } }
        }
        Abschnitt { t: "Dieser Laptop" }
        Kachel { n: "update"; farbe: "#ffa64d"; t: "RAIDPool OS " + (w.o ? w.o.version || "" : ""); s: w.o && w.o.updates ? w.o.updates + " Updates bereit" : "Updates findest du im Marktplatz"; Knopf { text: "Ansehen"; onKlick: w.tu("launch", {id: "raidpool-markt.desktop"}) } }
    }
    component Finden: Teil {
        Abschnitt { t: "Suche" }
        Schalter { k: "google"; n: "google"; t: "Vorschläge von Google"; s: "Was du tippst, geht über deinen Server an Google" }
        Kachel { n: "eye-off"; t: "Nie vorschlagen"; s: w.s.skip ? w.s.skip : "Ordner, Webseiten oder Wörter, mit Komma getrennt. Gilt für dein Konto"; Knopf { text: "Ändern"; onKlick: w.frage.frage({t: "Nie vorschlagen", s: "Ordner, Webseiten oder Wörter, mit Komma getrennt. Ein einzelnes Komma leert die Liste.", feld: w.s.skip || "", ja: "Speichern", f: t => w.setze("skip", t === "," ? "" : t)}) } }
        Kachel { n: "history"; t: "Verlauf für Vorschläge"; s: "Gemerkte Webseiten ansehen, übernehmen oder löschen"; Knopf { text: "Öffnen"; onKlick: dienst.tu("x/bereich", {key: "settings", arg: {web: 1, tab: "find"}}) } }
    }
    component Haus: Teil {
        Abschnitt { t: "Beim Klick auf Zuhause" }
        Punkt { k: "house"; v: "side"; n: "dock-right"; t: "Fenster am Rand"; s: "Legt sich an die Seite. Fest auf dem Schreibtisch oder immer im Vordergrund, dann bleibt der Platz frei" }
        Punkt { k: "house"; v: "dash"; n: "view-dashboard"; t: "Großes Fenster mit Dashboard"; s: "Deine Seite aus Home Assistant in voller Größe" }
        Punkt { k: "house"; v: "big"; n: "home-floor-1"; t: "Großes Fenster mit Räumen"; s: "Alle Räume nach Stockwerken" }
        Abschnitt { t: "Welche Seite" }
        Wort { visible: !(w.d.boards || []).length; height: 40; color: Stil.matt; text: "Dafür muss Home Assistant erreichbar sein." }
        Repeater { model: w.d.boards || []; Punkt { k: "board"; v: modelData.u; an: w.d.board === modelData.u || (w.d.board || "").startsWith(modelData.u + "/"); n: "view-dashboard-outline"; t: modelData.n } }
    }
    component Konto: Teil {
        Abschnitt { t: "Home Assistant" }
        Kachel { n: "account"; t: w.ich.in ? w.ich.n || "Angemeldet" : "Nicht angemeldet"; s: w.ich.in ? w.ich.admin ? "Administrator in Home Assistant" : "Benutzer in Home Assistant" : "Der Laptop funktioniert auch ohne Server. Mit ihm kommen Fotos, Filme, Mail und dein Zuhause dazu"; Knopf { visible: !w.ich.in; an: true; text: w.ich.ha ? "Anmelden" : "Verbinden"; onKlick: w.verbinden() } Knopf { visible: !!w.ich.in; text: "Abmelden"; onKlick: w.frage.frage({t: "Abmelden?", s: "Danach brauchst du wieder dein Konto von Home Assistant.", ja: "Abmelden", rot: true, f: () => w.setz({do: "abmelden"})}) } }
        Abschnitt { t: "Google" }
        Kachel { n: "google"; t: "Google-Konto"; s: "Für YouTube, Mail und Kalender. Einmal anmelden"; Knopf { text: "Öffnen"; onKlick: dienst.tu("x/bereich", {key: "settings", arg: {web: 1, tab: "google"}}) } }
        Abschnitt { t: "Über" }
        Kachel { n: "information-outline"; t: "RAIDPool OS"; s: "Startseite " + (w.ich.v || "") + ". Symbole: Material Design Icons (Apache 2.0)" }
    }
    mitte: [
        Item {
            id: halt
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => { const k = e.key; if (e.modifiers & Qt.ControlModifier && k === Qt.Key_W) w.close(); else if (k === Qt.Key_Down || k === Qt.Key_Up) rolle.rolle(k === Qt.Key_Down ? 120 : -120); else if (k === Qt.Key_PageDown || k === Qt.Key_PageUp) rolle.rolle((k === Qt.Key_PageDown ? 1 : -1) * height * .85); else return; e.accepted = true; }
            Flickable {
                id: fl
                anchors { fill: parent; leftMargin: 18; rightMargin: 24 }
                interactive: false; clip: true
                contentHeight: lader.height + 50
                Loader { id: lader; y: 4; width: Math.min(fl.width, w.ort === "paper" ? 99999 : 1000); active: w.bereit || ["hello", "pc"].includes(w.ort); sourceComponent: ({look: sLook, paper: sPaper, home: sHome, dock: sDock, lay: sLay, hello: sHello, pc: sPc, find: sFind, house: sHouse, me: sMe})[w.ort] }
                Wort { visible: !lader.active; y: 30; color: Stil.matt; text: "Die Startseite meldet sich gleich …" }
            }
            Rolle { id: rolle; anchors.fill: fl; ziel: fl }
        }
    ]
    Component { id: sLook; Design {} }
    Component { id: sPaper; Hintergrund {} }
    Component { id: sHome; Tisch {} }
    Component { id: sDock; Teil { Abschnitt { t: "Was in der Leiste steht" } Reihenfolge { k: "dock"; alle: w.d.dock || [] } } }
    Component { id: sLay; Docken {} }
    Component { id: sHello; Hallo {} }
    Component { id: sPc; Geraete {} }
    Component { id: sFind; Finden {} }
    Component { id: sHouse; Haus {} }
    Component { id: sMe; Konto {} }
}
