"""Videos dieses Geräts für das Fenster aufbereiten, wie RAIDPool es auf dem Server macht (aus nas/transcode.py).

ffprobe ermittelt die Spuren. Danach direkt ausliefern, nur umverpacken (Bild kopieren, Ton nach AAC) oder live nach
H.264/AAC umwandeln. MKV und AVI bekommt das Fenster so nie roh zu sehen, daran hat es sich aufgehängt."""

from __future__ import annotations

import glob
import json
import logging
import os
import shutil
import subprocess
import threading
import time

log = logging.getLogger("nas.video")

BROWSER_VIDEO = {"h264", "vp8", "vp9", "av1"}
BROWSER_AUDIO = {"aac", "mp3", "opus", "vorbis", "flac"}
DIRECT_EXT = {".mp4", ".m4v", ".mov", ".webm"}
MAX_STREAMS = 3
TEXT_SUBS = {"subrip", "ass", "ssa", "webvtt", "mov_text", "text"}


class Transcoder:
    def __init__(self):
        self.ffmpeg = shutil.which("ffmpeg")
        self.ffprobe = shutil.which("ffprobe")
        self.cache: dict[str, tuple] = {}
        self.lock = threading.Lock()
        self.procs: list[subprocess.Popen] = []

    def available(self):
        return bool(self.ffmpeg and self.ffprobe)

    # ------------------------------------------------------------ Analyse
    def probe(self, full, caps=(), aidx=None):
        """Abspielplan. caps = was der Player zusätzlich selbst kann (hevc, hevc10, vp9, av1) – dann wird nur
        umverpackt statt umgewandelt; ohne caps bleibt es beim sicheren H.264."""
        st = os.stat(full)
        sig = (st.st_size, int(st.st_mtime))
        hit = self.cache.get(full)
        if hit and hit[0] == sig:
            info = hit[1]
        else:
            info = self._analyse(full)
            self.cache[full] = (sig, info)
        if aidx is not None and 0 <= aidx < len(info.get("audios", [])) and aidx != info["audio_index"]:
            info = dict(info, audio_index=aidx, a=dict(info["a"] or {}, codec_name=info["audio_codecs"][aidx]), forced_audio=True)
        return self._plan(full, info, set(caps or ()))

    def _analyse(self, full):
        if not self.available():
            raise ValueError("ffmpeg fehlt – Video kann nicht umgewandelt werden")
        r = subprocess.run([self.ffprobe, "-v", "error", "-print_format", "json", "-show_streams", "-show_format", full],
                           capture_output=True, text=True, timeout=30)
        if r.returncode != 0:
            raise ValueError("Video nicht lesbar: " + (r.stderr.strip().splitlines() or ["unbekannter Fehler"])[-1])
        data = json.loads(r.stdout or "{}")
        v = next((s for s in data.get("streams", []) if s.get("codec_type") == "video"
                  and not (s.get("disposition") or {}).get("attached_pic")), None)
        audios = [s for s in data.get("streams", []) if s.get("codec_type") == "audio"]
        a = next((s for s in audios if (s.get("disposition") or {}).get("default")), audios[0] if audios else None)
        try:
            dur = float((data.get("format") or {}).get("duration") or (v or {}).get("duration") or 0)
        except ValueError:
            dur = 0
        subs = [s for s in data.get("streams", []) if s.get("codec_type") == "subtitle"]

        def lab(s, k):
            t = s.get("tags") or {}
            return {"i": k, "lang": t.get("language") or "", "title": t.get("title") or "", "codec": s.get("codec_name") or "",
                    "ch": s.get("channels") or 0, "def": bool((s.get("disposition") or {}).get("default")),
                    "forced": bool((s.get("disposition") or {}).get("forced"))}
        return {"v": v or {}, "a": a, "dur": dur, "audio_index": audios.index(a) if a in audios else 0,
                "audios": [lab(s, k) for k, s in enumerate(audios)], "audio_codecs": [s.get("codec_name") for s in audios],
                "subs": [dict(lab(s, k), text=s.get("codec_name") in TEXT_SUBS) for k, s in enumerate(subs)]}

    @staticmethod
    def _plan(full, info, caps):
        v, a, dur = info["v"], info["a"], info["dur"]
        vc = v.get("codec_name")
        ac = (a or {}).get("codec_name")
        ten_bit = "10" in str(v.get("pix_fmt", "")) or v.get("profile") in ("High 10", "High 4:2:2", "Main 10")
        ext = os.path.splitext(full)[1].lower()
        a_ok = ac is None or ac in BROWSER_AUDIO
        hevc_ok = vc == "hevc" and ("hevc10" in caps if ten_bit else "hevc" in caps)
        copy_ok = (vc == "h264" and not ten_bit) or hevc_ok or (vc in ("vp9", "av1") and vc in caps)
        v_ok = (vc in BROWSER_VIDEO and not (vc == "h264" and ten_bit)) or hevc_ok
        if v_ok and a_ok and not info.get("forced_audio") and ((ext in DIRECT_EXT and (vc in ("h264", "vp9", "av1")
                                                      or (hevc_ok and v.get("codec_tag_string") == "hvc1"))) or ext == ".webm"):
            mode = "direct"
        elif copy_ok:
            mode = "remux"          # Bild passt, nur Container/Ton anpassen – kaum Last auf dem Server
        else:
            mode = "transcode"
        # Codec-Angabe für den Browser-Player (Media Source): was im umgewandelten Strom tatsächlich steckt
        lvl = int(v.get("level") or 0)
        if mode == "remux" and vc == "h264":
            prof = {"Baseline": "42E0", "Constrained Baseline": "42E0", "Main": "4D40", "High": "6400"}.get(v.get("profile"), "6400")
            vcodec = f"avc1.{prof}{max(10, min(lvl or 40, 62)):02X}"
        elif mode == "remux" and vc == "hevc":
            vcodec = f"hvc1.{2 if ten_bit else 1}.{4 if ten_bit else 6}.L{lvl or 150}.B0"
        elif mode == "remux" and vc == "vp9":
            vcodec = f"vp09.00.50.{10 if ten_bit else 8:02d}"
        elif mode == "remux" and vc == "av1":
            vcodec = f"av01.0.12M.{10 if ten_bit else 8:02d}"
        else:
            vcodec = "avc1.640028"
        codecs = vcodec + (",mp4a.40.2" if a else "")
        return {"mode": mode, "duration": round(dur, 2), "video": vc, "audio": ac, "audio_ok": a_ok,
                "mime": f'video/mp4; codecs="{codecs}"', "w": v.get("width"), "h": v.get("height"),
                "audio_index": info["audio_index"], "audios": info.get("audios", []), "subs": info.get("subs", [])}

    # ------------------------------------------------------------ Grafikeinheit (VAAPI: Intel/AMD)
    @staticmethod
    def gpus():
        """Grafikeinheiten mit Render-Gerät: [(gerät, hersteller)] – hersteller intel/amd/nvidia/andere."""
        out = []
        for dev in sorted(glob.glob("/dev/dri/renderD*")):
            vendor = ""
            try:
                with open(f"/sys/class/drm/{os.path.basename(dev)}/device/vendor", encoding="ascii") as fh:
                    vendor = fh.read().strip().lower()
            except OSError:
                pass
            out.append((dev, {"0x8086": "intel", "0x1002": "amd", "0x10de": "nvidia"}.get(vendor, vendor or "unbekannt")))
        return out

    def hw(self):
        """Render-Gerät, mit dem ffmpeg H.264 per Grafikeinheit erzeugen kann – None, wenn keins geht.
        Wird einmal getestet (bei Proxmox muss die Grafikeinheit an die HA-VM durchgereicht sein)."""
        if getattr(self, "_hw", "?") != "?":
            return self._hw
        if not self.ffmpeg:
            self._hw = None
            return None
        self._hw = None
        for dev in sorted(glob.glob("/dev/dri/renderD*")):
            try:
                r = subprocess.run([self.ffmpeg, "-hide_banner", "-loglevel", "error", "-init_hw_device", f"vaapi=va:{dev}",
                                    "-filter_hw_device", "va", "-f", "lavfi", "-i", "testsrc=size=320x240:rate=10", "-t", "1",
                                    "-vf", "format=nv12,hwupload", "-c:v", "h264_vaapi", "-f", "null", "-"],
                                   capture_output=True, text=True, timeout=30)
            except (OSError, subprocess.TimeoutExpired):
                continue
            if r.returncode == 0:
                self._hw = dev
                log.info("Videos werden mit der Grafikeinheit umgewandelt (%s)", dev)
                break
            log.info("Grafikeinheit %s für Videos nicht nutzbar: %s", dev, (r.stderr.strip().splitlines() or [""])[-1][:200])
        return self._hw

    # ------------------------------------------------------------ Ausliefern
    def _args(self, full, plan, start, hw):
        args = [self.ffmpeg, "-hide_banner", "-loglevel", "error", "-nostdin"]
        if plan["mode"] == "transcode" and hw:
            # Dekodieren und Kodieren auf der Grafikeinheit; was sie nicht dekodieren kann, dekodiert der Prozessor
            args += ["-init_hw_device", f"vaapi=va:{hw}", "-filter_hw_device", "va",
                     "-hwaccel", "vaapi", "-hwaccel_device", "va", "-hwaccel_output_format", "vaapi"]
        if start > 0:
            args += ["-ss", f"{start:.2f}"]
        args += ["-i", full, "-map", "0:v:0", "-map", f"0:a:{plan['audio_index']}?", "-sn", "-dn"]
        if plan["mode"] == "transcode":
            w, h = plan.get("w") or 0, plan.get("h") or 0
            tw, th = (1920, int(round(h * 1920 / w / 2) * 2)) if w > 1920 and h else (w, h)
            if hw and tw and th:
                args += ["-vf", f"format=nv12|vaapi,hwupload,scale_vaapi=w={tw}:h={th}:format=nv12",
                         "-c:v", "h264_vaapi", "-qp", "22", "-g", "60"]
            else:
                args += ["-c:v", "libx264", "-preset", "veryfast", "-crf", "22", "-pix_fmt", "yuv420p",
                         "-vf", "scale=w='min(1920,iw)':h=-2", "-g", "60", "-threads", "0"]
        else:
            args += ["-c:v", "copy"] + (["-tag:v", "hvc1"] if plan["video"] == "hevc" else [])
        if plan["audio"] == "aac":
            args += ["-c:a", "copy"]
        else:
            args += ["-c:a", "aac", "-b:a", "192k", "-ac", "2"]
        # kleine Stücke (½ s): das Bild erscheint sofort, auch wenn die Kamera nur alle paar Sekunden ein Schlüsselbild setzt
        return args + ["-f", "mp4", "-movflags", "frag_keyframe+empty_moov+default_base_moof", "-frag_duration", "500000", "pipe:1"]

    def _spawn(self, args):
        with self.lock:
            # nie zu viele gleichzeitig: den ältesten Lauf beenden (meist ein verlassener Seek)
            self.procs = [p for p in self.procs if p.poll() is None]
            while len(self.procs) >= MAX_STREAMS:
                self.procs.pop(0).kill()
            proc = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, preexec_fn=_nice)
            self.procs.append(proc)
        err = []
        threading.Thread(target=lambda: err.append(proc.stderr.read().decode("utf-8", "replace")), daemon=True).start()
        return proc, err

    def open(self, full, start=0.0, caps=(), aidx=None):
        """Umwandeln starten. Gibt den Lauf und sein erstes Stück zurück."""
        plan = self.probe(full, caps, aidx)
        hw = self.hw() if plan["mode"] == "transcode" else None
        proc, err = self._spawn(self._args(full, plan, start, hw))
        first = proc.stdout.read1(64 * 1024)
        if not first and hw:   # die Grafikeinheit mag diese Datei nicht, dann der Prozessor
            proc.wait()
            proc, err = self._spawn(self._args(full, plan, start, None))
            first = proc.stdout.read1(64 * 1024)
        if not first:
            proc.wait()
            log.warning("Video: %s", "".join(err)[-300:])
            raise ValueError("Dieses Video lässt sich nicht abspielen")
        return proc, first

    def subtitle(self, full, idx):
        """Untertitelspur als WebVTT (für den Player im Browser)."""
        r = subprocess.run([self.ffmpeg, "-hide_banner", "-loglevel", "error", "-nostdin", "-i", full, "-map", f"0:s:{int(idx)}",
                            "-f", "webvtt", "pipe:1"], capture_output=True, timeout=120, preexec_fn=_nice)
        if r.returncode != 0 or not r.stdout:
            raise ValueError("Untertitel nicht lesbar")
        return r.stdout

    def frame(self, full, t, w=192):
        """Kleines Standbild an Stelle t (Vorschau beim Spulen) – nur Schlüsselbilder, immer nur eins gleichzeitig,
        damit das Spulen den Server nicht ausbremst."""
        if not hasattr(self, "_frame_lock"):
            self._frame_lock = threading.Semaphore(1)
        if not self._frame_lock.acquire(timeout=0.2):
            raise ValueError("beschäftigt")
        try:
            try:
                return self._frame(full, t, w, True)
            except ValueError:
                return self._frame(full, t, w, False)   # nach dem letzten Schlüsselbild
        finally:
            self._frame_lock.release()

    def _frame(self, full, t, w, key):
        try:
            return self._frame_run(full, t, w, key)
        except subprocess.TimeoutExpired as err:
            raise ValueError("Kein Bild") from err

    def _frame_run(self, full, t, w, key):
        r = subprocess.run([self.ffmpeg, "-hide_banner", "-loglevel", "error", "-nostdin", "-threads", "1"]
                           + (["-skip_frame", "nokey"] if key else ["-noaccurate_seek"]) + [
                            "-ss", f"{max(0.0, float(t)):.1f}", "-i", full,
                            "-frames:v", "1", "-vf", f"scale={int(w)}:-2", "-q:v", "6", "-f", "image2", "-c:v", "mjpeg", "pipe:1"],
                           capture_output=True, timeout=10, preexec_fn=_nice)
        if r.returncode != 0 or not r.stdout:
            raise ValueError("Kein Bild")
        return r.stdout


def _nice():
    try:
        os.nice(5)
    except OSError:
        pass
