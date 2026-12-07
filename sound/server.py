# sound/server.py
import hashlib
import json
import os
import signal
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import constants
import music
import sfx

ALLOWED_CHARS = "abcdefghijklmnopqrstuvwxyz0123456789_.-"
MAX_BODY = constants.MAX_SCORE_BYTES + 8192
CLEANUP_INTERVAL_SEC = 600

_state = {
    "started_at": int(time.time()),
    "last_cleanup": 0,
    "rendered": 0,
    "failed": 0
}

_lock = threading.Lock()


def storage_dir():
    path = os.path.abspath(constants.STORAGE_DIR)

    if not os.path.isdir(path):
        os.makedirs(path, exist_ok=True)

    return path


def file_name(kind, seed):
    stamp = "%d" % time.time_ns()
    digest = hashlib.sha1(("%s:%s:%s" % (kind, seed, stamp)).encode("utf-8")).hexdigest()[:16]
    return "%s_%s" % (kind, digest)


def is_safe_name(name):
    if not name or len(name) > 80 or name.startswith("."):
        return False

    for char in name.lower():
        if char not in ALLOWED_CHARS:
            return False

    return ".." not in name


def cleanup():
    now = time.time()

    with _lock:
        if now - _state["last_cleanup"] < CLEANUP_INTERVAL_SEC:
            return
        _state["last_cleanup"] = now

    directory = storage_dir()
    ttl = constants.TTL_HOURS * 3600
    entries = []

    for entry in os.listdir(directory):
        path = os.path.join(directory, entry)

        if not os.path.isfile(path):
            continue

        try:
            stat = os.stat(path)
        except OSError:
            continue

        if ttl > 0 and now - stat.st_mtime > ttl:
            try:
                os.remove(path)
            except OSError:
                pass
            continue

        entries.append((stat.st_mtime, path))

    if len(entries) > constants.MAX_FILES:
        entries.sort()
        extra = len(entries) - constants.MAX_FILES
        for index in range(extra):
            try:
                os.remove(entries[index][1])
            except OSError:
                pass


class Handler(BaseHTTPRequestHandler):
    server_version = "sWorldSound/1.0"
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        print("[sound] %s - %s" % (self.address_string(), fmt % args))

    def send_json(self, status, payload):
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def authorized(self):
        if not constants.TOKEN:
            return True

        return self.headers.get("X-Sound-Token", "") == constants.TOKEN

    def read_body(self):
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            return None, "sound.body_invalid"

        if length <= 0 or length > MAX_BODY:
            return None, "sound.body_invalid"

        raw = self.rfile.read(length)

        try:
            payload = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            return None, "sound.body_invalid"

        if not isinstance(payload, dict):
            return None, "sound.body_invalid"

        return payload, None

    def do_GET(self):
        path = self.path.split("?", 1)[0]

        if path == "/health":
            module, err = music.engine()
            return self.send_json(200, {
                "status": "ok",
                "uptime_sec": int(time.time()) - _state["started_at"],
                "rendered": _state["rendered"],
                "failed": _state["failed"],
                "engine": {"sfx": True, "music": module is not None, "music_error": err}
            })

        if path == "/kinds":
            return self.send_json(200, {"kinds": sfx.kinds(), "defaults": constants.SFX_KINDS})

        if path == "/presets":
            return self.send_json(200, {"presets": music.presets()})

        if path.startswith("/files/"):
            if not self.authorized():
                return self.send_json(401, {"error": "sound.not_authorized"})

            name = path[len("/files/"):]

            if not is_safe_name(name):
                return self.send_json(400, {"error": "sound.name_invalid"})

            file_path = os.path.join(storage_dir(), name)

            if not os.path.isfile(file_path):
                return self.send_json(404, {"error": "sound.file_not_found"})

            extension = os.path.splitext(name)[1].lower().lstrip(".")
            content_type = "audio/mpeg" if extension == "mp3" else "audio/wav"
            size = os.path.getsize(file_path)

            self.send_response(200)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(size))
            self.end_headers()

            handle = open(file_path, "rb")
            try:
                while True:
                    chunk = handle.read(65536)
                    if not chunk:
                        break
                    self.wfile.write(chunk)
            finally:
                handle.close()

            return None

        return self.send_json(404, {"error": "sound.not_found"})

    def do_POST(self):
        if not self.authorized():
            return self.send_json(401, {"error": "sound.not_authorized"})

        path = self.path.split("?", 1)[0]

        if path != "/sfx" and path != "/music":
            return self.send_json(404, {"error": "sound.not_found"})

        payload, err = self.read_body()

        if payload is None:
            return self.send_json(400, {"error": err})

        cleanup()
        directory = storage_dir()

        if path == "/sfx":
            kind = payload.get("kind")

            if not isinstance(kind, str) or kind not in constants.SFX_KINDS:
                return self.send_json(400, {"error": "sound.kind_unknown"})

            ms = payload.get("ms")
            seed = payload.get("seed")
            gain = payload.get("gain")
            name = file_name(kind, seed)
            target = os.path.join(directory, name + ".wav")

            samples, render_err = sfx.render(kind, ms if ms is not None else constants.SFX_KINDS[kind],
                                             seed, gain)

            if samples is None:
                return self.send_json(400, {"error": render_err})

            size = sfx.write_wav(target, samples)
            _state["rendered"] += 1

            return self.send_json(200, {
                "ok": True,
                "type": "sfx",
                "kind": kind,
                "file": name + ".wav",
                "format": "wav",
                "bytes": size,
                "duration_ms": sfx.duration_ms(samples)
            })

        text = payload.get("score_text")
        preset = payload.get("preset")

        if not isinstance(text, str) or not text.strip():
            if isinstance(preset, str) and preset:
                text, preset_err = music.read_preset(preset)

                if text is None:
                    return self.send_json(400, {"error": preset_err})
            else:
                return self.send_json(400, {"error": "sound.score_missing"})

        seed = payload.get("seed")
        gain = payload.get("gain")
        bitrate = payload.get("bitrate") or constants.DEFAULT_BITRATE
        name = file_name("music", seed)
        target = os.path.join(directory, name + ".mp3")

        rendered, render_err = music.render(text, target, seed, gain, int(bitrate), constants.SAMPLE_RATE)

        if rendered is None:
            _state["failed"] += 1
            status = 503 if render_err == "sound.deps_missing" else 400
            return self.send_json(status, {"error": render_err})

        _state["rendered"] += 1
        file_base = os.path.basename(rendered["path"])
        extension = os.path.splitext(file_base)[1].lower().lstrip(".")

        return self.send_json(200, {
            "ok": True,
            "type": "music",
            "preset": preset or "",
            "file": file_base,
            "format": extension,
            "bytes": rendered["bytes"],
            "duration_ms": rendered["duration_ms"]
        })


def main():
    host = constants.HOST
    port = constants.PORT
    directory = storage_dir()
    module, err = music.engine()

    print("[sound] storage: %s" % directory)
    print("[sound] source: %s" % os.path.abspath(constants.SOURCE_DIR))
    print("[sound] music engine: %s" % ("ready" if module is not None else err))
    print("[sound] listen: http://%s:%d" % (host, port))

    server = ThreadingHTTPServer((host, port), Handler)
    server.daemon_threads = True

    def shutdown(signum, frame):
        print("[sound] shutdown by signal %s" % signum)
        threading.Thread(target=server.shutdown, daemon=True).start()

    signal.signal(signal.SIGINT, shutdown)
    signal.signal(signal.SIGTERM, shutdown)

    try:
        server.serve_forever()
    finally:
        server.server_close()

    return 0


if __name__ == "__main__":
    sys.exit(main())