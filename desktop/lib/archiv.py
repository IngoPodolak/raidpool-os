"""Packen und Entpacken auf diesem Gerät. Zip und Tar macht Python selbst, 7z, Rar und alles mit Kennwort macht 7-Zip.
Kennwörter gehen über ein Terminal an 7-Zip, nie über die Kommandozeile, dort könnte sie jeder Benutzer mitlesen."""
import os
import pty
import re
import select
import shutil
import signal
import subprocess
import tarfile
import time
import zipfile

from raidpool_linux import jobs, localfs

ENDE = (".tar.gz", ".tar.bz2", ".tar.xz", ".tar.zst", ".tgz", ".zip", ".tar", ".7z", ".rar")


class Kennwort(ValueError):
    def __init__(self, falsch=False):
        super().__init__("Das Kennwort stimmt nicht" if falsch else "Dieses Archiv ist mit einem Kennwort geschützt")


def stamm(name):
    return next((name[:-len(e)] for e in ENDE if name.lower().endswith(e)), name) or "Archiv"


def sieben(args, job, pw="", cwd=None):
    """7-Zip laufen lassen. Fortschritt kommt aus seiner Anzeige, Anhalten und Abbrechen gehen über Signale."""
    tool = shutil.which("7z") or shutil.which("7zz")
    if not tool:
        raise ValueError("Dafür fehlt das Programm 7-Zip")
    me, you = pty.openpty()
    p = subprocess.Popen([tool, *args], stdin=you, stdout=you, stderr=you, cwd=cwd, start_new_session=True, env={**os.environ, "LC_ALL": "C.UTF-8"})
    os.close(you)
    out, asked, still = "", 0, False
    try:
        while True:
            if job.cancel:
                raise jobs.Cancelled
            if getattr(job, "halt", False) != still:
                still = not still
                os.killpg(p.pid, signal.SIGSTOP if still else signal.SIGCONT)
            if not select.select([me], [], [], .2)[0]:
                if p.poll() is not None:
                    break
                continue
            try:
                t = os.read(me, 4096).decode("utf-8", "replace")
            except OSError:   # Programm ist fertig
                break
            if not t:
                break
            out = (out + t)[-4000:]
            n = len(re.findall(r"(?:Enter|Verify) password[^\n:]*:", out))
            if n > asked:
                asked = n
                if not pw:
                    raise Kennwort
                os.write(me, pw.encode() + b"\n")
            if job.total and (m := re.findall(r"(\d+)%", t)):
                job.add(max(0, job.total * int(m[-1]) // 100 - job.bytes))
        code = p.wait()
    finally:
        if p.poll() is None:
            os.killpg(p.pid, signal.SIGKILL)
            p.wait()
        os.close(me)
    if code > 1:
        if "Wrong password" in out or "wrong password" in out:
            raise Kennwort(falsch=bool(pw))
        raise ValueError("Auf der Platte ist kein Platz mehr" if "No space left" in out or "not enough space" in out else "Das Archiv ist beschädigt oder unvollständig" if args[0] != "a" else "Packen hat nicht geklappt")


def pack(root, path, names, name, fmt="zip", pw="", done=lambda: None):
    d = localfs.resolve(root, path)[1]
    fmt = "7z" if fmt == "7z" else "zip"
    if pw and fmt == "zip" and not (pw.isascii() and pw.isprintable()):
        raise ValueError("Bei Zip geht ein Kennwort nur ohne Umlaute und Sonderzeichen anderer Sprachen. Nimm 7z oder ein anderes Kennwort")
    out = localfs.unique(os.path.join(d, localfs.clean(re.sub(r"\.(zip|7z)$", "", name, flags=re.I) + "." + fmt)))
    src = [os.path.join(d, localfs.clean(n)) for n in names]
    job = jobs.Job("zip", os.path.basename(out), dest=os.path.basename(d))

    def run(j):
        files = [f for s in src for f in localfs._walk_local(s)]
        j.total, j.total_files = sum(os.path.getsize(f) for f in files), len(files)
        tmp = out + ".rp-part"
        try:
            if fmt == "7z" or pw:
                sieben(["a", "-t" + fmt, "-bsp1", "-y", *(["-p"] if pw else []), *(["-mhe=on"] if pw and fmt == "7z" else ["-mem=AES256"] if pw else []), "--", tmp, *[os.path.basename(s) for s in src]], j, pw, d)
            else:
                with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED, compresslevel=5) as z:
                    for s in src:
                        for dp, ds, fs in os.walk(s):
                            if not ds and not fs:
                                z.write(dp, os.path.relpath(dp, d) + "/")
                    for f in files:
                        with open(f, "rb") as a, z.open(zipfile.ZipInfo.from_file(f, os.path.relpath(f, d)), "w", force_zip64=True) as b:
                            while chunk := a.read(1 << 20):
                                b.write(chunk)
                                j.add(len(chunk))
                        j.file_done()
            os.replace(tmp, out)
        finally:
            if os.path.exists(tmp):
                os.remove(tmp)
            done()
    job.run(run)
    return {"ok": True, "local": job.id, "name": os.path.basename(out)}


def verschluesselt(f):
    if zipfile.is_zipfile(f):
        with zipfile.ZipFile(f) as z:
            return any(x.flag_bits & 1 for x in z.infolist())
    if tarfile.is_tarfile(f) or not (tool := shutil.which("7z") or shutil.which("7zz")):
        return False
    r = subprocess.run([tool, "l", "-slt", "--", f], capture_output=True, text=True, stdin=subprocess.DEVNULL, check=False, timeout=60, errors="replace", env={**os.environ, "LC_ALL": "C.UTF-8"})
    return "\nEncrypted = +" in r.stdout or any(t in r.stdout + r.stderr for t in ("encrypted archive", "Enter password"))


def unpack(root, path, mode="folder", dest="", pw="", done=lambda: None):
    """mode: folder = neuer Ordner daneben, here = direkt daneben, to = in den Ordner „dest“. Einträge, die nach außen zeigen, werden nicht angenommen."""
    f = localfs.resolve(root, path)[1]
    base = os.path.dirname(f) if mode != "to" else dest
    name = stamm(os.path.basename(f))
    if not pw and verschluesselt(f):
        raise Kennwort
    job = jobs.Job("extract", os.path.basename(f), dest=os.path.basename(base) if mode != "folder" else name)

    def run(j):
        tmp = os.path.join(base, f".rp-entpacken-{os.getpid()}-{time.time_ns()}")
        os.mkdir(tmp)
        try:
            if zipfile.is_zipfile(f) and not pw:
                with zipfile.ZipFile(f) as z:
                    l = z.infolist()
                    j.total, j.total_files = sum(x.file_size for x in l), len(l)
                    for x in l:
                        z.extract(x, tmp)
                        j.add(x.file_size)
                        j.file_done()
            elif tarfile.is_tarfile(f):
                with tarfile.open(f) as t:
                    l = t.getmembers()
                    j.total, j.total_files = sum(x.size for x in l), len(l)
                    for x in l:
                        t.extract(x, tmp, filter="data")
                        j.add(x.size)
                        j.file_done()
            else:
                j.total = os.path.getsize(f)
                sieben(["x", "-y", "-bsp1", "-o" + tmp, "--", f], j, pw)
                real = os.path.realpath(tmp) + os.sep   # Verknüpfungen nach außen fliegen raus
                for dp, ds, fs in os.walk(tmp):
                    for n in ds + fs:
                        p = os.path.join(dp, n)
                        if os.path.islink(p) and not (os.path.realpath(p) + os.sep).startswith(real):
                            os.remove(p)
            if mode == "folder":
                os.rename(tmp, localfs.unique(os.path.join(base, name)))
            else:
                for n in os.listdir(tmp):
                    os.rename(os.path.join(tmp, n), localfs.unique(os.path.join(base, n)))
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
            done()
    job.run(run)
    return {"ok": True, "local": job.id, "name": name}
