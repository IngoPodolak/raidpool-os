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
    Q_INVOKABLE void lade(const QString &was, double ab = 0);
    Q_INVOKABLE void springe(double sekunden);
    Q_INVOKABLE void spur(const QString &art, int id);
    mpv_handle *mpv = nullptr;
signals:
    void posChanged(); void dauerChanged(); void geladenChanged(); void tonChanged(); void pauseChanged(); void wartetChanged();
    void bereitChanged(); void titelChanged(); void technikChanged(); void spurenChanged();
    void zuEnde(); void fehler(const QString &text);
    void neuesBild(); void ereignis(); void flaecheDa();
private:
    void lies();
    bool m_flaeche = false;
    QString m_offen;
    double m_ab = 0;
    double m_pos = 0, m_dauer = 0, m_geladen = 0, m_ton = 100;
    bool m_pause = false, m_wartet = true, m_bereit = false;
    QString m_titel, m_technik;
    QVariantList m_spuren;
};
