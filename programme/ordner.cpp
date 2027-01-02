#include "ordner.h"
#include "dienst.h"
#include <QCollator>
#include <QDateTime>
#include <QDir>
#include <QJsonArray>
#include <QLocale>
#include <malloc.h>

enum { Name = Qt::UserRole + 1, Pfad, Art, Groesse, Zeit, IstOrdner, Gewaehlt, Dev, Ort, Schnitt, Werte, Gruppe, Anzeige, Marke, Begleit, Offen, Fund, Fern };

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
    m_nachholen.setSingleShot(true);
    m_nachholen.setInterval(3000);
    connect(&m_nachholen, &QTimer::timeout, this, [this] { if (m_aktiv) m_sammlung.isEmpty() && m_root != "fotos" ? holeMehr() : lies(true); });
    connect(&m_tippen, &QTimer::timeout, this, [this] { lies(false); });
    connect(Dienst::ich(), &Dienst::dateienNeu, this, [this] { if (m_suche.isEmpty()) m_ruhe.start(); });
    connect(Dienst::ich(), &Dienst::ablageNeu, this, [this] { if (!m_da.isEmpty()) emit dataChanged(index(0), index(m_da.size() - 1), {Schnitt}); });
}

QHash<int, QByteArray> Ordner::roleNames() const {
    return {{Name, "name"}, {Pfad, "pfad"}, {Art, "art"}, {Groesse, "groesse"}, {Zeit, "zeit"}, {IstOrdner, "ordner"}, {Gewaehlt, "an"}, {Dev, "dev"}, {Ort, "ort"}, {Schnitt, "schnitt"}, {Werte, "werte"}, {Gruppe, "gruppe"}, {Anzeige, "anzeige"}, {Marke, "marke"}, {Begleit, "begleit"}, {Offen, "offen"}, {Fund, "fund"}, {Fern, "fern"}};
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
    case Werte: { QStringList l; for (const QString &k : m_spalten) l << wert(d, k); return l; }
    case Gruppe: return d.gruppe;
    case Anzeige: { const int p = d.name.lastIndexOf('.'); return m_endungen || d.ordner || p < 1 ? d.name : d.name.left(p); }
    case Marke: return d.marke;
    case Begleit: return !d.zu.isEmpty();
    case Offen: return m_dazu.contains(d.pfad) && m_nurHaupt == m_klapp.contains(d.pfad);
    case Fund: return d.mehr["snippet"].toString().simplified().remove("[[").remove("]]");
    case Fern: return d.mehr["online"].toBool() ? "online" : d.mehr["loc"].toObject()["s"].toString();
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
        m_stand.clear();
        m_echt.clear();
        if (!m_da.isEmpty()) { beginResetModel(); m_da.clear(); m_koepfe.clear(); endResetModel(); emit inhaltNeu(); }
        m_mehr.clear();
        m_klapp.clear();
        m_dazu.clear();
        m_filter.clear();
        m_lib.clear();
        m_wolke.clear();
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
void Ordner::setNach(const QString &n) { if (n != m_nach) { m_nach = n; ordne(); emit ordnungNeu(); if (!m_root.isEmpty()) holeMehr(); } }
void Ordner::setAb(bool a) { if (a != m_ab) { m_ab = a; ordne(); emit ordnungNeu(); } }
void Ordner::setVersteckte(bool v) { if (v != m_versteckte) { m_versteckte = v; emit ordnungNeu(); if (!m_root.isEmpty()) lies(true); } }

void Ordner::setMuster(const QStringList &m) {
    if (m == m_muster) return;
    m_muster = m;
    m_regeln.clear();
    for (const QString &x : m) m_regeln << QRegularExpression(QRegularExpression::wildcardToRegularExpression(x), QRegularExpression::CaseInsensitiveOption);
    emit ordnungNeu();
    ordne();
}
void Ordner::setGruppe(const QString &g) { if (g != m_gruppe) { m_gruppe = g; emit ordnungNeu(); ordne(); } }
void Ordner::setEndungen(bool e) { if (e != m_endungen) { m_endungen = e; emit ordnungNeu(); if (!m_da.isEmpty()) emit dataChanged(index(0), index(m_da.size() - 1), {Anzeige}); } }
void Ordner::setSpalten(const QStringList &s) {
    if (s == m_spalten) return;
    m_spalten = s;
    emit spaltenNeu();
    if (!m_da.isEmpty()) emit dataChanged(index(0), index(m_da.size() - 1), {Werte});
    if (!m_root.isEmpty()) holeMehr();
}
void Ordner::setSammlung(const QString &s) {
    if (s == m_sammlung) return;
    m_sammlung = s;
    m_wahl.clear();
    m_alle.clear();
    emit sammlungNeu();
    emit wahlNeu();
    if (!m_root.isEmpty()) lies(false);
}

void Ordner::setTief(bool t) { if (t == m_tief) return; m_tief = t; emit sammlungNeu(); if (!m_sammlung.isEmpty() && !m_root.isEmpty()) { m_alle.clear(); lies(false); } }

void Ordner::setNurHaupt(bool n) { if (n == m_nurHaupt) return; m_nurHaupt = n; m_klapp.clear(); emit ordnungNeu(); ordne(); }
void Ordner::setFilter(const QVariantMap &f) { if (f == m_filter) return; m_filter = f; emit ordnungNeu(); ordne(); }
void Ordner::klappe(const QString &p) { if (!m_klapp.remove(p)) m_klapp << p; ordne(); }

// ---------- Begleitdateien: RAW zum Bild, Untertitel und Vorschaubild zum Video, Live-Foto, Angaben der Kamera
static QString stamm(const QString &p) { const int i = p.lastIndexOf('.'); return (i > p.lastIndexOf('/') ? p.left(i) : p).toLower(); }
void Ordner::paare(QList<Datei> &l) {
    static const auto menge = [](const char *t) { const auto x = QString(t).split(' '); return QSet<QString>(x.begin(), x.end()); };
    static const QSet<QString> raw = menge("cr2 cr3 crw nef nrw arw srf sr2 dng orf rw2 raf pef srw 3fr erf kdc mrw x3f iiq rwl mef mos"), bild = menge("jpg jpeg heic heif png tif tiff webp"),
        film = menge("mp4 mov m4v mkv avi mts m2ts wmv webm 3gp mpg mpeg ts flv insv 360"), neben = menge("xmp lrf lrv thm srt aae json pp3 dop on1 nfo ass vtt sub idx info ini txt xml dat mpl cpi ctg bdm sup");
    static const QRegularExpression plakat("[-.](poster|fanart|thumb|landscape|banner|clearlogo|clearart|disc|logo|backdrop)$");
    m_dazu.clear();
    if (m_root == "papierkorb" || m_root == "fotos" || m_nach == "art" || m_nach == "endung" || m_gruppe == "art") return;
    const int n = l.size();
    QList<int> zu(n, -1);
    QStringList st(n), en(n);
    QHash<QString, int> bilder, filme, koepfe, ganz;
    for (int i = 0; i < n; ++i) if (!l[i].ordner) { st[i] = stamm(l[i].pfad); en[i] = l[i].name.section('.', -1).toLower(); if (bild.contains(en[i])) bilder[st[i]] = i; }
    QSet<int> hatRaw, kopf;
    auto dran = [&](int k, int i, const QString &m) { zu[i] = k; l[i].marke = m; kopf << k; };
    for (int i = 0; i < n; ++i) if (raw.contains(en[i])) if (const auto b = bilder.constFind(st[i]); b != bilder.cend() && !hatRaw.contains(*b)) { hatRaw << *b; dran(*b, i, "RAW"); }
    for (int i = 0; i < n; ++i) if (zu[i] < 0 && film.contains(en[i])) filme[st[i]] = i;
    for (auto f = filme.cbegin(); f != filme.cend(); ++f) {
        const int b = bilder.value(f.key(), -1), v = f.value();
        if (b < 0 || zu[b] >= 0) continue;
        if ((en[v] == "mov" || en[v] == "mp4") && l[v].groesse < 25000000 && (en[b].startsWith("hei") || en[b].startsWith("jp"))) dran(b, v, "LIVE");   // kurzer Film zum Foto
        else { for (int i = 0; i < n; ++i) if (zu[i] == b) zu[i] = v; kopf.remove(b); dran(v, b, "BILD"); }
    }
    for (int i = 0; i < n; ++i) if (zu[i] < 0 && !en[i].isEmpty() && (bild.contains(en[i]) || film.contains(en[i]) || raw.contains(en[i]))) { koepfe[st[i]] = i; ganz[l[i].pfad.toLower()] = i; }
    if (koepfe.isEmpty()) return;
    for (int i = 0; i < n; ++i) if (zu[i] < 0 && !kopf.contains(i) && bild.contains(en[i])) if (const auto m = plakat.match(st[i]); m.hasMatch()) if (const int h = koepfe.value(st[i].left(m.capturedStart()), -1); h >= 0 && h != i && film.contains(en[h])) { koepfe.remove(st[i]); dran(h, i, "BILD"); }
    for (int i = 0; i < n; ++i) if (zu[i] < 0 && !kopf.contains(i) && neben.contains(en[i])) {
        QString k = l[i].pfad.toLower();
        int h = -1;
        for (int z = 0; z < 3 && h < 0; ++z) { const QString s = stamm(k); if (s == k) break; k = s; h = koepfe.value(k, ganz.value(k, -1)); }
        if (h < 0) {   // GoPro: GL010001.LRV gehört zu GX010001.MP4
            static const QRegularExpression go("^g[lxh]\\d{6}$");
            const int b = st[i].lastIndexOf('/') + 1;
            if (const QString nm = st[i].mid(b); go.match(nm).hasMatch()) h = koepfe.value(st[i].left(b) + "gx" + nm.mid(2), koepfe.value(st[i].left(b) + "gh" + nm.mid(2), -1));
        }
        if (h >= 0 && h != i) dran(h, i, en[i].toUpper());
    }
    for (int i = 0; i < n; ++i) if (zu[i] >= 0) { l[i].zu = l[zu[i]].pfad; l[i].gruppe = l[zu[i]].gruppe; m_dazu[l[i].zu] << l[i]; }
    if (m_dazu.isEmpty()) return;
    QList<Datei> neu;
    const bool immer = !m_sammlung.isEmpty();
    for (Datei &d : l) {
        if (!d.zu.isEmpty()) continue;
        const auto k = m_dazu.constFind(d.pfad);
        if (k == m_dazu.cend()) { neu << d; continue; }
        d.marke = "+" + (k->size() == 1 ? k->first().marke : QString::number(k->size()));
        neu << d;
        if (!immer && m_nurHaupt == m_klapp.contains(d.pfad)) neu << *k;
    }
    l = neu;
}

// ---------- Spalten
QString Ordner::titel(const QString &k) {
    static const QHash<QString, QString> t{{"name", "Name"}, {"art", "Typ"}, {"endung", "Erweiterung"}, {"zeit", "Geändert"}, {"erstellt", "Erstellt"}, {"zugriff", "Letzter Zugriff"}, {"groesse", "Größe"}, {"aufnahme", "Aufgenommen"}, {"masse", "Abmessungen"}, {"laenge", "Länge"}, {"kamera", "Kamera"}, {"kopien", "Kopien"}, {"platten", "Platten"}};
    return t.value(k, k);
}
static QString endung(const Datei &d) { const int p = d.name.lastIndexOf('.'); return d.ordner || p < 1 ? QString() : d.name.mid(p + 1).toUpper(); }
static QString typ(const Datei &d) {
    static const QHash<QString, QString> t{{"folder", "Ordner"}, {"image", "Bild"}, {"video", "Video"}, {"audio", "Musik"}, {"pdf", "PDF"}, {"doc", "Dokument"}, {"archive", "Archiv"}, {"code", "Code"}};
    const QString e = endung(d);
    return d.ordner ? "Ordner" : t.contains(d.art) ? t[d.art] : e.isEmpty() || e.size() > 8 ? "Datei" : e + "-Datei";
}
static QString dauer(double s) {
    const int n = qRound(s), h = n / 3600;
    return n <= 0 ? QString() : h ? QString("%1:%2:%3").arg(h).arg(n / 60 % 60, 2, 10, QChar('0')).arg(n % 60, 2, 10, QChar('0')) : QString("%1:%2").arg(n / 60).arg(n % 60, 2, 10, QChar('0'));
}
QString Ordner::wert(const Datei &d, const QString &k) const {
    const QJsonObject &m = d.mehr;
    if (k == "art") return typ(d);
    if (k == "endung") return endung(d);
    if (k == "zeit") return wann(d.zeit);
    if (k == "erstellt") return wann(d.erstellt);
    if (k == "zugriff") return wann(d.zugriff);
    if (k == "groesse") return d.ordner ? m["dsize"].toDouble() > 0 ? menge(m["dsize"].toDouble()) : d.groesse > 0 ? menge(d.groesse) : QString() : menge(d.groesse);
    if (k == "aufnahme") return wann(m["taken"].toDouble());
    if (k == "masse") return m["w"].toInt() ? QString("%1 × %2").arg(m["w"].toInt()).arg(m["h"].toInt()) : QString();
    if (k == "laenge") return dauer(m["dur"].toDouble(m["duration"].toDouble()));
    if (k == "kamera") return m["camera"].toString();
    if (k == "kopien") return m["copies"].toVariant().toString();
    if (k == "platten") { QStringList l; for (const auto &x : m["disks"].toArray()) l << x.toString(); return l.join(", "); }
    return {};
}
double Ordner::zahl(const Datei &d, const QString &k) const {
    const QJsonObject &m = d.mehr;
    return k == "zeit" ? d.zeit : k == "erstellt" ? d.erstellt : k == "zugriff" ? d.zugriff : k == "groesse" ? std::max(double(d.groesse), m["dsize"].toDouble()) : k == "aufnahme" ? m["taken"].toDouble(d.zeit) : k == "masse" ? m["w"].toDouble() * m["h"].toDouble() : k == "laenge" ? m["dur"].toDouble(m["duration"].toDouble()) : k == "kopien" ? m["copies"].toVariant().toString().section(QChar(0x2013), 0, 0).toDouble() : 0;
}

// Aufnahmedatum, Ordnergrößen und so weiter kommen nach, die Liste wartet nicht darauf
void Ordner::holeMehr() {
    static const QStringList medien{"aufnahme", "masse", "laenge", "kamera"}, pool{"kopien", "platten"};
    const bool feld = m_root.startsWith("pool:") || m_root.startsWith("share:");
    QStringList w;
    for (const QString &k : m_spalten + QStringList{m_nach}) if (medien.contains(k)) { w << "media"; break; }
    for (const QString &k : m_spalten) if (feld && pool.contains(k)) { w << "copies"; break; }
    if (feld && m_spalten.contains("groesse")) w << "dirsize";
    if (w.isEmpty() || verstreut() || m_root == "fotos" || m_root == "papierkorb") return;
    const QString ort = m_root + "/" + m_pfad;
    Dienst::ich()->hole("x/merkmale", {{"root", m_root}, {"path", m_pfad}, {"want", w.join(',')}}, [this, ort](const QJsonObject &o, const QString &e) {
        if (!e.isEmpty() || ort != m_root + "/" + m_pfad || verstreut()) return;
        const auto l = o["items"].toObject();
        for (auto i = l.begin(); i != l.end(); ++i) m_mehr[i.key()] = i.value().toObject();
        bool neu = false;
        for (Datei &d : m_alle) if (const auto m = m_mehr.constFind(d.name); m != m_mehr.cend()) {
            auto x = d.mehr;
            for (auto i = m->begin(); i != m->end(); ++i) x[i.key()] = i.value();
            if (x != d.mehr) { d.mehr = x; neu = true; }
        }
        if (neu) ordne();
        if (o["pending"].toInt() > 0) m_nachholen.start();
    });
}

static QString art(const QJsonObject &x) {
    const QString k = x["kind"].toString();
    return x["dir"].toBool() ? "folder" : k.isEmpty() ? "file" : k;
}

void Ordner::lies(bool still) {
    if (m_root.isEmpty()) return;
    if (m_root == "start") { ++m_lauf; m_laedt = m_schreibbar = false; m_fehler.clear(); emit zustand(); return; }
    const int lauf = ++m_lauf;
    if (!still) { m_laedt = true; m_fehler.clear(); emit zustand(); }
    const bool suche = m_suche.size() >= 2 && m_root != "fotos", korb = m_root == "papierkorb";
    QVariantMap q{{"root", m_root}, {"path", m_pfad}};
    const bool fotos = m_root == "fotos", sammelt = fotos || !suche && !korb && !m_sammlung.isEmpty();
    if (suche) q["q"] = m_suche;
    if (fotos) q["stand"] = m_stand;   // unverändert: die Liste kommt nicht noch einmal
    if (sammelt) { q["recursive"] = m_tief ? 1 : 0; q["kinds"] = m_sammlung; }
    if (m_versteckte) q["hidden"] = 1;
    Dienst::ich()->hole(korb ? "x/papierkorb" : suche ? "search" : fotos ? "x/fotos" : sammelt ? lokal() ? "x/sammlung" : "media" : "list", korb ? QVariantMap() : q, [this, lauf, suche, korb, sammelt, fotos](const QJsonObject &o, const QString &e) {
        if (lauf != m_lauf) return;
        m_laedt = false;
        m_fehler = e.isEmpty() ? o["fehler"].toString() : e;
        m_schreibbar = !suche && !korb && !sammelt && o["writable"].toBool();
        if (fotos && o["gleich"].toBool()) { if (o["pending"].toInt() > 0) m_nachholen.start(); emit zustand(); return; }
        if (fotos) { m_stand = o["stand"].toString(); m_laedt = o["laedt"].toBool(); }
        if (!suche && !sammelt) { m_lib = o["lib"].toObject().toVariantMap(); m_wolke = o["mirror"].toObject()["id"].toVariant().toString(); }
        QList<Datei> l;
        for (const auto &v : o[korb ? "items" : suche ? "results" : "items"].toArray()) {
            const auto x = v.toObject();
            Datei d;
            d.name = x["name"].toString();
            d.ordner = x["dir"].toBool();
            d.art = art(x);
            d.groesse = x["size"].isDouble() ? qint64(x["size"].toDouble()) : -1;
            d.zeit = qint64(x[korb ? "t" : "mtime"].toDouble());
            d.erstellt = qint64(x["ctime"].toDouble());
            d.zugriff = qint64(x["atime"].toDouble());
            d.versteckt = x["hidden"].toBool();
            d.dev = x["dev"].toString();
            if (korb) { d.wo = x["wo"].toString(); d.id = x["id"].toString(); d.pfad = d.wo + ":" + d.id; d.ort = x["orig"].toString(); }
            else if (suche) { d.pfad = x["path"].toString(); d.ort = d.pfad.section('/', 0, -2); }
            else if (sammelt) {
                d.pfad = x["path"].toString();
                d.ort = (m_pfad.isEmpty() ? d.pfad : d.pfad.mid(m_pfad.size() + 1)).section('/', 0, -2);
                if (fotos) { d.wo = x["root"].toString(); d.id = x["imm"].toString(); d.ort.clear(); d.pfad = d.wo + "|" + d.pfad; }
                for (const char *k : {"taken", "w", "h", "camera", "duration", "fav", "echt", "hier", "immpfad"}) if (!x[k].isNull() && !x[k].isUndefined()) d.mehr[k] = x[k];
            } else d.pfad = m_pfad.isEmpty() ? d.name : m_pfad + "/" + d.name;
            if (!sammelt && !korb) {
                if (!suche) d.mehr = m_mehr.value(d.name);
                for (const char *k : {"online", "loc", "croot", "cpath", "thumb", "poster", "face", "cover", "count", "sub", "seen", "facets", "snippet", "hit", "doc", "label", "icon"}) if (!x[k].isNull() && !x[k].isUndefined()) d.mehr[k] = x[k];
            } else if (sammelt && !x["thumb"].isUndefined()) d.mehr["thumb"] = x["thumb"];
            l << d;
        }
        if (sammelt && o["pending"].toInt() > 0) m_nachholen.start();
        if (e.isEmpty() || !m_alle.isEmpty() || lauf == m_lauf) nimmListe(e.isEmpty() ? l : QList<Datei>());
        emit zustand();
        if (m_alle.size() > 5000) QTimer::singleShot(1500, this, [] { malloc_trim(0); });   // die gelesene Antwort war groß, der Platz soll zurück
        holeMehr();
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
    for (const Datei &d : std::as_const(m_alle)) if ((m_versteckte || !d.versteckt) && (m_suche.size() != 1 || d.name.contains(m_suche, Qt::CaseInsensitive)) && (d.ordner || m_regeln.isEmpty() || std::any_of(m_regeln.cbegin(), m_regeln.cend(), [&d](const auto &r) { return r.match(d.name).hasMatch(); }))) neu << d;
    if (!m_filter.isEmpty()) neu.removeIf([this](const Datei &d) {
        const auto f = d.mehr["facets"].toObject();
        for (auto i = m_filter.cbegin(); i != m_filter.cend(); ++i) { const auto w = i.value().toList(); if (w.isEmpty()) continue; const auto da = f[i.key()].toArray().toVariantList(); if (std::none_of(w.cbegin(), w.cend(), [&da](const QVariant &x) { return da.contains(x); })) return true; }
        return false;
    });
    for (Datei &d : neu) gruppiere(d);
    QCollator c(QLocale::German);
    c.setNumericMode(true);
    c.setCaseSensitivity(Qt::CaseInsensitive);
    const bool eigen = !m_lib.isEmpty() && m_nach == "name" && !m_ab && m_gruppe.isEmpty() && m_suche.isEmpty();   // die Mediathek hat ihre eigene Reihenfolge
    if (!eigen) {   // Schlüssel einmal je Datei rechnen, nicht bei jedem Vergleich
        const bool text = m_nach == "art" || m_nach == "endung" || m_nach == "kamera" || m_nach == "platten", zahlen = !text && m_nach != "name", gruppen = !m_gruppe.isEmpty(), nameAb = m_nach == "name" && m_ab;
        struct S { QCollatorSortKey name, wert; double zahl; int i; };
        std::vector<S> k;
        k.reserve(neu.size());
        const auto leer = c.sortKey(QString());
        for (int i = 0; i < neu.size(); ++i) k.push_back({c.sortKey(neu[i].name), text ? c.sortKey(wert(neu[i], m_nach)) : leer, zahlen ? zahl(neu[i], m_nach) : 0, i});
        std::stable_sort(k.begin(), k.end(), [&](const S &x, const S &y) {
            const Datei &a = neu[x.i], &b = neu[y.i];
            if (gruppen && a.gruppe != b.gruppe) return a.rang != b.rang ? a.rang < b.rang : c.compare(a.gruppe, b.gruppe) < 0;
            if (a.ordner != b.ordner) return a.ordner;
            const int v = text ? x.wert.compare(y.wert) : x.zahl < y.zahl ? 1 : x.zahl > y.zahl ? -1 : 0;   // Neuestes und Größtes zuerst
            if (!v) { const int n = x.name.compare(y.name); return nameAb ? n > 0 : n < 0; }
            return m_ab ? v > 0 : v < 0;
        });
        QList<Datei> fertig;
        fertig.reserve(neu.size());
        for (const S &x : k) fertig << std::move(neu[x.i]);
        neu = std::move(fertig);
    }
    paare(neu);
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
    m_koepfe.clear();
    for (int i = 0; i < m_da.size(); ++i) m_koepfe << (i ? m_koepfe.last() + (m_da[i].gruppe != m_da[i - 1].gruppe) : 1);
    emit inhaltNeu();
    emit wahlNeu();
}

// ---------- Gruppen
void Ordner::gruppiere(Datei &d) const {
    const QString &g = m_gruppe;
    d.rang = 0;
    d.gruppe.clear();
    if (g.isEmpty()) return;
    if (g == "art") { d.gruppe = typ(d); d.rang = d.ordner ? 0 : 1; }
    else if (g == "buchstabe") { const QChar z = d.name.normalized(QString::NormalizationForm_D).front().toUpper(); d.gruppe = z.isLetter() ? QString(z) : "#"; d.rang = z.isLetter() ? 1 : 0; }
    else if (g == "ordner") { d.gruppe = d.ort.isEmpty() ? "Dieser Ordner" : d.ort; d.rang = d.ort.isEmpty() ? 0 : 1; }
    else if (g == "groesse") {
        static const struct { double ab; const char *t; } l[] = {{1e9, "Über 1 GB"}, {1e8, "100 MB bis 1 GB"}, {1e6, "1 bis 100 MB"}, {1e5, "100 KB bis 1 MB"}, {0, "Unter 100 KB"}};
        if (d.ordner) { d.gruppe = "Ordner"; return; }
        for (int i = 0; i < 5; ++i) if (d.groesse >= l[i].ab || i == 4) { d.gruppe = l[i].t; d.rang = i + 1; break; }
    } else {
        const auto t = QDateTime::fromSecsSinceEpoch(qint64(g == "zeit" ? d.zeit : d.mehr["taken"].toDouble(d.zeit))).date(), h = QDate::currentDate();
        const QLocale de(QLocale::German);
        const qint64 n = t.daysTo(h);
        if (g == "jahr") { d.gruppe = QString::number(t.year()); d.rang = -t.year(); }
        else if (g == "tag") { d.gruppe = n == 0 ? "Heute" : n == 1 ? "Gestern" : de.toString(t, "dddd, d. MMMM yyyy"); d.rang = -double(t.toJulianDay()); }
        else if (g == "zeit" && n < 7) { d.gruppe = n <= 0 ? "Heute" : n == 1 ? "Gestern" : "Letzte 7 Tage"; d.rang = -1e9 + std::clamp<qint64>(n, 0, 2); }
        else { d.gruppe = de.toString(t, "MMMM yyyy"); d.rang = -(t.year() * 12 + t.month()); }
    }
    if (m_ab && (g == "jahr" || g == "tag" || g == "monat" || g == "zeit") && (m_nach == "zeit" || m_nach == "aufnahme")) d.rang = -d.rang;
}
int Ordner::koepfe(int i) const { return m_gruppe.isEmpty() || i < 0 || i >= m_koepfe.size() ? 0 : m_koepfe[i]; }
QVariantList Ordner::zwischen(double y1, double y2, double zeile, double kopf) const {
    QVariantList l;
    for (int i = std::max(0, int((y1 - (m_gruppe.isEmpty() ? 0 : m_koepfe.isEmpty() ? 0 : m_koepfe.last() * kopf)) / zeile)); i < m_da.size(); ++i) {
        const double y = i * zeile + koepfe(i) * kopf;
        if (y > y2) break;
        if (y + zeile > y1) l << i;
    }
    return l;
}

// ---------- Reihen
void Reihen::setOrdner(Ordner *o) {
    if (o == m_o) return;
    m_o = o;
    if (o) connect(o, &Ordner::inhaltNeu, this, &Reihen::baue);
    baue();
}
void Reihen::setBreit(int n) { n = std::max(1, n); if (n != m_n) { m_n = n; baue(); } }
void Reihen::baue() {
    QList<Zeile> z;
    const int n = m_o ? m_o->rowCount() : 0;
    for (int i = 0; i < n;) {
        int e = i;
        const QString g = m_o->bei(i).gruppe;
        while (e < n && m_o->bei(e).gruppe == g) ++e;
        if (!g.isEmpty()) z << Zeile{g, i, e - i};
        for (; i < e; i += m_n) z << Zeile{{}, i, std::min(m_n, e - i)};
        i = e;
    }
    if (z == m_z) { ++m_stand; emit neu(); return; }
    emit umbauVor();
    beginResetModel();
    m_z = z;
    m_k.clear();
    m_k.reserve(z.size() + 1);
    int k = 0;
    for (const Zeile &x : z) { m_k << k; k += !x.kopf.isEmpty(); }
    m_k << k;
    endResetModel();
    ++m_stand;
    emit neu();
    emit umbauNach();
}
QVariantMap Reihen::zeile(int i) const { return i < 0 || i >= m_z.size() ? QVariantMap() : QVariantMap{{"kopf", m_z[i].kopf}, {"ab", m_z[i].ab}, {"zahl", m_z[i].n}}; }
double Reihen::hoehe(int i, double zelle, double kopf) const { if (m_k.isEmpty()) return 0; i = std::clamp<int>(i, 0, m_k.size() - 1); return m_k[i] * kopf + (i - m_k[i]) * zelle; }
int Reihen::zeileBei(double y, double zelle, double kopf) const {
    int a = 0, b = m_z.size();
    while (b - a > 1) { const int m = (a + b) / 2; hoehe(m, zelle, kopf) <= y ? a = m : b = m; }
    return m_z.isEmpty() ? -1 : a;
}
QVariant Reihen::data(const QModelIndex &i, int r) const {
    if (!i.isValid() || i.row() >= m_z.size()) return {};
    const Zeile &z = m_z[i.row()];
    return r == Qt::UserRole + 1 ? QVariant(z.kopf) : r == Qt::UserRole + 2 ? QVariant(z.ab) : QVariant(z.n);
}
double Reihen::oben(int d, double zelle, double kopf) const {
    int a = 0, b = m_z.size();   // letzte Zeile, die nicht hinter dieser Datei anfängt. Die Überschrift hat dieselbe Nummer wie ihre erste Zeile
    while (b - a > 1) { const int m = (a + b) / 2; m_z[m].ab <= d ? a = m : b = m; }
    return m_z.isEmpty() ? 0 : hoehe(a, zelle, kopf);
}
int Reihen::beiHoehe(double y, double zelle, double kopf) const { const int i = zeileBei(y, zelle, kopf); return i < 0 ? -1 : m_z[i].ab; }
QVariantList Reihen::zwischen(double x1, double y1, double x2, double y2, double b, double zelle, double kopf) const {
    QVariantList l;
    double y = 0;
    for (const Zeile &z : m_z) {
        const double h = z.kopf.isEmpty() ? zelle : kopf;
        if (y > y2) break;
        if (z.kopf.isEmpty() && y + h > y1) for (int s = std::max(0, int(x1 / b)); s < z.n && s * b <= x2; ++s) l << z.ab + s;
        y += h;
    }
    return l;
}
int Reihen::nachbar(int d, int zeilen) const {
    QList<const Zeile *> l;
    int da = 0;
    for (const Zeile &z : m_z) if (z.kopf.isEmpty()) { if (d >= z.ab && d < z.ab + z.n) da = l.size(); l << &z; }
    if (l.isEmpty()) return -1;
    const Zeile &z = *l[std::clamp<int>(da + zeilen, 0, l.size() - 1)];
    return z.ab + std::min(d - l[da]->ab, z.n - 1);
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
QVariantMap Ordner::nimm(int i) const { return i < 0 || i >= m_da.size() ? QVariantMap() : karte(m_da[i]); }
QVariantMap Ordner::karte(const Datei &d) const {
    if (m_root == "fotos") return {{"root", d.wo}, {"path", d.pfad.section('|', 1)}, {"name", d.name}, {"art", d.art}, {"ordner", false}, {"groesse", double(d.groesse)}, {"zeit", double(d.zeit)}, {"aufnahme", d.mehr["taken"].toDouble(d.zeit)}, {"dev", d.dev}, {"imm", d.id}, {"fav", d.mehr["fav"].toBool()}, {"hier", d.mehr["hier"].toString()}, {"immpfad", d.mehr["immpfad"].toString()}, {"kamera", d.mehr["camera"].toString()}, {"masse", wert(d, "masse")}, {"dauer", dauer(d.mehr["duration"].toDouble())}, {"echt", d.mehr["echt"].toString()}};
    QVariantMap k{{"root", m_root}, {"path", d.pfad}, {"name", d.name}, {"art", d.art}, {"ordner", d.ordner}, {"groesse", double(d.groesse)}, {"zeit", double(d.zeit)}, {"dev", d.dev}, {"wo", d.wo}, {"id", d.id}, {"ort", d.ort}, {"marke", d.marke}, {"zu", d.zu}, {"dauer", dauer(d.mehr["dur"].toDouble(d.mehr["duration"].toDouble()))},
            {"w", d.mehr["w"].toInt()}, {"echt", m_echt.isEmpty() ? QString() : verstreut() ? QDir(m_echt).filePath(m_pfad.isEmpty() ? d.pfad : d.pfad.mid(m_pfad.size() + 1)) : QDir(m_echt).filePath(d.name)}};
    for (const char *n : {"online", "croot", "cpath", "thumb", "poster", "face", "cover", "count", "sub", "seen", "doc", "snippet"}) if (d.mehr.contains(n)) k[n] = d.mehr[n].toVariant();
    if (const auto l = d.mehr["loc"].toObject(); !l.isEmpty()) k["fest"] = l["s"].toString() == "pin";
    if (const auto x = m_dazu.constFind(d.pfad); x != m_dazu.cend()) for (const Datei &e : *x) if (e.marke == "RAW") k["raw"] = e.pfad;
    return k;
}
QVariantList Ordner::auswahl() const { QVariantList l; for (int i = 0; i < m_da.size(); ++i) if (m_wahl.contains(m_da[i].pfad)) l << nimm(i); return l; }
QVariantList Ordner::begleiter(const QString &p) const { QVariantList l; for (const Datei &d : m_dazu.value(p)) l << karte(d); return l; }
QVariantList Ordner::mitBegleitern() const {
    QVariantList l;
    for (const Datei &d : m_da) {
        if (!m_wahl.contains(d.pfad)) continue;
        l << karte(d);
        if (m_dazu.contains(d.pfad) && m_nurHaupt != m_klapp.contains(d.pfad)) l << begleiter(d.pfad);   // eingeklappt
    }
    return l;
}
void Ordner::ganzeGruppe(const QString &g) {
    QSet<QString> x;
    for (const Datei &d : std::as_const(m_da)) if (d.gruppe == g) x << d.pfad;
    m_wahl.contains(x) ? void(m_wahl.subtract(x)) : void(m_wahl.unite(x));
    wahlGeaendert();
}
QVariantList Ordner::vonArt(const QString &a) const { const QStringList arten = a.split(','); QVariantList l; for (int i = 0; i < m_da.size(); ++i) if (m_da[i].zu.isEmpty() && arten.contains(m_da[i].art)) l << nimm(i); return l; }
QVariantList Ordner::jahre() const {
    QVariantList l;
    int j = -1;
    for (int i = 0; i < m_da.size(); ++i) if (const int n = QDateTime::fromSecsSinceEpoch(qint64(m_da[i].mehr["taken"].toDouble(m_da[i].zeit))).date().year(); n != j) l << QVariantMap{{"jahr", j = n}, {"i", i}};
    return l;
}
QString Ordner::summe() const {
    qint64 s = 0;
    int o = 0;
    for (const Datei &d : m_da) if (m_wahl.contains(d.pfad)) { if (d.ordner) ++o; else s += std::max<qint64>(0, d.groesse); }
    return o == m_wahl.size() ? QString() : menge(s);
}
