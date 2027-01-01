#include "neben.h"
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QOpenGLContext>
#include <QOpenGLFunctions>
#include <QQuickWindow>
#include <QSGRenderNode>
#include <QTimer>

namespace {
/** Löscht seine Fläche ganz aus dem Bild, auch den Hintergrund des Fensters. Was danach gezeichnet wird, liegt wieder darüber. */
class Stanze : public QSGRenderNode {
public:
    QRectF r;
    void render(const RenderState *) override {
        auto *f = QOpenGLContext::currentContext()->functions();
        GLint alt[4];
        f->glGetIntegerv(GL_SCISSOR_BOX, alt);
        const bool an = f->glIsEnabled(GL_SCISSOR_TEST);
        f->glEnable(GL_SCISSOR_TEST);
        f->glScissor(GLint(r.x()), GLint(r.y()), GLsizei(r.width()), GLsizei(r.height()));
        f->glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
        f->glClearColor(0, 0, 0, 0);
        f->glClear(GL_COLOR_BUFFER_BIT);
        f->glScissor(alt[0], alt[1], alt[2], alt[3]);
        if (!an) f->glDisable(GL_SCISSOR_TEST);
    }
    StateFlags changedStates() const override { return ScissorState | ColorState; }
    RenderingFlags flags() const override { return {}; }
    QRectF rect() const override { return {}; }
};
}

Loch::Loch(QQuickItem *p) : QQuickItem(p) { setFlag(ItemHasContents); }

void Loch::itemChange(ItemChange c, const ItemChangeData &d) {
    if (c == ItemSceneChange) {
        disconnect(m_takt);
        if (d.window) m_takt = connect(d.window, &QQuickWindow::afterAnimating, this, &Loch::pruefe);
    }
    QQuickItem::itemChange(c, d);
}

void Loch::pruefe() {
    const QRectF r = mapRectToScene(boundingRect());
    if (r == m_ort) return;
    m_ort = r;
    update();
    emit ort(r);
}

QSGNode *Loch::updatePaintNode(QSGNode *alt, UpdatePaintNodeData *) {
    auto *n = static_cast<Stanze *>(alt);
    if (!n) n = new Stanze;
    const qreal k = window()->effectiveDevicePixelRatio(), h = window()->height() * k;
    const qreal x = std::floor(m_ort.x() * k), y = std::floor(m_ort.y() * k), u = std::ceil(m_ort.bottom() * k);
    n->r = QRectF(x, h - u, std::ceil(m_ort.right() * k) - x, u - y);
    n->markDirty(QSGNode::DirtyMaterial);
    return n;
}

Nebenbild::Nebenbild(QObject *p) : QObject(p) {
    m_p.setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(&m_p, &QProcess::readyReadStandardOutput, this, [this] {
        m_rest += m_p.readAllStandardOutput();
        for (qsizetype i; (i = m_rest.indexOf('\n')) >= 0; m_rest.remove(0, i + 1))
            if (const auto d = QJsonDocument::fromJson(m_rest.left(i)); d.isObject()) emit kam(d.object().toVariantMap());
    });
    connect(&m_p, &QProcess::finished, this, [this] {
        m_rest.clear();
        emit kam({{"weg", 1}});
        if (++m_falls < 4) QTimer::singleShot(600, this, &Nebenbild::starte);
    });
    QTimer::singleShot(0, this, &Nebenbild::starte);   // erst steht fest, welcher Helfer
}

Nebenbild::~Nebenbild() {
    disconnect(&m_p, nullptr, this, nullptr);
    m_p.closeWriteChannel();
    if (!m_p.waitForFinished(700)) m_p.kill();
}

void Nebenbild::starte() {
    const QString eigen = qEnvironmentVariable("RAIDPOOL_BILD"), da = (eigen.isEmpty() ? QFileInfo(QCoreApplication::applicationFilePath()).path() + "/lib" : QFileInfo(eigen).path()) + "/" + m_helfer + ".py";
    m_p.start(qEnvironmentVariable("RAIDPOOL_PYTHON", "/usr/bin/python3"), {da, QString::number(QCoreApplication::applicationPid())});
    m_p.write(m_vor);
    m_vor.clear();
}

void Nebenbild::sende(const QVariantMap &d) {
    const QByteArray z = QJsonDocument(QJsonObject::fromVariantMap(d)).toJson(QJsonDocument::Compact) + '\n';
    if (m_p.state() == QProcess::NotRunning) m_vor += z; else m_p.write(z);
}

static void schick(const QJsonObject &d) {
    auto m = QDBusMessage::createMethodCall("org.raidpool.Shell", "/org/raidpool/Shell", "org.raidpool.Shell", "Do");
    m << QString::fromUtf8(QJsonDocument(QJsonObject{{"bild", d}}).toJson(QJsonDocument::Compact));
    QDBusConnection::sessionBus().send(m);
}

void Nebenbild::lage(QQuickWindow *w, const QRectF &r, bool an) {
    schick({{"pid", QCoreApplication::applicationPid()}, {"an", an}, {"breit", w ? w->width() : 0}, {"r", QJsonArray{r.x(), r.y(), r.width(), r.height()}}});
}

void Nebenbild::durchlass(QQuickWindow *w, const QRectF &r) {
    if (!w) return;
    const QRegion neu = r.isEmpty() ? QRegion() : QRegion(0, 0, w->width(), w->height()).subtracted(QRegion(r.toAlignedRect()));
    if (neu == w->mask()) return;
    w->setMask(neu);
    w->update();
    schick({{"pid", QCoreApplication::applicationPid()}, {"klick", true}});
}
