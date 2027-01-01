import QtQuick

// Überschrift mit Trennung nach oben
Item {
    property string t
    property string s
    width: parent ? parent.width : 300
    height: 46
    Wort { id: a; x: 6; height: parent.height; verticalAlignment: Text.AlignBottom; bottomPadding: 9; text: parent.t; font.pixelSize: 17; font.weight: 700 }
    Wort { anchors { left: a.right; leftMargin: 10; right: parent.right } height: parent.height; verticalAlignment: Text.AlignBottom; bottomPadding: 10; text: parent.s; font.pixelSize: 13; color: Stil.matt }
}
