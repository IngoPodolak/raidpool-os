#include "film.h"
#include <QOpenGLContext>
#include <QOpenGLFramebufferObject>
#include <QQuickOpenGLUtils>
#include <QGuiApplication>
#include <QQuickWindow>
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <fcntl.h>
#include <unistd.h>
#include <QCollator>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDir>
#include <QLocale>
#include <QSet>
#include <QStandardPaths>
#include <clocale>

namespace {
void *gl(void *, const char *name) { return reinterpret_cast<void *>(QOpenGLContext::currentContext()->getProcAddress(name)); }

// Dieselbe Grafikkarte, auf der das Fenster gezeichnet wird, entschlüsselt auch das Video. So muss das Bild nie über den Prozessor
int karte() {
    auto frag = reinterpret_cast<PFNEGLQUERYDISPLAYATTRIBEXTPROC>(eglGetProcAddress("eglQueryDisplayAttribEXT"));
    auto name = reinterpret_cast<PFNEGLQUERYDEVICESTRINGEXTPROC>(eglGetProcAddress("eglQueryDeviceStringEXT"));
    EGLAttrib d = 0;
    if (!frag || !name || eglGetCurrentDisplay() == EGL_NO_DISPLAY || !frag(eglGetCurrentDisplay(), EGL_DEVICE_EXT, &d)) return -1;
    const char *n = name(reinterpret_cast<EGLDeviceEXT>(d), EGL_DRM_RENDER_NODE_FILE_EXT);
    return n ? ::open(n, O_RDWR | O_CLOEXEC) : -1;
}

class Maler : public QQuickFramebufferObject::Renderer {
public:
    explicit Maler(const Film *f) : m_film(const_cast<Film *>(f)) {}
    ~Maler() override { if (m_ctx) mpv_render_context_free(m_ctx); if (m_karte >= 0) ::close(m_karte); }
    QOpenGLFramebufferObject *createFramebufferObject(const QSize &s) override {
        if (!m_ctx) {
            mpv_opengl_init_params init{gl, nullptr};
            int spaeter = 1;
            m_karte = karte();
            mpv_opengl_drm_params_v2 drm{-1, -1, -1, nullptr, m_karte};
            mpv_render_param p[]{{MPV_RENDER_PARAM_API_TYPE, const_cast<char *>(MPV_RENDER_API_TYPE_OPENGL)}, {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &init},
                                 {MPV_RENDER_PARAM_ADVANCED_CONTROL, &spaeter}, {m_karte >= 0 ? MPV_RENDER_PARAM_DRM_DISPLAY_V2 : MPV_RENDER_PARAM_INVALID, &drm}, {MPV_RENDER_PARAM_INVALID, nullptr}};
            if (mpv_render_context_create(&m_ctx, m_film->mpv, p) < 0) {
                emit m_film->fehler("Das Bild lässt sich nicht zeichnen");
                m_ctx = nullptr;
            } else {
                mpv_render_context_set_update_callback(m_ctx, [](void *f) { emit static_cast<Film *>(f)->neuesBild(); }, m_film);
                emit m_film->flaecheDa();
            }
        }
        return QQuickFramebufferObject::Renderer::createFramebufferObject(s);
    }
    void render() override {
        if (!m_ctx) return;
        QQuickOpenGLUtils::resetOpenGLState();
        mpv_render_context_update(m_ctx);
        auto *b = framebufferObject();
        mpv_opengl_fbo f{int(b->handle()), b->width(), b->height(), 0};
        int um = 0, warten = 0;
        mpv_render_param p[]{{MPV_RENDER_PARAM_OPENGL_FBO, &f}, {MPV_RENDER_PARAM_FLIP_Y, &um}, {MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME, &warten}, {MPV_RENDER_PARAM_INVALID, nullptr}};
        mpv_render_context_render(m_ctx, p);
        QQuickOpenGLUtils::resetOpenGLState();
    }
private:
    Film *m_film;
    mpv_render_context *m_ctx = nullptr;
    int m_karte = -1;
};
}

Film::Film(QQuickItem *parent) : QQuickFramebufferObject(parent) {
    std::setlocale(LC_NUMERIC, "C");
    mpv = mpv_create();
    for (auto [k, v] : std::initializer_list<std::pair<const char *, const char *>>{{"vo", "libmpv"}, {"hwdec", "auto-safe"}, {"config", "no"}, {"alang", "de,ger,deu"}, {"slang", "de,ger,deu"},
             {"subs-with-matching-audio", "no"}, {"cache", "yes"}, {"demuxer-max-bytes", "300MiB"}, {"keep-open", "yes"}, {"ytdl", "no"}, {"vd-lavc-dr", "no"}, {"linear-downscaling", "no"}, {"sigmoid-upscaling", "no"}, {"correct-downscaling", "no"}, {"sub-auto", "fuzzy"}, {"save-position-on-quit", "no"}, {"watch-later-options", "start,aid,sid"}})
        mpv_set_option_string(mpv, k, v);
    const QByteArray merk = (QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/raidpool-os/player").toUtf8();
    mpv_set_option_string(mpv, "watch-later-directory", merk.constData());
    for (const QString &a : QCoreApplication::arguments())   // Zugang und Titel stehen in einer Datei, die nur der Benutzer lesen kann
        if (a.startsWith("--conf=")) mpv_set_option_string(mpv, "include", a.mid(7).toUtf8().constData());
    if (qEnvironmentVariableIsSet("RAIDPOOL_STUMM")) mpv_set_option_string(mpv, "ao", "null");
    mpv_initialize(mpv);
    mpv_observe_property(mpv, 0, "time-pos", MPV_FORMAT_DOUBLE);
    mpv_observe_property(mpv, 0, "duration", MPV_FORMAT_DOUBLE);
    mpv_observe_property(mpv, 0, "demuxer-cache-time", MPV_FORMAT_DOUBLE);
    mpv_observe_property(mpv, 0, "volume", MPV_FORMAT_DOUBLE);
    mpv_observe_property(mpv, 0, "speed", MPV_FORMAT_DOUBLE);
    mpv_observe_property(mpv, 0, "mute", MPV_FORMAT_FLAG);
    mpv_observe_property(mpv, 0, "eof-reached", MPV_FORMAT_FLAG);
    mpv_observe_property(mpv, 0, "track-list", MPV_FORMAT_NODE);
    for (const char *n : {"video-format", "width", "height", "hwdec-current"}) mpv_observe_property(mpv, 0, n, MPV_FORMAT_STRING);
    mpv_observe_property(mpv, 0, "pause", MPV_FORMAT_FLAG);
    mpv_observe_property(mpv, 0, "paused-for-cache", MPV_FORMAT_FLAG);
    mpv_observe_property(mpv, 0, "media-title", MPV_FORMAT_STRING);
    connect(this, &Film::ereignis, this, &Film::lies, Qt::QueuedConnection);
    connect(this, &Film::neuesBild, this, &QQuickItem::update, Qt::QueuedConnection);
    connect(this, &Film::flaecheDa, this, [this] { m_flaeche = true; if (!m_offen.isEmpty()) lade(std::exchange(m_offen, {}), m_ab); }, Qt::QueuedConnection);
    mpv_set_wakeup_callback(mpv, [](void *f) { emit static_cast<Film *>(f)->ereignis(); }, this);
}

Film::~Film() {
    mpv_set_wakeup_callback(mpv, nullptr, nullptr);
    auto *h = mpv;
    mpv = nullptr;
    // Der Zeichner gibt sein Bild zuerst frei, das geschieht im Zeichenfaden des Fensters
    if (auto *w = window()) QObject::connect(w, &QObject::destroyed, [h] { mpv_terminate_destroy(h); });
    else mpv_terminate_destroy(h);
}

QQuickFramebufferObject::Renderer *Film::createRenderer() const {
    window()->setPersistentGraphics(true);
    return new Maler(this);
}

void Film::lies() {
    while (mpv) {
        mpv_event *e = mpv_wait_event(mpv, 0);
        if (e->event_id == MPV_EVENT_NONE) break;
        if (e->event_id == MPV_EVENT_PLAYBACK_RESTART) {
            m_bereit = true;
            wach(!m_pause);
            m_wartet = false;
            emit bereitChanged();
            emit wartetChanged();
        }
        if (e->event_id == MPV_EVENT_END_FILE) {
            auto *x = static_cast<mpv_event_end_file *>(e->data);
            if (x->reason == MPV_END_FILE_REASON_ERROR) {
                m_wartet = false;
                emit wartetChanged();
                emit fehler(x->error == MPV_ERROR_LOADING_FAILED ? "Diese Datei lässt sich nicht öffnen" : "Dieses Video lässt sich nicht abspielen");
            }
        }
        if (e->event_id != MPV_EVENT_PROPERTY_CHANGE) continue;
        auto *p = static_cast<mpv_event_property *>(e->data);
        const QByteArray n = p->name;
        if (p->format == MPV_FORMAT_DOUBLE) {
            const double v = *static_cast<double *>(p->data);
            if (n == "time-pos") { m_pos = v; emit posChanged(); }
            else if (n == "duration") { m_dauer = v; emit dauerChanged(); }
            else if (n == "demuxer-cache-time") { m_geladen = v; emit geladenChanged(); }
            else if (n == "volume") { m_ton = v; emit tonChanged(); }
            else if (n == "speed") { m_tempo = v; emit tempoChanged(); }
        } else if (p->format == MPV_FORMAT_FLAG) {
            const bool v = *static_cast<int *>(p->data);
            if (n == "pause") { m_pause = v; emit pauseChanged(); wach(!m_pause && !m_ende && m_bereit); }
            else if (n == "mute") { m_stumm = v; emit stummChanged(); }
            else if (n == "eof-reached") { if (m_ende != v) { m_ende = v; emit endeChanged(); wach(!m_pause && !m_ende && m_bereit); } }
            else { m_wartet = v; emit wartetChanged(); }
        } else if (p->format == MPV_FORMAT_NODE) {
            spurenNeu(static_cast<mpv_node *>(p->data));
        } else if (p->format == MPV_FORMAT_STRING) {
            if (n != "media-title") { m_werte[QString::fromUtf8(n)] = QString::fromUtf8(*static_cast<char **>(p->data)); technikNeu(); continue; }
            m_titel = QString::fromUtf8(*static_cast<char **>(p->data));
            emit titelChanged();
        }
    }
}

// Alles kommt als Meldung von mpv. Die Oberfläche fragt nie nach und wartet nie: Sonst warten beide aufeinander und das Fenster friert ein
void Film::spurenNeu(const mpv_node *n) {
    m_spuren.clear();
    for (int i = 0; n && n->format == MPV_FORMAT_NODE_ARRAY && i < n->u.list->num; ++i) {
        const mpv_node &t = n->u.list->values[i];
        QVariantMap m{{"name", ""}, {"sprache", ""}, {"an", false}};
        bool bild = false;
        for (int k = 0; t.format == MPV_FORMAT_NODE_MAP && k < t.u.list->num; ++k) {
            const QByteArray w = t.u.list->keys[k];
            const mpv_node &v = t.u.list->values[k];
            if (w == "type") m["art"] = QString::fromUtf8(v.u.string);
            else if (w == "id") m["id"] = int(v.u.int64);
            else if (w == "title") m["name"] = QString::fromUtf8(v.u.string);
            else if (w == "lang") m["sprache"] = QString::fromUtf8(v.u.string);
            else if (w == "selected") m["an"] = bool(v.u.flag);
            else if (w == "albumart") bild = v.u.flag;
        }
        if (!bild) m_spuren << m;
    }
    emit spurenChanged();
}

void Film::technikNeu() {
    const QString hw = m_werte["hwdec-current"];
    m_technik = m_werte["video-format"].isEmpty() ? QString() : m_werte["video-format"].toUpper() + " · " + m_werte["width"] + "×" + m_werte["height"] + (hw.isEmpty() || hw == "no" ? " · Prozessor" : " · Grafikkarte");
    emit technikChanged();
}

QVariantList Film::nachbarn(const QString &was) const {
    QVariantList l;
    QFileInfo f(was);
    QDir d = f.isDir() ? QDir(was) : f.dir();
    if (was.isEmpty() || was.contains("://") || !d.exists()) return l;
    static const QSet<QString> film{"mkv", "mp4", "m4v", "mov", "avi", "webm", "mpg", "mpeg", "ts", "m2ts", "wmv", "flv", "ogv", "3gp", "vob"};
    auto da = d.entryInfoList(QDir::Files);
    QCollator c(QLocale::German);
    c.setNumericMode(true);
    std::sort(da.begin(), da.end(), [&](auto &a, auto &b) { return c.compare(a.fileName(), b.fileName()) < 0; });
    for (const QFileInfo &x : std::as_const(da)) if (film.contains(x.suffix().toLower())) l << QVariantMap{{"name", x.completeBaseName()}, {"pfad", x.absoluteFilePath()}};
    return l;
}

// Solange ein Video läuft, bleiben Bildschirm und Laptop wach
void Film::wach(bool an) {
    if (an == (m_wach > 0)) return;
    QDBusInterface s("org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver", "org.freedesktop.ScreenSaver");
    if (!an) { s.asyncCall("UnInhibit", m_wach); m_wach = 0; return; }
    s.setTimeout(1500);
    QDBusReply<uint> r = s.call("Inhibit", "RAIDPool Player", "Ein Video läuft");
    if (r.isValid()) m_wach = r.value();
}

void Film::platz(double u) { double p = 100 - std::min(40., u * 100); mpv_set_property_async(mpv, 0, "sub-pos", MPV_FORMAT_DOUBLE, &p); }

// Nur mittendrin. Sonst spränge ein zu Ende gesehenes Video beim nächsten Mal sofort zum folgenden
void Film::merken() { if (m_bereit && !m_ende && mpv && m_pos > 20 && m_pos < m_dauer * .96) { const char *c[] = {"write-watch-later-config", nullptr}; mpv_command_async(mpv, 0, c); } }

void Film::lade(const QString &was, double ab) {
    m_bereit = false;
    m_pos = 0;
    m_wartet = true;
    emit bereitChanged();
    emit wartetChanged();
    if (m_quelle != was) { m_quelle = was; emit quelleChanged(); }
    if (!m_flaeche) { m_offen = was; m_ab = ab; return; }   // ohne Zeichenfläche lehnt mpv jedes Video ab
    const QByteArray start = ab >= 0 ? "start=" + QByteArray::number(ab) : "", w = was.toUtf8();
    const char *c[] = {"loadfile", w.constData(), "replace", start.isEmpty() ? nullptr : start.constData(), nullptr};
    mpv_command_async(mpv, 0, c);
}
void Film::halt() {
    const char *c[] = {"stop", nullptr};
    mpv_command_async(mpv, 0, c);
    m_offen.clear();
    m_bereit = false;
    m_quelle.clear();
    wach(false);
    emit bereitChanged();
    emit quelleChanged();
}
void Film::setStumm(bool p) { int f = p; mpv_set_property_async(mpv, 0, "mute", MPV_FORMAT_FLAG, &f); }
void Film::setTempo(double t) { mpv_set_property_async(mpv, 0, "speed", MPV_FORMAT_DOUBLE, &t); }
void Film::setWiederholen(bool w) { m_wieder = w; const char *v = w ? "inf" : "no"; mpv_set_property_async(mpv, 0, "loop-file", MPV_FORMAT_STRING, &v); emit wiederholenChanged(); }
void Film::setPos(double s) { const QByteArray t = QByteArray::number(s); const char *c[] = {"seek", t.constData(), "absolute+exact", nullptr}; mpv_command_async(mpv, 0, c); }
void Film::springe(double s) { const QByteArray t = QByteArray::number(s); const char *c[] = {"seek", t.constData(), "relative", nullptr}; mpv_command_async(mpv, 0, c); }
void Film::setTon(double t) { mpv_set_property_async(mpv, 0, "volume", MPV_FORMAT_DOUBLE, &t); }
void Film::setPause(bool p) { int f = p; mpv_set_property_async(mpv, 0, "pause", MPV_FORMAT_FLAG, &f); }
void Film::spur(const QString &art, int id) { const QByteArray t = id ? QByteArray::number(id) : QByteArray("no"); const char *v = t.constData(); mpv_set_property_async(mpv, 0, art == "audio" ? "aid" : "sid", MPV_FORMAT_STRING, &v); }
