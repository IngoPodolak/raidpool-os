// Verbindung zum Dateidienst (desktop/lib/dateien.py). Alles läuft nebenher, die Oberfläche wartet nie
#pragma once
#include <QJSValue>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <functional>

class Dienst : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool da MEMBER m_da NOTIFY stand)
    Q_PROPERTY(bool fehlt MEMBER m_fehlt NOTIFY stand)
    Q_PROPERTY(bool online MEMBER m_online NOTIFY stand)
    Q_PROPERTY(bool gekoppelt MEMBER m_gekoppelt NOTIFY stand)
    Q_PROPERTY(QString server MEMBER m_server NOTIFY stand)
    Q_PROPERTY(QVariantList auftraege MEMBER m_auftraege NOTIFY auftraegeNeu)
    Q_PROPERTY(QVariantList verlauf MEMBER m_verlauf NOTIFY auftraegeNeu)
    Q_PROPERTY(bool zugleich MEMBER m_zugleich NOTIFY auftraegeNeu)
    Q_PROPERTY(QVariantList orte MEMBER m_orte NOTIFY orteNeu)
    Q_PROPERTY(QVariantList favoriten MEMBER m_favoriten NOTIFY orteNeu)
    Q_PROPERTY(QVariantMap typen MEMBER m_typen NOTIFY orteNeu)   // selbst gewählte Ordnertypen: „Ort|Pfad“ → Typ
    Q_PROPERTY(bool ablageVoll MEMBER m_ablageVoll NOTIFY ablageNeu)
    Q_PROPERTY(QStringList geschnitten MEMBER m_schnitt NOTIFY ablageNeu)
public:
    static Dienst *ich();
    Dienst();
    using Antwort = std::function<void(const QJsonObject &, const QString &fehler)>;
    void hole(const QString &was, const QVariantMap &q, Antwort f);
    void sende(const QString &was, const QVariantMap &b, Antwort f);
    // was: „x/…“ für den Dienst selbst, sonst eine Anfrage wie „list“ oder „rename“. f bekommt (Antwort, Fehlertext)
    Q_INVOKABLE void frage(const QString &was, const QVariantMap &q, const QJSValue &f = {});
    Q_INVOKABLE void tu(const QString &was, const QVariantMap &b, const QJSValue &f = {});
    Q_INVOKABLE QUrl adresse(const QString &was, const QVariantMap &q) const;
    Q_INVOKABLE void ladeOrte();
    Q_INVOKABLE static int tasten();   // gedrückte Umschalttasten, auch während etwas gezogen wird
    // Zwischenablage, auch mit anderen Programmen
    Q_INVOKABLE void ablegen(const QVariantList &dinge, bool schneiden);
    Q_INVOKABLE QVariantMap abgelegt() const;
    Q_INVOKABLE void text(const QString &t) const;
    Q_INVOKABLE void oeffneMit(const QString &pfad) const;
    Q_INVOKABLE void terminal(const QString &pfad) const;
    Q_INVOKABLE void starte(const QString &programm, const QStringList &a = {}) const;
    Q_INVOKABLE void antworte(const QVariantMap &antwort) const;   // Antwort eines Dateidialogs, leer heißt abgebrochen
    Q_INVOKABLE void waehle(const QVariantMap &frage, const QJSValue &f) const;   // eigener Dateidialog für dieses Programm, f bekommt die Pfade
    Q_INVOKABLE QVariant einstellung(const QString &k, const QVariant &sonst = {}) const;
    Q_INVOKABLE void stelle(const QString &k, const QVariant &v) const;
signals:
    void stand(); void auftraegeNeu(); void orteNeu(); void dateienNeu(); void ablageNeu(); void meldung(const QString &text);
private:
    void verbinde();
    void warte();
    void pruefeAblage();
    QNetworkAccessManager m_netz;
    QString m_basis, m_key, m_server;
    QTimer m_neu;
    int m_versuch = 0, m_rev = 0, m_dateien = 0;
    double m_gemeldet = 0;
    bool m_da = false, m_fehlt = false, m_online = false, m_gekoppelt = false, m_ablageVoll = false, m_zugleich = false;
    QVariantList m_auftraege, m_verlauf, m_orte, m_favoriten;
    QStringList m_schnitt;
    QVariantMap m_typen;
};
