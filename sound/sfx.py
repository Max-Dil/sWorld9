# sound/sfx.py
import array
import math
import random
import wave

import constants

TAU = 6.283185307179586
SR = constants.SAMPLE_RATE


def _samples(ms):
    count = int(SR * ms / 1000.0)
    return count if count > 0 else 1


def _noise(count, rng):
    return [rng.uniform(-1.0, 1.0) for _ in range(count)]


def _sine(count, start_freq, end_freq=None, phase=0.0):
    out = [0.0] * count
    freq = float(start_freq)
    end = float(start_freq if end_freq is None else end_freq)
    delta = (end - freq) / max(1, count - 1)
    step = TAU / SR
    ph = phase
    for i in range(count):
        ph += freq * step
        out[i] = math.sin(ph)
        freq += delta
    return out


def _saw(count, freq, detune=1.0):
    out = [0.0] * count
    step = freq * detune / SR
    ph = 0.0
    for i in range(count):
        ph += step
        if ph >= 1.0:
            ph -= math.floor(ph)
        out[i] = 2.0 * ph - 1.0
    return out


def _square(count, freq):
    out = [0.0] * count
    step = TAU * freq / SR
    ph = 0.0
    for i in range(count):
        ph += step
        out[i] = 1.0 if math.sin(ph) >= 0.0 else -1.0
    return out


def _decay(count, tau_ms):
    out = [0.0] * count
    k = math.exp(-1000.0 / (tau_ms * SR)) if tau_ms > 0.0 else 0.0
    value = 1.0
    for i in range(count):
        out[i] = value
        value *= k
    return out


def _attack_decay(count, attack_ms, tau_ms):
    out = [0.0] * count
    attack = int(SR * attack_ms / 1000.0)
    if attack < 1:
        attack = 1
    k = math.exp(-1000.0 / (tau_ms * SR)) if tau_ms > 0.0 else 0.0
    value = 1.0
    for i in range(count):
        if i < attack:
            out[i] = i / attack
        else:
            out[i] = value
            value *= k
    return out


def _lowpass(samples, cutoff):
    out = [0.0] * len(samples)
    a = math.exp(-TAU * cutoff / SR)
    b = 1.0 - a
    value = 0.0
    for i in range(len(samples)):
        value = b * samples[i] + a * value
        out[i] = value
    return out


def _highpass(samples, cutoff):
    low = _lowpass(samples, cutoff)
    return [samples[i] - low[i] for i in range(len(samples))]


def _bandpass(samples, low_cut, high_cut):
    return _highpass(_lowpass(samples, high_cut), low_cut)


def _sweep_lowpass(samples, start_cut, end_cut):
    out = [0.0] * len(samples)
    last = max(1, len(samples) - 1)
    value = 0.0
    for i in range(len(samples)):
        cutoff = start_cut + (end_cut - start_cut) * i / last
        a = math.exp(-TAU * cutoff / SR)
        value = (1.0 - a) * samples[i] + a * value
        out[i] = value
    return out


def _apply(samples, env):
    return [samples[i] * env[i] for i in range(len(samples))]


def _mix(layers):
    count = 0
    for samples, _ in layers:
        if len(samples) > count:
            count = len(samples)
    out = [0.0] * count
    for samples, gain in layers:
        for i in range(len(samples)):
            out[i] += samples[i] * gain
    return out


def _place(buffer, samples, start, gain):
    for i in range(len(samples)):
        index = start + i
        if index >= len(buffer):
            break
        buffer[index] += samples[i] * gain


def _reverb(samples, delay_ms, feedback, mix):
    delay = int(SR * delay_ms / 1000.0)
    if delay < 1:
        delay = 1
    wet = list(samples)
    for i in range(delay, len(wet)):
        wet[i] += wet[i - delay] * feedback
    return [samples[i] * (1.0 - mix) + wet[i] * mix for i in range(len(samples))]


def _normalize(samples, gain):
    peak = 0.0
    for value in samples:
        absolute = value if value >= 0.0 else -value
        if absolute > peak:
            peak = absolute
    if peak < 1e-9:
        return samples
    scale = 0.89 * gain / peak
    return [math.tanh(samples[i] * scale * 1.15) for i in range(len(samples))]


def _tone(count, freq, attack_ms, tau_ms, detune=1.0):
    return _apply(_saw(count, freq, detune), _attack_decay(count, attack_ms, tau_ms))


def _melody(buffer, notes, attack_ms, tau_ms, gain, detune=1.0):
    start = 0
    for freq, ms in notes:
        count = _samples(ms)
        _place(buffer, _tone(count, freq, attack_ms, tau_ms, detune), start, gain)
        start += int(count * 0.82)


def _explosion(ms, rng):
    count = _samples(ms)
    body = _apply(_lowpass(_noise(count, rng), 900.0), _decay(count, 320.0))
    crack = _apply(_highpass(_noise(count, rng), 2400.0), _decay(count, 45.0))
    sub = _apply(_sine(count, 110.0, 32.0), _decay(count, 480.0))
    return _reverb(_mix([(body, 0.55), (crack, 0.35), (sub, 0.85)]), 70.0, 0.3, 0.22)


def _cannon(ms, rng):
    count = _samples(ms)
    boom = _apply(_lowpass(_noise(count, rng), 420.0), _decay(count, 420.0))
    crack = _apply(_bandpass(_noise(count, rng), 900.0, 3600.0), _decay(count, 60.0))
    sub = _apply(_sine(count, 72.0, 26.0), _decay(count, 620.0))
    return _reverb(_mix([(boom, 0.7), (crack, 0.4), (sub, 0.9)]), 95.0, 0.36, 0.26)


def _nuke(ms, rng):
    count = _samples(ms)
    crack = _apply(_highpass(_noise(count, rng), 3000.0), _decay(count, 90.0))
    body = _apply(_lowpass(_noise(count, rng), 700.0), _decay(count, 900.0))
    sub = _apply(_sine(count, 64.0, 18.0), _decay(count, 1500.0))
    tail = _apply(_lowpass(_noise(count, rng), 180.0), _attack_decay(count, 260.0, 1900.0))
    mixed = _mix([(crack, 0.5), (body, 0.6), (sub, 0.95), (tail, 0.5)])
    return _reverb(mixed, 140.0, 0.45, 0.32)


def _shot(ms, rng):
    count = _samples(ms)
    crack = _apply(_highpass(_noise(count, rng), 2600.0), _decay(count, 26.0))
    thump = _apply(_sine(count, 190.0, 80.0), _decay(count, 90.0))
    return _reverb(_mix([(crack, 0.8), (thump, 0.7)]), 45.0, 0.25, 0.18)


def _sword(ms, rng):
    count = _samples(ms)
    ring = _mix([
        (_apply(_sine(count, 2140.0), _decay(count, 150.0)), 0.4),
        (_apply(_sine(count, 3170.0), _decay(count, 110.0)), 0.3),
        (_apply(_sine(count, 4530.0), _decay(count, 70.0)), 0.2)
    ])
    scrape = _apply(_bandpass(_noise(count, rng), 1800.0, 5200.0), _decay(count, 60.0))
    return _reverb(_mix([(ring, 0.8), (scrape, 0.45)]), 35.0, 0.2, 0.15)


def _arrow(ms, rng):
    count = _samples(ms)
    air = _sweep_lowpass(_noise(count, rng), 3200.0, 700.0)
    air = _apply(air, _attack_decay(count, 60.0, 180.0))
    return _reverb(air, 30.0, 0.15, 0.1)


def _hit(ms, rng):
    count = _samples(ms)
    thud = _apply(_sine(count, 150.0, 55.0), _decay(count, 130.0))
    body = _apply(_lowpass(_noise(count, rng), 1300.0), _decay(count, 70.0))
    return _reverb(_mix([(thud, 0.9), (body, 0.5)]), 40.0, 0.2, 0.14)


def _drum(ms, rng):
    count = _samples(ms)
    kick = _apply(_sine(count, 140.0, 42.0), _decay(count, 220.0))
    skin = _apply(_bandpass(_noise(count, rng), 400.0, 2400.0), _decay(count, 40.0))
    return _reverb(_mix([(kick, 1.0), (skin, 0.35)]), 60.0, 0.22, 0.16)


def _capture(ms, rng):
    count = _samples(ms)
    out = [0.0] * count
    _place(out, _tone(_samples(760), 220.0, 40.0, 420.0), 0, 0.5)
    _place(out, _tone(_samples(700), 277.0, 40.0, 400.0), _samples(45), 0.42)
    _place(out, _tone(_samples(660), 330.0, 40.0, 380.0), _samples(90), 0.36)
    thump = _apply(_sine(count, 96.0, 48.0), _decay(count, 260.0))
    _place(out, thump, 0, 0.55)
    return _reverb(out, 80.0, 0.32, 0.26)


def _victory(ms, rng):
    count = _samples(ms)
    out = [0.0] * count
    _melody(out, [(392.0, 200.0), (523.0, 200.0), (659.0, 200.0), (784.0, 340.0)], 12.0, 320.0, 0.42)
    chord_count = _samples(900)
    chord = [0.0] * chord_count
    for freq, gain in ((392.0, 0.22), (523.0, 0.2), (659.0, 0.18), (784.0, 0.16)):
        _place(chord, _tone(chord_count, freq, 30.0, 520.0), 0, gain)
    _place(out, chord, _samples(700), 1.0)
    _place(out, _apply(_sine(_samples(600), 120.0, 60.0), _decay(_samples(600), 220.0)), 0, 0.5)
    return _reverb(out, 110.0, 0.4, 0.3)


def _defeat(ms, rng):
    count = _samples(ms)
    out = [0.0] * count
    _melody(out, [(392.0, 300.0), (330.0, 300.0), (262.0, 300.0), (196.0, 520.0)], 40.0, 420.0, 0.4)
    pad_count = _samples(1100)
    pad = [0.0] * pad_count
    for freq, gain in ((131.0, 0.24), (196.0, 0.18), (262.0, 0.14)):
        _place(pad, _apply(_sine(pad_count, freq), _attack_decay(pad_count, 220.0, 900.0)), 0, gain)
    _place(out, pad, _samples(700), 1.0)
    return _reverb(out, 130.0, 0.42, 0.34)


def _levelup(ms, rng):
    count = _samples(ms)
    out = [0.0] * count
    _melody(out, [(523.0, 120.0), (659.0, 120.0), (784.0, 120.0), (1046.0, 300.0)], 6.0, 260.0, 0.5)
    shimmer = _apply(_highpass(_noise(count, rng), 6000.0), _decay(count, 220.0))
    return _reverb(_mix([(out, 1.0), (shimmer, 0.16)]), 90.0, 0.34, 0.26)


def _revolt(ms, rng):
    count = _samples(ms)
    swell = _apply(_bandpass(_noise(count, rng), 300.0, 2400.0), _attack_decay(count, 520.0, 900.0))
    out = [0.0] * count
    _place(out, swell, 0, 0.55)
    for offset in (0, 220, 460, 720):
        drum = _apply(_sine(_samples(320), 130.0, 48.0), _decay(_samples(320), 200.0))
        _place(out, drum, _samples(offset), 0.55)
    return _reverb(out, 100.0, 0.34, 0.28)


def _claim(ms, rng):
    count = _samples(ms)
    out = [0.0] * count
    _place(out, _apply(_sine(_samples(600), 880.0), _decay(_samples(600), 260.0)), 0, 0.5)
    _place(out, _apply(_sine(_samples(520), 1320.0), _decay(_samples(520), 200.0)), _samples(90), 0.35)
    return _reverb(out, 70.0, 0.3, 0.24)


def _select(ms, rng):
    count = _samples(ms)
    return _reverb(_apply(_sine(count, 1240.0), _decay(count, 45.0)), 25.0, 0.12, 0.1)


def _error(ms, rng):
    count = _samples(ms)
    out = [0.0] * count
    tone = _apply(_square(_samples(140), 180.0), _attack_decay(_samples(140), 6.0, 120.0))
    _place(out, tone, 0, 0.5)
    _place(out, tone, _samples(200), 0.5)
    return _lowpass(out, 3200.0)


def _success(ms, rng):
    count = _samples(ms)
    out = [0.0] * count
    _place(out, _apply(_sine(_samples(320), 660.0), _decay(_samples(320), 200.0)), 0, 0.45)
    _place(out, _apply(_sine(_samples(520), 990.0), _decay(_samples(520), 260.0)), _samples(120), 0.4)
    return _reverb(out, 60.0, 0.28, 0.22)


def _warning(ms, rng):
    count = _samples(ms)
    out = [0.0] * count
    tone = _apply(_square(_samples(180), 740.0), _attack_decay(_samples(180), 8.0, 150.0))
    _place(out, tone, 0, 0.35)
    _place(out, tone, _samples(300), 0.35)
    return _lowpass(out, 4200.0)


def _whoosh(ms, rng):
    count = _samples(ms)
    air = _sweep_lowpass(_noise(count, rng), 500.0, 4200.0)
    air = _apply(air, _attack_decay(count, 180.0, 260.0))
    return _reverb(air, 50.0, 0.2, 0.14)


def _bell(ms, rng):
    count = _samples(ms)
    out = _mix([
        (_apply(_sine(count, 523.0), _decay(count, 900.0)), 0.5),
        (_apply(_sine(count, 1052.0), _decay(count, 620.0)), 0.28),
        (_apply(_sine(count, 1580.0), _decay(count, 420.0)), 0.18),
        (_apply(_sine(count, 2176.0), _decay(count, 280.0)), 0.1)
    ])
    strike = _apply(_highpass(_noise(count, rng), 4000.0), _decay(count, 18.0))
    return _reverb(_mix([(out, 1.0), (strike, 0.2)]), 120.0, 0.4, 0.3)


RECIPES = {
    "explosion": _explosion,
    "cannon": _cannon,
    "nuke": _nuke,
    "shot": _shot,
    "sword": _sword,
    "arrow": _arrow,
    "hit": _hit,
    "drum": _drum,
    "capture": _capture,
    "victory": _victory,
    "defeat": _defeat,
    "levelup": _levelup,
    "revolt": _revolt,
    "claim": _claim,
    "select": _select,
    "error": _error,
    "success": _success,
    "warning": _warning,
    "whoosh": _whoosh,
    "bell": _bell
}


def kinds():
    return sorted(RECIPES.keys())


def render(kind, ms, seed, gain):
    if kind not in RECIPES:
        return None, "sound.kind_unknown"

    if ms is None:
        ms = constants.SFX_KINDS[kind]

    if ms < constants.MIN_SFX_MS or ms > constants.MAX_SFX_MS:
        return None, "sound.ms_invalid"

    rng = random.Random(seed if seed is not None else random.SystemRandom().getrandbits(32))
    samples = RECIPES[kind](int(ms), rng)
    return _normalize(samples, constants.clamp_gain(gain)), None


def duration_ms(samples):
    return int(round(len(samples) * 1000.0 / SR))


def write_wav(path, samples):
    values = array.array("h")
    for value in samples:
        sample = int(value * 32767.0)
        if sample > 32767:
            sample = 32767
        elif sample < -32768:
            sample = -32768
        values.append(sample)
        values.append(sample)
    handle = wave.open(path, "wb")
    try:
        handle.setnchannels(constants.CHANNELS)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(values.tobytes())
    finally:
        handle.close()
    return len(samples) * constants.CHANNELS * 2 + 44