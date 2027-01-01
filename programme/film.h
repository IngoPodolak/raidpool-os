// Videobild von mpv, direkt als Teil der Oberfläche gezeichnet: kein Browser, keine Umwandlung, jedes Format
#pragma once
#include <QtQuick/QQuickFramebufferObject>
#include <mpv/client.h>
#include <mpv/render_gl.h>

class Film : public QQuickFramebufferObject {
    Q_OBJECT
    Q_PROPERTY(double pos READ pos WRITE setPos NOTIFY posChanged)
    Q_PROPERTY(double dauer MEMBER m_dauer NOTIFY dauerChanged)
    Q_PROPERTY(double geladen MEMBER m_geladen NOTIFY geladenChanged)
    Q_PROPERTY(double ton READ ton WRITE setTon NOTIFY tonChanged)
    Q_PROPERTY(bool pause READ pause WRITE setPause NOTIFY pauseChanged)
    Q_PROPERTY(bool wartet MEMBER m_wartet NOTIFY wartetChanged)
    Q_PROPERTY(bool bereit MEMBER m_bereit NOTIFY bereitChanged)
    Q_PROPERTY(QString titel MEMBER m_titel NOTIFY titelChanged)
    Q_PROPERTY(QString technik MEMBER m_technik NOTIFY technikChanged)
    Q_PROPERTY(bool ende MEMBER m_ende NOTIFY endeChanged)
    Q_PROPERTY(bool stumm READ stumm WRITE setStumm NOTIFY stummChanged)
    Q_PROPERTY(bool wiederholen READ wiederholen WRITE setWiederholen NOTIFY wiederholenChanged)
    Q_PROPERTY(double tempo READ tempo WRITE setTempo NOTIFY tempoChanged)
    Q_PROPERTY(QString quelle MEMBER m_quelle NOTIFY quelleChanged)
    Q_PROPERTY(QVariantList spuren MEMBER m_spuren NOTIFY spurenChanged)
public:
    explicit Film(QQuickItem *parent = nullptr);
    ~Film() override;
    Renderer *createRenderer() const override;
    double pos() const { return m_pos; }
    void setPos(double s);
    double ton() const { return m_ton; }
    void setTon(double t);
    bool pause() const { return m_pause; }
    void setPause(bool p);
    bool stumm() const { return m_stumm; }
    void setStumm(bool s);
    bool wiederholen() const { return m_wieder; }
    void setWiederholen(bool w);
    double tempo() const { return m_tempo; }
    void setTempo(double t);
    Q_INVOKABLE QVariantList nachbarn(const QString &was) const;   // Videos im selben Ordner
    Q_INVOKABLE void platz(double unten);
    Q_INVOKABLE void merken();   // Stelle sichern
    Q_INVOKABLE void lade(const QString &was, double ab = 0);   // ab < 0: die Stelle, die mpv sich gemerkt hat
    Q_INVOKABLE void halt();
    Q_INVOKABLE void springe(double sekunden);
    Q_INVOKABLE void spur(const QString &art, int id);
    mpv_handle *mpv = nullptr;
signals:
    void posChanged(); void dauerChanged(); void geladenChanged(); void tonChanged(); void pauseChanged(); void wartetChanged();
    void bereitChanged(); void titelChanged(); void technikChanged(); void spurenChanged();
    void endeChanged(); void stummChanged(); void wiederholenChanged(); void tempoChanged(); void quelleChanged();
    void fehler(const QString &text);
    void neuesBild(); void ereignis(); void flaecheDa();
private:
    void lies();
    void wach(bool an);
    void spurenNeu(const mpv_node *n);
    void technikNeu();
    QHash<QString, QString> m_werte;
    uint m_wach = 0;
    bool m_ende = false, m_stumm = false, m_wieder = false;
    double m_tempo = 1;
    QString m_quelle;
    bool m_flaeche = false;
    QString m_offen;
    double m_ab = 0;
    double m_pos = 0, m_dauer = 0, m_geladen = 0, m_ton = 100;
    bool m_pause = false, m_wartet = false, m_bereit = false;
    QString m_titel, m_technik;
    QVariantList m_spuren;
};
