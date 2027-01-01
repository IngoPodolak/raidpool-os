// Programme von RAIDPool OS: eigenständig, ohne Browser und ohne Server
#include "bilder.h"
#include "dienst.h"
#include "eltern.h"
#include "film.h"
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
#include <QStandardPaths>
#include <QUrl>

int main(int argc, char **argv) {
    QElapsedTimer uhr;
    uhr.start();
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);   // das Videobild braucht dieselbe Technik
    QQuickWindow::setDefaultAlphaBuffer(true);
    QGuiApplication app(argc, argv);
    const QStringList a = app.arguments();
    const bool player = a.value(1) == "player", dokument = a.value(1) == "dokument", wahl = a.value(1) == "wahl";
    app.setApplicationDisplayName(player ? "Player" : dokument ? "Dokumente" : "Dateien");
    app.setDesktopFileName(player ? "raidpool-player" : dokument ? "raidpool-dokumente" : wahl ? "raidpool-wahl" : "raidpool-dateien");
    app.setFont(QFont("Roboto"));
    qmlRegisterType<Film>("RAIDPool", 1, 0, "Film");
    qmlRegisterType<Ordner>("RAIDPool", 1, 0, "Ordner");
    qmlRegisterType<Reihen>("RAIDPool", 1, 0, "Reihen");
    QQmlApplicationEngine e;
    e.addImageProvider("mdi", new Zeichen);
    e.rootContext()->setContextProperty("dienst", Dienst::ich());
    QQmlEngine::setObjectOwnership(Dienst::ich(), QQmlEngine::CppOwnership);
    // Dateidialog für andere Programme: Der Auftrag kommt von portal.py, die Antwort geht als JSON auf die Ausgabe
    const QVariantMap auftrag = wahl ? QJsonDocument::fromJson(qgetenv("RAIDPOOL_WAHL")).object().toVariantMap() : QVariantMap();
    e.rootContext()->setContextProperty("gesucht", auftrag);   // leer: ganz normales Fenster
    e.rootContext()->setContextProperty("filme", QStandardPaths::writableLocation(QStandardPaths::MoviesLocation));
    e.rootContext()->setContextProperty("start", [&] { QStringList l; for (int i = 2; i < a.size(); ++i) if (!a[i].startsWith("--")) l << (a[i].startsWith("file://") ? QUrl(a[i]).toLocalFile() : a[i]); return l.value(0); }());
    e.load(player ? QUrl("qrc:/qml/Player.qml") : dokument ? QUrl("qrc:/qml/Dokument.qml") : QUrl("qrc:/qml/Dateien.qml"));
    if (e.rootObjects().isEmpty()) return 1;
    if (wahl) {
        auto *w = qobject_cast<QQuickWindow *>(e.rootObjects().first());
        QTimer::singleShot(0, w, [w, auftrag] { gehoertZu(w, auftrag["eltern"].toString()); });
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
