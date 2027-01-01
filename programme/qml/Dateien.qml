import QtQuick
import RAIDPool 1.0
import "."

Fenster {
    id: w
    property var spur: []
    property var wieder: []
    property int wahl: -1
    property bool kacheln: false
    zeichen: "folder"
    farbe: "#5aa2ff"
    kopf: "Dateien"
    unter: "Dieser Laptop"
    function geh(p) { spur = spur.concat([o.pfad]); wieder = []; o.pfad = p; wahl = -1; }
    function zurueck() { if (!spur.length) return; wieder = wieder.concat([o.pfad]); o.pfad = spur[spur.length - 1]; spur = spur.slice(0, -1); wahl = -1; }
    function vor() { if (!wieder.length) return; spur = spur.concat([o.pfad]); o.pfad = wieder[wieder.length - 1]; wieder = wieder.slice(0, -1); wahl = -1; }
    function auf(i) { const d = o.nimm(i); if (!d.pfad) return; d.ordner ? geh(d.pfad) : o.oeffne(d.pfad, d.art); }
    Ordner { id: o; pfad: start || orte[orte.length - 2].pfad; versteckte: false }

    Row {
        id: leiste
        spacing: 8
        Knopf { text: "Neuer Ordner"; n: "folder-plus"; onKlick: o.neuerOrdner() }
        Knopf { n: "view-list"; an: !w.kacheln; onKlick: w.kacheln = false }
        Knopf { n: "view-grid"; an: w.kacheln; onKlick: w.kacheln = true }
        Knopf { n: "sort-variant"; text: ({name: "Name", zeit: "Datum", groesse: "Größe"})[o.nach]; onKlick: o.nach = ({name: "zeit", zeit: "groesse", groesse: "name"})[o.nach] }
        Knopf { n: o.versteckte ? "eye" : "eye-off"; an: o.versteckte; onKlick: o.versteckte = !o.versteckte }
        Knopf { n: "trash-can-outline"; enabled: w.wahl >= 0; onKlick: { o.papierkorb(o.nimm(w.wahl).pfad); w.wahl = -1; } }
    }
    Rectangle {
        id: seite
        anchors { top: leiste.bottom; topMargin: 14; bottom: parent.bottom }
        width: 232
        radius: 22
        color: Stil.tief
        ListView {
            anchors { fill: parent; margins: 8 }
            model: o.orte
            spacing: 3
            clip: true
            delegate: Rectangle {
                readonly property bool da: o.pfad === modelData.pfad
                width: ListView.view.width
                height: modelData.voll >= 0 ? 58 : 44
                radius: 22
                color: da ? Qt.rgba(1, 1, 1, .16) : mo.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"
                Behavior on color { ColorAnimation { duration: Stil.kurz } }
                Rectangle { x: 7; y: 7; width: 30; height: 30; radius: 15; color: parent.da ? Stil.akzent : Qt.rgba(.96, .72, .29, .2); Bild { anchors.centerIn: parent; n: modelData.sym; gr: 18; farbe: parent.parent.da ? Stil.aufAkzent : "#f5b84a" } }
                Wort { x: 48; height: 44; width: parent.width - 58; text: modelData.name; font.weight: parent.da ? 600 : 400 }
                Wort { visible: !!modelData.rest; anchors.right: parent.right; anchors.rightMargin: 12; height: 44; text: modelData.rest; font.pixelSize: 12; color: Stil.matt }
                Rectangle { visible: modelData.voll >= 0; x: 48; y: 43; width: parent.width - 62; height: 4; radius: 2; color: Stil.knopf; Rectangle { width: parent.width * Math.max(0, modelData.voll); height: 4; radius: 2; color: Stil.akzent } }
                MouseArea { id: mo; anchors.fill: parent; hoverEnabled: true; onClicked: w.geh(modelData.pfad) }
            }
        }
    }
    Row {
        id: pfad
        anchors { left: seite.right; leftMargin: 12; right: parent.right; top: seite.top }
        spacing: 8
        Knopf { n: "arrow-left"; enabled: w.spur.length > 0; onKlick: w.zurueck() }
        Knopf { n: "arrow-right"; enabled: w.wieder.length > 0; onKlick: w.vor() }
        Knopf { n: "arrow-up"; onKlick: w.geh(o.hoch()) }
        Rectangle {
            width: pfad.width - 3 * 46 - 238; height: 38; radius: 19; color: Stil.flaeche; clip: true
            Row {
                x: 8; height: parent.height
                Repeater {
                    model: o.weg
                    Row {
                        height: 38
                        Wort { visible: index > 0; text: "›"; height: 38; color: Stil.matt }
                        Knopf { text: modelData.name; leer: true; hoch: 30; anchors.verticalCenter: parent.verticalCenter; onKlick: w.geh(modelData.pfad) }
                    }
                }
            }
        }
        Rectangle {
            width: 230; height: 38; radius: 19; color: Stil.flaeche; border.color: suche.activeFocus ? Stil.akzent : "transparent"
            Bild { x: 12; anchors.verticalCenter: parent.verticalCenter; n: "magnify"; gr: 18; farbe: Stil.matt }
            TextInput { id: suche; anchors { fill: parent; leftMargin: 38; rightMargin: 12 } color: Stil.ink; font.pixelSize: 15; verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; onTextEdited: o.suche = text; Connections { target: o; function onPfadChanged() { suche.text = ""; } } }
            Wort { visible: !suche.text; x: 38; height: 38; text: "Hier suchen"; color: Stil.matt }
        }
    }
    Rectangle {
        anchors { left: seite.right; leftMargin: 12; right: parent.right; top: pfad.bottom; topMargin: 10; bottom: parent.bottom }
        radius: 22
        color: Stil.tief
        ListView {
            id: liste
            visible: !w.kacheln
            anchors { fill: parent; margins: 10; bottomMargin: 34 }
            clip: true
            model: visible ? o : null
            reuseItems: true
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: z
                required property int index
                required property string name
                required property string art
                required property string sym
                required property string groesse
                required property string zeit
                width: ListView.view.width
                height: 46
                radius: 16
                color: w.wahl === index ? Qt.rgba(.42, .75, .94, .28) : mz.containsMouse ? Qt.rgba(1, 1, 1, .07) : "transparent"
                Bild { x: 14; anchors.verticalCenter: parent.verticalCenter; n: z.sym; gr: 26; farbe: Stil.farbe[z.art] }
                Wort { x: 54; width: parent.width - 54 - 300; height: 46; text: z.name }
                Wort { anchors.right: gr.left; width: 180; height: 46; text: z.zeit; font.pixelSize: 13; color: Stil.matt }
                Wort { id: gr; anchors { right: parent.right; rightMargin: 14 } width: 90; height: 46; text: z.groesse; font.pixelSize: 13; color: Stil.matt; horizontalAlignment: Text.AlignRight }
                MouseArea { id: mz; anchors.fill: parent; hoverEnabled: true; onClicked: w.wahl = z.index; onDoubleClicked: w.auf(z.index) }
            }
        }
        GridView {
            visible: w.kacheln
            anchors { fill: parent; margins: 12; bottomMargin: 34 }
            clip: true
            model: visible ? o : null
            reuseItems: true
            boundsBehavior: Flickable.StopAtBounds
            cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 168)))
            cellHeight: 158
            delegate: Item {
                id: kz
                required property int index
                required property string name
                required property string pfad
                required property string art
                required property string sym
                width: GridView.view.cellWidth
                height: 158
                Rectangle {
                    anchors { fill: parent; margins: 5 }
                    radius: 18
                    color: w.wahl === kz.index ? Qt.rgba(.42, .75, .94, .28) : mk.containsMouse ? Qt.rgba(1, 1, 1, .09) : Stil.flaeche
                    Bild { visible: vb.status !== Image.Ready; x: (parent.width - 62) / 2; y: 26; n: kz.sym; gr: 62; farbe: Stil.farbe[kz.art] }
                    Image { id: vb; anchors { fill: parent; margins: 8; bottomMargin: 36 } asynchronous: true; fillMode: Image.PreserveAspectFit; sourceSize.height: 200; source: kz.art === "bild" ? "file://" + kz.pfad.split("/").map(encodeURIComponent).join("/") : "" }
                    Wort { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 9 } text: kz.name; font.pixelSize: 13; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle }
                }
                MouseArea { id: mk; anchors.fill: parent; hoverEnabled: true; onClicked: w.wahl = kz.index; onDoubleClicked: w.auf(kz.index) }
            }
        }
        Wort { visible: !o.anzahl; anchors.centerIn: parent; text: o.suche ? "Nichts gefunden" : "Dieser Ordner ist leer"; color: Stil.matt }
        Wort { anchors { left: parent.left; bottom: parent.bottom; margins: 12 } text: o.anzahl === 1 ? "1 Element" : o.anzahl + " Elemente"; font.pixelSize: 13; color: Stil.matt }
    }
    Shortcut { sequences: ["Alt+Left", "Backspace"]; enabled: !suche.activeFocus; onActivated: w.zurueck() }
    Shortcut { sequence: "Return"; onActivated: w.auf(w.wahl) }
    Shortcut { sequence: "Delete"; enabled: w.wahl >= 0 && !suche.activeFocus; onActivated: { o.papierkorb(o.nimm(w.wahl).pfad); w.wahl = -1; } }
    Shortcut { sequence: "Ctrl+F"; onActivated: suche.forceActiveFocus() }
}
