// Inhalt eines Ordners, gleich ob vom Laptop, vom Server oder aus dem Papierkorb. Auswahl und Ordnung liegen hier, das bleibt auch bei sehr vielen Dateien flink
#pragma once
#include <QAbstractListModel>
#include <QFileSystemWatcher>
#include <QSet>
#include <QTimer>
#include <QVariant>

struct Datei { QString name, pfad, art, dev, wo, id, ort; qint64 groesse = -1, zeit = 0; bool ordner = false, versteckt = false; };

class Ordner : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(QString root READ root NOTIFY ortNeu)
    Q_PROPERTY(QString pfad READ pfad NOTIFY ortNeu)
    Q_PROPERTY(bool aktiv MEMBER m_aktiv WRITE setAktiv NOTIFY aktivNeu)
    Q_PROPERTY(bool laedt MEMBER m_laedt NOTIFY zustand)
    Q_PROPERTY(bool schreibbar MEMBER m_schreibbar NOTIFY zustand)
    Q_PROPERTY(bool lokal READ lokal NOTIFY ortNeu)
    Q_PROPERTY(QString fehler MEMBER m_fehler NOTIFY zustand)
    Q_PROPERTY(QString echt MEMBER m_echt NOTIFY zustand)
    Q_PROPERTY(QString suche MEMBER m_suche WRITE setSuche NOTIFY sucheNeu)
    Q_PROPERTY(QString nach MEMBER m_nach WRITE setNach NOTIFY ordnungNeu)
    Q_PROPERTY(bool abwaerts MEMBER m_ab WRITE setAb NOTIFY ordnungNeu)
    Q_PROPERTY(bool versteckte MEMBER m_versteckte WRITE setVersteckte NOTIFY ordnungNeu)
    Q_PROPERTY(int anzahl READ rowCount NOTIFY inhaltNeu)
    Q_PROPERTY(int gewaehlt READ gewaehlt NOTIFY wahlNeu)
    Q_PROPERTY(int zeiger MEMBER m_zeiger NOTIFY wahlNeu)
    Q_PROPERTY(QString summe READ summe NOTIFY wahlNeu)
public:
    explicit Ordner(QObject *p = nullptr);
    int rowCount(const QModelIndex & = {}) const override { return m_da.size(); }
    QVariant data(const QModelIndex &i, int r) const override;
    QHash<int, QByteArray> roleNames() const override;
    QString root() const { return m_root; }
    QString pfad() const { return m_pfad; }
    bool lokal() const { return m_root.startsWith("local:"); }
    void setAktiv(bool a);
    void setSuche(const QString &s);
    void setNach(const QString &n);
    void setAb(bool a);
    void setVersteckte(bool v);
    int gewaehlt() const { return m_wahl.size(); }
    QString summe() const;
    Q_INVOKABLE void geh(const QString &root, const QString &pfad, const QString &wahl = {});
    Q_INVOKABLE void frisch() { lies(true); }
    Q_INVOKABLE void waehle(int i, bool strg = false, bool umschalt = false);
    Q_INVOKABLE void alle();
    Q_INVOKABLE void keine();
    Q_INVOKABLE void umkehren();
    Q_INVOKABLE void mehrere(const QVariantList &nummern, bool dazu);
    Q_INVOKABLE int finde(const QString &anfang) const;   // tippen springt zum Namen
    Q_INVOKABLE QVariantMap nimm(int i) const;
    Q_INVOKABLE QVariantList auswahl() const;
    Q_INVOKABLE QVariantList vonArt(const QString &art) const;   // alle Bilder oder Videos zum Blättern
    Q_INVOKABLE bool istGewaehlt(int i) const { return i >= 0 && i < m_da.size() && m_wahl.contains(m_da[i].pfad); }
    Q_INVOKABLE static QString menge(double n);
    Q_INVOKABLE static QString wann(double t);
signals:
    void ortNeu(); void zustand(); void sucheNeu(); void ordnungNeu(); void inhaltNeu(); void wahlNeu(); void aktivNeu(); void sprung(int i);
private:
    void lies(bool still);
    void nimmListe(const QList<Datei> &l);
    void ordne();
    void wacheUeber();
    void wahlGeaendert();
    QString m_root, m_pfad, m_echt, m_suche, m_nach = "name", m_fehler, m_ziel;
    bool m_ab = false, m_versteckte = false, m_laedt = false, m_schreibbar = false, m_aktiv = true;
    int m_lauf = 0, m_zeiger = -1, m_anker = -1;
    QList<Datei> m_alle, m_da;
    QSet<QString> m_wahl;
    QFileSystemWatcher m_wache;
    QTimer m_ruhe, m_takt, m_tippen;
};
