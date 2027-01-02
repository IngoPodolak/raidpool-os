import QtQuick

// Alles zur Ansicht an einer Stelle: Aufteilung, Abstand, Größe, Ordnung und was mit angezeigt wird. Bleibt offen, bis man daneben klickt
MouseArea {
    id: m
    property var haupt
    property point wo
    readonly property string art: haupt.feld ? haupt.feld.art : ""
    readonly property bool foto: art === "fotos"
    visible: false
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    z: 88
    onPressed: visible = false
    onWheel: {}
    function zeig(x, y) { wo = Qt.point(x, y); visible = true; karte.forceActiveFocus(); kommt.restart(); }
    onVisibleChanged: if (!visible) haupt.tasten()
    component Kopf: Wort { height: 26; font.pixelSize: 12; font.weight: 600; color: Stil.matt; verticalAlignment: Text.AlignBottom; bottomPadding: 4 }
    component Wahl: Row {   // kleine Auswahl nebeneinander, [[Wert, Name], …]
        id: wa
        property var l: []
        property var jetzt
        signal nimm(var x)
        spacing: 4
        Repeater {
            model: wa.l
            Rectangle {
                readonly property bool an: wa.jetzt === modelData[0]
                width: (wa.width - 4 * (wa.l.length - 1)) / wa.l.length; height: 34; radius: 17
                color: an ? Stil.akzent : wm.containsMouse ? Qt.rgba(1, 1, 1, .2) : Stil.knopf
                Behavior on color { ColorAnimation { duration: Stil.kurz } }
                Wort { anchors.fill: parent; anchors.margins: 4; horizontalAlignment: Text.AlignHCenter; text: modelData[1]; font.pixelSize: 13; font.weight: parent.an ? 600 : 400; color: parent.an ? Stil.aufAkzent : Stil.ink }
                MouseArea { id: wm; anchors.fill: parent; hoverEnabled: true; onClicked: wa.nimm(modelData[0]) }
            }
        }
    }
    component Schalter: Item {
        id: sc
        property string t
        property string k
        property bool an
        signal klick
        width: parent ? parent.width : 0; height: 36
        Rectangle { anchors { fill: parent; leftMargin: -8; rightMargin: -8 } radius: 14; color: sm.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent" }
        Wort { height: 36; width: parent.width - 110; text: sc.t; font.pixelSize: 14 }
        Wort { anchors { right: parent.right; rightMargin: 52 } height: 36; text: sc.k; font.pixelSize: 12; color: Stil.matt }
        Rectangle { anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 42; height: 24; radius: 12; color: sc.an ? Stil.akzent : Qt.rgba(1, 1, 1, .2); Behavior on color { ColorAnimation { duration: Stil.kurz } } Rectangle { x: sc.an ? 21 : 3; y: 3; width: 18; height: 18; radius: 9; color: "white"; Behavior on x { NumberAnimation { duration: Stil.kurz; easing.type: Easing.OutCubic } } } }
        MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; onClicked: sc.klick() }
    }
    Rectangle {
        id: karte
        x: Math.max(8, Math.min(m.wo.x, m.width - width - 8)); y: Math.max(8, Math.min(m.wo.y, m.height - height - 8))
        width: 356; height: Math.min(s.height + 32, m.height - 16); radius: 26
        color: Qt.rgba(.10, .11, .14, .98); border.color: Stil.linie
        transformOrigin: Item.TopRight
        Keys.onPressed: k => { if (k.key === Qt.Key_Escape) { m.visible = false; k.accepted = true; } }
        ParallelAnimation { id: kommt; NumberAnimation { target: karte; property: "opacity"; from: 0; to: 1; duration: Stil.kurz } NumberAnimation { target: karte; property: "scale"; from: .96; to: 1; duration: Stil.kurz; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: {} }
        Flickable {
            id: fl
            anchors { fill: parent; margins: 16 }
            contentHeight: s.height
            interactive: false; clip: true
            Column {
                id: s
                width: fl.width
                spacing: 6
                Grid {
                    columns: 3; spacing: 6
                    Repeater {
                        model: haupt.sichten
                        Rectangle {
                            readonly property bool an: m.art === modelData[0]
                            width: (s.width - 12) / 3; height: 66; radius: 18
                            color: an ? Stil.akzent : gm.containsMouse ? Qt.rgba(1, 1, 1, .2) : Stil.knopf
                            Behavior on color { ColorAnimation { duration: Stil.kurz } }
                            Bild { anchors.horizontalCenter: parent.horizontalCenter; y: 10; n: modelData[2]; gr: 24; farbe: parent.an ? Stil.aufAkzent : Stil.ink }
                            Wort { width: parent.width; y: 38; height: 20; horizontalAlignment: Text.AlignHCenter; text: modelData[1]; font.pixelSize: 13; color: parent.an ? Stil.aufAkzent : Stil.ink; font.weight: parent.an ? 600 : 400 }
                            MouseArea { id: gm; anchors.fill: parent; hoverEnabled: true; onClicked: haupt.zeigeAls(modelData[0]) }
                        }
                    }
                }
                Kopf { visible: gr.visible; text: m.foto ? "Bildgröße" : "Größe der Kacheln" }
                Item {
                    id: gr
                    visible: ["kacheln", "fotos", "medien"].includes(m.art)
                    width: parent.width; height: 26
                    readonly property real v: (haupt.kachel - 96) / (360 - 96)
                    Rectangle { y: 11; width: parent.width; height: 4; radius: 2; color: Stil.linie; Rectangle { width: parent.width * gr.v; height: 4; radius: 2; color: Stil.akzent } }
                    Rectangle { x: gr.v * (parent.width - 20); y: 3; width: 20; height: 20; radius: 10; color: "white" }
                    MouseArea { anchors.fill: parent; function setze(e) { haupt.kachel = Math.round(96 + Math.max(0, Math.min(1, (e.x - 10) / (width - 20))) * 264); } onPressed: e => setze(e); onPositionChanged: e => setze(e) }
                }
                Kopf { visible: di.visible; text: "Abstand" }
                Wahl { id: di; visible: ["liste", "namen", "spalten"].includes(m.art); width: parent.width; l: [["eng", "Eng"], ["normal", "Normal"], ["weit", "Weit"]]; jetzt: haupt.dichte; onNimm: x => haupt.dichte = x }
                Kopf { visible: so.visible; text: "Sortieren" }
                Flow {
                    id: so
                    visible: !m.foto && m.art !== "medien"
                    width: parent.width; spacing: 4
                    Repeater { model: ["name", "zeit", "groesse", "art", "endung", "erstellt", "aufnahme"]; Knopf { hoch: 32; an: haupt.nach === modelData; text: (haupt.wahl ? haupt.wahl.titel(modelData) : modelData) + (an ? haupt.ab ? "  ↑" : "  ↓" : ""); onKlick: haupt.ordne(modelData) } }
                }
                Wahl { visible: m.foto; width: parent.width; l: [["neu", "Neueste zuerst"], ["alt", "Älteste zuerst"], ["name", "Name"]]; jetzt: haupt.fotoNach; onNimm: x => haupt.fotoNach = x }
                Kopf { visible: gp.visible; text: "Gruppieren" }
                Flow {
                    id: gp
                    visible: !["medien", "spalten"].includes(m.art)
                    width: parent.width; spacing: 4
                    Repeater { model: m.foto ? [["", "Gar nicht"], ["tag", "Tag"], ["monat", "Monat"], ["jahr", "Jahr"], ["ordner", "Ordner"]] : [["", "Gar nicht"], ["art", "Typ"], ["zeit", "Datum"], ["groesse", "Größe"], ["buchstabe", "Buchstabe"]]; Knopf { hoch: 32; an: (m.foto ? haupt.fotoGruppe : haupt.gruppe) === modelData[0]; text: modelData[1]; onKlick: m.foto ? haupt.fotoGruppe = modelData[0] : haupt.gruppe = modelData[0] } }
                }
                Rectangle { width: parent.width; height: 1; color: Stil.linie }
                Schalter { visible: m.foto || m.art === "medien"; t: "Mit Unterordnern"; an: haupt.tief; onKlick: haupt.tief = !haupt.tief }
                Schalter { visible: m.art !== "medien"; t: "Begleitdateien einklappen"; an: haupt.nurHaupt; onKlick: haupt.nurHaupt = !haupt.nurHaupt }
                Schalter { t: "Markierfelder immer zeigen"; an: haupt.haken; onKlick: haupt.haken = !haupt.haken }
                Schalter { t: "Versteckte Dateien"; k: "Strg H"; an: haupt.versteckte; onKlick: haupt.versteckte = !haupt.versteckte }
                Schalter { t: "Dateiendungen"; an: haupt.endungen; onKlick: haupt.endungen = !haupt.endungen }
                Knopf { visible: m.art === "liste"; width: parent.width; text: "Spalten auswählen …"; n: "view-column"; onKlick: { const q = mapToItem(null, 0, 0); m.visible = false; haupt.menueSpalten(q.x, q.y); } }
            }
        }
        Rolle { anchors.fill: fl; anchors.rightMargin: -10; ziel: fl }
    }
}
