// Bild mit runden Ecken. Lädt nebenher, rechnet nebenher und hält die letzten Bilder im Speicher
#pragma once
#include <QImage>
#include <QQuickPaintedItem>
#include <QUrl>

class Ecken : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QUrl quelle MEMBER m_quelle WRITE setQuelle NOTIFY neu)
    Q_PROPERTY(qreal radius MEMBER m_radius WRITE setRadius NOTIFY neu)
    Q_PROPERTY(bool oben MEMBER m_oben NOTIFY neu)   // Zuschnitt: oberer Teil statt Mitte, für Plakate und Gesichter
    Q_PROPERTY(bool da READ da NOTIFY neu)
public:
    explicit Ecken(QQuickItem *p = nullptr);
    bool da() const { return !m_bild.isNull(); }
    void setQuelle(const QUrl &u);
    void setRadius(qreal r) { if (r != m_radius) { m_radius = r; update(); emit neu(); } }
    void paint(QPainter *g) override;
signals:
    void neu();
private:
    QUrl m_quelle;
    QImage m_bild;
    qreal m_radius = 0;
    bool m_oben = false;
};
