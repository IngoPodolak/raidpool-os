import QtQuick

// Startseite des Dateimanagers: Favoriten, alle Orte mit ihrem Platz und was zuletzt offen war
Item {
    id: u
    property var haupt
    property var platz
    readonly property var gruppen: {
        const l = dienst.orte, g = [["Ordner", l.filter(x => x.local && x.kind !== "disk" && x.kind !== "usb"), true], ["Laufwerke", l.filter(x => x.local && (x.kind === "disk" || x.kind === "usb") || !x.local && ["pool", "disk", "usb"].includes(x.kind))], ["Freigaben, Cloud und Mediatheken", l.filter(x => !x.local && !["pool", "disk", "usb"].includes(x.kind))]];
        return g.filter(x => x[1].length);
    }
    property var zuletzt: haupt.zuletzt
    component Titel: Wort { height: 34; font.pixelSize: 13; font.weight: 700; color: Stil.matt; verticalAlignment: Text.AlignBottom; bottomPadding: 6; leftPadding: 4 }
    component Feld: Rectangle {
        id: fe
        property string n
        property color farbe: "#f5b84a"
        property string t
        property string s
        property real voll: -1
        property bool ziel: false
        property string root
        property string pfad
        signal menue(real x, real y)
        height: voll >= 0 || s ? 72 : 56; radius: 20
        color: ziel ? Qt.rgba(.42, .75, .94, .45) : fm.containsMouse ? Qt.rgba(1, 1, 1, .15) : Stil.flaeche
        scale: fm.pressed ? .98 : 1
        Behavior on color { ColorAnimation { duration: Stil.kurz } }
        Behavior on scale { NumberAnimation { duration: Stil.kurz } }
        Bild { x: 16; anchors.verticalCenter: parent.verticalCenter; n: fe.n; gr: 30; farbe: fe.farbe }
        Wort { x: 60; y: fe.voll >= 0 || fe.s ? 12 : 0; height: fe.voll >= 0 || fe.s ? 22 : parent.height; width: parent.width - 74; text: fe.t; font.weight: 600 }
        Rectangle { visible: fe.voll >= 0; x: 60; y: 38; width: parent.width - 78; height: 5; radius: 3; color: Stil.knopf; Rectangle { height: 5; radius: 3; width: parent.width * Math.max(.02, fe.voll); color: fe.voll > .9 ? "#ff7d76" : Stil.akzent } }
        Wort { visible: !!fe.s; x: 60; y: fe.voll >= 0 ? 47 : 36; width: parent.width - 74; text: fe.s; font.pixelSize: 12; color: Stil.matt }
        MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: m => { u.platz.beruehrt(); if (m.button === Qt.RightButton) { const q = fm.mapToItem(null, m.x, m.y); return fe.menue(q.x, q.y); } m.button === Qt.MiddleButton ? u.haupt.neuerReiter(fe.root, fe.pfad, true) : u.platz.geh(fe.root, fe.pfad); } }
        DropArea { anchors.fill: parent; onEntered: { fe.ziel = true; u.haupt.zugZiel = fe.t; } onExited: { fe.ziel = false; u.haupt.zugZiel = ""; } onDropped: d => { fe.ziel = false; u.haupt.fallen(d, fe.root, fe.pfad, fe); } }
    }
    Flickable {
        id: fl
        anchors { fill: parent; leftMargin: 6; rightMargin: 14 }
        contentHeight: s.height + 16
        interactive: false; clip: true
        readonly property int reihe: Math.max(1, Math.floor(width / 250))
        readonly property real breit: (width - 8 * (reihe - 1)) / reihe
        Column {
            id: s
            width: fl.width
            Titel { visible: dienst.favoriten.length > 0; text: "Favoriten" }
            Flow { width: parent.width; spacing: 8; Repeater { model: dienst.favoriten; Feld { width: fl.breit; root: modelData.root; pfad: modelData.path; t: modelData.name; n: modelData.path ? u.haupt.ordnerZeichen(modelData.root, modelData.path, modelData.name) : u.haupt.symbol(modelData.root); onMenue: (x, y) => u.haupt.menueOrt(Object.assign({fav: true}, modelData), x, y) } } }
            Repeater {
                model: u.gruppen
                Column {
                    id: g
                    readonly property var d: modelData
                    width: s.width
                    Titel { text: g.d[0] }
                    Flow { width: parent.width; spacing: 8; Repeater { model: g.d[1]; Feld { width: fl.breit; root: modelData.id; pfad: ""; t: modelData.name; n: u.haupt.symbol(modelData.id); opacity: modelData.mounted === false ? .5 : 1; voll: modelData.total && !g.d[2] ? 1 - modelData.free / modelData.total : -1; s: modelData.total && !g.d[2] ? u.haupt.menge(modelData.free) + " frei von " + u.haupt.menge(modelData.total) : modelData.mounted === false ? "nicht verbunden" : ""; onMenue: (x, y) => u.haupt.menueOrt({root: modelData.id, path: "", name: modelData.name}, x, y) } } }
                }
            }
            Titel { text: "Zuletzt verwendet" }
            Wort { visible: !u.zuletzt.length; x: 4; height: 30; text: "Noch keine Dateien geöffnet"; color: Stil.matt; font.pixelSize: 14 }
            Repeater {
                model: u.zuletzt.slice(0, 12)
                Rectangle {
                    width: s.width; height: 44; radius: 16
                    color: zm.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"
                    Bild { x: 14; anchors.verticalCenter: parent.verticalCenter; n: Stil.zeichen(modelData.art, modelData.name); gr: 24; farbe: Stil.farbe[modelData.art] || Stil.farbe.file }
                    Wort { x: 52; height: 44; width: parent.width * .45; text: modelData.name; font.pixelSize: 14 }
                    Wort { x: 60 + parent.width * .45; height: 44; width: parent.width * .55 - 190; text: [u.haupt.ortName(modelData.root)].concat(modelData.path.split("/").slice(0, -1)).join(" › "); font.pixelSize: 13; color: Stil.matt; elide: Text.ElideMiddle }
                    Wort { anchors { right: parent.right; rightMargin: 14 } height: 44; text: u.haupt.wahl ? u.haupt.wahl.wann(modelData.t) : ""; font.pixelSize: 13; color: Stil.matt }
                    MouseArea { id: zm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: m => { const d = modelData, oben = d.path.split("/").slice(0, -1).join("/"); if (m.button === Qt.LeftButton) return u.haupt.oeffneEins(u.platz, d); const q = zm.mapToItem(null, m.x, m.y); u.haupt.zeigMenue(q.x, q.y, [{t: "Öffnen", n: "open-in-new", f: () => u.haupt.oeffneEins(u.platz, d)}, {t: "Ordner zeigen", n: "folder-open", f: () => u.platz.geh(d.root, oben, d.name)}, {t: "Aus der Liste nehmen", n: "close", f: () => u.haupt.vergiss(d)}]); } }
                }
            }
        }
    }
    Rolle { anchors.fill: parent; ziel: fl }
}
