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
    property bool kacheln: haupt.kacheln
    readonly property bool korb: o.root === "papierkorb"
    readonly property var ansicht: kacheln ? gitter : liste
    readonly property int spalten: kacheln ? Math.max(1, Math.floor(gitter.width / gitter.cellWidth)) : 1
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
    function zeige(i) { const a = ansicht; if (i < 0) return; const r = Math.floor(i / spalten) * (kacheln ? gitter.cellHeight : 46), y = a.contentY - a.originY; if (r < y) rolle.geh(r); else if (r + (kacheln ? gitter.cellHeight : 46) > y + a.height) rolle.geh(r + (kacheln ? gitter.cellHeight : 46) - a.height); }
    function bewege(d, um) { const n = Math.max(0, Math.min(o.anzahl - 1, o.zeiger < 0 ? 0 : o.zeiger + d)); o.waehle(n, false, um); zeige(n); }
    // Das Ziehen hält eine eigene Schleife offen, bis man loslässt. Frischt sich die Liste dabei auf, darf die gezogene Zeile verschwinden, darum hängt es nicht an ihr
    function ziehe(art, name) {
        const l = o.auswahl();
        if (!l.length || geist.Drag.active) return;
        geist.Drag.mimeData = haupt.gepaeck(l);
        geist.Drag.imageSource = "image://mdi/" + (l.length > 1 ? "file-multiple" : Stil.zeichen(art, name)) + "/6cc0f0";
        geist.Drag.active = true;
        geist.Drag.active = false;
    }
    Item { id: griff }
    Item { id: geist; width: 1; height: 1; Drag.dragType: Drag.Automatic; Drag.supportedActions: Qt.CopyAction | Qt.MoveAction; Drag.proposedAction: Qt.MoveAction }
    function suchen() { suche.forceActiveFocus(); suche.selectAll(); }

    Ordner {
        id: o
        aktiv: b.aktiv && b.visible
        versteckte: haupt.versteckte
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
                        Knopf { id: tk; text: modelData[0]; leer: true; hoch: 30; anchors.verticalCenter: parent.verticalCenter; onKlick: b.geh(o.root, modelData[1]); DropArea { anchors.fill: parent; enabled: !b.korb; onEntered: tk.an = true; onExited: tk.an = false; onDropped: d => { tk.an = false; haupt.fallen(d, o.root, modelData[1]); } } }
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
    // ---------- Spalten, ein Klick ordnet
    Item {
        id: spaltenkopf
        visible: !b.kacheln
        x: 10; y: 54; width: parent.width - 20; height: visible ? 28 : 0
        component Titel: Item {
            property string k
            property string t
            property bool rechts: false
            height: 28
            Wort { id: tw; anchors { left: parent.rechts ? undefined : parent.left; right: parent.rechts ? parent.right : undefined } height: 28; text: parent.t + (o.nach === parent.k ? o.abwaerts ? "  ↑" : "  ↓" : ""); font.pixelSize: 12; font.weight: o.nach === parent.k ? 700 : 400; color: o.nach === parent.k ? Stil.ink : Stil.matt }
            MouseArea { anchors.fill: parent; onClicked: { if (o.nach === parent.k) o.abwaerts = !o.abwaerts; else { o.nach = parent.k; o.abwaerts = false; } } }
        }
        Titel { x: 54; width: parent.width - 54 - zeitB - groB - 20; k: "name"; t: b.korb ? "Name und früherer Ort" : "Name" }
        Titel { x: parent.width - groB - zeitB - 14; width: zeitB; visible: zeitB > 0; k: "zeit"; t: b.korb ? "Gelöscht" : "Geändert" }
        Titel { x: parent.width - groB - 14; width: groB; k: "groesse"; t: "Größe"; rechts: true }
    }
    readonly property int zeitB: width > 520 ? 170 : 0
    readonly property int groB: 84

    Item {
        id: flaeche
        anchors { left: parent.left; right: parent.right; top: b.kacheln ? kopf.bottom : spaltenkopf.bottom; bottom: fuss.top; leftMargin: 10; rightMargin: 6; topMargin: b.kacheln ? 10 : 0 }
        clip: true
        ListView {
            id: liste
            visible: !b.kacheln
            anchors { fill: parent; rightMargin: 10 }
            interactive: false
            model: visible ? o : null
            cacheBuffer: 400
            reuseItems: true
            add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Stil.lang } }
            displaced: Transition { NumberAnimation { property: "y"; duration: Stil.lang; easing.type: Easing.OutCubic } }
            delegate: Zelle {
                width: ListView.view.width
                height: 46
                Rectangle {
                    anchors { fill: parent; topMargin: 1; bottomMargin: 1 }
                    radius: 16
                    color: parent.ziel ? Qt.rgba(.42, .75, .94, .45) : parent.an ? Qt.rgba(.42, .75, .94, .28) : parent.drueber ? Qt.rgba(1, 1, 1, .07) : "transparent"
                }
                opacity: schnitt ? .45 : 1
                Bild { x: 14; anchors.verticalCenter: parent.verticalCenter; n: Stil.zeichen(parent.art, parent.name); gr: 26; farbe: Stil.farbe[parent.art] || Stil.farbe.file }
                Wort { x: 54; y: parent.ort ? 4 : 0; width: parent.width - 54 - b.zeitB - b.groB - 20 - (parent.dev ? 26 : 0); height: parent.ort ? 22 : 46; text: parent.name }
                Wort { visible: !!parent.ort; x: 54; y: 24; width: parent.width - 54 - b.zeitB - b.groB - 20; height: 17; text: parent.ort; font.pixelSize: 12; color: Stil.matt; elide: Text.ElideMiddle }
                Bild { visible: !!parent.dev; x: parent.width - b.zeitB - b.groB - 42; anchors.verticalCenter: parent.verticalCenter; n: "check-circle"; gr: 17; farbe: "#5fd08a" }
                Wort { visible: b.zeitB > 0; x: parent.width - b.groB - b.zeitB - 14; width: b.zeitB; height: 46; text: parent.zeit; font.pixelSize: 13; color: Stil.matt }
                Wort { x: parent.width - b.groB - 14; width: b.groB; height: 46; text: parent.groesse; font.pixelSize: 13; color: Stil.matt; horizontalAlignment: Text.AlignRight }
            }
        }
        GridView {
            id: gitter
            visible: b.kacheln
            anchors { fill: parent; rightMargin: 10 }
            interactive: false
            model: visible ? o : null
            cacheBuffer: 600
            reuseItems: true
            cellWidth: Math.floor(width / Math.max(1, Math.floor(width / haupt.kachel)))
            cellHeight: haupt.kachel * .92
            delegate: Zelle {
                id: kz
                width: GridView.view.cellWidth
                height: GridView.view.cellHeight
                opacity: schnitt ? .45 : 1
                Rectangle {
                    anchors { fill: parent; margins: 4 }
                    radius: 18
                    color: kz.ziel ? Qt.rgba(.42, .75, .94, .45) : kz.an ? Qt.rgba(.42, .75, .94, .28) : kz.drueber ? Qt.rgba(1, 1, 1, .1) : Stil.flaeche
                    readonly property bool bildlich: !b.korb && ["image", "video", "pdf"].includes(kz.art)
                    Bild { visible: vb.status !== Image.Ready; anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -14 } n: Stil.zeichen(kz.art, kz.name); gr: Math.min(76, haupt.kachel * .4); farbe: Stil.farbe[kz.art] || Stil.farbe.file }
                    Image { id: vb; anchors { fill: parent; margins: 8; bottomMargin: 34 } asynchronous: true; cache: true; fillMode: Image.PreserveAspectFit; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Stil.lang } } source: parent.bildlich ? dienst.adresse("thumb", {root: o.root, path: kz.pfad, size: haupt.kachel > 230 ? 640 : 320}) : "" }
                    Bild { visible: kz.art === "video" && vb.status === Image.Ready; anchors.centerIn: vb; n: "play-circle"; gr: 38; opacity: .9 }
                    Bild { visible: !!kz.dev; anchors { right: parent.right; top: parent.top; margins: 10 } n: "check-circle"; gr: 18; farbe: "#5fd08a" }
                    Wort { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 } height: 20; text: kz.name; font.pixelSize: 13; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle }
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
                const a = b.ansicht, x1 = Math.min(v0.x, centroid.position.x), x2 = Math.max(v0.x, centroid.position.x), y = a.contentY - a.originY, y1 = Math.min(v0.y - a.contentY, centroid.position.y) + y, y2 = Math.max(v0.y - a.contentY, centroid.position.y) + y, l = [], H = b.kacheln ? gitter.cellHeight : 46, W = b.kacheln ? gitter.cellWidth : a.width;
                for (let z = Math.max(0, Math.floor(y1 / H)); z <= Math.floor(y2 / H); z++) for (let s = Math.max(0, Math.floor(x1 / W)); s <= Math.min(b.spalten - 1, Math.floor(x2 / W)); s++) l.push(z * b.spalten + s);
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
        Rolle { id: rolle; anchors.fill: parent; ziel: b.ansicht }
        DropArea { id: fall; z: -1; anchors.fill: parent; enabled: !b.korb; onDropped: d => haupt.fallen(d, o.root, o.pfad) }
        Rectangle { visible: fall.containsDrag; anchors.fill: parent; radius: 18; color: "transparent"; border { width: 2; color: Stil.akzent } }
        Column {
            visible: !o.anzahl
            anchors.centerIn: parent
            spacing: 10
            Bild { visible: !o.laedt; anchors.horizontalCenter: parent.horizontalCenter; n: o.fehler ? "alert-circle-outline" : b.korb ? "trash-can-outline" : o.suche ? "magnify" : "folder-open-outline"; gr: 46; farbe: Stil.matt }
            Wort { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, b.width - 50); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: o.laedt ? "" : o.fehler ? o.fehler : b.korb ? "Der Papierkorb ist leer" : o.suche ? "Nichts gefunden" : "Dieser Ordner ist leer"; color: Stil.matt }
        }
    }
    Item {
        id: fuss
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 32
        Wort { x: 18; height: 28; width: parent.width - 120; font.pixelSize: 13; color: Stil.matt; text: (o.anzahl === 1 ? "1 Element" : o.anzahl + " Elemente") + (o.gewaehlt ? ", " + o.gewaehlt + " ausgewählt" + (o.summe ? " (" + o.summe + ")" : "") : "") + (!o.lokal && o.root !== "papierkorb" && !dienst.online ? ", ohne Verbindung" : "") }
    }
    Rectangle { visible: o.laedt; anchors { top: kopf.bottom; topMargin: 2; left: parent.left; leftMargin: 20 } height: 2; radius: 1; color: Stil.akzent; width: 60; SequentialAnimation on x { running: o.laedt; loops: Animation.Infinite; NumberAnimation { from: 20; to: b.width - 90; duration: 700; easing.type: Easing.InOutQuad } NumberAnimation { to: 20; duration: 700; easing.type: Easing.InOutQuad } } }

    component Zelle: Item {
        id: z
        required property int index
        required property string name
        required property string pfad
        required property string art
        required property string groesse
        required property string zeit
        required property bool ordner
        required property bool an
        required property string dev
        required property string ort
        required property bool schnitt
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
                if (m.button === Qt.RightButton) { if (!da) o.waehle(z.index); }
                else if (m.button === Qt.LeftButton) { if (da && !strg && !um) spaeter = true; else o.waehle(z.index, !!strg, !!um); }   // sonst ginge beim Ziehen die Auswahl verloren
            }
            onClicked: m => {
                if (m.button === Qt.RightButton) { const q = mz.mapToItem(null, m.x, m.y); haupt.menueDinge(b, q.x, q.y); }
                else if (m.button === Qt.MiddleButton) { const d = o.nimm(z.index); if (d.ordner && !b.korb) haupt.neuerReiter(d.root, d.path, true); }
                else if (spaeter) o.waehle(z.index);
            }
            onDoubleClicked: m => { if (m.button === Qt.LeftButton && !(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) b.auf(z.index); }
            drag.onActiveChanged: if (drag.active) Qt.callLater(b.ziehe, z.art, z.name)
        }
        DropArea { anchors.fill: parent; enabled: z.ordner && !b.korb && !z.an; onEntered: z.ziel = true; onExited: z.ziel = false; onDropped: d => { z.ziel = false; haupt.fallen(d, o.root, z.pfad); } }
    }
}
