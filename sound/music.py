# sound/music.py
import json
import os
import sys

import constants

_engine = None
_engine_error = None


def engine():
    global _engine, _engine_error

    if _engine is not None:
        return _engine, None

    if _engine_error is not None:
        return None, _engine_error

    source = os.path.abspath(constants.SOURCE_DIR)

    if source not in sys.path:
        sys.path.insert(0, source)

    try:
        import text2music
    except Exception as exc:
        _engine_error = "sound.deps_missing"
        print("engine import failed: %s" % exc, file=sys.stderr)
        return None, _engine_error

    _engine = text2music
    return _engine, None


def presets():
    source = os.path.abspath(constants.SOURCE_DIR)
    names = []

    if not os.path.isdir(source):
        return names

    for entry in sorted(os.listdir(source)):
        if not entry.endswith(".json"):
            continue
        names.append(entry[:-5])

    return names


def read_preset(name):
    if not constants.is_name(name):
        return None, "sound.preset_invalid"

    path = os.path.join(os.path.abspath(constants.SOURCE_DIR), name + ".json")

    if not os.path.isfile(path):
        return None, "sound.preset_not_found"

    handle = open(path, "r", encoding="utf-8")
    try:
        text = handle.read()
    finally:
        handle.close()

    if len(text) > constants.MAX_SCORE_BYTES:
        return None, "sound.score_too_large"

    return text, None


def read_score_file(path):
    if not os.path.isfile(path):
        return None, "sound.score_not_found"

    handle = open(path, "r", encoding="utf-8")
    try:
        text = handle.read()
    finally:
        handle.close()

    if len(text) > constants.MAX_SCORE_BYTES:
        return None, "sound.score_too_large"

    return text, None


def parse_score(module, text):
    if not isinstance(text, str) or not text.strip():
        return None, "sound.score_invalid"

    if len(text) > constants.MAX_SCORE_BYTES:
        return None, "sound.score_too_large"

    try:
        cleaned = module.clean_ai_json(text)
        score = json.loads(cleaned)
    except Exception as exc:
        print("score parse failed: %s" % exc, file=sys.stderr)
        return None, "sound.score_invalid"

    if not isinstance(score, dict):
        return None, "sound.score_invalid"

    if not isinstance(score.get("arrangement"), list) or not score["arrangement"]:
        return None, "sound.score_invalid"

    return score, None


def estimate_seconds(score):
    bpm = score.get("bpm", 120)

    try:
        bpm = float(bpm)
    except (TypeError, ValueError):
        bpm = 120.0

    if bpm < 20.0:
        bpm = 20.0

    beats = 0.0

    for section in score.get("arrangement", []):
        if not isinstance(section, dict):
            continue
        try:
            beats += float(section.get("duration", 0) or 0)
        except (TypeError, ValueError):
            continue

    if beats <= 0.0:
        beats = 128.0

    return beats * 60.0 / bpm


def render(text, out_path, seed, gain, bitrate, sr):
    module, err = engine()

    if module is None:
        return None, err

    score, parse_err = parse_score(module, text)

    if score is None:
        return None, parse_err

    seconds = estimate_seconds(score)

    if seconds > constants.MAX_MUSIC_SECONDS:
        return None, "sound.score_too_long"

    if seed is not None:
        try:
            score = module.apply_uniqueness(score, seed=int(seed), variation=0.35, humanize_ms=6.0,
                                            generative=True)
        except Exception as exc:
            print("uniqueness failed: %s" % exc, file=sys.stderr)
            return None, "sound.render_failed"

    try:
        audio = module.render_song(score, sr=sr)
    except Exception as exc:
        print("render failed: %s" % exc, file=sys.stderr)
        return None, "sound.render_failed"

    gain = constants.clamp_gain(gain)

    if gain != 1.0:
        audio = audio * gain

    try:
        saved = module.export_mp3(out_path, audio, sr=sr, bitrate=bitrate)
    except Exception as exc:
        print("export failed: %s" % exc, file=sys.stderr)
        return None, "sound.encode_failed"

    if not saved or not os.path.isfile(saved):
        return None, "sound.encode_failed"

    duration = int(round(len(audio) * 1000.0 / sr))

    return {"path": saved, "duration_ms": duration, "bytes": os.path.getsize(saved)}, None