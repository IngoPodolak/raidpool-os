// Der Dialog gehört zu dem Fenster, das ihn gerufen hat: Er bleibt darüber. Dessen Kennung kommt über das Portal (xdg-foreign)
#include "eltern.h"
#include "xdg-foreign.h"
#include <QGuiApplication>
#include <QWindow>
#include <cstring>
#include <qpa/qplatformnativeinterface.h>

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
