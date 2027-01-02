import QtQuick
import RAIDPool 1.0
import "."

// Ein Feld mit einem Ordner: Weg, Suche, Liste oder Kacheln
Item {
    id: b
    property var haupt
    property bool aktiv: false
    property alias o: o
    property var spur: []
    property var wieder: []
    property string sicht: haupt.sicht            // liste, spalten, kacheln, fotos, medien
    readonly property string art: korb && ["fotos", "medien", "spalten"].includes(sicht) ? "liste" : sicht
    readonly property bool kacheln: ["kacheln", "fotos", "medien", "namen"].includes(art)
    readonly property int zeile: haupt.zeile
    readonly property int kopfH: 38               // Überschrift einer Gruppe
    readonly property var breiten: haupt.breiten
    readonly property var zeigt: {                // so viele Spalten, wie neben dem Namen Platz haben
        const l = [];
        let w = flaeche.width - stufen.width - 54 - 210;
        for (const k of korb ? ["zeit", "groesse"] : art === "spalten" ? [] : haupt.spalten) { const x = haupt.breite(k); if (x > w) break; w -= x; l.push(k); }
        return l;
    }
    readonly property int zeigtB: zeigt.reduce((a, k) => a + haupt.breite(k), 0)
    property int stand: 0                         // zählt Änderungen der Auswahl, die Kacheln hören darauf
    readonly property bool korb: o.root === "papierkorb"
    readonly property var ansicht: kacheln ? gitter : liste
    readonly property int spalten: kacheln ? Math.max(1, (art === "namen" ? Math.floor(gitter.width / 270) : Math.round(gitter.width / (art === "medien" ? haupt.kachel * 1.45 : haupt.kachel)))) : 1
    readonly property real zelleB: gitter.width / spalten
    readonly property real zelleH: art === "namen" ? zeile : art === "fotos" ? zelleB : art === "medien" ? zelleB * 9 / 16 + 46 : haupt.kachel * .92
    readonly property string name: o.pfad ? o.pfad.split("/").pop() : haupt.ortName(o.root)
    signal beruehrt
    function geh(root, pfad, wahl) { if (root === o.root && pfad === o.pfad && !wahl) return; if (o.root) spur = spur.concat([[o.root, o.pfad]]); wieder = []; o.geh(root, pfad, wahl || ""); }
    function schritt(von, nach) { const x = von.pop(); if (!x) return; nach.push([o.root, o.pfad]); spurChanged(); wiederChanged(); o.geh(x[0], x[1], ""); }
    function zurueck() { schritt(spur, wieder); }
    function vor() { schritt(wieder, spur); }
    function hoch() { if (!o.pfad) return; const t = o.pfad.split("/"), n = t.pop(); geh(o.root, t.join("/"), n); }
    function auf(i) {
        const d = o.nimm(i);
        if (!d.path) return;
        if (korb) return haupt.sag("Erst zurückholen, dann lässt es sich öffnen");
        d.ordner ? geh(d.root, d.path) : haupt.oeffne(b, d);
    }
    function zeige(i) {
        if (i < 0) return;
        const a = ansicht, h = kacheln ? zelleH : zeile, r = kacheln ? reihen.oben(i, zelleH, kopfH) : i * zeile + o.koepfe(i) * kopfH, y = a.contentY - a.originY;
        if (r < y + (i === 0 ? 0 : 1)) rolle.geh(i === 0 ? 0 : r); else if (r + h > y + a.height) rolle.geh(r + h - a.height);
    }
    function bewege(d, um) { nimm(o.zeiger < 0 ? 0 : o.zeiger + d, um); }
    function runter(z, um) { nimm(o.zeiger < 0 ? 0 : kacheln ? reihen.nachbar(o.zeiger, z) : o.zeiger + z, um); }
    function nimm(i, um) { const n = Math.max(0, Math.min(o.anzahl - 1, i)); o.waehle(n, false, um); zeige(n); }
    // Das Ziehen hält eine eigene Schleife offen, bis man loslässt. Frischt sich die Liste dabei auf, darf die gezogene Zeile verschwinden, darum hängt es nicht an ihr
    function ziehe(art, name) {
        const l = o.auswahl();
        if (!l.length || geist.Drag.active) return;
        geist.Drag.mimeData = haupt.gepaeck(l);
        geist.Drag.imageSource = "image://mdi/" + (l.length > 1 ? "file-multiple" : Stil.zeichen(art, name)) + "/6cc0f0";
        geist.Drag.active = true;
        geist.Drag.active = false;
        haupt.zugZiel = "";
    }
    Item { id: griff }
    Item { id: geist; width: 1; height: 1; Drag.dragType: Drag.Automatic; Drag.supportedActions: Qt.CopyAction | Qt.MoveAction; Drag.proposedAction: Qt.MoveAction }
    function suchen() { suche.forceActiveFocus(); suche.selectAll(); }

    Ordner {
        id: o
        aktiv: b.aktiv && b.visible
        versteckte: haupt.versteckte
        endungen: haupt.endungen
        muster: haupt.muster
        spalten: b.zeigt
        sammlung: b.art === "fotos" ? "image,video" : b.art === "medien" ? "video,audio" : ""
        tief: haupt.tief
        nach: b.art === "fotos" ? haupt.fotoNach === "name" ? "name" : "aufnahme" : b.art === "medien" ? "name" : haupt.nach
        abwaerts: b.art === "fotos" ? haupt.fotoNach === "alt" : b.art !== "medien" && haupt.ab
        gruppe: b.art === "fotos" ? haupt.fotoGruppe : b.art === "medien" ? "ordner" : b.art === "spalten" ? "" : haupt.gruppe
        onWahlNeu: { b.stand++; if (haupt.dialog && b.aktiv) haupt.gewaehlt(); }
        onOrtNeu: { suche.text = ""; rolle.geh(0, true); haupt.ortNeu(); }
        onSprung: i => Qt.callLater(b.zeige, i)
    }
    Rectangle { anchors.fill: parent; radius: 22; color: Stil.tief; border.width: 1; border.color: b.aktiv && haupt.felder > 1 ? Qt.rgba(.42, .75, .94, .55) : "transparent" }

    // ---------- Weg und Suche
    Row {
        id: kopf
        x: 10; y: 10
        width: parent.width - 20
        height: 38
        spacing: 6
        Knopf { n: "arrow-left"; enabled: b.spur.length > 0; onKlick: b.zurueck() }
        Knopf { visible: b.width > 460; n: "arrow-right"; enabled: b.wieder.length > 0; onKlick: b.vor() }
        Knopf { n: "arrow-up"; enabled: !!o.pfad; onKlick: b.hoch() }
        Rectangle {
            id: weg
            width: kopf.width - x - sf.width - 6; height: 38; radius: 19; color: Stil.flaeche; clip: true
            readonly property var teile: [[haupt.ortName(o.root), ""]].concat(o.pfad ? o.pfad.split("/").map((n, i, a) => [n, a.slice(0, i + 1).join("/")]) : [])
            Row {
                id: teile
                x: Math.min(8, weg.width - width - 8)
                height: parent.height
                Repeater {
                    model: weg.teile
                    Row {
                        height: 38
                        Wort { visible: index > 0; text: "›"; height: 38; color: Stil.matt }
                        Knopf { id: tk; text: modelData[0]; leer: true; hoch: 30; anchors.verticalCenter: parent.verticalCenter; onKlick: b.geh(o.root, modelData[1]); DropArea { anchors.fill: parent; enabled: !b.korb; onEntered: { tk.an = true; haupt.zugZiel = tk.text; } onExited: tk.an = false; onDropped: d => { tk.an = false; haupt.fallen(d, o.root, modelData[1], tk); } } }
                    }
                }
            }
        }
        Rectangle {
            id: sf
            width: suche.activeFocus || suche.text ? Math.min(240, b.width * .4) : Math.min(b.width > 560 ? 190 : 38, b.width * .32); height: 38; radius: 19; color: Stil.flaeche; border.color: suche.activeFocus ? Stil.akzent : "transparent"
            Behavior on width { NumberAnimation { duration: Stil.kurz; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: b.suchen() }
            Bild { x: 10; anchors.verticalCenter: parent.verticalCenter; n: "magnify"; gr: 18; farbe: Stil.matt }
            TextInput {
                id: suche
                anchors { fill: parent; leftMargin: 36; rightMargin: text ? 34 : 10 }
                color: Stil.ink; font.pixelSize: 15; verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; selectionColor: Stil.akzent
                onTextEdited: o.suche = text
                onActiveFocusChanged: if (activeFocus) b.beruehrt()
                Keys.onPressed: e => { if (e.key === Qt.Key_Escape) { text = ""; o.suche = ""; haupt.tasten(); e.accepted = true; } else if ([Qt.Key_Down, Qt.Key_Return, Qt.Key_Enter].includes(e.key)) { haupt.tasten(); if (o.anzahl) { o.waehle(0); b.zeige(0); } e.accepted = true; } }
            }
            Wort { visible: !suche.text && parent.width > 100; x: 36; height: 38; text: "Hier suchen"; color: Stil.matt }
            Knopf { visible: !!suche.text; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } n: "close"; hoch: 28; leer: true; onKlick: { suche.text = ""; o.suche = ""; } }
        }
    }
    // ---------- Spaltenköpfe: ein Klick ordnet, am Rand ziehen ändert die Breite, Rechtsklick wählt Spalten
    Item {
        id: spaltenkopf
        visible: !b.kacheln && b.art !== "spalten"
        x: 10; y: 54; width: parent.width - 26; height: visible ? 28 : 0
        component Titel: Item {
            id: ti
            property string k
            property string t
            readonly property bool rechts: k === "groesse"
            height: 28
            Wort { anchors { left: ti.rechts ? undefined : parent.left; right: ti.rechts ? parent.right : undefined } width: Math.min(implicitWidth, parent.width - 4); height: 28; text: ti.t + (o.nach === ti.k ? o.abwaerts ? "  ↑" : "  ↓" : ""); font.pixelSize: 12; font.weight: o.nach === ti.k ? 700 : 400; color: o.nach === ti.k ? Stil.ink : Stil.matt }
            MouseArea { id: tm; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: m => { b.beruehrt(); if (m.button === Qt.RightButton) { const q = tm.mapToItem(null, m.x, m.y); return haupt.menueSpalten(q.x, q.y); } haupt.ordne(ti.k); } }
        }
        Titel { x: 54; width: parent.width - 54 - b.zeigtB - 14; k: "name"; t: b.korb ? "Name und früherer Ort" : "Name" }
        Row {
            anchors { right: parent.right; rightMargin: 14 }
            Repeater {
                model: b.zeigt
                Titel {
                    k: modelData
                    t: b.korb && modelData === "zeit" ? "Gelöscht" : o.titel(modelData)
                    width: haupt.breite(modelData)
                    Rectangle { x: -9; y: 7; width: 1; height: 14; color: zm.containsMouse || zm.pressed ? Stil.akzent : Stil.linie }
                    MouseArea { id: zm; x: -14; width: 11; height: 28; hoverEnabled: true; cursorShape: Qt.SplitHCursor; property real vx; property real vb; onPressed: m => { vx = mapToItem(b, m.x, 0).x; vb = haupt.breite(modelData); } onPositionChanged: m => { if (pressed) haupt.stelleBreite(modelData, vb - mapToItem(b, m.x, 0).x + vx); } }
                }
            }
        }
    }

    Row {
        id: balken
        visible: b.art === "fotos" || b.art === "medien"
        x: 12; y: 56; width: parent.width - 24; height: visible ? 36 : 0
        spacing: 6
        clip: true
        Knopf { visible: b.art === "fotos"; hoch: 34; n: "play"; text: "Diashow"; an: true; enabled: o.anzahl > 0; onKlick: haupt.diashow(b) }
        Knopf { visible: b.art === "medien"; hoch: 34; n: "play"; text: "Alle abspielen"; an: true; enabled: o.anzahl > 0; onKlick: haupt.spieleAlle(b, false) }
        Knopf { visible: b.art === "medien"; hoch: 34; n: "shuffle-variant"; text: b.width > 560 ? "Zufällig" : ""; enabled: o.anzahl > 1; onKlick: haupt.spieleAlle(b, true) }
        Knopf { hoch: 34; n: "folder-multiple"; text: b.width > 640 ? "Mit Unterordnern" : ""; an: haupt.tief; onKlick: haupt.tief = !haupt.tief }
        Repeater { model: b.art === "fotos" && b.width > 900 ? [["neu", "Neueste zuerst"], ["alt", "Älteste zuerst"], ["name", "Name"]] : []; Knopf { hoch: 34; text: modelData[1]; an: haupt.fotoNach === modelData[0]; onKlick: haupt.fotoNach = modelData[0] } }
    }
    Item {
        id: flaeche
        anchors { left: parent.left; right: parent.right; top: spaltenkopf.visible ? spaltenkopf.bottom : balken.visible ? balken.bottom : kopf.bottom; bottom: fuss.top; leftMargin: 10; rightMargin: 6; topMargin: spaltenkopf.visible ? 0 : 10 }
        clip: true
        // ---------- Spaltenansicht: links die Ordner darüber, rechts der offene
        Flickable {
            id: stufen
            readonly property var ebenen: b.art === "spalten" && o.pfad ? [""].concat(o.pfad.split("/").slice(0, -1).map((n, i, a) => a.slice(0, i + 1).join("/"))) : []
            width: ebenen.length ? Math.min(ebenen.length, Math.max(1, Math.floor((flaeche.width - 330) / 226))) * 226 : 0
            height: parent.height
            visible: width > 0
            clip: true
            interactive: false
            contentWidth: ebenen.length * 226
            contentX: Math.max(0, contentWidth - width)
            Row {
                Repeater {
                    model: stufen.ebenen.length
                    Item {
                        id: st
                        readonly property string pfad: stufen.ebenen[index] ?? ""
                        readonly property string offen: o.pfad.split("/")[index] ?? ""
                        readonly property string ort: o.root + "|" + pfad
                        width: 226; height: stufen.height
                        onOrtChanged: so.geh(o.root, pfad)
                        Ordner { id: so; aktiv: b.aktiv && b.visible; versteckte: haupt.versteckte; endungen: haupt.endungen; nach: haupt.nach; abwaerts: haupt.ab; onInhaltNeu: { for (let i = 0; i < anzahl; i++) if (nimm(i).name === st.offen) { const y = i * b.zeile; if (y + b.zeile > sl.height) sr.geh(y - sl.height / 2, true); break; } } }
                        ListView {
                            id: sl
                            anchors { fill: parent; rightMargin: 10 }
                            interactive: false; clip: true; reuseItems: true
                            model: so
                            delegate: Rectangle {
                                id: sz
                                required property int index
                                required property string name
                                required property string anzeige
                                required property string pfad
                                required property string art
                                required property bool ordner
                                width: sl.width; height: b.zeile; radius: 14
                                color: name === st.offen ? Qt.rgba(1, 1, 1, .15) : sm.containsMouse ? Qt.rgba(1, 1, 1, .07) : "transparent"
                                Bild { x: 10; anchors.verticalCenter: parent.verticalCenter; n: Stil.zeichen(sz.art, sz.name); gr: 22; farbe: Stil.farbe[sz.art] || Stil.farbe.file }
                                Wort { x: 42; width: parent.width - 66; height: parent.height; text: sz.anzeige; font.pixelSize: 14 }
                                Bild { visible: sz.ordner; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } n: "chevron-right"; gr: 16; farbe: Stil.matt }
                                MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; onClicked: { b.beruehrt(); haupt.tasten(); sz.ordner ? b.geh(o.root, sz.pfad) : b.geh(o.root, st.pfad, sz.name); } }
                                DropArea { anchors.fill: parent; enabled: sz.ordner; onDropped: d => haupt.fallen(d, o.root, sz.pfad, sz) }
                            }
                        }
                        Rolle { id: sr; anchors { fill: sl; rightMargin: -6 } ziel: sl }
                        Rectangle { anchors.right: parent.right; anchors.rightMargin: 2; width: 1; height: parent.height; color: Stil.linie }
                    }
                }
            }
        }
        component Kopf: Item {
            property string text
            property int zahl: -1
            Wort { id: kt; x: 14; height: parent.height; verticalAlignment: Text.AlignBottom; bottomPadding: 7; text: parent.text; font.pixelSize: 14; font.weight: 700; width: Math.min(implicitWidth, parent.width - 90) }
            Wort { visible: parent.zahl >= 0; anchors.left: kt.right; anchors.leftMargin: 8; height: parent.height; verticalAlignment: Text.AlignBottom; bottomPadding: 8; text: parent.zahl; font.pixelSize: 12; color: Stil.matt }
        }
        component Haken: Item {   // Markierfeld, ein Klick nimmt dazu oder heraus
            id: hk
            property var von
            readonly property bool zeig: haupt.haken || von.an && o.gewaehlt > 1
            visible: zeig || von.drueber && haupt.haken
            width: 30; height: 30
            z: 3
            Bild { anchors.centerIn: parent; n: hk.von.an ? "checkbox-marked" : "checkbox-blank-outline"; gr: 20; farbe: hk.von.an ? Stil.akzent : Stil.matt }
            MouseArea { anchors.fill: parent; onClicked: { b.beruehrt(); haupt.tasten(); o.waehle(hk.von.nr, true); } }
        }
        ListView {
            id: liste
            visible: !b.kacheln
            anchors { fill: parent; leftMargin: stufen.width; rightMargin: 10 }
            interactive: false
            model: visible ? o : null
            cacheBuffer: 400
            reuseItems: true
            section.property: o.gruppe ? "gruppe" : ""
            section.delegate: Kopf { required property string section; width: liste.width; height: b.kopfH; text: section }
            add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Stil.lang } }
            displaced: Transition { NumberAnimation { property: "y"; duration: Stil.lang; easing.type: Easing.OutCubic } }
            delegate: Zelle {
                id: lz
                required property int index
                required name
                required pfad
                required art
                required ordner
                required an
                required dev
                required property string anzeige
                required property string ort
                required property bool schnitt
                required property var werte
                readonly property int vor: haupt.haken ? 28 : 0
                nr: index
                width: ListView.view.width
                height: b.zeile
                Rectangle {
                    anchors { fill: parent; topMargin: 1; bottomMargin: 1 }
                    radius: 16
                    color: lz.ziel ? Qt.rgba(.42, .75, .94, .45) : lz.an ? Qt.rgba(.42, .75, .94, .28) : lz.drueber ? Qt.rgba(1, 1, 1, .07) : "transparent"
                }
                opacity: schnitt ? .45 : 1
                Haken { von: lz; x: 8; visible: haupt.haken; anchors.verticalCenter: parent.verticalCenter }
                Bild { x: 14 + lz.vor; anchors.verticalCenter: parent.verticalCenter; n: Stil.zeichen(lz.art, lz.name); gr: Math.min(32, b.zeile * .56); farbe: Stil.farbe[lz.art] || Stil.farbe.file }
                Column {
                    x: 54 + lz.vor; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - b.zeigtB - 24 - (lz.dev ? 26 : 0) - (b.art === "spalten" && lz.ordner ? 26 : 0)
                    Wort { width: parent.width; text: lz.anzeige; font.pixelSize: b.zeile < 42 ? 14 : 15 }
                    Wort { visible: !!lz.ort && b.zeile > 40; width: parent.width; text: lz.ort; font.pixelSize: 12; color: Stil.matt; elide: Text.ElideMiddle }
                }
                Bild { visible: !!lz.dev; x: parent.width - b.zeigtB - 42; anchors.verticalCenter: parent.verticalCenter; n: "check-circle"; gr: 17; farbe: "#5fd08a" }
                Bild { visible: b.art === "spalten" && lz.ordner; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } n: "chevron-right"; gr: 18; farbe: Stil.matt }
                Row {
                    anchors { right: parent.right; rightMargin: 14 }
                    Repeater { model: b.zeigt; Wort { width: haupt.breite(modelData); height: b.zeile; rightPadding: modelData === "groesse" ? 0 : 12; text: lz.werte[index] ?? ""; font.pixelSize: 13; color: Stil.matt; horizontalAlignment: modelData === "groesse" ? Text.AlignRight : Text.AlignLeft } }
                }
            }
        }
        // ---------- Kacheln, Fotos und Medien: Zeilen mit mehreren Dateien, dazwischen die Überschriften der Gruppen
        Reihen { id: reihen; ordner: b.kacheln ? o : null; breit: b.spalten }
        ListView {
            id: gitter
            visible: b.kacheln
            anchors { fill: parent; rightMargin: 10 }
            interactive: false
            model: reihen
            cacheBuffer: 600
            reuseItems: true
            delegate: Item {
                id: rz
                required property string kopf
                required property int ab
                required property int zahl
                width: gitter.width
                height: kopf ? b.kopfH : b.zelleH
                Kopf { visible: !!rz.kopf; width: parent.width; height: parent.height; text: rz.kopf; zahl: rz.zahl }
                Row {
                    Repeater {
                        model: rz.kopf ? 0 : rz.zahl
                        Zelle {
                            id: kz
                            readonly property var d: { reihen.stand; return o.nimm(rz.ab + index); }
                            readonly property bool schlicht: b.art === "namen"
                            readonly property bool foto: b.art === "fotos"
                            readonly property bool film: b.art === "medien"
                            readonly property bool bildlich: !b.korb && ["image", "video", "pdf"].includes(art)
                            nr: rz.ab + index
                            name: d.name || ""
                            pfad: d.path || ""
                            art: d.art || ""
                            ordner: !!d.ordner
                            dev: d.dev || ""
                            an: { b.stand; return o.istGewaehlt(nr); }
                            width: b.zelleB; height: b.zelleH
                            opacity: dienst.geschnitten.includes(o.root + "/" + pfad) ? .45 : 1
                            Rectangle {
                                visible: kz.schlicht
                                anchors { fill: parent; margins: 1; rightMargin: 6 }
                                radius: 14
                                color: kz.ziel ? Qt.rgba(.42, .75, .94, .45) : kz.an ? Qt.rgba(.42, .75, .94, .28) : kz.drueber ? Qt.rgba(1, 1, 1, .07) : "transparent"
                                readonly property int vor: haupt.haken ? 28 : 0
                                Bild { x: 10 + parent.vor; anchors.verticalCenter: parent.verticalCenter; n: kz.schlicht ? Stil.zeichen(kz.art, kz.name) : ""; gr: Math.min(28, b.zeile * .54); farbe: Stil.farbe[kz.art] || Stil.farbe.file }
                                Wort { x: 44 + parent.vor; width: parent.width - x - (kz.dev ? 30 : 10); height: parent.height; text: kz.schlicht ? haupt.endungen || kz.ordner ? kz.name : kz.name.replace(/(.)\.[^.]+$/, "$1") : ""; font.pixelSize: b.zeile < 42 ? 13 : 14 }
                                Bild { visible: !!kz.dev; anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } n: "check-circle"; gr: 16; farbe: "#5fd08a" }
                            }
                            Rectangle {
                                visible: !kz.schlicht
                                anchors { fill: parent; margins: kz.foto ? 2 : 4 }
                                radius: kz.foto ? 4 : 18
                                color: kz.ziel ? Qt.rgba(.42, .75, .94, .45) : kz.an ? Qt.rgba(.42, .75, .94, .28) : kz.drueber ? Qt.rgba(1, 1, 1, .1) : Stil.flaeche
                                Bild { visible: vb.status !== Image.Ready; anchors.centerIn: vb; n: Stil.zeichen(kz.art, kz.name); gr: Math.min(76, haupt.kachel * .4); farbe: Stil.farbe[kz.art] || Stil.farbe.file }
                                Image {
                                    id: vb
                                    anchors { fill: parent; margins: kz.foto ? kz.an ? 9 : 0 : 8; bottomMargin: kz.foto ? kz.an ? 9 : 0 : kz.film ? 46 : 34 }
                                    asynchronous: true; clip: true
                                    fillMode: kz.foto || kz.film ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                    opacity: status === Image.Ready ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: Stil.lang } }
                                    source: kz.bildlich && !kz.schlicht && kz.pfad ? dienst.adresse("thumb", {root: o.root, path: kz.pfad, size: b.zelleB > 230 ? 640 : 320, v: kz.d.zeit}) : ""
                                }
                                Bild { visible: kz.art === "video" && vb.status === Image.Ready && !kz.foto; anchors.centerIn: vb; n: "play-circle"; gr: 38; opacity: .9 }
                                Rectangle { visible: kz.art === "video" && (kz.foto || kz.film); anchors { right: vb.right; bottom: vb.bottom; margins: 7 } height: 22; width: dt.implicitWidth + 32; radius: 11; color: Qt.rgba(0, 0, 0, .6); Bild { x: 5; y: 2; n: "play"; gr: 18 } Wort { id: dt; x: 23; height: 22; text: kz.d.dauer || ""; font.pixelSize: 12 } }
                                Bild { visible: !!kz.dev; anchors { right: parent.right; top: parent.top; margins: 10 } n: "check-circle"; gr: 18; farbe: "#5fd08a" }
                                Bild { visible: kz.foto && kz.an; anchors { left: parent.left; top: parent.top; margins: 3 } n: "check-circle"; gr: 22; farbe: Stil.akzent }
                                Wort { visible: !kz.foto; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: kz.film ? 13 : 8; leftMargin: 12 } height: 20; text: haupt.endungen && !kz.film || kz.ordner ? kz.name : kz.name.replace(/(.)\.[^.]+$/, "$1"); font.pixelSize: kz.film ? 14 : 13; horizontalAlignment: kz.film ? Text.AlignLeft : Text.AlignHCenter; elide: kz.film ? Text.ElideRight : Text.ElideMiddle }
                            }
                            Haken { von: kz; x: kz.schlicht ? 6 : 8; y: kz.schlicht ? (b.zeile - 30) / 2 : 8; visible: haupt.haken && !kz.foto }
                        }
                    }
                }
            }
        }
        // Freie Fläche: Rahmen aufziehen, Klick hebt die Auswahl auf, Rechtsklick zeigt das Menü des Ordners
        DragHandler {
            id: zug
            target: null
            acceptedDevices: PointerDevice.Mouse
            property var v0
            onActiveChanged: { b.beruehrt(); if (active) v0 = Qt.point(centroid.pressPosition.x, centroid.pressPosition.y + b.ansicht.contentY); }
            onCentroidChanged: if (active && v0) {
                const a = b.ansicht, dx = b.kacheln ? 0 : stufen.width, x1 = Math.min(v0.x, centroid.position.x) - dx, x2 = Math.max(v0.x, centroid.position.x) - dx, y = a.contentY - a.originY, y1 = Math.min(v0.y - a.contentY, centroid.position.y) + y, y2 = Math.max(v0.y - a.contentY, centroid.position.y) + y;
                const l = b.kacheln ? reihen.zwischen(x1, y1, x2, y2, b.zelleB, b.zelleH, b.kopfH) : o.zwischen(y1, y2, b.zeile, b.kopfH);
                o.mehrere(l, !!(centroid.modifiers & Qt.ControlModifier));
            }
        }
        Rectangle { visible: zug.active; readonly property real oben: zug.v0 ? zug.v0.y - b.ansicht.contentY : 0; x: zug.v0 ? Math.min(zug.v0.x, zug.centroid.position.x) : 0; y: Math.min(oben, zug.centroid.position.y); width: zug.v0 ? Math.abs(zug.centroid.position.x - zug.v0.x) : 0; height: Math.abs(zug.centroid.position.y - oben); radius: 8; color: Qt.rgba(.42, .75, .94, .18); border.color: Stil.akzent }
        // Liegt unter den Dateien. Ein TapHandler je Taste ging nicht: Der für rechts meldete sich auch beim linken Klick und sogar auf den Dateien
        MouseArea {
            id: grund
            z: -1
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => {
                b.beruehrt();
                haupt.tasten();
                o.keine();
                if (m.button !== Qt.RightButton) return;
                const q = grund.mapToItem(null, m.x, m.y);
                haupt.menueOrdner(b, q.x, q.y);
            }
        }
        Rolle { id: rolle; anchors { fill: parent; leftMargin: stufen.width } ziel: b.ansicht }
        DropArea { id: fall; z: -1; anchors.fill: parent; enabled: !b.korb; onContainsDragChanged: haupt.zugZiel = containsDrag ? b.name : ""; onDropped: d => haupt.fallen(d, o.root, o.pfad, fall) }
        Rectangle { visible: fall.containsDrag; anchors.fill: parent; radius: 18; color: "transparent"; border { width: 2; color: Stil.akzent } }
        Column {
            visible: !o.anzahl
            anchors.centerIn: parent
            spacing: 10
            Bild { visible: !o.laedt; anchors.horizontalCenter: parent.horizontalCenter; n: o.fehler ? "alert-circle-outline" : b.korb ? "trash-can-outline" : o.suche ? "magnify" : "folder-open-outline"; gr: 46; farbe: Stil.matt }
            Wort { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, b.width - 50); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: o.laedt ? "" : o.fehler ? o.fehler : b.korb ? "Der Papierkorb ist leer" : o.suche ? "Nichts gefunden" : b.art === "fotos" ? "Hier sind keine Fotos" : b.art === "medien" ? "Hier sind keine Videos und keine Musik" : "Dieser Ordner ist leer"; color: Stil.matt }
        }
    }
    Item {
        id: fuss
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 44
        readonly property var d: { b.stand; return o.gewaehlt === 1 ? o.auswahl()[0] || null : null; }
        readonly property bool tu: o.gewaehlt > 0 && !b.korb && !haupt.dialog
        readonly property bool darf: o.schreibbar || o.verstreut
        readonly property bool lang: b.width > 900
        Wort { x: 18; height: 40; width: Math.min(implicitWidth, parent.width - 36 - (akt.visible ? akt.width : zz.visible ? zz.width : 0)); font.pixelSize: 13; color: Stil.matt; text: (o.gewaehlt ? o.gewaehlt + " von " + o.anzahl + " ausgewählt" + (o.summe ? "  ·  " + o.summe : "") : o.anzahl === 1 ? "1 Element" : o.anzahl + " Elemente") + (!o.lokal && o.root !== "papierkorb" && !dienst.online ? "  ·  ohne Verbindung" : "") + (!o.laedt && !o.fehler && !b.korb && !o.verstreut && !o.schreibbar && o.root ? "  ·  nur lesen" : "") }
        component Tat: Knopf { hoch: 34; leer: true }
        Row {
            id: akt
            visible: fuss.tu
            anchors { right: parent.right; rightMargin: 10 }
            y: 3; spacing: 2
            Tat { n: "content-copy"; text: fuss.lang ? "Kopieren nach …" : ""; onKlick: haupt.nachOrdner("copy", o.auswahl()) }
            Tat { n: "folder-move"; text: fuss.lang ? "Verschieben nach …" : ""; enabled: fuss.darf; onKlick: haupt.nachOrdner("move", o.auswahl()) }
            Tat { visible: o.gewaehlt === 1; n: "pencil"; text: fuss.lang ? "Umbenennen" : ""; enabled: fuss.darf; onKlick: haupt.umbenennen() }
            Tat { visible: o.gewaehlt === 1 && o.root.startsWith("pool:"); n: "share-variant-outline"; enabled: dienst.online; onKlick: haupt.teile(fuss.d) }
            Tat { n: "trash-can-outline"; enabled: fuss.darf; zeichen: "#ff7d76"; onKlick: haupt.loeschen() }
            Tat { n: "close"; onKlick: o.keine() }
        }
        Knopf { id: zz; visible: !fuss.tu && !haupt.dialog && !b.korb && b.width > 420; anchors { right: parent.right; rightMargin: 10 } y: 3; hoch: 34; leer: true; text: "Ziehen: " + ({fragen: "Fragen", kopieren: "Kopieren", verschieben: "Verschieben"})[haupt.ziehen]; n: "cursor-move"; onKlick: { const q = zz.mapToItem(null, zz.width - 286, -180); haupt.menueZiehen(q.x, q.y); } }
    }
    Rectangle { visible: o.laedt; anchors { top: kopf.bottom; topMargin: 2; left: parent.left; leftMargin: 20 } height: 2; radius: 1; color: Stil.akzent; width: 60; SequentialAnimation on x { running: o.laedt; loops: Animation.Infinite; NumberAnimation { from: 20; to: b.width - 90; duration: 700; easing.type: Easing.InOutQuad } NumberAnimation { to: 20; duration: 700; easing.type: Easing.InOutQuad } } }

    component Zelle: Item {
        id: z
        property int nr
        property string name
        property string pfad
        property string art
        property bool ordner
        property bool an
        property string dev
        property bool ziel: false
        readonly property bool drueber: mz.containsMouse
        MouseArea {
            id: mz
            property bool spaeter
            z: 2
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            drag.target: pressedButtons & Qt.LeftButton && !b.korb ? griff : null
            drag.threshold: 9
            onPressed: m => {
                b.beruehrt();
                haupt.tasten();
                const da = z.an, strg = m.modifiers & Qt.ControlModifier, um = m.modifiers & Qt.ShiftModifier;
                spaeter = false;
                if (m.button === Qt.RightButton) { if (!da) o.waehle(z.nr); }
                else if (m.button === Qt.LeftButton) { if (da && !strg && !um) spaeter = true; else o.waehle(z.nr, !!strg, !!um); }   // sonst ginge beim Ziehen die Auswahl verloren
            }
            onClicked: m => {
                if (m.button === Qt.RightButton) { const q = mz.mapToItem(null, m.x, m.y); haupt.menueDinge(b, q.x, q.y); }
                else if (m.button === Qt.MiddleButton) { const d = o.nimm(z.nr); if (d.ordner && !b.korb) haupt.neuerReiter(d.root, d.path, true); }
                else if (spaeter) o.waehle(z.nr);
                if (b.art === "spalten" && z.ordner && m.button === Qt.LeftButton && !(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) b.auf(z.nr);
            }
            onDoubleClicked: m => { if (m.button === Qt.LeftButton && !(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) b.auf(z.nr); }
            drag.onActiveChanged: if (drag.active) Qt.callLater(b.ziehe, z.art, z.name)
        }
        DropArea { anchors.fill: parent; enabled: z.ordner && !b.korb && !z.an; onEntered: { z.ziel = true; haupt.zugZiel = z.name; springauf.restart(); } onExited: { z.ziel = false; springauf.stop(); haupt.zugZiel = fall.containsDrag ? b.name : ""; } onDropped: d => { z.ziel = false; springauf.stop(); haupt.fallen(d, o.root, z.pfad, z); } Timer { id: springauf; interval: 1400; onTriggered: { z.ziel = false; b.geh(o.root, z.pfad); } } }   // kurz darüber warten öffnet den Ordner
    }
}
