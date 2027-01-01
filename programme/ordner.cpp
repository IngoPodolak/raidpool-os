#include "ordner.h"
#include "dienst.h"
#include <QCollator>
#include <QDateTime>
#include <QDir>
#include <QJsonArray>
#include <QLocale>

enum { Name = Qt::UserRole + 1, Pfad, Art, Groesse, Zeit, IstOrdner, Gewaehlt, Dev, Ort, Schnitt };

QString Ordner::menge(double n) { return n < 0 ? QString() : QLocale(QLocale::German).formattedDataSize(qint64(n), n < 1024 ? 0 : 1, QLocale::DataSizeTraditionalFormat).replace("kB", "KB"); }
QString Ordner::wann(double t) {
    if (t <= 0) return {};
    const auto d = QDateTime::fromSecsSinceEpoch(qint64(t)), j = QDateTime::currentDateTime();
    const QString u = d.toString("HH:mm");
    if (d.date() == j.date()) return "Heute, " + u;
    if (d.date() == j.date().addDays(-1)) return "Gestern, " + u;
    return QLocale(QLocale::German).toString(d, "d. MMM yyyy, ") + u;
}

Ordner::Ordner(QObject *p) : QAbstractListModel(p) {
    m_ruhe.setSingleShot(true);
    m_ruhe.setInterval(150);
    m_tippen.setSingleShot(true);
    m_tippen.setInterval(350);
    m_takt.setInterval(8000);   // Ordner auf dem Server melden sich nicht von selbst
    m_takt.start();
    connect(&m_wache, &QFileSystemWatcher::directoryChanged, &m_ruhe, qOverload<>(&QTimer::start));
    connect(&m_ruhe, &QTimer::timeout, this, [this] { lies(true); });
    connect(&m_takt, &QTimer::timeout, this, [this] { if (m_aktiv && !lokal() && m_root != "papierkorb" && m_suche.isEmpty() && !m_laedt) lies(true); });
    connect(&m_tippen, &QTimer::timeout, this, [this] { lies(false); });
    connect(Dienst::ich(), &Dienst::dateienNeu, this, [this] { if (m_suche.isEmpty()) m_ruhe.start(); });
    connect(Dienst::ich(), &Dienst::ablageNeu, this, [this] { if (!m_da.isEmpty()) emit dataChanged(index(0), index(m_da.size() - 1), {Schnitt}); });
}

QHash<int, QByteArray> Ordner::roleNames() const {
    return {{Name, "name"}, {Pfad, "pfad"}, {Art, "art"}, {Groesse, "groesse"}, {Zeit, "zeit"}, {IstOrdner, "ordner"}, {Gewaehlt, "an"}, {Dev, "dev"}, {Ort, "ort"}, {Schnitt, "schnitt"}};
}
QVariant Ordner::data(const QModelIndex &i, int r) const {
    if (!i.isValid() || i.row() >= m_da.size()) return {};
    const Datei &d = m_da[i.row()];
    switch (r) {
    case Name: return d.name;
    case Pfad: return d.pfad;
    case Art: return d.art;
    case Groesse: return d.ordner && d.groesse <= 0 ? QString() : menge(d.groesse);
    case Zeit: return wann(d.zeit);
    case IstOrdner: return d.ordner;
    case Gewaehlt: return m_wahl.contains(d.pfad);
    case Dev: return d.dev;
    case Ort: return d.ort;
    case Schnitt: return Dienst::ich()->property("geschnitten").toStringList().contains(m_root + "/" + d.pfad);
    }
    return {};
}

void Ordner::geh(const QString &root, const QString &pfad, const QString &wahl) {
    m_ziel = wahl;
    if (root != m_root || pfad != m_pfad) {
        m_root = root;
        m_pfad = pfad;
        m_wahl.clear();
        m_zeiger = m_anker = -1;
        m_alle.clear();
        m_echt.clear();
        if (!m_suche.isEmpty()) { m_suche.clear(); emit sucheNeu(); }
        emit ortNeu();
        emit wahlNeu();
    }
    lies(false);
}

void Ordner::setAktiv(bool a) { if (a != m_aktiv) { m_aktiv = a; emit aktivNeu(); if (a) m_ruhe.start(); } }
void Ordner::setSuche(const QString &s) {
    if (s == m_suche) return;
    m_suche = s;
    emit sucheNeu();
    m_wahl.clear();
    wahlGeaendert();
    if (s.size() < 2) { ++m_lauf; m_tippen.stop(); lies(true); } else m_tippen.start();
}
void Ordner::setNach(const QString &n) { if (n != m_nach) { m_nach = n; ordne(); emit ordnungNeu(); } }
void Ordner::setAb(bool a) { if (a != m_ab) { m_ab = a; ordne(); emit ordnungNeu(); } }
void Ordner::setVersteckte(bool v) { if (v != m_versteckte) { m_versteckte = v; emit ordnungNeu(); if (!m_root.isEmpty()) lies(true); } }

static QString art(const QJsonObject &x) {
    const QString k = x["kind"].toString();
    return x["dir"].toBool() ? "folder" : k.isEmpty() ? "file" : k;
}

void Ordner::lies(bool still) {
    if (m_root.isEmpty()) return;
    const int lauf = ++m_lauf;
    if (!still) { m_laedt = true; m_fehler.clear(); emit zustand(); }
    const bool suche = m_suche.size() >= 2, korb = m_root == "papierkorb";
    QVariantMap q{{"root", m_root}, {"path", m_pfad}};
    if (suche) q["q"] = m_suche;
    if (m_versteckte) q["hidden"] = 1;
    Dienst::ich()->hole(korb ? "x/papierkorb" : suche ? "search" : "list", korb ? QVariantMap() : q, [this, lauf, suche, korb](const QJsonObject &o, const QString &e) {
        if (lauf != m_lauf) return;
        m_laedt = false;
        m_fehler = e;
        m_schreibbar = !suche && !korb && o["writable"].toBool();
        QList<Datei> l;
        for (const auto &v : o[korb ? "items" : suche ? "results" : "items"].toArray()) {
            const auto x = v.toObject();
            Datei d;
            d.name = x["name"].toString();
            d.ordner = x["dir"].toBool();
            d.art = art(x);
            d.groesse = x["size"].isDouble() ? qint64(x["size"].toDouble()) : -1;
            d.zeit = qint64(x[korb ? "t" : "mtime"].toDouble());
            d.versteckt = x["hidden"].toBool();
            d.dev = x["dev"].toString();
            if (korb) { d.wo = x["wo"].toString(); d.id = x["id"].toString(); d.pfad = d.wo + ":" + d.id; d.ort = x["orig"].toString(); }
            else if (suche) { d.pfad = x["path"].toString(); d.ort = d.pfad.section('/', 0, -2); }
            else d.pfad = m_pfad.isEmpty() ? d.name : m_pfad + "/" + d.name;
            l << d;
        }
        if (e.isEmpty() || !m_alle.isEmpty() || lauf == m_lauf) nimmListe(e.isEmpty() ? l : QList<Datei>());
        emit zustand();
        if (lokal() && m_echt.isEmpty()) wacheUeber();
    });
}

void Ordner::nimmListe(const QList<Datei> &l) {
    m_alle = l;
    ordne();
    if (!m_ziel.isEmpty()) {
        for (int i = 0; i < m_da.size(); ++i) if (m_da[i].name == m_ziel) { m_ziel.clear(); waehle(i); emit sprung(i); break; }
    }
}

void Ordner::ordne() {
    QList<Datei> neu;
    for (const Datei &d : std::as_const(m_alle)) if ((m_versteckte || !d.versteckt) && (m_suche.size() != 1 || d.name.contains(m_suche, Qt::CaseInsensitive))) neu << d;
    QCollator c(QLocale::German);
    c.setNumericMode(true);
    c.setCaseSensitivity(Qt::CaseInsensitive);
    std::stable_sort(neu.begin(), neu.end(), [&](const Datei &a, const Datei &b) {
        if (a.ordner != b.ordner) return a.ordner;
        int v = 0;
        if (m_nach == "zeit") v = a.zeit < b.zeit ? 1 : a.zeit > b.zeit ? -1 : 0;   // neueste zuerst
        else if (m_nach == "groesse") v = a.groesse < b.groesse ? 1 : a.groesse > b.groesse ? -1 : 0;
        else if (m_nach == "art") v = QString::compare(a.name.section('.', -1), b.name.section('.', -1), Qt::CaseInsensitive);
        if (!v) return m_nach == "name" && m_ab ? c.compare(a.name, b.name) > 0 : c.compare(a.name, b.name) < 0;
        return m_ab ? v > 0 : v < 0;
    });
    const QString z = m_zeiger >= 0 && m_zeiger < m_da.size() ? m_da[m_zeiger].pfad : QString();
    // Gleiche Reihenfolge: nur Werte auffrischen, dann flackert nichts und die Liste bleibt stehen
    bool gleich = neu.size() == m_da.size();
    for (int i = 0; gleich && i < neu.size(); ++i) gleich = neu[i].pfad == m_da[i].pfad;
    if (gleich) {
        m_da = neu;
        if (!m_da.isEmpty()) emit dataChanged(index(0), index(m_da.size() - 1));
    } else {
        // Einzelne neue oder verschwundene Dateien gleiten an ihren Platz, größere Umbauten ersetzen alles
        QSet<QString> alt, da;
        for (const Datei &d : std::as_const(m_da)) alt << d.pfad;
        for (const Datei &d : std::as_const(neu)) da << d.pfad;
        QStringList a, b;
        for (const Datei &d : std::as_const(m_da)) if (da.contains(d.pfad)) a << d.pfad;
        for (const Datei &d : std::as_const(neu)) if (alt.contains(d.pfad)) b << d.pfad;
        if (a == b && !a.isEmpty() && std::abs(neu.size() - m_da.size()) < 200) {
            for (int i = m_da.size() - 1; i >= 0; --i) if (!da.contains(m_da[i].pfad)) { beginRemoveRows({}, i, i); m_da.removeAt(i); endRemoveRows(); }
            for (int i = 0; i < neu.size(); ++i) if (!alt.contains(neu[i].pfad)) { beginInsertRows({}, i, i); m_da.insert(i, neu[i]); endInsertRows(); }
            m_da = neu;
            if (!m_da.isEmpty()) emit dataChanged(index(0), index(m_da.size() - 1));
        } else { beginResetModel(); m_da = neu; endResetModel(); }
        m_wahl.intersect(da);
    }
    m_zeiger = m_anker = -1;
    for (int i = 0; !z.isEmpty() && i < m_da.size(); ++i) if (m_da[i].pfad == z) m_zeiger = m_anker = i;
    emit inhaltNeu();
    emit wahlNeu();
}

void Ordner::wacheUeber() {
    const int lauf = m_lauf;
    Dienst::ich()->hole("x/echt", {{"root", m_root}, {"path", m_pfad}}, [this, lauf](const QJsonObject &o, const QString &) {
        if (lauf != m_lauf) return;
        m_echt = o["pfad"].toString();
        if (!m_wache.directories().isEmpty()) m_wache.removePaths(m_wache.directories());
        if (!m_echt.isEmpty()) m_wache.addPath(m_echt);
        emit zustand();
    });
}

// ---------- Auswahl
void Ordner::wahlGeaendert() { if (!m_da.isEmpty()) emit dataChanged(index(0), index(m_da.size() - 1), {Gewaehlt}); emit wahlNeu(); }
void Ordner::waehle(int i, bool strg, bool umschalt) {
    if (i < 0 || i >= m_da.size()) return;
    if (umschalt) {
        const int a = m_anker < 0 ? i : m_anker;
        if (!strg) m_wahl.clear();
        for (int k = std::min(a, i); k <= std::max(a, i); ++k) m_wahl << m_da[k].pfad;
        m_anker = a;
    } else {
        if (strg) { if (!m_wahl.remove(m_da[i].pfad)) m_wahl << m_da[i].pfad; }
        else m_wahl = {m_da[i].pfad};
        m_anker = i;
    }
    m_zeiger = i;
    wahlGeaendert();
}
void Ordner::alle() { for (const Datei &d : std::as_const(m_da)) m_wahl << d.pfad; wahlGeaendert(); }
void Ordner::keine() { if (m_wahl.isEmpty()) return; m_wahl.clear(); wahlGeaendert(); }
void Ordner::umkehren() { QSet<QString> n; for (const Datei &d : std::as_const(m_da)) if (!m_wahl.contains(d.pfad)) n << d.pfad; m_wahl = n; wahlGeaendert(); }
void Ordner::mehrere(const QVariantList &l, bool dazu) {
    QSet<QString> n = dazu ? m_wahl : QSet<QString>();
    for (const auto &x : l) if (x.toInt() >= 0 && x.toInt() < m_da.size()) n << m_da[x.toInt()].pfad;
    if (n != m_wahl) { m_wahl = n; wahlGeaendert(); }
}
int Ordner::finde(const QString &t) const {
    const int n = m_da.size(), ab = t.size() == 1 ? m_zeiger + 1 : std::max(0, m_zeiger);
    for (int k = 0; k < n; ++k) { const int i = (ab + k) % n; if (m_da[i].name.startsWith(t, Qt::CaseInsensitive)) return i; }
    return -1;
}
QVariantMap Ordner::nimm(int i) const {
    if (i < 0 || i >= m_da.size()) return {};
    const Datei &d = m_da[i];
    return {{"root", m_root}, {"path", d.pfad}, {"name", d.name}, {"art", d.art}, {"ordner", d.ordner}, {"groesse", double(d.groesse)}, {"zeit", double(d.zeit)}, {"dev", d.dev}, {"wo", d.wo}, {"id", d.id}, {"ort", d.ort},
            {"echt", m_echt.isEmpty() ? QString() : m_suche.size() >= 2 ? QDir(m_echt).filePath(m_pfad.isEmpty() ? d.pfad : d.pfad.mid(m_pfad.size() + 1)) : QDir(m_echt).filePath(d.name)}};
}
QVariantList Ordner::auswahl() const { QVariantList l; for (int i = 0; i < m_da.size(); ++i) if (m_wahl.contains(m_da[i].pfad)) l << nimm(i); return l; }
QVariantList Ordner::vonArt(const QString &a) const { QVariantList l; for (int i = 0; i < m_da.size(); ++i) if (m_da[i].art == a) l << nimm(i); return l; }
QString Ordner::summe() const {
    qint64 s = 0;
    int o = 0;
    for (const Datei &d : m_da) if (m_wahl.contains(d.pfad)) { if (d.ordner) ++o; else s += std::max<qint64>(0, d.groesse); }
    return o == m_wahl.size() ? QString() : menge(s);
}
