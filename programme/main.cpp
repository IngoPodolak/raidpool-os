// Programme von RAIDPool OS: eigenständig, ohne Browser und ohne Server
#include "bilder.h"
#include "dienst.h"
#include "ecken.h"
#include "eltern.h"
#include "film.h"
#include "neben.h"
#include "ordner.h"
#include <QElapsedTimer>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlExpression>
#include <QTimer>
#include <QQuickWindow>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QUrl>
#include <csignal>
#include <unistd.h>

int main(int argc, char **argv) {
    QElapsedTimer uhr;
    uhr.start();
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);   // das Videobild braucht dieselbe Technik
    QQuickWindow::setDefaultAlphaBuffer(true);
    QGuiApplication app(argc, argv);
    const QStringList a = app.arguments();
    const bool wahl = a.value(1) == "wahl";
    struct Programm { const char *art, *name, *id, *qml; };
    static const Programm alle[] = {{"dateien", "Dateien", "raidpool-dateien", "Dateien"}, {"player", "Player", "raidpool-player", "Player"}, {"dokument", "Dokumente", "raidpool-dokumente", "Dokument"}, {"wahl", "Dateien", "raidpool-wahl", "Dateien"}, {"fotos", "Fotos", "raidpool-fotos", "Fotos"}, {"medien", "Medien", "raidpool-medien", "Medien"}, {"markt", "Marktplatz", "raidpool-markt", "Markt"}, {"maschinen", "Maschinen", "raidpool-maschinen", "Maschinen"}, {"einstellungen", "Einstellungen", "raidpool-einstellungen", "Einstellungen"}, {"youtube", "YouTube", "raidpool-youtube", "YouTube"}, {"kalender", "Kalender", "raidpool-kalender", "Kalender"}, {"mail", "Mail", "raidpool-mail", "Mail"}, {"papiere", "Dokumente", "raidpool-papiere", "Papiere"}, {"speicher", "Speicher", "raidpool-speicher", "Speicher"}, {"auslastung", "Auslastung", "raidpool-auslastung", "Auslastung"}, {"sicherung", "Sicherung", "raidpool-sicherung", "Sicherung"}};
    const Programm *p = alle;
    for (const Programm &x : alle) if (a.value(1) == x.art) p = &x;
    app.setApplicationDisplayName(p->name);
    app.setDesktopFileName(p->id);
    app.setFont(QFont("Roboto"));
    qmlRegisterType<Film>("RAIDPool", 1, 0, "Film");
    qmlRegisterType<Ordner>("RAIDPool", 1, 0, "Ordner");
    qmlRegisterType<Ecken>("RAIDPool", 1, 0, "Ecken");
    qmlRegisterType<Loch>("RAIDPool", 1, 0, "Loch");
    qmlRegisterType<Nebenbild>("RAIDPool", 1, 0, "Nebenbild");
    qmlRegisterType<Reihen>("RAIDPool", 1, 0, "Reihen");
    QQmlApplicationEngine e;
    e.addImageProvider("mdi", new Zeichen);
    e.rootContext()->setContextProperty("dienst", Dienst::ich());
    QQmlEngine::setObjectOwnership(Dienst::ich(), QQmlEngine::CppOwnership);
    // Dateidialog für andere Programme: Der Auftrag kommt von portal.py, die Antwort geht als JSON auf die Ausgabe
    const QVariantMap auftrag = wahl ? QJsonDocument::fromJson(qgetenv("RAIDPOOL_WAHL")).object().toVariantMap() : QVariantMap();
    e.rootContext()->setContextProperty("gesucht", auftrag);   // leer: ganz normales Fenster
    e.rootContext()->setContextProperty("downloads", QStandardPaths::writableLocation(QStandardPaths::DownloadLocation));
    e.rootContext()->setContextProperty("filme", QStandardPaths::writableLocation(QStandardPaths::MoviesLocation));
    e.rootContext()->setContextProperty("start", [&] { QStringList l; for (int i = 2; i < a.size(); ++i) if (!a[i].startsWith("--")) l << (a[i].startsWith("file://") ? QUrl(a[i]).toLocalFile() : a[i]); return l.value(0); }());
    e.rootContext()->setContextProperty("mitgegeben", [&] { for (const QString &x : a) if (x.startsWith("--liste=")) { QFile f(x.mid(8)); if (f.open(QFile::ReadOnly)) { const auto d = QJsonDocument::fromJson(f.readAll()).object().toVariantMap(); f.remove(); return d; } } return QVariantMap(); }());   // mehrere Videos auf einmal
    e.load(QUrl(QString("qrc:/qml/%1.qml").arg(p->qml)));
    if (e.rootObjects().isEmpty()) return 1;
    if (wahl) {
        auto *w = qobject_cast<QQuickWindow *>(e.rootObjects().first());
        QTimer::singleShot(0, w, [w, auftrag] { gehoertZu(w, auftrag["eltern"].toString()); });
        QObject::connect(&app, &QGuiApplication::aboutToQuit, loeseVon);
        // Das rufende Programm zieht seine Frage zurück: geordnet gehen, siehe loeseVon
        static int rohr[2];
        if (!pipe(rohr)) {
            auto *n = new QSocketNotifier(rohr[0], QSocketNotifier::Read, &app);
            QObject::connect(n, &QSocketNotifier::activated, &app, [n] { n->setEnabled(false); loeseVon(); QCoreApplication::exit(0); });
            signal(SIGTERM, [](int) { if (write(rohr[1], "x", 1) < 0) _exit(1); });
        }
    }
    // Nur für Tests: Anweisungen aus einer Datei ausführen und das Ergebnis danebenlegen
    if (const QString f = qEnvironmentVariable("RAIDPOOL_PROBE"); !f.isEmpty()) {
        auto *t = new QTimer(&app);
        QObject::connect(t, &QTimer::timeout, &app, [f, &e] {
            QFile q(f);
            if (!q.open(QFile::ReadOnly)) return;
            const QString c = QString::fromUtf8(q.readAll());
            q.remove();
            auto *w = e.rootObjects().first();
            QQmlExpression x(qmlContext(w), w, c);
            const QVariant r = x.evaluate();
            QFile o(f + ".aus.neu");
            if (o.open(QFile::WriteOnly)) o.write((x.hasError() ? "FEHLER " + x.error().toString() : r.toString()).toUtf8());
            o.close();
            QFile::rename(f + ".aus.neu", f + ".aus");
        });
        t->start(60);
    }
    if (qEnvironmentVariableIsSet("RAIDPOOL_MESSEN")) {
        auto *w = qobject_cast<QQuickWindow *>(e.rootObjects().first());
        QObject::connect(w, &QQuickWindow::frameSwapped, &app, [&uhr] { static bool da = false; if (!da) { da = true; fprintf(stderr, "erstes Bild nach %lld ms\n", uhr.elapsed()); } });
        if (auto *f = w->findChild<Film *>()) QObject::connect(f, &Film::bereitChanged, &app, [&uhr, f] { static bool da = false; if (!da) { da = true; fprintf(stderr, "Video laeuft nach %lld ms  %s\n", uhr.elapsed(), qPrintable(f->property("technik").toString())); } });
    }
    return app.exec();
}
