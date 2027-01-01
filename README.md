# RAIDPool OS

Ein kleiner Setup-Stick, zwei Ziele:

- **Laptop oder PC:** RAIDPool OS direkt auf der Hardware, auf Basis von Zorin OS. Die RAIDPool-Startseite ist der Schreibtisch. Windows 11 läuft auf Wunsch als Maschine darin (KVM).
- **Server:** Proxmox, darauf Home Assistant OS mit den gewählten Apps.

Der Stick enthält nur das Setup. Zorin, Proxmox, Home Assistant und Windows kommen bei der Installation frisch vom Hersteller, jeweils mit Prüfsumme (außer Windows, dafür veröffentlicht Microsoft keine maschinenlesbare).

> Testversion. Der gewählte Datenträger wird vollständig gelöscht.

## Bedienen
Am Gerät mit Maus, Tastatur oder Touchscreen, oder im Browser eines anderen Geräts unter `http://raidpoolos.local`. Wer zuerst öffnet, bedient. Die Weboberfläche läuft im Heimnetz ohne Verschlüsselung, Passwörter also nur im eigenen Netz eingeben.

## Netz beim Einrichten
Mit Kabel geht es sofort los, auch wenn es erst später eingesteckt wird. Ohne Kabel öffnet das Gerät das WLAN „RAIDPool OS Setup“ (Passwort `raidpool-os`). Dort öffnet sich das Setup von selbst und bringt das Gerät ins Heim-WLAN. Das Passwort ist für alle Sticks gleich: Gib im Hotspot nur das WLAN-Passwort ein und erledige den Rest im Heimnetz.

## Ohne Server
Dateimanager, Dokumentenbetrachter und Player sind eigene Programme (`programme/`, C++ und Qt Quick). Sie sprechen mit dem Dateidienst (`desktop/lib/dateien.py`), der Laptop, Server, Papierkorb und Offline-Ordner hinter einer Schnittstelle zusammenfasst und auch ohne Server läuft. Word, Excel und PowerPoint wandeln die Programme der ArtCraft-Suite für die Ansicht in Seiten um (`desktop/lib/betrachter.py`).

Dateien, Fotos, Videos, Musik und die Suche der Startseite arbeiten mit den Ordnern dieses Laptops (`desktop/lib/pc.py`). Der Baustein dafür steckt in der Startseite selbst (`device.js`) und ist derselbe wie in der RAIDPool-App für Windows.

## Updates auf dem Laptop
Marktplatz → Dieser Laptop. Dort stehen Grundsystem, Linux-Programme, RAIDPool OS mit Startseite, Dateimanager und Avatar zusammen.

## Zurück zum vorigen Stand
Vor jedem Update merkt sich der Laptop das ganze System. Zurück geht es im Marktplatz unter „Dieser Laptop“ oder beim Start mit Esc, auch wenn das System nicht mehr hochkommt. Eigene Dateien bleiben unberührt.

## Finger und Gesicht
Oben rechts im Statusmenü. Das Gesicht geht nur mit einer Infrarot-Kamera (Windows Hello), eingebaut oder angesteckt. Es schaut immer nur eine: die angesteckte, sonst die eingebaute. Alles bleibt auf dem Gerät, das Passwort geht immer.

## Aufbau
| Ordner | Inhalt |
|---|---|
| `setup/` | Setup-Programm (Python) und Oberfläche; Programme, Dienste und Quellen stehen in `catalog.json` |
| `desktop/` | Paket `raidpool-os`: GNOME-Sitzung, Startseite auf dem Gerät, Programme und Fenster, Anmeldung, Windows |
| `server/` | läuft nach der Installation auf Proxmox und richtet Home Assistant ein |
| `stick/` | Abbild des Sticks (Debian Live) |
| `tests/` | Tests, Klicktests mit Bildern, Durchlauf in einer virtuellen Maschine |

Die Startseite wird beim Bauen aus dem RAIDPool-Repository übernommen. Änderungen dort landen also ohne Zutun auch hier.

## Ausprobieren ohne Stick
`cd setup && python3 -m raidpool_setup --demo --port 8080` verändert nichts.
