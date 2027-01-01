// Ein Bild aus einem anderen Prozess: Loch ist die Öffnung im Fenster, Nebenbild der Prozess, dessen Fenster der Schreibtisch dahinterlegt
#pragma once
#include <QProcess>
#include <QQuickItem>
#include <QVariantMap>

class Loch : public QQuickItem {
    Q_OBJECT
public:
    explicit Loch(QQuickItem *p = nullptr);
signals:
    void ort(const QRectF &r);   // Lage im Fenster, sobald sie sich ändert
protected:
    QSGNode *updatePaintNode(QSGNode *alt, UpdatePaintNodeData *) override;
    void itemChange(ItemChange c, const ItemChangeData &d) override;
private:
    void pruefe();
    QRectF m_ort;
    QMetaObject::Connection m_takt;
};

class Nebenbild : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString helfer MEMBER m_helfer)   // welches Programm aus lib/ das Bild liefert
public:
    explicit Nebenbild(QObject *p = nullptr);
    ~Nebenbild() override;
    Q_INVOKABLE void sende(const QVariantMap &d);
    Q_INVOKABLE void lage(QQuickWindow *w, const QRectF &r, bool an);   // dem Schreibtisch sagen, wohin das Bild gehört
    Q_INVOKABLE void durchlass(QQuickWindow *w, const QRectF &r);      // Klicks in dieser Fläche gehen an das Bild dahinter, leer: keine
signals:
    void kam(const QVariantMap &d);
private:
    void starte();
    QString m_helfer = "bildfenster";
    QByteArray m_vor;
    QProcess m_p;
    QByteArray m_rest;
    int m_falls = 0;
};
