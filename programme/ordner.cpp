#include "ordner.h"
#include <QCollator>
#include <QCoreApplication>
#include <QDir>
#include <QFutureWatcher>
#include <QLocale>
#include <QMimeDatabase>
#include <QProcess>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QDesktopServices>
#include <QUrl>
#include <QtConcurrent>

enum { Name = Qt::UserRole + 1, Pfad, Art, Sym, Groesse, Zeit, IstOrdner };

static QString zahl(qint64 n) { return QLocale(QLocale::German).formattedDataSize(n, n < 1024 ? 0 : 1, QLocale::DataSizeTraditionalFormat); }

Ordner::Ordner(QObject *p) : QAbstractListModel(p) {
    connect(this, &Ordner::sucheChanged, this, [this] { m_versteckte ? lies() : ordne(); });
    m_ruhe.setSingleShot(true);
    m_ruhe.setInterval(150);
    connect(&m_wache, &QFileSystemWatcher::directoryChanged, &m_ruhe, qOverload<>(&QTimer::start));
    connect(&m_ruhe, &QTimer::timeout, this, &Ordner::lies);
}

QHash<int, QByteArray> Ordner::roleNames() const { return {{Name, "name"}, {Pfad, "pfad"}, {Art, "art"}, {Sym, "sym"}, {Groesse, "groesse"}, {Zeit, "zeit"}, {IstOrdner, "ordner"}}; }

QVariant Ordner::data(const QModelIndex &i, int r) const {
    if (!i.isValid() || i.row() >= m_da.size()) return {};
    const Datei &d = m_da[i.row()];
    switch (r) {
    case Name: return d.name;
    case Pfad: return d.pfad;
    case Art: return d.art;
    case Sym: return d.sym;
    case Groesse: return d.ordner ? QString() : zahl(d.groesse);
    case Zeit: return QLocale(QLocale::German).toString(d.zeit, "d. MMM yyyy, HH:mm");
    case IstOrdner: return d.ordner;
    }
    return {};
}

void Ordner::setPfad(const QString &p) {
    if (p == m_pfad || !QFileInfo(p).isDir()) return;
    if (!m_pfad.isEmpty()) m_wache.removePath(m_pfad);
    m_pfad = p;
    m_suche.clear();
    m_wache.addPath(p);
    emit pfadChanged();
    lies();
}

void Ordner::lies() {
    const int lauf = ++m_lauf;
    auto *w = new QFutureWatcher<QList<Datei>>(this);
    connect(w, &QFutureWatcherBase::finished, this, [this, w, lauf] {
        if (lauf == m_lauf) { m_alle = w->result(); ordne(); }
        w->deleteLater();
    });
    w->setFuture(QtConcurrent::run([p = m_pfad, v = m_versteckte] {
        static const QMimeDatabase arten;
        QList<Datei> l;
        for (const QFileInfo &f : QDir(p).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | (v ? QDir::Hidden : QDir::Filter(0)))) {
            QString art = "datei", sym = "file";
            if (f.isDir()) art = "ordner", sym = "folder";
            else {
                const QString m = arten.mimeTypeForFile(f, QMimeDatabase::MatchExtension).name();
                if (m.startsWith("image/")) art = "bild", sym = "image";
                else if (m.startsWith("video/") || m == "application/x-matroska") art = "film", sym = "movie-open";
                else if (m.startsWith("audio/")) art = "musik", sym = "music-note";
                else if (m == "application/pdf") art = "pdf", sym = "file-pdf-box";
                else if (m.startsWith("text/") || m.contains("document")) art = "text", sym = "file-document";
                else if (m.contains("zip") || m.contains("compressed") || m.contains("tar")) art = "archiv", sym = "folder-zip";
            }
            l << Datei{f.fileName(), f.filePath(), art, sym, f.size(), f.lastModified(), f.isDir()};
        }
        return l;
    }));
}

void Ordner::ordne() {
    beginResetModel();
    m_da.clear();
    for (const Datei &d : std::as_const(m_alle)) if (m_suche.isEmpty() || d.name.contains(m_suche, Qt::CaseInsensitive)) m_da << d;
    QCollator c(QLocale::German);
    c.setNumericMode(true);
    c.setCaseSensitivity(Qt::CaseInsensitive);
    std::stable_sort(m_da.begin(), m_da.end(), [&](const Datei &a, const Datei &b) {
        if (a.ordner != b.ordner) return a.ordner;
        if (m_nach == "zeit") return a.zeit > b.zeit;
        if (m_nach == "groesse" && a.groesse != b.groesse) return a.groesse > b.groesse;
        return c.compare(a.name, b.name) < 0;
    });
    endResetModel();
    emit geaendert();
}

QString Ordner::hoch() const { QDir d(m_pfad); return d.cdUp() ? d.path() : m_pfad; }

QVariantList Ordner::weg() const {
    QVariantList l;
    const QString heim = QDir::homePath();
    QString p = m_pfad;
    while (p.startsWith("/")) {
        l.prepend(QVariantMap{{"name", p == heim ? "Persönlicher Ordner" : p == "/" ? "Dieser Laptop" : QFileInfo(p).fileName()}, {"pfad", p}});
        if (p == heim || p == "/") break;
        p = QFileInfo(p).path();
    }
    return l;
}

QVariantList Ordner::orte() const {
    QVariantList l;
    auto add = [&](const QString &n, const QString &s, const QString &p, const QString &rest = {}, double voll = -1) { if (QFileInfo(p).isDir()) l << QVariantMap{{"name", n}, {"sym", s}, {"pfad", p}, {"rest", rest}, {"voll", voll}}; };
    using S = QStandardPaths;
    add("Schreibtisch", "monitor", S::writableLocation(S::DesktopLocation));
    add("Downloads", "download", S::writableLocation(S::DownloadLocation));
    add("Dokumente", "file-document", S::writableLocation(S::DocumentsLocation));
    add("Bilder", "image", S::writableLocation(S::PicturesLocation));
    add("Musik", "music-note", S::writableLocation(S::MusicLocation));
    add("Videos", "movie-open", S::writableLocation(S::MoviesLocation));
    add("Persönlicher Ordner", "account", QDir::homePath());
    const QStorageInfo r = QStorageInfo::root();
    add("Rechner", "harddisk", "/", zahl(r.bytesAvailable()) + " frei", r.bytesTotal() ? 1. - double(r.bytesAvailable()) / r.bytesTotal() : -1);
    return l;
}

QVariantMap Ordner::nimm(int i) const {
    if (i < 0 || i >= m_da.size()) return {};
    QVariantMap m;
    const auto r = roleNames();
    for (auto k = r.begin(); k != r.end(); ++k) m[k.value()] = data(index(i), k.key());
    return m;
}

QString Ordner::neuerOrdner() {
    QDir d(m_pfad);
    QString n = "Neuer Ordner";
    for (int i = 2; d.exists(n); ++i) n = QString("Neuer Ordner %1").arg(i);
    return d.mkdir(n) ? d.filePath(n) : QString();
}
bool Ordner::umbenennen(const QString &p, const QString &n) {
    const QString z = QFileInfo(p).dir().filePath(n);
    return !n.isEmpty() && !n.contains('/') && !QFileInfo::exists(z) && QFile::rename(p, z);
}
bool Ordner::papierkorb(const QString &p) { return QFile::moveToTrash(p); }
void Ordner::oeffne(const QString &p, const QString &art) {
    if (art == "film" || art == "musik") QProcess::startDetached(QCoreApplication::applicationFilePath(), {"player", p});
    else QDesktopServices::openUrl(QUrl::fromLocalFile(p));
}
