import QtQuick

// Strg+P: einen Ordner, eine Datei oder mit „>“ einen Befehl tippen und hinspringen
MouseArea {
    id: m
    property var haupt
    property var l: []
    property int hier: 0
    property int lauf: 0
    visible: false
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    z: 93
    onWheel: {}
    onPressed: zu()
    function auf() { visible = true; e.text = ""; e.forceActiveFocus(); suche(); kommt.restart(); }
    function zu() { visible = false; haupt.tasten(); }
    readonly property var befehle: [
        {n: "home", t: "Übersicht", f: () => haupt.feld.geh("start", "")}, {n: "trash-can-outline", t: "Papierkorb", f: () => haupt.feld.geh("papierkorb", "")}, {n: "tab-plus", t: "Neuer Reiter", f: () => haupt.neuerReiter(haupt.feld.o.root, haupt.feld.o.pfad)},
        {n: "view-split-vertical", t: "Felder nebeneinander", f: () => haupt.felder > 1 ? haupt.blatt.weniger() : haupt.blatt.mehr(haupt.feld.o.root, haupt.feld.o.pfad)}, {n: "information-outline", t: "Eigenschaften ein und aus", f: () => haupt.info = !haupt.info},
        {n: "eye", t: "Versteckte Dateien ein und aus", f: () => haupt.versteckte = !haupt.versteckte}, {n: "swap-horizontal", t: "Übertragungen zeigen", f: () => haupt.zeigAuftraege()}, {n: "folder-plus", t: "Neuer Ordner", f: () => haupt.feld.o.schreibbar && haupt.neu(true)}]
    function suche() {
        const t = e.text.trim(), k = t.toLowerCase(), nr = ++lauf, r = [], da = {};
        hier = 0;
        if (t[0] === ">") return void (l = befehle.filter(x => x.t.toLowerCase().includes(t.slice(1).trim().toLowerCase())).map(x => Object.assign({art: "Befehl"}, x)));
        const ort = (x, art) => { const s = x.root + "|" + x.path; if (da[s] || !dienst.orte.some(o => o.id === x.root)) return; da[s] = 1; const n = x.name || (x.path ? x.path.split("/").pop() : haupt.ortName(x.root)); if (k && !(n + " " + x.path).toLowerCase().includes(k)) return; r.push({n: x.path ? haupt.ordnerZeichen(x.root, x.path, n) : haupt.symbol(x.root), t: n, s: [haupt.ortName(x.root)].concat(x.path.split("/").slice(0, -1)).filter(Boolean).join(" › "), art, root: x.root, pfad: x.path}); };
        dienst.favoriten.forEach(x => ort(x, "Favorit"));
        haupt.zuletztOrdner.forEach(x => ort(x, "Zuletzt"));
        dienst.orte.forEach(x => ort({root: x.id, path: "", name: x.name}, "Ort"));
        l = r.slice(0, 12);
        if (/^[~\/]/.test(t)) return void dienst.frage("x/wo", {pfad: t}, (x, f) => { if (nr === lauf && !f) l = [{n: "folder", t: t, s: "", art: "Pfad", root: x.root, pfad: x.path, wahl: x.wahl}].concat(l); });
        const o = haupt.feld.o;
        if (k.length > 1 && o.root && !["start", "papierkorb"].includes(o.root)) warte.restart();
    }
    Timer { id: warte; interval: 180; onTriggered: { const nr = m.lauf, o = m.haupt.feld.o; dienst.frage("search", {root: o.root, path: "", q: e.text.trim(), limit: 30}, (x, f) => { if (nr !== m.lauf || f) return; const da = m.l.map(y => y.root + "|" + y.pfad); m.l = m.l.concat((x.results || []).filter(y => !da.includes(o.root + "|" + y.path)).slice(0, 15).map(y => ({n: Stil.zeichen(y.dir ? "folder" : y.kind, y.name), farbe: Stil.farbe[y.dir ? "folder" : y.kind], t: y.name, s: [m.haupt.ortName(o.root)].concat(y.path.split("/").slice(0, -1)).join(" › "), art: y.dir ? "Ordner" : "Datei", root: o.root, pfad: y.dir ? y.path : y.path.split("/").slice(0, -1).join("/"), wahl: y.dir ? "" : y.name}))); }); } }
    function nimm(x, mit) { if (!x) return; zu(); if (x.f) return x.f(); if (mit & Qt.ControlModifier) return haupt.neuerReiter(x.root, x.pfad, false, x.wahl || ""); if (mit & Qt.ShiftModifier && haupt.felder < 3) return haupt.blatt.mehr(x.root, x.pfad); haupt.feld.geh(x.root, x.pfad, x.wahl || ""); }
    Rectangle {
        id: karte
        width: Math.min(640, m.width - 40); height: 64 + Math.min(440, lv.contentHeight) + 42
        anchors.horizontalCenter: parent.horizontalCenter; y: 84
        radius: 28; color: Qt.rgba(.10, .11, .14, .98); border.color: Stil.linie
        Behavior on height { NumberAnimation { duration: Stil.kurz; easing.type: Easing.OutCubic } }
        ParallelAnimation { id: kommt; NumberAnimation { target: karte; property: "opacity"; from: 0; to: 1; duration: Stil.kurz } NumberAnimation { target: karte; property: "scale"; from: .97; to: 1; duration: Stil.lang; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: {} }
        Bild { x: 22; y: 20; n: "magnify"; gr: 24; farbe: Stil.matt }
        TextInput {
            id: e
            x: 58; width: parent.width - 80; height: 64
            color: Stil.ink; font.pixelSize: 18; verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; selectionColor: Stil.akzent
            onTextEdited: m.suche()
            Keys.onPressed: k => { k.accepted = true; if (k.key === Qt.Key_Escape) m.zu(); else if (k.key === Qt.Key_Down) m.hier = Math.min(m.l.length - 1, m.hier + 1); else if (k.key === Qt.Key_Up) m.hier = Math.max(0, m.hier - 1); else if (k.key === Qt.Key_Return || k.key === Qt.Key_Enter) m.nimm(m.l[m.hier], k.modifiers); else k.accepted = false; }
            Wort { visible: !e.text; anchors.fill: parent; text: "Ordner, Datei oder Pfad, mit > ein Befehl"; font.pixelSize: 18; color: Stil.matt }
        }
        ListView {
            id: lv
            anchors { fill: parent; topMargin: 64; bottomMargin: 42; leftMargin: 10; rightMargin: 10 }
            interactive: false; clip: true
            model: m.l
            currentIndex: m.hier
            highlightFollowsCurrentItem: true
            delegate: Rectangle {
                width: lv.width; height: 44; radius: 16
                color: index === m.hier ? Qt.rgba(1, 1, 1, .15) : lm.containsMouse ? Qt.rgba(1, 1, 1, .07) : "transparent"
                Bild { x: 14; anchors.verticalCenter: parent.verticalCenter; n: modelData.n; gr: 22; farbe: modelData.farbe || (modelData.f ? Stil.ink : "#f5b84a") }
                Wort { id: lt; x: 48; height: 44; width: Math.min(implicitWidth, parent.width * .5); text: modelData.t; font.weight: 600; font.pixelSize: 14 }
                Wort { x: lt.x + lt.width + 12; height: 44; width: parent.width - x - 100; text: modelData.s || ""; font.pixelSize: 13; color: Stil.matt; elide: Text.ElideMiddle }
                Wort { anchors { right: parent.right; rightMargin: 14 } height: 44; text: modelData.art; font.pixelSize: 12; color: Stil.matt }
                MouseArea { id: lm; anchors.fill: parent; hoverEnabled: true; onClicked: k => m.nimm(modelData, k.modifiers) }
            }
        }
        Wort { x: 24; anchors.bottom: parent.bottom; height: 40; text: "Enter öffnet   ·   Strg Enter im neuen Reiter   ·   ⇧ Enter daneben"; font.pixelSize: 12; color: Stil.matt }
    }
}
