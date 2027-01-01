// Zeichen und Vorschaubilder. Zeichen kommen aus derselben Sammlung wie auf der Startseite, Vorschauen entstehen nebenher
#pragma once
#include <QFile>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QQuickAsyncImageProvider>
#include <QQuickImageProvider>
#include <QSvgRenderer>

class Zeichen : public QQuickImageProvider {
public:
    Zeichen() : QQuickImageProvider(QQuickImageProvider::Pixmap) { QFile f(":/zeichen.json"); if (f.open(QFile::ReadOnly)) m_form = QJsonDocument::fromJson(f.readAll()).object(); }
    QPixmap requestPixmap(const QString &id, QSize *s, const QSize &w) override {   // name/farbe
        const QStringList t = id.split('/');
        const int n = w.width() > 0 ? w.width() : 48;
        QPixmap p(n, n);
        p.fill(Qt::transparent);
        QSvgRenderer r(QString("<svg viewBox='0 0 24 24' xmlns='http://www.w3.org/2000/svg'><path fill='#%1' d='%2'/></svg>").arg(t.value(1, "ffffff"), m_form[t[0]].toString()).toUtf8());
        QPainter g(&p);
        r.render(&g);
        if (s) *s = p.size();
        return p;
    }
private:
    QJsonObject m_form;
};
