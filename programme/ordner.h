// Inhalt eines Ordners. Gelesen wird nebenher, das Fenster bleibt immer bedienbar
#pragma once
#include <QAbstractListModel>
#include <QDateTime>
#include <QFileSystemWatcher>
#include <QTimer>

struct Datei { QString name, pfad, art, sym; qint64 groesse; QDateTime zeit; bool ordner; };

class Ordner : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(QString pfad READ pfad WRITE setPfad NOTIFY pfadChanged)
    Q_PROPERTY(QString suche MEMBER m_suche NOTIFY sucheChanged)
    Q_PROPERTY(QString nach MEMBER m_nach NOTIFY sucheChanged)
    Q_PROPERTY(bool versteckte MEMBER m_versteckte NOTIFY sucheChanged)
    Q_PROPERTY(int anzahl READ anzahl NOTIFY geaendert)
    Q_PROPERTY(QVariantList weg READ weg NOTIFY pfadChanged)
    Q_PROPERTY(QVariantList orte READ orte CONSTANT)
public:
    explicit Ordner(QObject *p = nullptr);
    int rowCount(const QModelIndex & = {}) const override { return m_da.size(); }
    QVariant data(const QModelIndex &i, int r) const override;
    QHash<int, QByteArray> roleNames() const override;
    QString pfad() const { return m_pfad; }
    void setPfad(const QString &p);
    int anzahl() const { return m_da.size(); }
    QVariantList weg() const;
    QVariantList orte() const;
    Q_INVOKABLE QString hoch() const;
    Q_INVOKABLE QVariantMap nimm(int i) const;
    Q_INVOKABLE QString neuerOrdner();
    Q_INVOKABLE bool umbenennen(const QString &pfad, const QString &name);
    Q_INVOKABLE bool papierkorb(const QString &pfad);
    Q_INVOKABLE void oeffne(const QString &pfad, const QString &art);
signals:
    void pfadChanged(); void sucheChanged(); void geaendert();
private:
    void lies();
    void ordne();
    QString m_pfad, m_suche, m_nach = "name";
    bool m_versteckte = false;
    int m_lauf = 0;
    QList<Datei> m_alle, m_da;
    QFileSystemWatcher m_wache;
    QTimer m_ruhe;
};
