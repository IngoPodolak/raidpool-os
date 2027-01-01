"""Das Programm Einstellungen mit echter Startseite. Aufruf wie dateien_check.py."""
from pathlib import Path

_t = Path(__file__).with_name("fotos_check.py").read_text()
exec(_t[:_t.index('if __name__ == "__main__" and')])  # noqa: S102


def win(): return next((w for w in wins().values() if "Einstellungen" in w["title"]), None)  # noqa: E704


TITEL = "Einstellungen"
starte("einstellungen")
is_("Stand der Startseite kommt an", soon(lambda: q("bereit") == "true", 25))
time.sleep(2)
shot("e_look")
is_("Sechs Designs und mehr", int(q("d.designs.length")) > 5)
q("setze('shape', 'eckig')")
time.sleep(2)
is_("Form geändert und bestätigt", q("d.s.shape") == "eckig" and int(q("d.rev")) > 1)
shot("e_eckig")
q("setze('shape', 'rund')")
for o in ("paper", "home", "dock", "lay", "hello", "pc", "find", "house", "me"):
    q(f"gehe('{o}')")
    time.sleep(2.2)
    shot("e_" + o)
q("gehe('paper')")
q("setz({do: 'bild', v: 'sea'})")
is_("Gezeichnetes Bild gewählt", soon(lambda: q("d.paper") == "sea", 8))
time.sleep(2)
shot("e_meer")
q("gehe('dock')")
vor = q("d.s.dock.length")
q("liste('dock', 'load')")
is_("Leiste geändert", soon(lambda: q("d.s.dock.length") != vor, 6))
q("gehe('lay')")
q("setz({do: 'lay', c: [30, 40, 30]})")
is_("Eigene Aufteilung", soon(lambda: q("d.lays.some(x => x.own)") == "true", 6))
print(open("/tmp/dateien.err").read()[-1500:] if Path("/tmp/dateien.err").exists() else "")
q("close()")
time.sleep(1)
call("/org/raidpool/Shell", "org.raidpool.Shell.Open", '{"key":"settings","arg":{}}')
sys.exit(1 if BAD else 0)
