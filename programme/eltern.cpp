// Der Dialog gehört zu dem Fenster, das ihn gerufen hat: Er bleibt darüber. Dessen Kennung kommt über das Portal (xdg-foreign)
#include "eltern.h"
#include "xdg-foreign.h"
#include "xdg-schale.h"
#include <QEvent>
#include <QQuickWindow>
#include <QGuiApplication>
#include <QWindow>
#include <cstring>
#include <qpa/qplatformnativeinterface.h>
#include <qpa/qplatformwindow.h>

static zxdg_importer_v2 *g_importer = nullptr;
static zxdg_imported_v2 *g_kennung = nullptr;
static wl_display *g_anzeige = nullptr;
static wl_event_queue *g_reihe = nullptr;
static void da(void *, wl_registry *r, uint32_t name, const char *i, uint32_t) { if (!strcmp(i, zxdg_importer_v2_interface.name)) g_importer = static_cast<zxdg_importer_v2 *>(wl_registry_bind(r, name, &zxdg_importer_v2_interface, 1)); }
static void weg(void *, wl_registry *, uint32_t) {}

void gehoertZu(QWindow *w, const QString &kennung) {
    if (!w || !kennung.startsWith("wayland:") || !QGuiApplication::platformName().startsWith("wayland")) return;
    auto *n = QGuiApplication::platformNativeInterface();
    auto *d = static_cast<wl_display *>(n->nativeResourceForIntegration("wl_display"));
    auto *s = static_cast<wl_surface *>(n->nativeResourceForWindow("surface", w));
    if (!d || !s) return;
    // Eigene Warteschlange, damit Qt seine Ereignisse behält
    auto *q = wl_display_create_queue(d);
    auto *eigen = static_cast<wl_display *>(wl_proxy_create_wrapper(d));
    wl_proxy_set_queue(reinterpret_cast<wl_proxy *>(eigen), q);
    auto *r = wl_display_get_registry(eigen);
    static const wl_registry_listener l{da, weg};
    wl_registry_add_listener(r, &l, nullptr);
    wl_display_roundtrip_queue(d, q);
    if (g_importer) zxdg_imported_v2_set_parent_of(g_kennung = zxdg_importer_v2_import_toplevel(g_importer, kennung.mid(8).toUtf8().constData()), s);
    g_anzeige = d;
    g_reihe = q;
    wl_display_flush(d);
    wl_proxy_wrapper_destroy(eigen);   // Warteschlange und Kennung leben so lange wie das Fenster
}

// Muss vor dem Schließen des Fensters geschehen: Verschwindet zuerst das Fenster, greift mutter 46 beim Aufräumen der Kennung auf freigegebenen Speicher zu, und die ganze Sitzung stürzt ab
void loeseVon() {
    if (!g_kennung) return;
    zxdg_imported_v2_destroy(g_kennung);
    g_kennung = nullptr;
    wl_display_roundtrip_queue(g_anzeige, g_reihe);
}

// Nach einem Größenwechsel schickt Qt oft noch ein Bild in alter Größe. mutter kürzt die Fenstermaße dann darauf und rechnet sie nie neu:
// Schatten, Ecken und Glas säßen falsch. Darum melden wir die Maße noch einmal, sobald die neuen Bilder draußen sind
namespace {
struct Masse : QObject {
    using QObject::QObject;
    bool eventFilter(QObject *o, QEvent *e) override {
        if (e->type() != QEvent::Resize) return false;
        auto *w = qobject_cast<QQuickWindow *>(o);
        if (!w || !w->isVisible() || !(w->flags() & Qt::FramelessWindowHint)) return false;
        if (!w->property("_masse").isValid()) QObject::connect(w, &QQuickWindow::frameSwapped, w, [w] { bild(w); }, Qt::QueuedConnection);
        w->setProperty("_masse", 3);
        return false;
    }
    static void bild(QQuickWindow *w) {
        const int n = w->property("_masse").toInt();
        if (n < 1) return;
        w->setProperty("_masse", n - 1);
        if (n == 1 && w->handle()) {
            auto *s = static_cast<xdg_surface *>(QGuiApplication::platformNativeInterface()->nativeResourceForWindow("xdg_surface", w));
            const QSize g = w->handle()->geometry().size();
            if (s && !g.isEmpty()) xdg_surface_set_window_geometry(s, 0, 0, g.width(), g.height());
            if (qEnvironmentVariableIsSet("RAIDPOOL_MESSEN")) fprintf(stderr, "Masse %d x %d%s\n", g.width(), g.height(), s ? "" : " ohne Fenster");
        }
        w->update();   // gilt erst mit dem nächsten Bild
    }
};
}
void masseNachmelden() { if (QGuiApplication::platformName().startsWith("wayland")) qApp->installEventFilter(new Masse(qApp)); }
