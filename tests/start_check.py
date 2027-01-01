"""Nach dem Anmelden muss man etwas sehen. OHNE=1 stellt eine fremde Erweiterung nach, die beim Start die Übersicht von GNOME
abschaltet, GROSS=<großes Bild> einen Hintergrund, der lange lädt. Erst beides zusammen ließ den Bildschirm dunkel.
Aufruf: [OHNE=1] CHECK=tests/start_check.py tests/fenster_check.sh <raidpool>"""
from pathlib import Path

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102
time.sleep(2)
s = ev("const u=Main.layoutManager.uiGroup;[Main.sessionMode.hasOverview,Main.layoutManager._startingUp,u.opacity,u.scale_x,u.scale_y].join()")
print(s)
is_("Oberfläche ist sichtbar und in voller Größe", "false,255,1,1" in s)
shot("start")
print("FEHLER:" if BAD else "alles ok", *BAD)
raise SystemExit(bool(BAD))
