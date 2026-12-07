# sound/mix.py
import math
import os
import sys

import constants
import music
import sfx

SR = constants.SAMPLE_RATE


def _index(ms, total):
    value = int(round(ms * SR / 1000.0))
    if value < 0:
        return 0
    if value > total:
        return total
    return value


def _mix_into(buffer, samples, start, end, gain, loop, fade_in, fade_out):
    if not samples or gain <= 0.0:
        return 0

    begin = _index(start, len(buffer))
    finish = _index(end, len(buffer))
    length = finish - begin

    if length <= 0:
        return 0

    source_length = len(samples)

    if loop:
        repeats = length // source_length + 1
        chunk = (samples * repeats)[:length]
    else:
        available = source_length - 0
        if available <= 0:
            return 0
        chunk = samples[:length]
        length = len(chunk)
        finish = begin + length

    fade_in_samples = int(fade_in * SR / 1000.0)
    fade_out_samples = int(fade_out * SR / 1000.0)
    fade_out_start = length - fade_out_samples

    for i in range(length):
        value = chunk[i] * gain

        if i < fade_in_samples:
            value *= i / fade_in_samples

        if fade_out_samples > 0 and i >= fade_out_start:
            left = length - i
            value *= left / fade_out_samples if left > 0 else 0.0

        buffer[begin + i] += value

    return length


def _music_text(layer):
    preset = layer.get("preset") or ""
    score_file = layer.get("score_file") or ""

    if preset:
        return music.read_preset(preset)

    if score_file:
        return music.read_score_file(score_file)

    return None, "sound.score_missing"


def _downmix(audio):
    if hasattr(audio, "ndim") and audio.ndim == 2:
        return [(float(row[0]) + float(row[1])) * 0.5 for row in audio]

    if hasattr(audio, "tolist"):
        return [float(value) for value in audio.tolist()]

    return [float(value) for value in audio]


def _trim_score(score, seconds):
    bpm = score.get("bpm", 120)

    try:
        bpm = float(bpm)
    except (TypeError, ValueError):
        bpm = 120.0

    if bpm < 20.0:
        bpm = 20.0

    target_beats = seconds * bpm / 60.0
    arrangement = []
    cursor = 0.0

    for section in score.get("arrangement", []):
        if not isinstance(section, dict):
            continue

        try:
            start = float(section.get("start", cursor))
            duration = float(section.get("duration", 16.0))
        except (TypeError, ValueError):
            continue

        cursor = start + duration

        if start >= target_beats:
            break

        trimmed = dict(section)
        trimmed["duration"] = min(duration, target_beats - start)
        arrangement.append(trimmed)

    if not arrangement:
        return None, "sound.score_invalid"

    result = dict(score)
    result["arrangement"] = arrangement
    return result, None


def render(spec, out_path, gain, bitrate):
    if not isinstance(spec, dict):
        return None, "sound.mix_invalid"

    duration_ms = spec.get("duration_ms")

    if not isinstance(duration_ms, (int, float)) or duration_ms <= 0:
        return None, "sound.duration_invalid"

    if duration_ms > constants.MAX_MIX_SECONDS * 1000:
        return None, "sound.mix_too_long"

    total = int(round(duration_ms * SR / 1000.0))
    buffer = [0.0] * total
    layers = 0
    cache = {}

    for layer in spec.get("sfx") or []:
        if not isinstance(layer, dict):
            continue

        kind = layer.get("kind")

        if kind not in constants.SFX_KINDS:
            return None, "sound.kind_unknown"

        ms = layer.get("ms") or constants.SFX_KINDS[kind]
        samples, err = sfx.render(kind, ms, layer.get("seed"), layer.get("gain"))

        if samples is None:
            return None, err

        at = layer.get("at") or 0
        placed = _mix_into(buffer, samples, at, at + ms, 1.0, False, 0, 0)

        if placed > 0:
            layers = layers + 1

    for layer in spec.get("music") or []:
        if not isinstance(layer, dict):
            continue

        text, err = _music_text(layer)

        if text is None:
            return None, err

        module, engine_err = music.engine()

        if module is None:
            return None, engine_err

        score, parse_err = music.parse_score(module, text)

        if score is None:
            return None, parse_err

        seconds = music.estimate_seconds(score)

        if seconds > constants.MAX_MUSIC_SECONDS:
            return None, "sound.score_too_long"

        at = layer.get("at") or 0
        end = layer.get("end") or duration_ms
        span = max(0, min(end, duration_ms) - at)
        needed = min(span + 4000, constants.MAX_MIX_SECONDS * 1000)
        key = (layer.get("preset") or layer.get("score_file") or "", int(needed / 1000))

        samples = cache.get(key)

        if samples is None:
            trimmed, trim_err = _trim_score(score, needed / 1000.0)

            if trimmed is None:
                return None, trim_err

            try:
                audio = module.render_song(trimmed, sr=SR)
            except Exception as exc:
                print("mix music failed: %s" % exc, file=sys.stderr)
                return None, "sound.render_failed"

            samples = _downmix(audio)
            cache[key] = samples

        placed = _mix_into(buffer, samples, at, end, layer.get("gain") or 0.7,
                           layer.get("loop") is True, layer.get("fade") or 0, layer.get("out") or 0)

        if placed > 0:
            layers = layers + 1

    if layers == 0:
        return None, "sound.mix_empty"

    peak = 0.0

    for value in buffer:
        absolute = value if value >= 0.0 else -value
        if absolute > peak:
            peak = absolute

    if peak < 1e-9:
        return None, "sound.mix_empty"

    level = 0.89 * constants.clamp_gain(gain) / peak
    buffer = [math.tanh(value * level * 1.05) for value in buffer]

    saved = out_path
    module, _ = music.engine()

    if module is not None and os.path.splitext(out_path)[1].lower() == ".mp3":
        try:
            import numpy

            audio = numpy.asarray(buffer, dtype=numpy.float32)
            saved = module.export_mp3(out_path, audio, sr=SR, bitrate=bitrate)
        except Exception as exc:
            print("mix encode failed: %s" % exc, file=sys.stderr)
            saved = None

    if saved is None or not os.path.isfile(saved):
        saved = os.path.splitext(out_path)[0] + ".wav"
        sfx.write_wav(saved, buffer)

    if not os.path.isfile(saved):
        return None, "sound.encode_failed"

    return {
        "path": saved,
        "duration_ms": duration_ms,
        "bytes": os.path.getsize(saved),
        "format": os.path.splitext(saved)[1].lower().lstrip("."),
        "layers": layers
    }, None