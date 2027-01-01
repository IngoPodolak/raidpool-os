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
             {"subs-with-matching-audio", "no"}, {"cache", "yes"}, {"demuxer-max-bytes", "300MiB"}, {"keep-open", "yes"}, {"ytdl", "no"}, {"profile", "fast"}, {"video-sync", "audio"}})
        mpv_set_option_string(mpv, k, v);
    if (qEnvironmentVariableIsSet("RAIDPOOL_STUMM")) mpv_set_option_string(mpv, "ao", "null");
    mpv_initialize(mpv);
    mpv_observe_property(mpv, 0, "time-pos", MPV_FORMAT_DOUBLE);
    mpv_observe_property(mpv, 0, "duration", MPV_FORMAT_DOUBLE);
    mpv_observe_property(mpv, 0, "demuxer-cache-time", MPV_FORMAT_DOUBLE);
    mpv_observe_property(mpv, 0, "volume", MPV_FORMAT_DOUBLE);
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
            m_wartet = false;
            emit bereitChanged();
            emit wartetChanged();
            auto lies = [this](const char *n) { char *c = mpv_get_property_string(mpv, n); QString s = QString::fromUtf8(c ? c : ""); mpv_free(c); return s; };
            const QString hw = lies("hwdec-current");
            m_technik = lies("video-format").toUpper() + " · " + lies("width") + "×" + lies("height") + (hw.isEmpty() || hw == "no" ? " · Prozessor" : " · Grafikkarte");
            emit technikChanged();
            m_spuren.clear();
            for (int i = 0, n = lies("track-list/count").toInt(); i < n; ++i) {
                const QByteArray p = "track-list/" + QByteArray::number(i) + "/";
                m_spuren << QVariantMap{{"art", lies(p + "type")}, {"id", lies(p + "id").toInt()}, {"name", lies(p + "title")}, {"sprache", lies(p + "lang")}, {"an", lies(p + "selected") == "yes"}};
            }
            emit spurenChanged();
        }
        if (e->event_id == MPV_EVENT_END_FILE) {
            auto *x = static_cast<mpv_event_end_file *>(e->data);
            if (x->reason == MPV_END_FILE_REASON_ERROR) emit fehler(QString::fromUtf8(mpv_error_string(x->error)));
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
        } else if (p->format == MPV_FORMAT_FLAG) {
            const bool v = *static_cast<int *>(p->data);
            if (n == "pause") { m_pause = v; emit pauseChanged(); }
            else { m_wartet = v; emit wartetChanged(); }
        } else if (p->format == MPV_FORMAT_STRING) {
            m_titel = QString::fromUtf8(*static_cast<char **>(p->data));
            emit titelChanged();
        }
    }
}

void Film::lade(const QString &was, double ab) {
    if (!m_flaeche) { m_offen = was; m_ab = ab; return; }   // ohne Zeichenfläche lehnt mpv jedes Video ab
    const QByteArray start = ab > 0 ? "start=" + QByteArray::number(ab) : "", w = was.toUtf8();
    const char *c[] = {"loadfile", w.constData(), "replace", start.isEmpty() ? nullptr : start.constData(), nullptr};
    mpv_command_async(mpv, 0, c);
}
void Film::setPos(double s) { const QByteArray t = QByteArray::number(s); const char *c[] = {"seek", t.constData(), "absolute+keyframes", nullptr}; mpv_command_async(mpv, 0, c); }
void Film::springe(double s) { const QByteArray t = QByteArray::number(s); const char *c[] = {"seek", t.constData(), "relative", nullptr}; mpv_command_async(mpv, 0, c); }
void Film::setTon(double t) { mpv_set_property_async(mpv, 0, "volume", MPV_FORMAT_DOUBLE, &t); }
void Film::setPause(bool p) { int f = p; mpv_set_property_async(mpv, 0, "pause", MPV_FORMAT_FLAG, &f); }
void Film::spur(const QString &art, int id) { mpv_set_property_string(mpv, art == "audio" ? "aid" : "sid", id ? QByteArray::number(id).constData() : "no"); }
