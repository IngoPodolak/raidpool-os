import QtQuick

// Ordner auswählen: links die Orte, rechts die Ordner. zeige({t, ja, root, pfad, nurRoot, f: (root, pfad) => …})
Blatt {
    id: w
    property var d: ({})
    property string root
    property string pfad
    property var l: []
    property string stand                       // was gerade zu sehen ist
    readonly property var ort: dienst.orte.find(x => x.id === root) || null
    titel: d.t || ""
    ja: d.ja || "Wählen"
    breit: 760
    geht: !!root && !!ort && ort.writable !== false
    function zeige(x) { d = x; auf(); const o = dienst.orte.find(y => y.id === x.root) ? x.root : "local:home"; geh(o, o === x.root ? x.pfad || "" : ""); }
    function geh(r, p) {
        root = r; pfad = p; fehler = "";
        const k = r + "|" + p;
        dienst.frage("tree", {root: r, path: p}, (x, e) => { if (root + "|" + pfad !== k) return; stand = k; fehler = e; l = e ? [] : x.dirs || []; roll.geh(0, true); });
    }
    function neu() { frage.frage({t: "Neuer Ordner", feld: "Neuer Ordner", ja: "Anlegen", pruefe: t => /\//.test(t) ? "Ein Schrägstrich geht im Namen nicht" : "", f: t => dienst.tu("mkdir", {root, path: pfad, name: t}, (r, e) => e ? fehler = e : geh(root, (pfad ? pfad + "/" : "") + t))}); }
    onFertig: { const f = d.f, r = root, p = pfad; weg(); f(r, p); }
    links: Knopf { text: "Neuer Ordner"; n: "folder-plus"; hoch: 42; enabled: w.geht; onKlick: w.neu() }
    Row {
        width: parent.width; height: Math.max(200, Math.min(400, w.height - 190)); spacing: 12
        Rectangle {
            width: 210; height: parent.height; radius: 20; color: Stil.tief
            ListView {
                id: ol
                anchors { fill: parent; margins: 6 }
                interactive: false; clip: true; spacing: 2
                model: dienst.favoriten.map(x => ({id: x.root, pfad: x.path, name: x.name, n: "star"})).concat(dienst.orte.filter(x => (x.writable !== false || x.local) && x.mounted !== false).map(x => ({id: x.id, pfad: "", name: x.name, n: haupt.symbol(x.id)})))
                delegate: Rectangle {
                    width: ol.width; height: 38; radius: 19
                    color: w.root === modelData.id && w.pfad === modelData.pfad ? Qt.rgba(1, 1, 1, .16) : om.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"
                    Bild { x: 10; anchors.verticalCenter: parent.verticalCenter; n: modelData.n; gr: 20; farbe: modelData.n === "star" ? "#ffd166" : "#f5b84a" }
                    Wort { x: 40; width: parent.width - 48; height: 38; text: modelData.name; font.pixelSize: 14 }
                    MouseArea { id: om; anchors.fill: parent; hoverEnabled: true; onClicked: w.geh(modelData.id, modelData.pfad) }
                }
            }
            Rolle { anchors.fill: parent; ziel: ol }
        }
        Rectangle {
            width: parent.width - 222; height: parent.height; radius: 20; color: Stil.tief; clip: true
            Row {
                id: wg
                x: Math.min(6, parent.width - width - 6); y: 6
                Repeater {
                    model: [[haupt.ortName(w.root), ""]].concat(w.pfad ? w.pfad.split("/").map((n, i, a) => [n, a.slice(0, i + 1).join("/")]) : [])
                    Row { Wort { visible: index > 0; text: "›"; height: 32; color: Stil.matt } Knopf { text: modelData[0]; leer: true; hoch: 32; onKlick: w.geh(w.root, modelData[1]) } }
                }
            }
            ListView {
                id: dl
                anchors { fill: parent; margins: 6; topMargin: 44 }
                interactive: false; clip: true
                model: w.l
                delegate: Rectangle {
                    width: dl.width; height: 40; radius: 16
                    color: dm.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"
                    Bild { x: 12; anchors.verticalCenter: parent.verticalCenter; n: "folder"; gr: 22; farbe: Stil.farbe.folder }
                    Wort { x: 46; width: parent.width - 80; height: 40; text: modelData.name }
                    Bild { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } n: "chevron-right"; gr: 18; farbe: Stil.matt }
                    MouseArea { id: dm; anchors.fill: parent; hoverEnabled: true; onClicked: w.geh(w.root, modelData.path) }
                }
            }
            Rolle { id: roll; anchors.fill: dl; ziel: dl }
            Wort { visible: !w.l.length && w.stand === w.root + "|" + w.pfad && !w.fehler; anchors.centerIn: dl; text: "Keine weiteren Ordner"; color: Stil.matt }
        }
    }
    property var haupt
    Frage { id: frage; parent: w; onZu: w.forceActiveFocus() }
}
