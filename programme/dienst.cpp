#include "dienst.h"
#include "eltern.h"
#include <QClipboard>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusUnixFileDescriptor>
#include <QDateTime>
#include <QFile>
#include <QGuiApplication>
#include <QJSEngine>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMimeData>
#include <QNetworkReply>
#include <QProcess>
#include <QSettings>
#include <QUrlQuery>
#include <fcntl.h>
#include <unistd.h>

Dienst *Dienst::ich() { static auto *d = new Dienst; return d; }

Dienst::Dienst() {
    m_netz.setTransferTimeout(0);
    m_neu.setSingleShot(true);
    connect(&m_neu, &QTimer::timeout, this, &Dienst::verbinde);
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, &Dienst::pruefeAblage);
    if (QCoreApplication::arguments().value(1) != "player") verbinde();   // der Player kommt ohne aus
}

// Der Dienst schreibt Port und Schlüssel in eine Datei, die nur dieser Benutzer lesen kann. Läuft er nicht, wird er gestartet
void Dienst::verbinde() {
    QFile f(qEnvironmentVariable("XDG_RUNTIME_DIR") + "/raidpool-dateien.json");
    QJsonObject o;
    if (f.open(QFile::ReadOnly)) o = QJsonDocument::fromJson(f.readAll()).object();
    const bool lebt = o["pid"].toInt() > 0 && QFile::exists(QString("/proc/%1").arg(o["pid"].toInt()));
    if (!lebt) {
        if (m_versuch == 0) QProcess::startDetached("systemctl", {"--user", "start", "raidpool-dateien.service"});
        if (++m_versuch == 60) { m_fehlt = true; emit stand(); }
        return m_neu.start(m_versuch < 60 ? 100 : 2000);
    }
    m_basis = QString("http://127.0.0.1:%1/").arg(o["port"].toInt());
    m_key = o["key"].toString();
    m_rev = 0;
    m_versuch = 1;
    ladeOrte();
    warte();
}

QUrl Dienst::adresse(const QString &was, const QVariantMap &q) const {
    QUrl u(m_basis + (was.startsWith("x/") || was.startsWith("os/") || was.startsWith("setup") ? was : was.startsWith("api/") ? "web/" + was : "web/api/fm/" + was));
    QUrlQuery p;
    for (auto i = q.begin(); i != q.end(); ++i) p.addQueryItem(i.key(), QString::fromLatin1(QUrl::toPercentEncoding(i.value().toString())));
    p.addQueryItem("vk", m_key);
    u.setQuery(p);
    return u;
}

static void fertig(QNetworkReply *r, const Dienst::Antwort &f) {
    const auto j = QJsonDocument::fromJson(r->readAll());
    const QJsonObject o = j.isArray() ? QJsonObject{{"liste", j.array()}} : j.object();
    const int c = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    QString e;
    if (c == 0) e = "Der Dateidienst antwortet nicht";
    else if (c >= 400) e = o["error"].toString("Das hat nicht geklappt");
    if (f) f(o, e);
    r->deleteLater();
}

void Dienst::hole(const QString &was, const QVariantMap &q, Antwort f) {
    auto *r = m_netz.get(QNetworkRequest(adresse(was, q)));
    connect(r, &QNetworkReply::finished, this, [r, f] { fertig(r, f); });
}
void Dienst::sende(const QString &was, const QVariantMap &b, Antwort f) {
    QNetworkRequest a(adresse(was, {}));
    a.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
    auto *r = m_netz.post(a, QJsonDocument(QJsonObject::fromVariantMap(b)).toJson(QJsonDocument::Compact));
    connect(r, &QNetworkReply::finished, this, [r, f] { fertig(r, f); });
}
static Dienst::Antwort js(const QJSValue &f) {
    if (!f.isCallable()) return {};
    return [f](const QJsonObject &o, const QString &e) { if (auto *m = qjsEngine(Dienst::ich()); m) { QJSValue r = f.call({m->toScriptValue(o.toVariantMap()), e}); if (r.isError()) qWarning("%s", qPrintable(r.toString())); } };
}
void Dienst::frage(const QString &was, const QVariantMap &q, const QJSValue &f) { hole(was, q, js(f)); }
void Dienst::tu(const QString &was, const QVariantMap &b, const QJSValue &f) { sende(was, b, js(f)); }

int Dienst::tasten() {
    auto m = QDBusMessage::createMethodCall("org.raidpool.Shell", "/org/raidpool/Shell", "org.raidpool.Shell", "Keys");
    const auto r = QDBusConnection::sessionBus().call(m, QDBus::Block, 250);
    const int k = r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty() ? r.arguments().first().toInt() : 0;
    return (k & 1 ? int(Qt::ShiftModifier) : 0) | (k & 2 ? int(Qt::ControlModifier) : 0) | (k & 4 ? int(Qt::AltModifier) : 0) | int(QGuiApplication::queryKeyboardModifiers().toInt());
}

void Dienst::ladeOrte() {
    hole("x/orte", {}, [this](const QJsonObject &o, const QString &e) {
        if (!e.isEmpty()) return;
        const auto l = o["roots"].toArray().toVariantList(), v = o["favoriten"].toArray().toVariantList();
        const auto t = o["typen"].toObject().toVariantMap();
        m_da = true;
        if (l != m_orte || v != m_favoriten || t != m_typen) { m_orte = l; m_favoriten = v; m_typen = t; emit orteNeu(); }
        emit stand();
    });
}

// Eine offene Anfrage, die der Dienst erst beantwortet, wenn sich etwas ändert
void Dienst::warte() {
    hole("x/warten", {{"seit", m_rev}}, [this](const QJsonObject &o, const QString &e) {
        if (!e.isEmpty()) { m_da = false; emit stand(); m_versuch = 0; return m_neu.start(300); }
        m_rev = o["rev"].toInt();
        const bool an = o["online"].toBool(), gk = o["gekoppelt"].toBool();
        const bool anders = an != m_online || gk != m_gekoppelt;
        m_online = an;
        m_gekoppelt = gk;
        m_server = o["server"].toString();
        if (anders) { emit stand(); ladeOrte(); }
        const auto l = o["jobs"].toArray().toVariantList();
        const auto v = o["verlauf"].toArray().toVariantList();
        const bool z = o["zugleich"].toBool();
        if (l != m_auftraege || v != m_verlauf || z != m_zugleich) { m_auftraege = l; m_verlauf = v; m_zugleich = z; emit auftraegeNeu(); }
        const int d = o["dateien"].toInt();
        if (d != m_dateien) { const bool erst = !m_dateien; m_dateien = d; if (!erst) { emit dateienNeu(); ladeOrte(); } }
        for (const auto &x : o["meldungen"].toArray()) {
            const double t = x.toArray()[0].toDouble();
            if (!m_gemeldet) m_gemeldet = QDateTime::currentMSecsSinceEpoch() / 1000. - 2;
            if (t > m_gemeldet) { m_gemeldet = t; emit meldung(x.toArray()[1].toString()); }
        }
        warte();
    });
}

// ---------- Zwischenablage
static const char *EIGEN = "application/x-raidpool-dateien", *GNOME = "x-special/gnome-copied-files";

void Dienst::ablegen(const QVariantList &dinge, bool schneiden) {
    auto *m = new QMimeData;
    QList<QUrl> l;
    QStringList s;
    for (const auto &x : dinge) {
        const auto d = x.toMap();
        if (!d["echt"].toString().isEmpty()) l << QUrl::fromLocalFile(d["echt"].toString());
        s << d["root"].toString() + "/" + d["path"].toString();
    }
    m->setData(EIGEN, QJsonDocument(QJsonObject{{"schneiden", schneiden}, {"dinge", QJsonArray::fromVariantList(dinge)}}).toJson());
    if (!l.isEmpty()) {
        m->setUrls(l);
        QByteArray g = schneiden ? "cut" : "copy";
        for (const QUrl &u : l) g += "\n" + u.toEncoded();
        m->setData(GNOME, g);
    }
    QGuiApplication::clipboard()->setMimeData(m);
    m_schnitt = schneiden ? s : QStringList();
    m_ablageVoll = true;
    emit ablageNeu();
}

QVariantMap Dienst::abgelegt() const {
    const QMimeData *m = QGuiApplication::clipboard()->mimeData();
    if (!m) return {};
    if (m->hasFormat(EIGEN)) return QJsonDocument::fromJson(m->data(EIGEN)).object().toVariantMap();
    QVariantList l;
    for (const QUrl &u : m->urls()) if (u.isLocalFile()) l << QVariantMap{{"datei", u.toLocalFile()}};
    if (l.isEmpty()) return {};
    return {{"schneiden", m->data(GNOME).startsWith("cut")}, {"dinge", l}};
}

void Dienst::pruefeAblage() {
    const QMimeData *m = QGuiApplication::clipboard()->mimeData();
    const bool v = m && (m->hasFormat(EIGEN) || m->hasUrls());
    const bool eigen = m && m->hasFormat(EIGEN);
    if (v != m_ablageVoll || (!eigen && !m_schnitt.isEmpty())) { m_ablageVoll = v; if (!eigen) m_schnitt.clear(); emit ablageNeu(); }
}

void Dienst::text(const QString &t) const { QGuiApplication::clipboard()->setText(t); }

// Auswahl „Öffnen mit“ des Systems
void Dienst::oeffneMit(const QString &pfad) const {
    const int fd = ::open(QFile::encodeName(pfad).constData(), O_RDONLY | O_CLOEXEC);
    if (fd < 0) return;
    auto m = QDBusMessage::createMethodCall("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.OpenURI", "OpenFile");
    m << QString() << QVariant::fromValue(QDBusUnixFileDescriptor(fd)) << QVariantMap{{"ask", true}, {"writable", true}};
    QDBusConnection::sessionBus().asyncCall(m);
    ::close(fd);
}
void Dienst::terminal(const QString &pfad) const { QProcess::startDetached("gnome-terminal", {"--working-directory=" + pfad}); }
void Dienst::starte(const QString &p, const QStringList &a) const { QProcess::startDetached(p, a); }

static QSettings &merk() { static QSettings s("raidpool-os", "dateimanager"); return s; }
void Dienst::antworte(const QVariantMap &antwort) const {
    loeseVon();
    fprintf(stdout, "%s\n", QJsonDocument(QJsonObject::fromVariantMap(antwort)).toJson(QJsonDocument::Compact).constData());
    fflush(stdout);
    QCoreApplication::exit(0);
}
void Dienst::waehle(const QVariantMap &frage, const QJSValue &f) const {
    auto *p = new QProcess(QCoreApplication::instance());
    auto env = QProcessEnvironment::systemEnvironment();
    env.insert("RAIDPOOL_WAHL", QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(frage)).toJson(QJsonDocument::Compact)));
    env.remove("RAIDPOOL_PROBE");
    p->setProcessEnvironment(env);
    QObject::connect(p, &QProcess::finished, p, [p, f] {
        const auto l = p->readAllStandardOutput().trimmed().split('\n');
        const auto o = QJsonDocument::fromJson(l.last()).object()["pfade"].toArray().toVariantList();
        if (!o.isEmpty()) { auto g = f; g.call({qjsEngine(Dienst::ich())->toScriptValue(o)}); }
        p->deleteLater();
    });
    p->start(QCoreApplication::applicationFilePath(), {"wahl"});
}
QVariant Dienst::einstellung(const QString &k, const QVariant &sonst) const {
    const QVariant v = merk().value(k, sonst);
    return v.typeId() == QMetaType::QString && (v == "true" || v == "false") ? QVariant(v == "true") : v;
}
void Dienst::stelle(const QString &k, const QVariant &v) const { merk().setValue(k, v); }
