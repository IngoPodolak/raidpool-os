# Programme von RAIDPool OS

Eigenständige Programme ohne Browser: C++ und Qt Quick, Videos über libmpv. Stand: Prototyp, noch nicht im Paket.

- `raidpool-programm dateien [Ordner]`
- `raidpool-programm player Datei-oder-Adresse`

Bauen: `cmake -S programme -B bau && cmake --build bau` (Ubuntu 24.04: qt6-declarative-dev, qt6-svg-dev, libmpv-dev, libegl-dev, dazu qml6-module-qtquick und -window).
Messen: `RAIDPOOL_MESSEN=1` schreibt, wann das erste Bild steht und wann ein Video läuft.

Gestaltung an einer Stelle: `qml/Stil.qml`. Das Glas hinter den Fenstern zeichnet der Schreibtisch.
