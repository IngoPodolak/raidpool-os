#include "ecken.h"
#include <QCache>
#include <QNetworkAccessManager>
#include <QNetworkDiskCache>
#include <QStandardPaths>
#include <QNetworkReply>
#include <QPainter>
#include <QPainterPath>
#include <QPointer>
#include <QThreadPool>

static QCache<QUrl, QImage> &speicher() { static QCache<QUrl, QImage> c(160 * 1024); return c; }   // in Kilobyte

Ecken::Ecken(QQuickItem *p) : QQuickPaintedItem(p) { setAntialiasing(true); }

void Ecken::setQuelle(const QUrl &u) {
    if (u == m_quelle) return;
    m_quelle = u;
    m_bild = {};
    if (const QImage *b = speicher().object(u)) m_bild = *b;
    update();
    emit neu();
    if (u.isEmpty() || da()) return;
    static auto *netz = [] {   // Bilder aus dem Internet bleiben auf der Platte, dann stehen sie beim nächsten Öffnen sofort da
        auto *n = new QNetworkAccessManager(qApp);
        auto *c = new QNetworkDiskCache(n);
        c->setCacheDirectory(QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/raidpool-os/netzbilder");
        c->setMaximumCacheSize(200ll << 20);
        n->setCache(c);
        return n;
    }();
    QNetworkRequest q(u);
    const bool fern = u.scheme() == "https";
    q.setAttribute(QNetworkRequest::CacheLoadControlAttribute, fern ? QNetworkRequest::PreferCache : QNetworkRequest::AlwaysNetwork);
    q.setAttribute(QNetworkRequest::CacheSaveControlAttribute, fern);
    auto *r = netz->get(q);
    connect(r, &QNetworkReply::finished, this, [this, r, u] {
        r->deleteLater();
        if (u != m_quelle || r->error()) return;
        QThreadPool::globalInstance()->start([ich = QPointer<Ecken>(this), u, d = r->readAll()] {
            const QImage b = QImage::fromData(d).convertToFormat(QImage::Format_ARGB32_Premultiplied);
            QMetaObject::invokeMethod(qApp, [ich, u, b] {
                if (b.isNull()) return;
                speicher().insert(u, new QImage(b), std::max<qsizetype>(1, b.sizeInBytes() / 1024));
                if (!ich || ich->m_quelle != u) return;
                ich->m_bild = b;
                ich->update();
                emit ich->neu();
            });
        });
    });
    connect(this, &Ecken::neu, r, [this, r, u] { if (m_quelle != u && r->isRunning()) r->abort(); });
}

void Ecken::paint(QPainter *g) {
    if (m_bild.isNull() || width() < 1 || height() < 1) return;
    const qreal f = std::max(width() / m_bild.width(), height() / m_bild.height());
    const QSizeF s(width() / f, height() / f);
    const QRectF aus(QPointF((m_bild.width() - s.width()) / 2, m_oben ? 0 : (m_bild.height() - s.height()) / 2), s);
    g->setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
    QPainterPath p;
    p.addRoundedRect(boundingRect(), m_radius, m_radius);
    // Ein Pinsel statt eines Ausschnitts, sonst wären die Ecken stufig
    QBrush b(m_bild);
    b.setTransform(QTransform::fromScale(f, f).translate(-aus.x(), -aus.y()));
    g->fillPath(p, b);
}
