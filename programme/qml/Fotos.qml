import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// Alle Fotos an einem Ort: was auf dem Laptop liegt und was Immich auf dem Server hat. Doppeltes steht nur einmal da
Programm {
    id: w
    merkname: "fotos"
    zeichen: "image-multiple"
    farbe: "#ff7d86"
    kopf: "Fotos"
    title: "Fotos"
    unter: suche.text && blick.startsWith("Suche/") ? "Suche nach „" + suche.text + "“" : blick.includes("/") ? blick.split("/").slice(1).join(" · ") : (punkte.find(p => p.id === blick) || {}).t || ""
    property string blick: ""                       // alle, Favoriten, Videos, laptop, Alben, Personen, Orte, „Alben/Urlaub 2026“, „Suche/Strand“
    property var orte: []                           // Kacheln für Alben, Personen und Orte
    property bool ladeOrte: false
    property string ortFehler
    property real kachel: Number(dienst.einstellung("fotoKachel", 176))
    property string gruppe: dienst.einstellung("fotosGruppe", "monat")
    property int stand: 0
    property var jahre: []
    readonly property bool decken: ["Alben", "Personen", "Orte"].includes(blick) || /^Orte\/[^/]+$/.test(blick)
    readonly property bool personen: blick === "Personen"
    readonly property bool waehlt: o.gewaehlt > 0
    ort: blick.split("/")[0]
    punkte: [{id: "alle", t: "Alle Fotos", n: "image-multiple"}, {id: "Favoriten", t: "Favoriten", n: "heart-outline"}, {id: "Videos", t: "Videos", n: "movie-open-outline"}].concat(dienst.gekoppelt ? [{kopf: "Sammlung"}, {id: "Alben", t: "Alben", n: "image-album"}, {id: "Personen", t: "Personen", n: "account-multiple"}, {id: "Orte", t: "Orte", n: "map-marker"}] : [], [{kopf: "Dieses Gerät"}, {id: "laptop", t: "Auf dem Laptop", n: "laptop"}])
    zu: an.visible && an.gross || kino.visible && kino.gross
    onKachelChanged: dienst.stelle("fotoKachel", kachel)
    onGruppeChanged: dienst.stelle("fotosGruppe", gruppe)
    onActiveChanged: if (active && blick && !decken) o.frisch()
    onGehe: id => geh(id)
    onClosing: kino.film && kino.schliessen()
    Component.onCompleted: geh(decodeURIComponent(start.replace(/^rp:\/*/, "")) || "alle")

    function tasten() { halt.forceActiveFocus(); }
    function geh(b) {
        if (!b.startsWith("Suche/")) suche.weg();
        blick = b;
        if (decken) return holeOrte();
        o.geh("fotos", b);
        rolle.geh(0, true);
        tasten();
    }
    function zurueck() { if (waehlt) return o.keine(); if (blick.startsWith("Suche/")) return geh("alle"); if (blick.includes("/")) geh(blick.split("/").slice(0, -1).join("/")); }
    function holeOrte() {
        const b = blick;
        orte = [];
        ortFehler = "";
        ladeOrte = true;
        frischeOrte(b);
    }
    function frischeOrte(b) { dienst.frage("x/alben", {path: b}, (r, e) => { if (b !== blick) return; ladeOrte = false; if (e) return void (orte.length || (ortFehler = e)); if (JSON.stringify(orte) !== JSON.stringify(r.items)) orte = r.items; }); }
    Connections { target: dienst; function onDateienNeu() { if (w.decken) w.frischeOrte(w.blick); } }
    /** Vorschaubild: liegt das Foto auch hier, macht es der Laptop, sonst kommt es vom Server und bleibt im Zwischenspeicher. */
    function bild(d, g) { return dienst.adresse("x/bild", d.hier ? {art: "echt", path: d.hier, size: g, v: d.zeit} : d.imm ? {art: "imm", id: d.imm, size: g} : {art: "datei", root: d.root, path: d.path, size: g, v: d.zeit}); }
    function ding(d) { return d.hier ? Object.assign({}, d, {root: "local:pictures", path: d.hier}) : d; }
    function oeffne(i) {
        const d = o.nimm(i);
        if (!d.path) return;
        const l = o.vonArt(d.art), k = Math.max(0, l.findIndex(x => x.path === d.path && x.root === d.root));
        d.art === "video" ? kino.zeig("video", l.map(ding), k) : an.zeig("image", l, k);
    }
    function tu(text) { return (r, e) => { if (e) return frage.frage({t: "Das hat nicht geklappt", s: e, ja: "Gut"}); if (text) sag(text); }; }
    function herz(l, an_) { const i = l.filter(d => d.imm); if (!i.length) return sag("Favoriten gibt es nur für Fotos in Immich"); for (const d of i) dienst.tu("x/herz", {id: d.imm, an: an_}, tu()); }
    function behalte(l) { const q = l.filter(d => d.root !== "immich" && !d.dev); if (!q.length) return sag("Liegt schon auf dem Laptop"); dienst.tu("x/uebertragen", {op: "copy", items: q.map(d => ({root: d.root, path: d.path})), dest: {root: "local:pictures", path: ""}, conflict: "rename"}, tu((q.length === 1 ? "Das Foto kommt" : q.length + " Fotos kommen") + " in den Ordner Bilder")); }
    function unterwegs(l, an_) { const nach = {}; for (const d of l) if (d.root.startsWith("pool:")) (nach[d.root] = nach[d.root] || []).push(d.path); for (const r in nach) dienst.tu("x/offline", {root: r, paths: nach[r], an: an_}, tu(an_ ? "Wird für unterwegs geladen" : "Nur noch auf dem Server")); }
    function kopiere(l) { dienst.ablegen(l.map(ding), false); sag(l.length === 1 ? "Foto kopiert" : l.length + " Fotos kopiert"); }
    function loesche(l, danach) {
        if (!l.length) return;
        const beide = l.some(d => d.hier && d.imm), was = l.length === 1 ? "„" + l[0].name + "“" : l.length + " Fotos";
        const los = nur => () => dienst.tu("x/fotosweg", {nur, items: l.map(d => ({imm: d.imm, immpfad: d.immpfad, root: d.root, path: d.path, hier: d.hier}))}, (r, e) => { if (e) return tu()(r, e); o.keine(); o.frisch(); sag(was + (nur ? " vom Laptop entfernt" : " in den Papierkorb gelegt")); danach && danach(); });
        frage.frage({t: was + " löschen?", s: l.some(d => d.imm) ? beide ? "Liegt auf dem Server und auf dem Laptop. Gelöschtes kommt in den Papierkorb." : "Kommt in den Papierkorb von Immich." : "Kommt in den Papierkorb.", ja: beide ? "Überall löschen" : "Löschen", rot: true, f: los(""), mehr: beide ? [{t: "Nur vom Laptop", f: los("laptop")}] : []});
    }
    function zeigOrdner(d) { const q = ding(d), t = q.path.split("/"); if (q.root === "immich") return sag("Die Datei liegt nicht im Pool"); dienst.starte("raidpool-dateien", ["rp:" + q.root + "/" + q.path]); }
    function menueFotos(x, y) {
        const l = o.auswahl(), d = l[0], eins = l.length === 1;
        if (!d) return;
        const pool = l.some(z => z.root.startsWith("pool:") && !z.hier);
        menue.zeig(x, y, [
            eins && {t: "Öffnen", n: "open-in-new", k: "Enter", f: () => oeffne(o.zeiger)},
            l.some(z => z.imm) && {t: l.every(z => z.fav) ? "Kein Favorit mehr" : "Favorit", n: l.every(z => z.fav) ? "heart" : "heart-outline", k: "F", aus: !dienst.online, f: () => herz(l, !l.every(z => z.fav))},
            {hr: 1},
            {t: "Kopieren", n: "content-copy", k: "Strg C", f: () => kopiere(l)},
            pool && {t: "In den Ordner Bilder laden", n: "download", aus: !dienst.online, f: () => behalte(l)},
            pool && (l.every(z => z.dev) ? {t: "Nicht mehr offline behalten", n: "cloud-outline", f: () => unterwegs(l, false)} : {t: "Offline verfügbar machen", n: "cloud-download", aus: !dienst.online, f: () => unterwegs(l, true)}),
            eins && d.art === "image" && {t: "Bearbeiten", n: "pencil", f: () => extern(ding(d))},
            eins && {t: "Im Ordner zeigen", n: "folder-open", f: () => zeigOrdner(d)},
            {hr: 1},
            {t: "In den Papierkorb", n: "trash-can-outline", rot: true, k: "Entf", f: () => loesche(l)}
        ]);
    }
    function menueAnsicht(x, y) { menue.zeig(x, y, [{kopf: "Gruppieren"}].concat([["tag", "Nach Tag"], ["monat", "Nach Monat"], ["jahr", "Nach Jahr"]].map(z => ({t: z[1], an: gruppe === z[0], f: () => gruppe = z[0]})), [{kopf: "Größe der Bilder"}], [[120, "Klein"], [176, "Mittel"], [260, "Groß"]].map(z => ({t: z[1], an: Math.abs(kachel - z[0]) < 30, f: () => kachel = z[0]})))); }
    function bildTaste(e) {
        const d = an.d;
        if (!d) return false;
        if (e.key === Qt.Key_Delete) { loesche([d], () => an.entferne()); return true; }
        if (e.key === Qt.Key_L || e.key === Qt.Key_H) { herzHier(); return true; }
        return false;
    }
    function herzHier() { const l = an.liste.slice(), d = Object.assign({}, l[an.stelle]); if (!d.imm) return herz([d]); d.fav = !d.fav; l[an.stelle] = d; an.liste = l; herz([d], d.fav); }

    rechts: [
        Suchfeld { id: suche; visible: dienst.gekoppelt && w.width > 640; width: w.klein ? 180 : 260; leer: "Strand, Hund, Auto …"; ruhe: 600; onLos: t => { if (t.length > 1) w.geh("Suche/" + t.replace(/\//g, " ")); else if (!t && w.blick.startsWith("Suche/")) w.geh("alle"); } onFertig: w.tasten() },
        Knopf { id: ak; n: "tune-variant"; onKlick: { const q = ak.mapToItem(null, 0, 46); w.menueAnsicht(q.x + ak.width - 286, q.y); } },
        Item { width: 6; height: 1 }
    ]
    mitte: [
        Ordner { id: o; aktiv: w.visible && !w.decken; nach: "aufnahme"; gruppe: w.gruppe; onWahlNeu: w.stand++; onInhaltNeu: w.jahre = jahre() },
        Reihen { id: reihen; ordner: o; breit: gitter.spalten },
        Item {
            id: halt
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                const k = e.key, strg = e.modifiers & Qt.ControlModifier, um = !!(e.modifiers & Qt.ShiftModifier), z = (d) => { const n = Math.max(0, Math.min(o.anzahl - 1, d)); o.waehle(n, false, um); gitter.zeige(n); };
                if (strg && k === Qt.Key_F) suche.auf();
                else if (strg && k === Qt.Key_A) o.alle();
                else if (strg && k === Qt.Key_C) { if (w.waehlt) w.kopiere(o.auswahl()); }
                else if (strg && (k === Qt.Key_Plus || k === Qt.Key_Minus)) w.kachel = Math.max(90, Math.min(420, w.kachel * (k === Qt.Key_Plus ? 1.2 : 1 / 1.2)));
                else if (strg && k === Qt.Key_W) w.close();
                else if (k === Qt.Key_Escape || k === Qt.Key_Backspace) w.zurueck();
                else if (w.decken) return;
                else if (k === Qt.Key_Delete) w.loesche(o.auswahl());
                else if (k === Qt.Key_F) { const l = o.auswahl(); if (l.length) w.herz(l, !l.every(d => d.fav)); }
                else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) w.oeffne(Math.max(0, o.zeiger));
                else if (k === Qt.Key_Right) z(o.zeiger + 1);
                else if (k === Qt.Key_Left) z(o.zeiger - 1);
                else if (k === Qt.Key_Down || k === Qt.Key_Up) z(o.zeiger < 0 ? 0 : reihen.nachbar(o.zeiger, k === Qt.Key_Down ? 1 : -1));
                else if (k === Qt.Key_PageDown || k === Qt.Key_PageUp) rolle.rolle((k === Qt.Key_PageDown ? 1 : -1) * gitter.height * .9, false);
                else if (k === Qt.Key_Home || k === Qt.Key_End) rolle.geh(k === Qt.Key_Home ? 0 : rolle.weit);
                else return;
                e.accepted = true;
            }
            // ---------- Kopfzeile: Weg zurück oder Werkzeuge für die Auswahl
            Item {
                id: balken
                x: 14; y: 10
                width: parent.width - 28
                height: visible ? 42 : 0
                visible: w.waehlt || w.blick.includes("/") || !dienst.online && dienst.gekoppelt && !w.decken && w.blick !== "laptop"
                Row {
                    spacing: 8
                    Knopf { visible: w.waehlt || w.blick.includes("/"); n: w.waehlt ? "close" : "arrow-left"; onKlick: w.zurueck() }
                    Wort { height: 38; text: w.waehlt ? o.gewaehlt + " ausgewählt" : w.blick.includes("/") ? w.blick.split("/").pop() : "Ohne Verbindung. Du siehst, was zuletzt da war"; font.weight: 600; font.pixelSize: w.waehlt || w.blick.includes("/") ? 17 : 14; color: w.waehlt || w.blick.includes("/") ? Stil.ink : Stil.matt }
                }
                Row {
                    visible: w.waehlt
                    anchors.right: parent.right
                    spacing: 8
                    Knopf { n: "heart-outline"; text: w.width > 1080 ? "Favorit" : ""; onKlick: { const l = o.auswahl(); w.herz(l, !l.every(d => d.fav)); } }
                    Knopf { n: "download"; text: w.width > 1080 ? "Laden" : ""; onKlick: w.behalte(o.auswahl()) }
                    Knopf { n: "content-copy"; text: w.width > 1080 ? "Kopieren" : ""; onKlick: w.kopiere(o.auswahl()) }
                    Knopf { n: "trash-can-outline"; text: w.width > 1080 ? "Löschen" : ""; onKlick: w.loesche(o.auswahl()) }
                }
            }
            // ---------- Fotowand
            Gitter {
                id: gitter
                readonly property int spalten: Math.max(2, Math.round(width / w.kachel))
                property int hoechstens: 0
                onSpaltenChanged: if (spalten > hoechstens) hoechstens = spalten
                function zeige(i) { const r = reihen.oben(i, zelle, kopfH), y = contentY; if (r < y) rolle.geh(r - kopfH); else if (r + zelle > y + height) rolle.geh(r + zelle - height); }
                visible: !w.decken
                anchors { left: parent.left; right: parent.right; top: balken.bottom; bottom: parent.bottom; leftMargin: 14; rightMargin: w.jahre.length > 1 ? 62 : 18; topMargin: 4 }
                clip: true
                quelle: reihen
                zelle: width / spalten; kopfH: 46
                zeile: Item {
                    id: rz
                    readonly property string kopf: parent ? parent.parent.kopf : ""
                    readonly property int ab: parent ? parent.parent.ab : 0
                    readonly property int zahl: parent ? parent.parent.zahl : 0
                    Wort { visible: !!rz.kopf; x: 4; height: parent.height; verticalAlignment: Text.AlignBottom; bottomPadding: 10; text: rz.kopf; font.pixelSize: 17; font.weight: 700 }
                    Knopf { visible: !!rz.kopf && (kh.hovered || w.waehlt); anchors { right: parent.right; bottom: parent.bottom; bottomMargin: 6 } hoch: 30; leer: true; n: "check-all"; text: "Alle " + rz.zahl; onKlick: { const l = []; for (let i = 0; i < rz.zahl; i++) l.push(rz.ab + i); o.mehrere(l, true); } }
                    HoverHandler { id: kh; enabled: !!rz.kopf }
                    Row {
                        visible: !rz.kopf
                        Repeater {
                            model: gitter.hoechstens
                            Item {
                                id: z
                                readonly property int nr: rz.ab + index
                                readonly property bool gibt: !rz.kopf && index < rz.zahl
                                visible: gibt
                                readonly property var d: { reihen.stand; return gibt ? o.nimm(nr) : ({}); }
                                readonly property bool an: { w.stand; return gibt && o.istGewaehlt(nr); }
                                width: gitter.zelle; height: gitter.zelle
                                Rectangle {
                                    anchors { fill: parent; margins: 2 }
                                    radius: 6
                                    color: z.an ? Qt.rgba(.42, .75, .94, .28) : Stil.flaeche
                                    Bild { visible: b.status === Image.Error; anchors.centerIn: parent; n: z.d.art === "video" ? "movie-open" : "image"; gr: 40; farbe: Stil.matt }
                                    Image {
                                        id: b
                                        anchors { fill: parent; margins: z.an ? 10 : 0 }
                                        Behavior on anchors.margins { NumberAnimation { duration: Stil.kurz } }
                                        asynchronous: true; clip: true
                                        fillMode: Image.PreserveAspectCrop
                                        opacity: status === Image.Ready ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: Stil.lang } }
                                        source: z.d.path ? w.bild(z.d, gitter.zelle * Screen.devicePixelRatio > 330 ? 640 : 320) : ""
                                    }
                                    Rectangle { visible: zm.containsMouse || z.an; width: parent.width; height: 46; radius: 6; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, .45) } GradientStop { position: 1; color: "transparent" } } }
                                    Rectangle { visible: z.d.art === "video"; anchors { right: parent.right; bottom: parent.bottom; margins: 7 } height: 22; width: dt.implicitWidth + 32; radius: 11; color: Qt.rgba(0, 0, 0, .6); Bild { x: 5; y: 2; n: "play"; gr: 18 } Wort { id: dt; x: 23; height: 22; text: z.d.dauer || ""; font.pixelSize: 12 } }
                                    Bild { visible: !!z.d.fav; anchors { left: parent.left; bottom: parent.bottom; margins: 8 } n: "heart"; gr: 18 }
                                    Bild { visible: !!z.d.dev && w.blick !== "laptop" && !!z.d.imm; anchors { right: parent.right; top: parent.top; margins: 8 } n: "check-circle"; gr: 17; farbe: "#5fd08a" }
                                }
                                MouseArea {
                                    id: zm
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: m => {
                                        w.tasten();
                                        const q = zm.mapToItem(null, m.x, m.y), strg = !!(m.modifiers & Qt.ControlModifier), um = !!(m.modifiers & Qt.ShiftModifier);
                                        if (m.button === Qt.RightButton) { if (!z.an) o.waehle(z.nr); return w.menueFotos(q.x, q.y); }
                                        if (strg || um || w.waehlt) return o.waehle(z.nr, !um || strg, um);
                                        w.oeffne(z.nr);
                                    }
                                    onPressAndHold: o.waehle(z.nr, true)
                                }
                                MouseArea {   // der Kreis oben links wählt aus
                                    visible: zm.containsMouse || containsMouse || z.an
                                    hoverEnabled: true
                                    width: 40; height: 40
                                    Bild { x: 9; y: 9; n: z.an ? "check-circle" : "check-circle-outline"; gr: 23; farbe: z.an ? Stil.akzent : "white"; opacity: z.an || parent.containsMouse ? 1 : .75 }
                                    onClicked: m => { w.tasten(); o.waehle(z.nr, true, !!(m.modifiers & Qt.ShiftModifier)); }
                                }
                            }
                        }
                    }
                }
                WheelHandler { acceptedModifiers: Qt.ControlModifier; onWheel: e => w.kachel = Math.max(90, Math.min(420, w.kachel * (e.angleDelta.y > 0 ? 1.1 : 1 / 1.1))) }
            }
            Rolle { id: rolle; visible: gitter.visible; anchors { left: gitter.left; top: gitter.top; bottom: gitter.bottom; right: parent.right; rightMargin: 5 } ziel: gitter }
            // ---------- Jahre: ein Klick springt hin
            Item {
                id: zeit
                visible: gitter.visible && w.jahre.length > 1
                anchors { right: parent.right; rightMargin: 18; top: gitter.top; bottom: gitter.bottom; topMargin: 8; bottomMargin: 8 }
                width: 40
                readonly property int jetzt: { reihen.stand; const ab = reihen.beiHoehe(gitter.contentY + 60, gitter.zelle, gitter.kopfH); let k = 0; w.jahre.forEach((x, j) => { if (x.i <= ab) k = j; }); return k; }
                readonly property int schritt: Math.max(1, Math.ceil(w.jahre.length * 24 / Math.max(1, height)))
                Column {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    Repeater {
                        model: w.jahre
                        Item {
                            visible: index % zeit.schritt === 0
                            width: 40; height: Math.min(34, zeit.height / Math.ceil(w.jahre.length / zeit.schritt))
                            readonly property bool da: index === zeit.jetzt
                            Rectangle { visible: parent.da || jm.containsMouse; anchors.centerIn: parent; width: 42; height: 22; radius: 11; color: parent.da ? Stil.akzent : Stil.knopf }
                            Wort { anchors.centerIn: parent; text: modelData.jahr; font.pixelSize: 12; font.weight: parent.da ? 700 : 400; color: parent.da ? Stil.aufAkzent : Stil.matt }
                            MouseArea { id: jm; anchors.fill: parent; hoverEnabled: true; onClicked: rolle.geh(reihen.oben(modelData.i, gitter.zelle, gitter.kopfH) - gitter.kopfH) }
                        }
                    }
                }
            }
            // ---------- Alben, Personen, Orte
            GridView {
                id: gv
                visible: w.decken
                anchors { left: parent.left; right: parent.right; top: balken.bottom; bottom: parent.bottom; margins: 16; topMargin: 10; rightMargin: 22 }
                clip: true
                interactive: false
                cacheBuffer: 600
                model: w.orte
                cellWidth: Math.floor(width / Math.max(2, Math.round(width / (w.personen ? 158 : 226))))
                cellHeight: w.personen ? cellWidth + 20 : !w.orte.some(x => x.bild) ? 84 : cellWidth * .78 + 52
                delegate: Item {
                    id: ok
                    width: gv.cellWidth; height: gv.cellHeight
                    readonly property string bild: modelData.gesicht ? dienst.adresse("x/bild", {art: "person", id: modelData.gesicht, size: 320}) : modelData.bild ? dienst.adresse("x/bild", {art: "imm", id: modelData.bild, size: 640}) : ""
                    readonly property bool schlicht: gv.cellHeight === 84
                    Rectangle {
                        anchors { fill: parent; margins: 6 }
                        radius: 20
                        color: om.containsMouse ? Qt.rgba(1, 1, 1, .14) : w.personen ? "transparent" : Stil.flaeche
                        scale: om.pressed ? .97 : 1
                        Behavior on scale { NumberAnimation { duration: Stil.kurz } }
                        Rundbild { visible: !ok.schlicht; anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 } height: w.personen ? width : parent.height - 62; radius: w.personen ? width / 2 : 14; quelle: ok.bild; ersatz: w.personen ? "account" : "image-album" }
                        Bild { visible: ok.schlicht; x: 20; anchors.verticalCenter: parent.verticalCenter; n: "map-marker"; gr: 26; farbe: "#ff7d86" }
                        Wort { x: ok.schlicht ? 58 : 14; y: ok.schlicht ? 0 : w.personen ? parent.width : parent.height - 50; width: parent.width - x - 12; height: ok.schlicht ? parent.height : 24; horizontalAlignment: w.personen ? Text.AlignHCenter : Text.AlignLeft; text: modelData.benannt === false ? "Ohne Namen" : modelData.name; font.weight: 600; color: modelData.benannt === false ? Stil.matt : Stil.ink }
                        Wort { visible: !ok.schlicht && !w.personen; x: 14; y: parent.height - 28; width: parent.width - 26; text: [modelData.n ? modelData.n + (modelData.n === 1 ? " Foto" : " Fotos") : "", modelData.sub].filter(Boolean).join(" · "); font.pixelSize: 13; color: Stil.matt }
                        MouseArea { id: om; anchors.fill: parent; hoverEnabled: true; onClicked: w.geh(w.blick + "/" + modelData.name) }
                    }
                }
            }
            Rolle { visible: gv.visible; anchors { fill: gv; rightMargin: -16 } ziel: gv }
            // ---------- Nichts da
            Column {
                id: leer
                visible: w.decken ? !w.orte.length : !o.anzahl
                anchors.centerIn: parent
                spacing: 12
                readonly property bool laedt: w.decken ? w.ladeOrte : o.laedt
                readonly property string f: w.decken ? w.ortFehler : o.fehler
                Bild { anchors.horizontalCenter: parent.horizontalCenter; n: parent.f ? "alert-circle-outline" : w.blick.startsWith("Suche/") ? "magnify" : "image-multiple"; gr: 52; farbe: Stil.matt; SequentialAnimation on opacity { running: leer.visible && leer.laedt; loops: Animation.Infinite; alwaysRunToEnd: true; NumberAnimation { to: .3; duration: 600 } NumberAnimation { to: 1; duration: 600 } } }
                Wort { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, halt.width - 60); wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Stil.matt; text: parent.laedt ? "Wird geladen …" : parent.f || (w.blick.startsWith("Suche/") ? "Nichts gefunden" : w.blick === "laptop" ? "Im Ordner Bilder liegt noch nichts" : w.blick === "Favoriten" ? "Noch keine Favoriten" : w.decken ? "Hier ist noch nichts" : "Noch keine Fotos") }
            }
        }
    ]
    darueber: [
        Ansicht {
            id: an
            haupt: w
            x: gross ? 0 : 22 + w.menueBreit + 12; y: gross ? 0 : 74
            width: gross ? w.width : w.width - w.menueBreit - 56; height: gross ? w.height : w.height - 96
            vorschau: w.bild
            unter: d ? [new Date(d.aufnahme * 1000).toLocaleString(Qt.locale("de_DE"), "d. MMMM yyyy, HH:mm"), d.kamera, d.masse].filter(Boolean).join("  ·  ") : ""
            knoepfe: !d ? [] : [d.imm && dienst.online && {n: d.fav ? "heart" : "heart-outline", farbe: d.fav ? "#ff7d86" : "", f: () => w.herzHier()}, d.root.startsWith("pool:") && !d.hier && {n: "download", f: () => w.behalte([d])}, {n: "folder-open", f: () => w.zeigOrdner(d)}, {n: "trash-can-outline", f: () => w.loesche([d], () => an.entferne())}].filter(Boolean)
        },
        Ansicht {
            id: kino
            kino: true
            haupt: w
            x: gross ? 0 : mini ? w.width - width - 34 : 22 + w.menueBreit + 12; y: gross ? 0 : mini ? w.height - height - 34 : 74
            width: mini ? 400 : gross ? w.width : w.width - w.menueBreit - 56; height: mini ? 225 : gross ? w.height : w.height - 96
        }
    ]
}
