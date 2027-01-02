// Inhalt eines Ordners, gleich ob vom Laptop, vom Server oder aus dem Papierkorb. Auswahl und Ordnung liegen hier, das bleibt auch bei sehr vielen Dateien flink
#pragma once
#include <QAbstractListModel>
#include <QFileSystemWatcher>
#include <QRegularExpression>
#include <QSet>
#include <QTimer>
#include <QVariant>

#include <QJsonObject>

struct Datei { QString name, pfad, art, dev, wo, id, ort, gruppe; qint64 groesse = -1, zeit = 0, erstellt = 0, zugriff = 0; bool ordner = false, versteckt = false; QJsonObject mehr; double rang = 0; QString zu, marke; };   // zu: gehört zu dieser Datei (RAW zum Bild), marke: kurzer Hinweis dahinter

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
    Q_PROPERTY(QStringList muster MEMBER m_muster WRITE setMuster NOTIFY ordnungNeu)   // nur passende Dateien zeigen, etwa *.pdf. „/“ heißt: nur Ordner
    Q_PROPERTY(QString gruppe MEMBER m_gruppe WRITE setGruppe NOTIFY ordnungNeu)
    Q_PROPERTY(QStringList spalten MEMBER m_spalten WRITE setSpalten NOTIFY spaltenNeu)
    Q_PROPERTY(QString sammlung MEMBER m_sammlung WRITE setSammlung NOTIFY sammlungNeu)   // „image,video“: alles aus diesem Ordner und darunter
    Q_PROPERTY(bool tief MEMBER m_tief WRITE setTief NOTIFY sammlungNeu)   // Sammlung mit Unterordnern
    Q_PROPERTY(bool endungen MEMBER m_endungen WRITE setEndungen NOTIFY ordnungNeu)
    Q_PROPERTY(bool nurHaupt MEMBER m_nurHaupt WRITE setNurHaupt NOTIFY ordnungNeu)   // Begleitdateien eingeklappt zeigen
    Q_PROPERTY(QVariantMap filter MEMBER m_filter WRITE setFilter NOTIFY ordnungNeu)   // Mediatheken: {Merkmal: [Werte]}
    Q_PROPERTY(QVariantMap lib MEMBER m_lib NOTIFY zustand)   // was der Server zu einer Mediathek sagt: Kopf, Filter, Ansicht
    Q_PROPERTY(QString wolke MEMBER m_wolke NOTIFY zustand)   // Ordner wird mit einer Cloud abgeglichen
    Q_PROPERTY(bool verstreut READ verstreut NOTIFY zustand)   // Treffer aus mehreren Ordnern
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
    void setMuster(const QStringList &m);
    void setGruppe(const QString &g);
    void setSpalten(const QStringList &s);
    void setSammlung(const QString &s);
    void setEndungen(bool e);
    void setTief(bool t);
    void setNurHaupt(bool n);
    void setFilter(const QVariantMap &f);
    bool verstreut() const { return m_suche.size() >= 2 || !m_sammlung.isEmpty(); }
    const Datei &bei(int i) const { return m_da[i]; }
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
    Q_INVOKABLE QVariantList mitBegleitern() const;   // dazu alles, was eingeklappt dazugehört. Zum Kopieren, Verschieben und Löschen
    Q_INVOKABLE QVariantList begleiter(const QString &pfad) const;
    Q_INVOKABLE void klappe(const QString &pfad);
    Q_INVOKABLE void ganzeGruppe(const QString &name);   // alles darin markieren, beim zweiten Mal wieder nicht
    Q_INVOKABLE QVariantList vonArt(const QString &art) const;   // alle Bilder oder Videos zum Blättern
    Q_INVOKABLE QVariantList jahre() const;   // erstes Foto je Jahr, für die Sprungleiste
    Q_INVOKABLE bool istGewaehlt(int i) const { return i >= 0 && i < m_da.size() && m_wahl.contains(m_da[i].pfad); }
    // Überschriften der Gruppen zählen beim Rollen und beim Auswahlrahmen mit
    Q_INVOKABLE int koepfe(int i) const;
    Q_INVOKABLE QVariantList zwischen(double y1, double y2, double zeile, double kopf) const;
    Q_INVOKABLE static QString titel(const QString &spalte);
    Q_INVOKABLE static QString menge(double n);
    Q_INVOKABLE static QString wann(double t);
signals:
    void ortNeu(); void zustand(); void sucheNeu(); void ordnungNeu(); void inhaltNeu(); void wahlNeu(); void aktivNeu(); void spaltenNeu(); void sammlungNeu(); void sprung(int i);
private:
    void lies(bool still);
    void nimmListe(const QList<Datei> &l);
    void ordne();
    void gruppiere(Datei &d) const;
    void holeMehr();
    void paare(QList<Datei> &l);
    QVariantMap karte(const Datei &d) const;
    QString wert(const Datei &d, const QString &spalte) const;
    double zahl(const Datei &d, const QString &spalte) const;
    void wacheUeber();
    void wahlGeaendert();
    QString m_root, m_pfad, m_echt, m_suche, m_nach = "name", m_fehler, m_ziel, m_gruppe, m_sammlung, m_stand;
    QStringList m_spalten{"zeit", "groesse"};
    QHash<QString, QJsonObject> m_mehr;
    QList<int> m_koepfe;
    bool m_ab = false, m_versteckte = false, m_laedt = false, m_schreibbar = false, m_aktiv = true, m_endungen = true, m_tief = true, m_nurHaupt = false;
    QVariantMap m_filter, m_lib;
    QString m_wolke;
    QSet<QString> m_klapp;
    QHash<QString, QList<Datei>> m_dazu;
    int m_lauf = 0, m_zeiger = -1, m_anker = -1;
    QStringList m_muster;
    QList<QRegularExpression> m_regeln;
    QList<Datei> m_alle, m_da;
    QSet<QString> m_wahl;
    QFileSystemWatcher m_wache;
    QTimer m_ruhe, m_takt, m_tippen, m_nachholen;
};

// Zeilen für Kacheln und Fotos: entweder die Überschrift einer Gruppe oder bis zu n Dateien nebeneinander
class Reihen : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(Ordner *ordner MEMBER m_o WRITE setOrdner NOTIFY neu)
    Q_PROPERTY(int breit MEMBER m_n WRITE setBreit NOTIFY neu)
    Q_PROPERTY(int stand MEMBER m_stand NOTIFY neu)
public:
    using QAbstractListModel::QAbstractListModel;
    int rowCount(const QModelIndex & = {}) const override { return m_z.size(); }
    QVariant data(const QModelIndex &i, int r) const override;
    QHash<int, QByteArray> roleNames() const override { return {{Qt::UserRole + 1, "kopf"}, {Qt::UserRole + 2, "ab"}, {Qt::UserRole + 3, "zahl"}}; }
    void setOrdner(Ordner *o);
    void setBreit(int n);
    Q_INVOKABLE QVariantMap zeile(int i) const;   // {kopf, ab, zahl}, leer außerhalb
    Q_INVOKABLE double hoehe(int zeile, double zelle, double kopf) const;   // Lage dieser Zeile
    Q_INVOKABLE int zeileBei(double y, double zelle, double kopf) const;
    Q_INVOKABLE double gesamt(double zelle, double kopf) const { return hoehe(m_z.size(), zelle, kopf); }
    Q_INVOKABLE double oben(int datei, double zelle, double kopf) const;
    Q_INVOKABLE int beiHoehe(double y, double zelle, double kopf) const;   // erste Datei an dieser Stelle
    Q_INVOKABLE QVariantList zwischen(double x1, double y1, double x2, double y2, double breite, double zelle, double kopf) const;
    Q_INVOKABLE int nachbar(int datei, int zeilen) const;   // darüber oder darunter
signals:
    void neu(); void umbauVor(); void umbauNach();
private:
    struct Zeile { QString kopf; int ab, n; bool operator==(const Zeile &) const = default; };
    void baue();
    Ordner *m_o = nullptr;
    int m_n = 1, m_stand = 0;
    QList<Zeile> m_z;
    QList<int> m_k;   // so viele Überschriften stehen vor dieser Zeile
};
