import QtQuick
import QtQuick.Pdf
import "."

// Dokument als Seiten: rollen, vergrößern, suchen, Text markieren und kopieren
Item {
    id: s
    property string datei
    property bool folien: false            // Präsentation: ganze Folie statt Seitenbreite
    property string fehler
    readonly property bool fertig: doc.status === PdfDocument.Ready
    readonly property int seite: blatt.currentPage
    readonly property int anzahl: doc.pageCount
    readonly property int treffer: zahl.count
    property bool eigen: false             // Größe selbst gewählt
    property alias suche: blatt.searchString
    signal kennwort
    function passe() { if (!fertig || eigen || width < 50) return; const g = doc.pagePointSize(0); blatt.renderScale = Math.max(.2, folien ? Math.min((width - 60) / g.width, (height - 30) / g.height) : Math.min((width - 60) / Math.max(g.width, doc.maxPageWidth), 1.9)); }
    function zoom(f) { eigen = true; const p = blatt.currentPage; blatt.renderScale = Math.max(.2, Math.min(6, blatt.renderScale * f)); nach.p = p; nach.restart(); }
    function ganz() { eigen = false; passe(); }
    function geh(n) { blatt.goToPage(Math.max(0, Math.min(anzahl - 1, n))); }
    function weiter(n) { n > 0 ? blatt.searchForward() : blatt.searchBack(); }
    function kopiere() { blatt.copySelectionToClipboard(); return !!blatt.selectedText; }
    function oeffne(k) { doc.password = k; }
    Timer { id: nach; property int p; interval: 60; onTriggered: if (s.seite !== p) s.geh(p) }
    Timer { id: spaeter; interval: 80; onTriggered: s.passe() }
    onWidthChanged: spaeter.restart()
    onHeightChanged: spaeter.restart()
    PdfDocument {
        id: doc
        source: s.datei ? "file://" + s.datei.split("/").map(encodeURIComponent).join("/") : ""
        onPasswordRequired: { passwort = true; s.kennwort(); }
        onStatusChanged: s.neu()
        property bool passwort: false
    }
    function neu() { const status = doc.status; { if (status === PdfDocument.Ready) { s.eigen = false; s.passe(); } else if (status === PdfDocument.Error && !doc.passwort) s.fehler = "Diese Datei lässt sich nicht lesen"; } }
    ListView { id: zahl; visible: false; width: 1; height: 1; model: blatt.searchModel; delegate: Item { width: 1; height: 40 } }
    PdfMultiPageView { id: blatt; anchors.fill: parent; document: doc }
    WheelHandler { acceptedModifiers: Qt.ControlModifier; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: e => s.zoom(e.angleDelta.y > 0 ? 1.12 : 1 / 1.12) }
}
