/* Programme mit GTK 3 fragen das Portal nur, wenn GTK_USE_PORTAL gesetzt ist. Für die ganze Sitzung gesetzt, würden aber auch Links und
 * Dokumente über das Portal geöffnet und dabei nachgefragt. Darum gilt es nur in den zwei Augenblicken, in denen GTK danach sieht:
 * beim Start und beim Zeigen eines Dateidialogs. */
#include <gtk/gtk.h>

static void (*zeige)(GtkNativeDialog *);

static void mit_portal(GtkNativeDialog *d) {
    g_setenv("GTK_USE_PORTAL", "1", TRUE);
    zeige(d);
    g_unsetenv("GTK_USE_PORTAL");
}
static gboolean weg(gpointer p) {
    (void)p;
    g_unsetenv("GTK_USE_PORTAL");
    GtkNativeDialogClass *k = g_type_class_ref(GTK_TYPE_FILE_CHOOSER_NATIVE);
    if (k->show != mit_portal) { zeige = k->show; k->show = mit_portal; }
    return G_SOURCE_REMOVE;
}
G_MODULE_EXPORT void gtk_module_init(gint *argc, gchar ***argv) {
    (void)argc; (void)argv;
    const char *d = g_getenv("XDG_CURRENT_DESKTOP");
    if (g_getenv("GTK_USE_PORTAL") || !d || !g_str_has_prefix(d, "raidpool")) return;
    g_setenv("GTK_USE_PORTAL", "1", TRUE);
    g_idle_add_full(G_PRIORITY_HIGH, weg, NULL, NULL);
}
