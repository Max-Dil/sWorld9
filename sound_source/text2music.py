#!/usr/bin/env python3
"""
text2music.py — Однофайловый движок генерации музыки из текста в MP3.
Принимает JSON-партитуру (в том числе прямо из ответа ИИ с markdown-блоками)
и синтезирует многодорожечный стерео-трек с инструментами, ударными и эффектами.

НОВОЕ: «Движок уникальности» (включён по умолчанию)
  • уникальный сид на каждый рендер (энтропия ОС) — два рендера никогда не совпадают;
  • мутация партитуры: проходящие ноты, смещение по ступеням лада, инверсии аккордов,
    смена режимов арпеджио, «ghost»-ноты в ударных, смена ритма;
  • гуманизация: случайные микро-сдвиги времени и громкости, рубато (плавающий темп);
  • «аналоговый дрейф»: индивидуальный строй дорожек и дрейф высоты каждой ноты;
  • случайная подстройка тембров (cutoff, resonance, attack, detune);
  • генеративный мотивный слой: новая мелодия в тональности трека
    (мотив + трансформации: сдвиг, инверсия, ретроград);
  • уникальная реверберация и тихий шумовой пол (разный в каждом рендере);
  • sidecar-файл *.json с сидом, параметрами и SHA-256 аудио — доказательство авторства/происхождения.

Зависимости:
    pip install numpy scipy lameenc
    (при отсутствии lameenc используется ffmpeg; при отсутствии ffmpeg — сохраняется WAV)

# 1. Демо-трек:
python text2music.py --demo -o demo.mp3

# 2. Партитура от ИИ (можно сохранять прямо с ```json```):
python text2music.py song.txt -o track.mp3 --bitrate 320

# 3. Управление уникальностью:
python text2music.py song.txt -o t.mp3 --variation 0.7          # сильнее мутации (0..1)
python text2music.py song.txt -o t.mp3 --seed 12345             # воспроизвести конкретную версию
python text2music.py song.txt -o t.mp3 --no-generative          # без доп. мелодии
python text2music.py song.txt -o t.mp3 --no-unique              # оригинальная партитура 1-в-1
"""

import argparse
import copy
import hashlib
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import wave
from typing import Any, Dict, List, Optional, Tuple

import numpy as np

try:
    from scipy import signal as scipy_signal
    HAS_SCIPY = True
except ImportError:
    HAS_SCIPY = False

try:
    import lameenc
    HAS_LAMEENC = True
except ImportError:
    HAS_LAMEENC = False


# =============================================================================
# 1. МУЗЫКАЛЬНАЯ ТЕОРИЯ: НОТЫ И АККОРДЫ
# =============================================================================

NOTE_OFFSETS = {
    "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3,
    "E": 4, "Fb": 4, "E#": 5, "F": 5, "F#": 6, "Gb": 6,
    "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10,
    "B": 11, "Cb": 11, "B#": 0,
}

CHORD_INTERVALS = {
    "": [0, 4, 7],
    "maj": [0, 4, 7],
    "m": [0, 3, 7],
    "min": [0, 3, 7],
    "5": [0, 7],
    "dim": [0, 3, 6],
    "aug": [0, 4, 8],
    "+": [0, 4, 8],
    "sus2": [0, 2, 7],
    "sus4": [0, 5, 7],
    "sus": [0, 5, 7],
    "6": [0, 4, 7, 9],
    "m6": [0, 3, 7, 9],
    "7": [0, 4, 7, 10],
    "dom7": [0, 4, 7, 10],
    "maj7": [0, 4, 7, 11],
    "M7": [0, 4, 7, 11],
    "m7": [0, 3, 7, 10],
    "min7": [0, 3, 7, 10],
    "dim7": [0, 3, 6, 9],
    "m7b5": [0, 3, 6, 10],
    "mmaj7": [0, 3, 7, 11],
    "add9": [0, 4, 7, 14],
    "madd9": [0, 3, 7, 14],
    "9": [0, 4, 7, 10, 14],
    "maj9": [0, 4, 7, 11, 14],
    "m9": [0, 3, 7, 10, 14],
    "11": [0, 4, 7, 10, 14, 17],
    "m11": [0, 3, 7, 10, 14, 17],
    "13": [0, 4, 7, 10, 14, 21],
    "7sus4": [0, 5, 7, 10],
}

NOTE_RE = re.compile(r"^([A-Ga-g])([#b]?)(-?\d+)$")
CHORD_RE = re.compile(r"^([A-Ga-g][#b]?)([^/@]*)(?:/([A-Ga-g][#b]?))?(?:@(-?\d+))?$")


def note_to_midi(note: str) -> int:
    m = NOTE_RE.match(note.strip())
    if not m:
        raise ValueError(f"Некорректная нота: '{note}'")
    name = m.group(1).upper() + m.group(2)
    octave = int(m.group(3))
    return (octave + 1) * 12 + NOTE_OFFSETS[name]


def midi_to_freq(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def parse_chord_to_midis(chord_expr: str, default_octave: int = 4) -> List[int]:
    """Разбирает строку вида 'Am7@3', 'Cmaj7', 'G/B@3' в список MIDI-номеров."""
    expr = chord_expr.strip()
    m = CHORD_RE.match(expr)
    if not m:
        raise ValueError(f"Некорректный аккорд: '{chord_expr}'")
    root_name = m.group(1)[0].upper() + m.group(1)[1:]
    quality = (m.group(2) or "").strip()
    bass_name = m.group(3)
    octave = int(m.group(4)) if m.group(4) is not None else default_octave

    intervals = CHORD_INTERVALS.get(quality)
    if intervals is None:
        intervals = CHORD_INTERVALS.get(quality.lower(), [0, 4, 7])

    root_midi = (octave + 1) * 12 + NOTE_OFFSETS[root_name]
    midis = [root_midi + iv for iv in intervals]

    if bass_name:
        bn = bass_name[0].upper() + bass_name[1:]
        bass_midi = octave * 12 + NOTE_OFFSETS[bn]
        while bass_midi >= root_midi:
            bass_midi -= 12
        midis.insert(0, bass_midi)

    return midis


def expand_note_spec(spec: Any, transpose: int = 0) -> Tuple[str, List[int], Optional[dict]]:
    """
    Возвращает (тип, [midi...], meta).
    Поддерживает:
      - "C4"
      - ["C4", "E4", "G4"]
      - "chord:Am7@3"
      - "arp:Am7@4:up:0.25"
    """
    if isinstance(spec, (int, float)):
        return "notes", [int(spec) + transpose], None

    if isinstance(spec, list):
        midis = []
        for item in spec:
            if isinstance(item, (int, float)):
                midis.append(int(item) + transpose)
            else:
                midis.append(note_to_midi(str(item)) + transpose)
        return "notes", midis, None

    s = str(spec).strip()
    if s.lower().startswith("chord:"):
        midis = parse_chord_to_midis(s[6:])
        return "notes", [m + transpose for m in midis], None

    if s.lower().startswith("arp:"):
        parts = s.split(":")
        chord_part = parts[1] if len(parts) > 1 else "C@4"
        mode = parts[2].lower() if len(parts) > 2 else "up"
        step = float(parts[3]) if len(parts) > 3 else 0.25
        midis = [m + transpose for m in parse_chord_to_midis(chord_part)]
        return "arp", midis, {"mode": mode, "step": max(0.0625, step)}

    return "notes", [note_to_midi(s) + transpose], None


# =============================================================================
# 2. DSP-УТИЛИТЫ: ФИЛЬТРЫ, ОГИБАЮЩИЕ, ЭФФЕКТЫ
# =============================================================================

def make_adsr(
    n_hold: int,
    sr: int,
    attack: float,
    decay: float,
    sustain: float,
    release: float,
) -> np.ndarray:
    a_n = max(1, int(attack * sr))
    d_n = max(1, int(decay * sr))
    r_n = max(1, int(release * sr))
    n_hold = max(1, n_hold)

    env_hold = np.empty(n_hold, dtype=np.float64)
    if n_hold <= a_n:
        env_hold[:] = np.linspace(0.0, 1.0, n_hold, endpoint=False)
        end_level = float(env_hold[-1]) if n_hold > 0 else 0.0
    elif n_hold <= a_n + d_n:
        env_hold[:a_n] = np.linspace(0.0, 1.0, a_n, endpoint=False)
        rem = n_hold - a_n
        decay_curve = sustain + (1.0 - sustain) * np.exp(-5.0 * np.arange(d_n) / d_n)
        env_hold[a_n:] = decay_curve[:rem]
        end_level = float(env_hold[-1])
    else:
        env_hold[:a_n] = np.linspace(0.0, 1.0, a_n, endpoint=False)
        env_hold[a_n : a_n + d_n] = sustain + (1.0 - sustain) * np.exp(
            -5.0 * np.arange(d_n) / d_n
        )
        env_hold[a_n + d_n :] = sustain
        end_level = sustain

    rel_curve = end_level * np.exp(-6.0 * np.arange(r_n) / r_n)
    # Плавное обнуление последних 2 мс для защиты от щелчков
    fade = min(r_n, max(1, int(0.002 * sr)))
    rel_curve[-fade:] *= np.linspace(1.0, 0.0, fade)

    return np.concatenate([env_hold, rel_curve])


def biquad_filter(
    audio: np.ndarray,
    sr: int,
    cutoff: float,
    q: float = 0.707,
    ftype: str = "lowpass",
) -> np.ndarray:
    cutoff = float(np.clip(cutoff, 25.0, sr * 0.46))
    q = float(np.clip(q, 0.4, 12.0))

    if HAS_SCIPY:
        w0 = 2.0 * math.pi * cutoff / sr
        cos_w0 = math.cos(w0)
        sin_w0 = math.sin(w0)
        alpha = sin_w0 / (2.0 * q)

        if ftype == "highpass":
            b0 = (1.0 + cos_w0) / 2.0
            b1 = -(1.0 + cos_w0)
            b2 = (1.0 + cos_w0) / 2.0
        elif ftype == "bandpass":
            b0 = alpha
            b1 = 0.0
            b2 = -alpha
        else:  # lowpass
            b0 = (1.0 - cos_w0) / 2.0
            b1 = 1.0 - cos_w0
            b2 = (1.0 - cos_w0) / 2.0

        a0 = 1.0 + alpha
        a1 = -2.0 * cos_w0
        a2 = 1.0 - alpha

        b = np.array([b0 / a0, b1 / a0, b2 / a0], dtype=np.float64)
        a = np.array([1.0, a1 / a0, a2 / a0], dtype=np.float64)

        if audio.ndim == 1:
            return scipy_signal.lfilter(b, a, audio)
        out = np.empty_like(audio)
        for ch in range(audio.shape[1]):
            out[:, ch] = scipy_signal.lfilter(b, a, audio[:, ch])
        return out

    # Чистый NumPy FFT-фоллбек (быстрый и без циклов)
    n = audio.shape[0]
    n_fft = 1 << (n - 1).bit_length()
    freqs = np.fft.rfftfreq(n_fft, d=1.0 / sr)
    ratio = freqs / cutoff
    q_safe = min(q, 3.0)

    if ftype == "highpass":
        inv_r = np.where(freqs > 1e-6, cutoff / np.maximum(freqs, 1e-6), 1e6)
        mag = 1.0 / np.sqrt((1.0 - inv_r**2) ** 2 + (inv_r / q_safe) ** 2)
        mag[0] = 0.0
    elif ftype == "bandpass":
        bw = max(cutoff / q_safe, 30.0)
        mag = 1.0 / np.sqrt(1.0 + ((freqs - cutoff) / (bw * 0.5)) ** 2)
    else:
        mag = 1.0 / np.sqrt((1.0 - ratio**2) ** 2 + (ratio / q_safe) ** 2)

    if audio.ndim == 1:
        spec = np.fft.rfft(audio, n=n_fft)
        return np.fft.irfft(spec * mag, n=n_fft)[:n]
    out = np.empty_like(audio)
    for ch in range(audio.shape[1]):
        spec = np.fft.rfft(audio[:, ch], n=n_fft)
        out[:, ch] = np.fft.irfft(spec * mag, n=n_fft)[:n]
    return out


def apply_filter_envelope(
    sig: np.ndarray,
    sr: int,
    base_cutoff: float,
    env_amount: float,
    env_decay: float,
    q: float,
    ftype: str = "lowpass",
) -> np.ndarray:
    """Быстрая огибающая фильтра через кроссфейд двух полос (без пошаговых циклов)."""
    if abs(env_amount) < 30.0:
        return biquad_filter(sig, sr, base_cutoff, q=q, ftype=ftype)

    peak_cutoff = float(np.clip(base_cutoff + env_amount, 60.0, sr * 0.45))
    low_sig = biquad_filter(sig, sr, base_cutoff, q=q, ftype=ftype)
    high_sig = biquad_filter(sig, sr, peak_cutoff, q=max(0.7, q * 0.85), ftype=ftype)

    t = np.arange(sig.shape[0], dtype=np.float64) / sr
    morph = np.exp(-t / max(0.015, env_decay))
    if sig.ndim == 2:
        morph = morph[:, None]
    return low_sig * (1.0 - morph) + high_sig * morph


def apply_drive(sig: np.ndarray, drive: float) -> np.ndarray:
    if drive <= 0.001:
        return sig
    gain = 1.0 + drive * 9.0
    return np.tanh(sig * gain) / math.tanh(gain)


def apply_chorus(stereo: np.ndarray, sr: int, mix: float) -> np.ndarray:
    if mix <= 0.001:
        return stereo
    n = stereo.shape[0]
    t = np.arange(n, dtype=np.float64)
    lfo_l = (0.014 + 0.004 * np.sin(2.0 * math.pi * 0.85 * t / sr)) * sr
    lfo_r = (0.017 + 0.004 * np.sin(2.0 * math.pi * 1.05 * t / sr + 1.7)) * sr

    idx_l = np.clip(t - lfo_l, 0, n - 1)
    idx_r = np.clip(t - lfo_r, 0, n - 1)
    base_idx = np.arange(n, dtype=np.float64)

    wet_l = np.interp(idx_l, base_idx, stereo[:, 0])
    wet_r = np.interp(idx_r, base_idx, stereo[:, 1])
    wet = np.column_stack([wet_l, wet_r])
    return stereo * (1.0 - 0.35 * mix) + wet * (0.65 * mix)


def apply_pingpong_delay(
    stereo: np.ndarray,
    sr: int,
    delay_sec: float,
    feedback: float,
    mix: float,
) -> np.ndarray:
    if mix <= 0.001 or delay_sec <= 0.01:
        return stereo
    delay_samples = max(1, int(delay_sec * sr))
    feedback = float(np.clip(feedback, 0.0, 0.82))
    n = stereo.shape[0]
    wet = np.zeros_like(stereo)

    # Легкий фильтр обратной связи (эффект аналогового дилея)
    tap_src = biquad_filter(stereo, sr, 4200.0, q=0.7, ftype="lowpass")
    tap_gain = 1.0
    offset = delay_samples
    swap = False

    while offset < n and tap_gain > 0.005:
        length = n - offset
        if swap:
            wet[offset:, 0] += tap_src[:length, 1] * tap_gain
            wet[offset:, 1] += tap_src[:length, 0] * tap_gain
        else:
            wet[offset:, 0] += tap_src[:length, 0] * tap_gain
            wet[offset:, 1] += tap_src[:length, 1] * tap_gain
        tap_gain *= feedback
        offset += delay_samples
        swap = not swap

    return stereo + wet * mix


def apply_convolution_reverb(
    stereo: np.ndarray,
    sr: int,
    decay_sec: float = 2.0,
    damping_hz: float = 5500.0,
    seed: int = 42,
) -> np.ndarray:
    """Студийная стерео-реверберация (ранние отражения + плотный хвост через FFT).
    seed делает импульсную характеристику «комнаты» уникальной для каждого рендера."""
    n_in = stereo.shape[0]
    ir_len = max(int(0.5 * sr), int(decay_sec * sr))
    rng = np.random.default_rng(seed)

    t = np.arange(ir_len, dtype=np.float64) / sr
    env = np.exp(-6.5 * t / max(0.3, decay_sec))
    # Небольшой pre-delay 18 мс для чистоты атаки
    predelay = int(0.018 * sr)

    ir = np.zeros((ir_len, 2), dtype=np.float64)
    # Ранние отражения (слегка случайные времена -> уникальная «комната»)
    early_taps = [
        (0.019, 0.35, 0.15), (0.027, 0.12, 0.32),
        (0.038, 0.25, 0.18), (0.051, 0.14, 0.24),
        (0.067, 0.18, 0.16),
    ]
    for sec, gl, gr in early_taps:
        if seed != 42:
            sec = sec * float(rng.uniform(0.9, 1.12))
        idx = int(sec * sr)
        if idx < ir_len:
            ir[idx, 0] += gl
            ir[idx, 1] += gr

    # Поздний диффузный хвост
    noise = rng.standard_normal((ir_len, 2))
    fade_in = np.minimum(1.0, np.arange(ir_len) / max(1, int(0.04 * sr)))
    tail = noise * (env * fade_in)[:, None] * 0.18
    if predelay < ir_len:
        ir[predelay:] += tail[: ir_len - predelay]

    # Смягчаем высокие частоты в хвосте реверберации
    ir = biquad_filter(ir, sr, damping_hz, q=0.7, ftype="lowpass")
    ir = biquad_filter(ir, sr, 120.0, q=0.7, ftype="highpass")

    # Нормализация энергии IR
    energy = math.sqrt(float(np.mean(np.sum(ir**2, axis=0))))
    if energy > 1e-9:
        ir /= energy * 1.4

    n_fft = 1 << (n_in + ir_len - 1).bit_length()
    out = np.zeros_like(stereo)
    for ch in range(2):
        spec_sig = np.fft.rfft(stereo[:, ch], n=n_fft)
        spec_ir = np.fft.rfft(ir[:, ch], n=n_fft)
        out[:, ch] = np.fft.irfft(spec_sig * spec_ir, n=n_fft)[:n_in]
    return out


# =============================================================================
# 3. СИНТЕЗАТОР ИНСТРУМЕНТОВ И УДАРНЫХ
# =============================================================================

PRESETS: Dict[str, Dict[str, Any]] = {
    "piano": {
        "engine": "piano", "attack": 0.004, "decay": 0.65, "sustain": 0.25, "release": 0.35,
        "cutoff": 4200, "filter_env": 3200, "filter_decay": 0.28, "resonance": 0.75,
        "volume": 0.8, "reverb": 0.25,
    },
    "epiano": {
        "engine": "fm", "fm_ratio": 1.0, "fm_index": 2.4, "fm_decay": 0.45, "fm_bell": 0.22,
        "attack": 0.005, "decay": 0.8, "sustain": 0.35, "release": 0.4,
        "cutoff": 5500, "resonance": 0.7, "chorus": 0.28, "volume": 0.78, "reverb": 0.28,
    },
    "guitar": {
        "engine": "pluck", "pluck_damping": 0.9955, "pluck_brightness": 0.82,
        "attack": 0.002, "decay": 0.9, "sustain": 0.45, "release": 0.28,
        "cutoff": 6500, "resonance": 0.7, "volume": 0.85, "reverb": 0.22,
    },
    "electric_guitar": {
        "engine": "pluck", "pluck_damping": 0.9975, "pluck_brightness": 0.95,
        "attack": 0.002, "decay": 1.1, "sustain": 0.6, "release": 0.22,
        "cutoff": 3400, "resonance": 1.2, "drive": 0.65, "chorus": 0.15,
        "volume": 0.68, "reverb": 0.22,
    },
    "bass_guitar": {
        "engine": "pluck", "pluck_damping": 0.996, "pluck_brightness": 0.45,
        "attack": 0.003, "decay": 0.55, "sustain": 0.4, "release": 0.15,
        "cutoff": 1400, "resonance": 0.9, "drive": 0.12, "volume": 0.95, "reverb": 0.03,
    },
    "synth_bass": {
        "engine": "subtractive", "wave": "saw", "sub_mix": 0.55, "unison": 2, "detune": 7.0,
        "attack": 0.005, "decay": 0.22, "sustain": 0.55, "release": 0.12,
        "cutoff": 320, "filter_env": 1800, "filter_decay": 0.16, "resonance": 1.8,
        "drive": 0.18, "volume": 0.88, "reverb": 0.02,
    },
    "sub_bass": {
        "engine": "subtractive", "wave": "sine", "sub_mix": 0.0, "unison": 1, "detune": 0.0,
        "attack": 0.008, "decay": 0.2, "sustain": 0.85, "release": 0.18,
        "cutoff": 260, "resonance": 0.7, "drive": 0.15, "volume": 0.95, "reverb": 0.0,
    },
    "acid_bass": {
        "engine": "subtractive", "wave": "saw", "sub_mix": 0.2, "unison": 1, "detune": 0.0,
        "attack": 0.003, "decay": 0.18, "sustain": 0.35, "release": 0.08,
        "cutoff": 280, "filter_env": 2900, "filter_decay": 0.14, "resonance": 5.5,
        "drive": 0.45, "volume": 0.8, "reverb": 0.08,
    },
    "supersaw": {
        "engine": "subtractive", "wave": "saw", "unison": 5, "detune": 16.0, "width": 0.85,
        "attack": 0.02, "decay": 0.35, "sustain": 0.75, "release": 0.35,
        "cutoff": 5500, "filter_env": 2200, "filter_decay": 0.25, "resonance": 0.9,
        "volume": 0.65, "reverb": 0.32,
    },
    "pad": {
        "engine": "subtractive", "wave": "saw", "unison": 5, "detune": 14.0, "width": 0.95,
        "attack": 0.45, "decay": 0.6, "sustain": 0.82, "release": 1.1,
        "cutoff": 1800, "filter_env": 600, "filter_decay": 0.9, "resonance": 0.8,
        "chorus": 0.4, "volume": 0.55, "reverb": 0.48,
    },
    "strings": {
        "engine": "subtractive", "wave": "saw", "unison": 5, "detune": 11.0, "width": 0.8,
        "vibrato_rate": 5.2, "vibrato_depth": 0.0045,
        "attack": 0.28, "decay": 0.4, "sustain": 0.85, "release": 0.7,
        "cutoff": 2800, "resonance": 0.75, "chorus": 0.25, "volume": 0.6, "reverb": 0.45,
    },
    "lead": {
        "engine": "subtractive", "wave": "saw", "sub_mix": 0.25, "unison": 3, "detune": 9.0,
        "width": 0.5, "vibrato_rate": 5.6, "vibrato_depth": 0.005,
        "attack": 0.01, "decay": 0.25, "sustain": 0.75, "release": 0.22,
        "cutoff": 3200, "filter_env": 2600, "filter_decay": 0.18, "resonance": 1.6,
        "drive": 0.15, "delay_mix": 0.22, "delay_beats": 0.75, "delay_feedback": 0.35,
        "volume": 0.72, "reverb": 0.28,
    },
    "pluck": {
        "engine": "subtractive", "wave": "saw", "unison": 3, "detune": 8.0, "width": 0.6,
        "attack": 0.003, "decay": 0.22, "sustain": 0.08, "release": 0.2,
        "cutoff": 500, "filter_env": 4500, "filter_decay": 0.14, "resonance": 1.4,
        "delay_mix": 0.25, "delay_beats": 0.75, "delay_feedback": 0.38,
        "volume": 0.75, "reverb": 0.3,
    },
    "bell": {
        "engine": "fm", "fm_ratio": 3.5, "fm_index": 4.2, "fm_decay": 0.6, "fm_bell": 0.0,
        "attack": 0.002, "decay": 1.1, "sustain": 0.08, "release": 0.9,
        "cutoff": 9000, "resonance": 0.7, "volume": 0.62, "reverb": 0.45,
    },
    "organ": {
        "engine": "organ", "attack": 0.012, "decay": 0.08, "sustain": 0.95, "release": 0.09,
        "cutoff": 4500, "resonance": 0.7, "chorus": 0.35, "drive": 0.12,
        "volume": 0.68, "reverb": 0.25,
    },
    "flute": {
        "engine": "flute", "vibrato_rate": 5.0, "vibrato_depth": 0.006,
        "attack": 0.09, "decay": 0.2, "sustain": 0.85, "release": 0.25,
        "cutoff": 4800, "resonance": 0.7, "volume": 0.72, "reverb": 0.38,
    },
    "brass": {
        "engine": "subtractive", "wave": "saw", "unison": 4, "detune": 10.0, "width": 0.6,
        "attack": 0.06, "decay": 0.25, "sustain": 0.78, "release": 0.25,
        "cutoff": 900, "filter_env": 3400, "filter_decay": 0.35, "resonance": 1.3,
        "drive": 0.15, "volume": 0.7, "reverb": 0.3,
    },
    "chiptune": {
        "engine": "subtractive", "wave": "pulse", "pulse_width": 0.25, "unison": 1,
        "attack": 0.002, "decay": 0.12, "sustain": 0.65, "release": 0.06,
        "cutoff": 8500, "resonance": 0.7, "volume": 0.65, "reverb": 0.08,
    },
    "drums": {
        "engine": "drums", "volume": 0.92, "reverb": 0.12,
    },
}


def generate_waveform(phase: np.ndarray, wave_type: str, pulse_width: float = 0.5) -> np.ndarray:
    if wave_type == "sine":
        return np.sin(phase)
    frac = (phase / (2.0 * math.pi)) % 1.0
    if wave_type == "saw":
        return 2.0 * frac - 1.0
    if wave_type == "square":
        return np.where(frac < 0.5, 1.0, -1.0)
    if wave_type == "pulse":
        return np.where(frac < pulse_width, 1.0, -1.0)
    if wave_type == "triangle":
        return 4.0 * np.abs(frac - 0.5) - 1.0
    return np.sin(phase)


def synth_karplus_strong(
    freq: float,
    total_samples: int,
    sr: int,
    damping: float = 0.996,
    brightness: float = 0.85,
    rng: Optional[np.random.Generator] = None,
) -> np.ndarray:
    """Быстрый векторный алгоритм Карплуса-Стронга с точным строем."""
    if rng is None:
        rng = np.random.default_rng()
    freq = max(32.0, min(freq, 4000.0))
    exact_period = sr / freq
    L = max(3, int(round(exact_period)))
    effective_sr = L * freq
    target_eff_samples = int(math.ceil(total_samples * (effective_sr / sr))) + L
    num_periods = max(2, int(math.ceil(target_eff_samples / L)))

    # Возбуждение струны (фильтрация начального шумового импульса)
    buf = rng.uniform(-1.0, 1.0, L)
    buf -= np.mean(buf)
    if brightness < 0.98:
        passes = max(1, int((1.0 - brightness) * 6))
        for _ in range(passes):
            buf = 0.5 * (buf + np.roll(buf, 1))

    out_eff = np.empty(num_periods * L, dtype=np.float64)
    # Частотно-зависимое затухание, чтобы верхние ноты не звучали неестественно долго
    freq_damp = damping ** (1.0 + max(0.0, (freq - 220.0) / 1400.0))
    blend = 0.5 + 0.45 * (1.0 - brightness)

    for p in range(num_periods):
        out_eff[p * L : (p + 1) * L] = buf
        buf = ((1.0 - blend) * buf + blend * np.roll(buf, 1)) * freq_damp

    # Ресемплинг к точному sample rate для идеального строя
    x_old = np.linspace(0.0, 1.0, len(out_eff))
    x_new = np.linspace(0.0, total_samples / (len(out_eff) * (sr / effective_sr)), total_samples)
    sig = np.interp(x_new, x_old, out_eff)
    return sig


def synth_note(
    freq: float,
    duration_sec: float,
    velocity: float,
    params: Dict[str, Any],
    sr: int,
    rng: np.random.Generator,
) -> np.ndarray:
    """Синтезирует одну ноту в стерео (N, 2)."""
    engine = params.get("engine", "subtractive")
    attack = float(params.get("attack", 0.01))
    decay = float(params.get("decay", 0.25))
    sustain = float(params.get("sustain", 0.7))
    release = float(params.get("release", 0.25))

    n_hold = max(1, int(duration_sec * sr))
    env = make_adsr(n_hold, sr, attack, decay, sustain, release)
    total_n = len(env)
    t = np.arange(total_n, dtype=np.float64) / sr

    vib_rate = float(params.get("vibrato_rate", 0.0))
    vib_depth = float(params.get("vibrato_depth", 0.0))

    if vib_rate > 0.0 and vib_depth > 0.0:
        vib_fade = np.minimum(1.0, t / 0.35)
        inst_freq = freq * (1.0 + vib_depth * vib_fade * np.sin(2.0 * math.pi * vib_rate * t))
        base_phase = 2.0 * math.pi * np.cumsum(inst_freq) / sr
    else:
        base_phase = 2.0 * math.pi * freq * t

    stereo = np.zeros((total_n, 2), dtype=np.float64)

    if engine == "piano":
        # Богатый гармонический спектр + короткий удар молоточка
        harmonics = [(1, 1.0, 1.0), (2, 0.48, 1.4), (3, 0.25, 2.0),
                     (4, 0.14, 2.8), (5, 0.07, 3.6), (6, 0.04, 4.5)]
        mono = np.zeros(total_n, dtype=np.float64)
        for h, amp, damp in harmonics:
            if freq * h < sr * 0.45:
                h_env = np.exp(-t * damp * (1.0 + freq / 700.0))
                mono += amp * h_env * np.sin(base_phase * h)
        # Легкий FM-транзиент молоточка
        hammer = 0.28 * np.exp(-t / 0.025) * np.sin(base_phase + 2.5 * np.exp(-t / 0.015) * np.sin(base_phase * 2.0))
        mono = (mono + hammer) * 0.55
        stereo[:, 0] = mono
        stereo[:, 1] = mono

    elif engine == "fm":
        ratio = float(params.get("fm_ratio", 2.0))
        index = float(params.get("fm_index", 3.0)) * (0.5 + 0.5 * velocity)
        fm_decay = float(params.get("fm_decay", 0.4))
        mod_env = index * np.exp(-t / max(0.02, fm_decay))
        modulator = mod_env * np.sin(base_phase * ratio)
        mono = np.sin(base_phase + modulator)
        bell_amt = float(params.get("fm_bell", 0.0))
        if bell_amt > 0.0:
            mono += bell_amt * np.exp(-t / 0.08) * np.sin(base_phase * 14.0)
        mono *= 0.72
        stereo[:, 0] = mono
        stereo[:, 1] = mono

    elif engine == "pluck":
        damping = float(params.get("pluck_damping", 0.996))
        brightness = float(params.get("pluck_brightness", 0.85)) * (0.6 + 0.4 * velocity)
        mono = synth_karplus_strong(freq, total_n, sr, damping=damping, brightness=brightness, rng=rng)
        stereo[:, 0] = mono
        stereo[:, 1] = mono

    elif engine == "organ":
        drawbars = [(0.5, 0.45), (1.0, 0.85), (1.5, 0.3), (2.0, 0.6), (3.0, 0.25), (4.0, 0.3), (6.0, 0.12)]
        mono = np.zeros(total_n, dtype=np.float64)
        for mult, amp in drawbars:
            if freq * mult < sr * 0.45:
                mono += amp * np.sin(base_phase * mult)
        mono *= 0.42
        stereo[:, 0] = mono
        stereo[:, 1] = mono

    elif engine == "flute":
        mono = np.sin(base_phase) + 0.22 * np.sin(base_phase * 2.0) + 0.06 * np.sin(base_phase * 3.0)
        breath = rng.standard_normal(total_n) * 0.12
        breath = biquad_filter(breath, sr, min(freq * 2.2, 5000.0), q=1.5, ftype="bandpass")
        breath_env = np.exp(-t / 0.18) + 0.25
        mono = (mono + breath * breath_env) * 0.65
        stereo[:, 0] = mono
        stereo[:, 1] = mono

    else:  # subtractive (saw, square, triangle, sine, pulse, unison supersaw)
        wave_type = params.get("wave", "saw")
        pulse_w = float(params.get("pulse_width", 0.5))
        unison = max(1, int(params.get("unison", 1)))
        detune_cents = float(params.get("detune", 0.0))
        width = float(params.get("width", 0.5))
        sub_mix = float(params.get("sub_mix", 0.0))

        if unison == 1:
            mono = generate_waveform(base_phase, wave_type, pulse_w)
            stereo[:, 0] = mono
            stereo[:, 1] = mono
        else:
            offsets = np.linspace(-detune_cents, detune_cents, unison)
            pans = np.linspace(-width, width, unison)
            norm = 1.0 / math.sqrt(unison)
            for c_off, p in zip(offsets, pans):
                factor = 2.0 ** (c_off / 1200.0)
                rand_phi = float(rng.uniform(0.0, 2.0 * math.pi))
                v_sig = generate_waveform(base_phase * factor + rand_phi, wave_type, pulse_w) * norm
                ang = (p + 1.0) * (math.pi / 4.0)
                stereo[:, 0] += v_sig * math.cos(ang)
                stereo[:, 1] += v_sig * math.sin(ang)

        if sub_mix > 0.0:
            sub = np.sin(base_phase * 0.5) * sub_mix
            stereo[:, 0] += sub
            stereo[:, 1] += sub
            stereo /= (1.0 + 0.6 * sub_mix)

    # Применяем фильтр с огибающей (зависит от velocity для живости)
    cutoff = float(params.get("cutoff", 8000.0))
    filter_env = float(params.get("filter_env", 0.0)) * (0.35 + 0.65 * velocity)
    filter_decay = float(params.get("filter_decay", 0.25))
    resonance = float(params.get("resonance", 0.707))
    ftype = params.get("filter_type", "lowpass")

    if cutoff < sr * 0.42 or abs(filter_env) > 30.0:
        stereo = apply_filter_envelope(stereo, sr, cutoff, filter_env, filter_decay, resonance, ftype)

    # Огибающая амплитуды и динамика
    vel_gain = 0.25 + 0.75 * (velocity ** 1.2)
    stereo *= (env * vel_gain)[:, None]
    return stereo


def synth_drum(
    drum_type: str,
    velocity: float,
    sr: int,
    rng: np.random.Generator,
) -> np.ndarray:
    """Синтез полноценной ударной установки (стерео)."""
    name = drum_type.lower().strip()
    aliases = {
        "bd": "kick", "bassdrum": "kick", "808": "kick_808",
        "sd": "snare", "sn": "snare", "cp": "clap",
        "hh": "hihat_closed", "ch": "hihat_closed", "hat": "hihat_closed",
        "oh": "hihat_open", "openhat": "hihat_open",
        "cr": "crash", "cymbal": "crash", "rd": "ride",
        "lt": "tom_low", "mt": "tom_mid", "ht": "tom_high",
        "rm": "rim", "sh": "shaker", "cb": "cowbell",
    }
    name = aliases.get(name, name)

    if name == "kick":
        n = int(0.38 * sr)
        t = np.arange(n) / sr
        f = 46.0 + 115.0 * np.exp(-t / 0.032)
        phase = 2.0 * math.pi * np.cumsum(f) / sr
        body = np.sin(phase) * np.exp(-t / 0.12)
        click = np.sin(2.0 * math.pi * 1600.0 * t) * np.exp(-t / 0.004) * 0.35
        mono = np.tanh((body + click) * 1.65) * 0.95

    elif name == "kick_808":
        n = int(0.85 * sr)
        t = np.arange(n) / sr
        f = 38.0 + 95.0 * np.exp(-t / 0.038)
        phase = 2.0 * math.pi * np.cumsum(f) / sr
        mono = np.tanh(np.sin(phase) * 1.45) * np.exp(-t / 0.38) * 0.95

    elif name == "snare":
        n = int(0.28 * sr)
        t = np.arange(n) / sr
        f = 135.0 + 95.0 * np.exp(-t / 0.025)
        body = np.sin(2.0 * math.pi * np.cumsum(f) / sr) * np.exp(-t / 0.065) * 0.65
        noise = rng.standard_normal(n)
        noise = biquad_filter(noise, sr, 2400.0, q=0.8, ftype="highpass")
        noise = biquad_filter(noise, sr, 9500.0, q=0.7, ftype="lowpass")
        snare_wire = noise * np.exp(-t / 0.095) * 0.85
        mono = np.tanh((body + snare_wire) * 1.35) * 0.85

    elif name == "clap":
        n = int(0.32 * sr)
        t = np.arange(n) / sr
        noise = rng.standard_normal(n)
        noise = biquad_filter(noise, sr, 1350.0, q=1.1, ftype="bandpass")
        env = np.zeros(n)
        for ms in (0.0, 0.011, 0.022, 0.032):
            idx = int(ms * sr)
            rem = n - idx
            if rem > 0:
                env[idx:] += np.exp(-np.arange(rem) / (0.012 * sr)) * 0.55
        tail_idx = int(0.032 * sr)
        env[tail_idx:] += np.exp(-np.arange(n - tail_idx) / (0.085 * sr)) * 0.6
        mono = np.tanh(noise * env * 2.2) * 0.78

    elif name in ("hihat_closed", "hihat_open"):
        is_open = name == "hihat_open"
        dur = 0.42 if is_open else 0.065
        decay_tau = 0.14 if is_open else 0.018
        n = int(dur * sr)
        t = np.arange(n) / sr
        metal = np.zeros(n)
        for mf in (205.3, 304.4, 369.6, 522.7, 540.0, 800.0):
            metal += np.sign(np.sin(2.0 * math.pi * mf * t))
        sig = metal * 0.12 + rng.standard_normal(n) * 0.65
        sig = biquad_filter(sig, sr, 6800.0, q=0.8, ftype="highpass")
        mono = sig * np.exp(-t / decay_tau) * (0.48 if is_open else 0.42)

    elif name == "crash":
        n = int(1.9 * sr)
        t = np.arange(n) / sr
        metal = sum(np.sign(np.sin(2.0 * math.pi * mf * t)) for mf in (311.0, 466.0, 622.0, 830.0)) * 0.08
        sig = metal + rng.standard_normal(n) * 0.7
        sig = biquad_filter(sig, sr, 4200.0, q=0.7, ftype="highpass")
        mono = sig * np.exp(-t / 0.55) * 0.48

    elif name == "ride":
        n = int(0.95 * sr)
        t = np.arange(n) / sr
        bell = (
            np.sin(2.0 * math.pi * 2450.0 * t) * 0.35
            + np.sin(2.0 * math.pi * 3890.0 * t) * 0.25
            + rng.standard_normal(n) * 0.35
        )
        bell = biquad_filter(bell, sr, 3000.0, q=0.8, ftype="highpass")
        mono = bell * np.exp(-t / 0.28) * 0.42

    elif name in ("tom_low", "tom_mid", "tom_high"):
        f_map = {"tom_low": (105.0, 58.0), "tom_mid": (160.0, 92.0), "tom_high": (225.0, 135.0)}
        f_hi, f_lo = f_map[name]
        n = int(0.38 * sr)
        t = np.arange(n) / sr
        f = f_lo + (f_hi - f_lo) * np.exp(-t / 0.045)
        mono = np.sin(2.0 * math.pi * np.cumsum(f) / sr) * np.exp(-t / 0.13) * 0.85

    elif name == "rim":
        n = int(0.05 * sr)
        t = np.arange(n) / sr
        mono = (
            np.sin(2.0 * math.pi * 1750.0 * t) * 0.6
            + np.sin(2.0 * math.pi * 460.0 * t) * 0.5
            + rng.standard_normal(n) * 0.2
        ) * np.exp(-t / 0.008) * 0.75

    elif name == "shaker":
        n = int(0.11 * sr)
        t = np.arange(n) / sr
        noise = biquad_filter(rng.standard_normal(n), sr, 6500.0, q=1.2, ftype="bandpass")
        env = np.minimum(1.0, t / 0.02) * np.exp(-t / 0.03)
        mono = noise * env * 0.45

    elif name == "cowbell":
        n = int(0.28 * sr)
        t = np.arange(n) / sr
        sq = np.sign(np.sin(2.0 * math.pi * 540.0 * t)) + np.sign(np.sin(2.0 * math.pi * 800.0 * t))
        sig = biquad_filter(sq * 0.5, sr, 950.0, q=1.5, ftype="bandpass")
        mono = sig * np.exp(-t / 0.075) * 0.65

    else:
        return np.zeros((1, 2), dtype=np.float64)

    # Легкое естественное панорамирование элементов установки
    pan_map = {
        "hihat_closed": -0.22, "hihat_open": -0.24, "shaker": 0.25,
        "crash": -0.35, "ride": 0.32, "tom_high": -0.25, "tom_mid": 0.05,
        "tom_low": 0.28, "clap": 0.06, "rim": 0.18,
    }
    pan = pan_map.get(name, 0.0)
    ang = (pan + 1.0) * (math.pi / 4.0)
    gain = 0.25 + 0.75 * velocity
    return np.column_stack([mono * math.cos(ang) * gain, mono * math.sin(ang) * gain])


# =============================================================================
# 4. ПАРСИНГ ТЕКСТА И РЕНДЕРИНГ ТРЕКА
# =============================================================================

def clean_ai_json(raw_text: str) -> str:
    """Извлекает JSON из ответа ИИ (убирает ```json```, // комментарии и лишние запятые)."""
    text = raw_text.strip()
    fence = re.search(r"```(?:json)?\s*([\s\S]*?)```", text, re.IGNORECASE)
    if fence:
        text = fence.group(1).strip()
    else:
        first_brace = text.find("{")
        last_brace = text.rfind("}")
        if first_brace != -1 and last_brace != -1 and last_brace > first_brace:
            text = text[first_brace : last_brace + 1]

    # Удаляем // комментарии вне строковых литералов
    def _strip_comment(match: re.Match) -> str:
        if match.group(1) is not None:
            return match.group(1)
        return ""

    text = re.sub(r'("(?:\\.|[^"\\])*")|//[^\n]*', _strip_comment, text)
    # Удаляем висячие запятые перед } или ]
    text = re.sub(r",\s*([}\]])", r"\1", text)
    return text


def infer_pattern_length(pat: Dict[str, Any]) -> float:
    if "length" in pat:
        return max(0.25, float(pat["length"]))
    if "grid" in pat:
        spb = float(pat.get("steps_per_beat", 4))
        max_steps = 0
        for row in pat["grid"].values():
            clean = re.sub(r"[\s|]", "", str(row))
            max_steps = max(max_steps, len(clean))
        return max(1.0, max_steps / spb)
    if "notes" in pat:
        max_end = 4.0
        for ev in pat["notes"]:
            if isinstance(ev, list) and len(ev) >= 3:
                max_end = max(max_end, float(ev[0]) + float(ev[2]))
        return math.ceil(max_end / 4.0) * 4.0
    return 4.0


def expand_arp_events(
    start_beat: float,
    midis: List[int],
    duration: float,
    velocity: float,
    mode: str,
    step: float,
    rng: np.random.Generator,
) -> List[Tuple[float, int, float, float]]:
    if not midis:
        return []
    seq = sorted(midis)
    if mode == "down":
        seq = seq[::-1]
    elif mode == "updown" and len(seq) > 2:
        seq = seq + seq[-2:0:-1]

    events = []
    pos = 0.0
    idx = 0
    while pos < duration - 1e-6:
        note_dur = min(step * 0.92, duration - pos)
        if mode == "random":
            m = int(rng.choice(seq))
        else:
            m = seq[idx % len(seq)]
        events.append((start_beat + pos, m, note_dur, velocity))
        pos += step
        idx += 1
    return events


def render_song(song: Dict[str, Any], sr: int = 44100) -> np.ndarray:
    bpm = float(song.get("bpm", 120.0))
    sec_per_beat = 60.0 / bpm
    swing = float(np.clip(song.get("swing", 0.0), 0.0, 0.45))
    master_reverb_decay = float(song.get("reverb_decay", 2.2))
    master_reverb_level = float(song.get("master_reverb", 0.85))
    seed = int(song.get("seed", 1337))
    rng = np.random.default_rng(seed)

    # --- Параметры «движка уникальности» (по умолчанию выключены = поведение оригинала) ---
    hum_ms = float(song.get("humanize_ms", 0.0))
    rubato = float(song.get("rubato", 0.0))
    tune_spread = float(song.get("tune_spread_cents", 0.0))
    drift_cents = float(song.get("drift_cents", 0.0))
    noise_floor = float(song.get("noise_floor", 0.0))
    hrng = np.random.default_rng((seed * 2654435761 + 0x5EED) % (2**32))

    rub_p1 = float(hrng.uniform(24.0, 40.0))
    rub_p2 = float(hrng.uniform(9.0, 15.0))
    rub_ph1 = float(hrng.uniform(0, 2 * math.pi))
    rub_ph2 = float(hrng.uniform(0, 2 * math.pi))

    def _rub(b: float) -> float:
        return rubato * (math.sin(2 * math.pi * b / rub_p1 + rub_ph1)
                         + 0.5 * math.sin(2 * math.pi * b / rub_p2 + rub_ph2))

    rub0 = _rub(0.0) if rubato > 0 else 0.0

    def beat_to_sample(b: float) -> int:
        t_sec = b * sec_per_beat
        if rubato > 0:
            t_sec += _rub(b) - rub0
        return max(0, int(t_sec * sr))

    def jitter() -> int:
        if hum_ms <= 0:
            return 0
        return int(hrng.normal(0.0, hum_ms / 1000.0 * sr))

    def hv(v: float) -> float:
        if hum_ms <= 0:
            return v
        return float(np.clip(v * (1.0 + hrng.normal(0.0, 0.045)), 0.05, 1.0))

    # 1. Собираем конфигурацию инструментов
    raw_instruments: Dict[str, Any] = song.get("instruments", {})
    instruments: Dict[str, Dict[str, Any]] = {}
    for inst_name, cfg in raw_instruments.items():
        if isinstance(cfg, str):
            preset_name = cfg
            overrides = {}
        else:
            preset_name = cfg.get("preset", inst_name)
            overrides = dict(cfg)
        base = dict(PRESETS.get(preset_name, PRESETS["piano"]))
        base.update(overrides)
        instruments[inst_name] = base

    patterns: Dict[str, Dict[str, Any]] = song.get("patterns", {})
    arrangement: List[Dict[str, Any]] = song.get("arrangement", [])

    # Если аранжировка не указана, проигрываем все паттерны одновременно
    if not arrangement and patterns:
        max_len = max(infer_pattern_length(p) for p in patterns.values())
        arrangement = [{
            "section": "Main",
            "duration": max_len,
            "tracks": {k: k for k in instruments if k in patterns},
        }]

    # 2. Разворачиваем таймлайн секций
    timeline: List[Tuple[float, float, Dict[str, Any]]] = []
    cursor_beat = 0.0
    total_beats = 0.0
    for sec in arrangement:
        start = float(sec["start"]) if "start" in sec else cursor_beat
        dur = float(sec.get("duration", 16.0))
        timeline.append((start, dur, sec.get("tracks", {})))
        cursor_beat = start + dur
        total_beats = max(total_beats, cursor_beat)

    if total_beats <= 0:
        raise ValueError("Пустая композиция: не найдено ни одной секции.")

    content_sec = total_beats * sec_per_beat
    if content_sec < 8.0:
        tail_sec = max(0.6, master_reverb_decay + 0.4)
    else:
        tail_sec = max(3.5, master_reverb_decay + 1.5)
    total_samples = int(math.ceil(content_sec * sr)) + int((tail_sec + 0.5) * sr)
    master_dry = np.zeros((total_samples, 2), dtype=np.float64)
    reverb_send = np.zeros((total_samples, 2), dtype=np.float64)

    # Группируем все события по инструментам
    track_names = set()
    for _, _, trks in timeline:
        track_names.update(trks.keys())

    # 3. Рендерим каждый трек отдельно (для чистых поканальных эффектов)
    for track_name in sorted(track_names):
        if track_name not in instruments:
            preset_fallback = track_name if track_name in PRESETS else "piano"
            instruments[track_name] = dict(PRESETS[preset_fallback])
        params = instruments[track_name]
        is_drums = params.get("engine") == "drums"
        track_buf = np.zeros((total_samples, 2), dtype=np.float64)

        # Индивидуальный «строй» дорожки (как у неидеально настроенного инструмента)
        track_tune = float(hrng.normal(0.0, tune_spread)) if tune_spread > 0 else 0.0

        def note_freq(m_num: float) -> float:
            cents = track_tune
            if drift_cents > 0:
                cents += float(hrng.normal(0.0, drift_cents))
            return midi_to_freq(m_num + cents / 100.0)

        for sec_start, sec_dur, trks in timeline:
            if track_name not in trks or trks[track_name] is None:
                continue
            entry = trks[track_name]

            sec_vol = 1.0
            sec_transpose = 0
            if isinstance(entry, str):
                pat_seq = [entry]
            elif isinstance(entry, list):
                pat_seq = entry
            elif isinstance(entry, dict):
                sec_vol = float(entry.get("volume", 1.0))
                sec_transpose = int(entry.get("transpose", 0))
                if "patterns" in entry:
                    pat_seq = list(entry["patterns"])
                else:
                    pat_seq = [entry["pattern"]]
            else:
                continue

            if pat_seq is None or isinstance(pat_seq, (str, dict)):
                pat_seq = [pat_seq]

            def _flatten(seq):
                out = []
                for p in seq:
                    if isinstance(p, (list, tuple)):
                        out.extend(_flatten(p))
                    elif isinstance(p, dict):
                        out.extend(_flatten([p.get("pattern")]))
                    else:
                        out.append(p)
                return out

            pat_seq = _flatten(pat_seq) or [None]

            local_beat = 0.0
            seq_idx = 0
            while local_beat < sec_dur - 1e-6:
                pat_name = pat_seq[seq_idx % len(pat_seq)]
                seq_idx += 1
                if pat_name is None or pat_name not in patterns:
                    local_beat += 4.0
                    continue
                pat = patterns[pat_name]
                pat_len = infer_pattern_length(pat)

                # --- РЕНДЕР УДАРНОЙ СЕТКИ (GRID) ---
                if "grid" in pat:
                    spb = float(pat.get("steps_per_beat", 4))
                    step_beats = 1.0 / spb
                    for drum_name, row_str in pat["grid"].items():
                        clean_row = re.sub(r"[\s|]", "", str(row_str))
                        for i, ch in enumerate(clean_row):
                            if ch in (".", "-", "_", "0"):
                                continue
                            if ch.lower() == "x":
                                vel = 1.0 if ch == "X" else 0.92
                            elif ch.lower() == "o":
                                vel = 0.62
                            elif ch.isdigit():
                                vel = int(ch) / 9.0
                            else:
                                vel = 0.8

                            beat_in_pat = i * step_beats
                            if swing > 0.0 and (i % 2 == 1):
                                beat_in_pat += swing * step_beats
                            if beat_in_pat >= pat_len - 1e-6 or (local_beat + beat_in_pat) >= sec_dur - 1e-6:
                                continue

                            abs_beat = sec_start + local_beat + beat_in_pat
                            sample_pos = max(0, beat_to_sample(abs_beat) + jitter())
                            hit = synth_drum(drum_name, hv(vel * sec_vol), sr, rng)
                            end_pos = min(total_samples, sample_pos + len(hit))
                            if end_pos > sample_pos:
                                track_buf[sample_pos:end_pos] += hit[: end_pos - sample_pos]

                # --- РЕНДЕР НОТ / АККОРДОВ / АРПЕДЖИО ---
                if "notes" in pat and not is_drums:
                    for ev in pat["notes"]:
                        if not isinstance(ev, list) or len(ev) < 3:
                            continue
                        ev_beat = float(ev[0])
                        ev_spec = ev[1]
                        ev_dur = float(ev[2])
                        ev_vel = float(ev[3]) if len(ev) > 3 else 0.8

                        if ev_beat >= pat_len - 1e-6 or (local_beat + ev_beat) >= sec_dur - 1e-6:
                            continue
                        clipped_dur = min(ev_dur, sec_dur - (local_beat + ev_beat))

                        # Свинг для слабых 16-х долей
                        swing_shift = 0.0
                        if swing > 0.0:
                            sixteenth = round(ev_beat * 4.0)
                            if abs(ev_beat * 4.0 - sixteenth) < 0.05 and (sixteenth % 2 == 1):
                                swing_shift = swing * 0.25

                        kind, midis, meta = expand_note_spec(ev_spec, transpose=sec_transpose)
                        if kind == "arp" and meta:
                            arp_notes = expand_arp_events(
                                ev_beat, midis, clipped_dur, ev_vel, meta["mode"], meta["step"], rng
                            )
                            for a_beat, m_num, a_dur, a_vel in arp_notes:
                                abs_b = sec_start + local_beat + a_beat + swing_shift
                                s_pos = max(0, beat_to_sample(abs_b) + jitter())
                                sig = synth_note(note_freq(m_num), a_dur * sec_per_beat,
                                                 hv(a_vel * sec_vol), params, sr, rng)
                                e_pos = min(total_samples, s_pos + len(sig))
                                if e_pos > s_pos:
                                    track_buf[s_pos:e_pos] += sig[: e_pos - s_pos]
                        else:
                            chord_scale = 1.0 / (len(midis) ** 0.42) if len(midis) > 1 else 1.0
                            abs_b = sec_start + local_beat + ev_beat + swing_shift
                            s_pos = max(0, beat_to_sample(abs_b) + jitter())
                            for m_num in midis:
                                # Микро-гуманизация аккордов (2-5 мс) для живого звучания
                                strum = int(rng.uniform(0.0, 0.004) * sr) if len(midis) > 1 else 0
                                pos = s_pos + strum
                                sig = synth_note(
                                    note_freq(m_num),
                                    clipped_dur * sec_per_beat,
                                    hv(ev_vel * sec_vol),
                                    params,
                                    sr,
                                    rng,
                                ) * chord_scale
                                e_pos = min(total_samples, pos + len(sig))
                                if e_pos > pos:
                                    track_buf[pos:e_pos] += sig[: e_pos - pos]

                local_beat += pat_len

        # Поканальная обработка (Drive -> Chorus -> Delay -> Pan -> Volume)
        drive = float(params.get("drive", 0.0))
        if drive > 0.0:
            track_buf = apply_drive(track_buf, drive)

        chorus_mix = float(params.get("chorus", 0.0))
        if chorus_mix > 0.0:
            track_buf = apply_chorus(track_buf, sr, chorus_mix)

        delay_mix = float(params.get("delay_mix", 0.0))
        if delay_mix > 0.0:
            delay_beats = float(params.get("delay_beats", 0.75))
            delay_fb = float(params.get("delay_feedback", 0.35))
            track_buf = apply_pingpong_delay(track_buf, sr, delay_beats * sec_per_beat, delay_fb, delay_mix)

        # Опциональный трековый обрезной фильтр (для чистоты микса)
        hp = float(params.get("highpass", 0.0))
        if hp > 20.0:
            track_buf = biquad_filter(track_buf, sr, hp, q=0.707, ftype="highpass")

        # Панорама и громкость
        pan = float(np.clip(params.get("pan", 0.0), -1.0, 1.0))
        vol = float(params.get("volume", 0.75))
        if abs(pan) > 1e-4:
            ang = (pan + 1.0) * (math.pi / 4.0)
            track_buf[:, 0] *= math.cos(ang) * math.sqrt(2.0)
            track_buf[:, 1] *= math.sin(ang) * math.sqrt(2.0)
        track_buf *= vol

        master_dry += track_buf
        rev_amt = float(params.get("reverb", 0.2))
        if rev_amt > 0.0:
            reverb_send += track_buf * rev_amt

    # 4. Мастер-шина: реверберация + DC-фильтр + мягкий лимитер + нормализация
    if master_reverb_level > 0.001 and np.max(np.abs(reverb_send)) > 1e-6:
        rev_seed = 42 if "humanize_ms" not in song else int(hrng.integers(1, 2**31 - 1))
        wet_rev = apply_convolution_reverb(reverb_send, sr, decay_sec=master_reverb_decay, seed=rev_seed)
        mix = master_dry + wet_rev * master_reverb_level
    else:
        mix = master_dry

    silence_thr = 10.0 ** (-90.0 / 20.0)
    loud = np.nonzero(np.abs(mix).max(axis=1) > silence_thr)[0]
    if loud.size:
        mix = mix[: min(len(mix), int(loud[-1]) + int(0.02 * sr))]

    if noise_floor > 0.0 and content_sec >= 30.0:
        air = hrng.standard_normal(mix.shape)
        air = biquad_filter(air, sr, 7000.0, q=0.7, ftype="lowpass")
        air = biquad_filter(air, sr, 400.0, q=0.7, ftype="highpass")
        mix = mix + air * noise_floor

    # Убираем инфразвук / DC-смещение
    mix = biquad_filter(mix, sr, 28.0, q=0.707, ftype="highpass")

    # Мягкая аналоговая сатурация и нормализация до -1 dBFS
    peak = float(np.max(np.abs(mix)))
    if peak > 1e-6:
        mix = mix / peak * 1.15
        mix = np.tanh(mix)
        final_peak = float(np.max(np.abs(mix)))
        mix = mix / max(final_peak, 1e-6) * 0.90

    # Плавный fade-out в самом конце хвоста
    fade_n = min(len(mix), int(0.03 * sr))
    if fade_n > 1:
        mix[-fade_n:] *= np.linspace(1.0, 0.0, fade_n)[:, None]
    return mix


# =============================================================================
# 5. ДВИЖОК УНИКАЛЬНОСТИ: МУТАЦИЯ ПАРТИТУРЫ И ГЕНЕРАТИВНЫЙ СЛОЙ
# =============================================================================

MAJOR_SCALE = [0, 2, 4, 5, 7, 9, 11]
MINOR_SCALE = [0, 2, 3, 5, 7, 8, 10]


def collect_pitch_classes(song: Dict[str, Any]) -> np.ndarray:
    """Гистограмма высот (12 классов) по всем нотам партитуры."""
    hist = np.zeros(12)
    for pat in song.get("patterns", {}).values():
        for ev in pat.get("notes", []) if isinstance(pat, dict) else []:
            if not isinstance(ev, list) or len(ev) < 3:
                continue
            try:
                _, midis, _ = expand_note_spec(ev[1])
            except Exception:
                continue
            w = float(ev[2])
            for m in midis:
                hist[m % 12] += w
    return hist


def detect_scale(song: Dict[str, Any]) -> Tuple[int, str, List[int]]:
    """Определяет тональность (корень, лад, ноты лада)."""
    hist = collect_pitch_classes(song)
    if hist.sum() <= 0:
        return 9, "minor", [(9 + i) % 12 for i in MINOR_SCALE]
    best = (-1e9, 9, "minor")
    for root in range(12):
        for mode, scale in (("major", MAJOR_SCALE), ("minor", MINOR_SCALE)):
            pcs = {(root + i) % 12 for i in scale}
            inside = sum(hist[p] for p in pcs)
            score = inside - 0.8 * (hist.sum() - inside) + 0.15 * hist[root]
            if score > best[0]:
                best = (score, root, mode)
    _, root, mode = best
    scale = MAJOR_SCALE if mode == "major" else MINOR_SCALE
    return root, mode, [(root + i) % 12 for i in scale]


def scale_step(midi: int, steps: int, scale_pcs: List[int]) -> int:
    """Сдвигает ноту на steps ступеней внутри лада."""
    if steps == 0:
        return midi
    sign = 1 if steps > 0 else -1
    remaining = abs(steps)
    m = midi
    guard = 0
    while remaining > 0 and guard < 48:
        m += sign
        guard += 1
        if m % 12 in scale_pcs:
            remaining -= 1
    return m


def _spec_kind(spec: Any) -> str:
    if isinstance(spec, str):
        low = spec.strip().lower()
        if low.startswith("chord:"):
            return "chord"
        if low.startswith("arp:"):
            return "arp"
        return "single"
    return "other"


def mutate_note_events(
    events: List[Any],
    v: float,
    scale_pcs: List[int],
    rng: np.random.Generator,
    pat_len: float,
) -> List[Any]:
    """Мутация нотных событий паттерна. Всё остаётся в тональности трека."""
    mids = []
    for ev in events:
        if isinstance(ev, list) and len(ev) >= 3 and _spec_kind(ev[1]) == "single":
            try:
                mids.append(note_to_midi(ev[1]))
            except Exception:
                pass
    melodic = bool(mids) and (sum(mids) / len(mids)) >= 55

    out: List[Any] = []
    for ev in events:
        if not isinstance(ev, list) or len(ev) < 3:
            out.append(ev)
            continue
        beat, spec, dur = float(ev[0]), ev[1], float(ev[2])
        vel = float(ev[3]) if len(ev) > 3 else 0.8
        vel = float(np.clip(vel + rng.normal(0.0, 0.05 * (0.5 + v)), 0.1, 1.0))
        kind = _spec_kind(spec)

        if kind == "single":
            try:
                m = note_to_midi(spec)
            except Exception:
                out.append([beat, spec, dur, vel])
                continue
            if melodic:
                if rng.random() < 0.18 * v:
                    m = scale_step(m, int(rng.choice([-2, -1, 1, 2])), scale_pcs)
                if dur >= 1.0 and rng.random() < 0.35 * v:
                    half = dur * 0.5
                    passing = scale_step(m, int(rng.choice([-1, 1])), scale_pcs)
                    out.append([beat, m, half * 0.95, vel])
                    out.append([beat + half, passing, dur - half, vel * 0.85])
                    continue
                if abs(beat - round(beat)) > 1e-6 and rng.random() < 0.12 * v:
                    shifted = beat + float(rng.choice([-0.25, 0.25]))
                    if 0.0 <= shifted and shifted + dur <= pat_len + 1e-6:
                        beat = shifted
            else:
                if dur <= 1.0 and rng.random() < 0.08 * v:
                    m += 12
            out.append([beat, int(m), dur, vel])

        elif kind == "chord":
            try:
                midis = parse_chord_to_midis(str(spec).strip()[6:])
            except Exception:
                out.append([beat, spec, dur, vel])
                continue
            if len(midis) >= 3 and rng.random() < 0.55 * v:
                for _ in range(int(rng.integers(1, len(midis)))):
                    midis = midis[1:] + [midis[0] + 12]
            if len(midis) >= 4 and rng.random() < 0.25 * v:
                midis[-2] -= 12  # drop-2 воисинг
            out.append([beat, [int(x) for x in sorted(midis)], dur, vel])

        elif kind == "arp":
            parts = str(spec).split(":")
            if len(parts) >= 3 and rng.random() < 0.4 * v:
                parts[2] = str(rng.choice(["up", "down", "updown", "random"]))
                spec = ":".join(parts)
            out.append([beat, spec, dur, vel])
        else:
            out.append([beat, spec, dur, vel])
    return out


def mutate_grid_row(row: str, name: str, v: float, rng: np.random.Generator) -> str:
    nm = name.lower().strip()
    is_hat = nm in ("hh", "ch", "hat", "hihat_closed", "hihat_open", "oh", "openhat", "shaker", "sh", "ride", "rd")
    is_snare = nm in ("snare", "sd", "sn")
    out = []
    for ch in str(row):
        if ch in "| \t":
            out.append(ch)
        elif is_hat and ch in ".-_0" and rng.random() < 0.10 * v:
            out.append("3")  # тихая ghost-нота
        elif is_hat and ch not in ".-_0" and rng.random() < 0.10 * v:
            out.append("o")  # смена акцента
        elif is_hat and ch not in ".-_0" and rng.random() < 0.04 * v:
            out.append(".")  # пропущенный удар
        elif is_snare and ch in ".-_0" and rng.random() < 0.05 * v:
            out.append("2")  # ghost snare
        else:
            out.append(ch)
    return "".join(out)


def build_generative_pattern(
    root_pc: int,
    scale_pcs: List[int],
    rng: np.random.Generator,
    v: float,
    bars: int = 4,
) -> Dict[str, Any]:
    """Мотив + трансформации (сдвиг по ступеням, инверсия, ретроград) -> новая мелодия."""
    pool = [m for m in range(64, 90) if m % 12 in scale_pcs]
    root_candidates = [i for i, m in enumerate(pool) if m % 12 == root_pc]
    start_idx = int(rng.choice(root_candidates)) if root_candidates else len(pool) // 2

    rhythm_cells = [
        [1.0, 0.5, 0.5, 1.0, 1.0],
        [0.75, 0.75, 0.5, 1.0, 1.0],
        [1.5, 0.5, 1.0, 1.0],
        [0.5, 0.5, 0.5, 0.5, 1.0, 1.0],
        [1.0, 1.0, 2.0],
        [0.5, 1.0, 0.5, 1.0, 1.0],
    ]
    rhythm = rhythm_cells[int(rng.integers(0, len(rhythm_cells)))]

    idx = start_idx
    motif = []
    for _ in rhythm:
        motif.append(idx)
        idx = int(np.clip(idx + int(rng.choice([-2, -1, -1, 0, 1, 1, 2])), 0, len(pool) - 1))

    center = int(np.mean(motif))
    ops = ["same", "up", "invert", "retro", "down", "same"]
    events = []
    for bar in range(bars):
        op = "same" if bar == 0 else str(rng.choice(ops))
        idxs = list(motif)
        durs = list(rhythm)
        if op == "up":
            idxs = [i + 2 for i in idxs]
        elif op == "down":
            idxs = [i - 2 for i in idxs]
        elif op == "invert":
            idxs = [2 * center - i for i in idxs]
        elif op == "retro":
            idxs = idxs[::-1]
            durs = durs[::-1]
        beat = bar * 4.0
        rest_tail = rng.random() < 0.25 * (0.5 + v)
        for k, (i, d) in enumerate(zip(idxs, durs)):
            i = int(np.clip(i, 0, len(pool) - 1))
            if rest_tail and beat - bar * 4.0 >= 2.0:
                break
            vel = float(np.clip(0.72 + rng.normal(0, 0.06), 0.4, 0.95))
            events.append([round(beat, 3), int(pool[i]), round(d * 0.92, 3), round(vel, 3)])
            beat += d
    return {"length": bars * 4.0, "notes": events}


def apply_uniqueness(
    song: Dict[str, Any],
    seed: int,
    variation: float = 0.35,
    humanize_ms: float = 6.0,
    generative: bool = True,
) -> Dict[str, Any]:
    """Возвращает уникализированную копию партитуры."""
    song = copy.deepcopy(song)
    rng = np.random.default_rng(seed)
    v = float(np.clip(variation, 0.0, 1.0))

    song["seed"] = int(seed)
    song["humanize_ms"] = float(humanize_ms)
    song["rubato"] = 0.005 + 0.010 * v
    song["tune_spread_cents"] = 3.0 + 4.0 * v
    song["drift_cents"] = 1.5 + 2.0 * v
    song["noise_floor"] = 0.0005
    song["bpm"] = round(float(song.get("bpm", 120.0)) * (1.0 + rng.uniform(-0.02, 0.02) * v), 2)

    root_pc, mode, scale_pcs = detect_scale(song)

    # --- Мутация паттернов ---
    for pname, pat in song.get("patterns", {}).items():
        if not isinstance(pat, dict):
            continue
        length = infer_pattern_length(pat)
        if "notes" in pat:
            pat["notes"] = mutate_note_events(pat["notes"], v, scale_pcs, rng, length)
            pat["length"] = length
        if "grid" in pat:
            pat["length"] = length
            pat["grid"] = {k: mutate_grid_row(r, k, v, rng) for k, r in pat["grid"].items()}

    # --- Лёгкая подстройка тембров ---
    insts = song.setdefault("instruments", {})
    for name in list(insts.keys()):
        cfg = insts[name]
        cfg = {"preset": cfg} if isinstance(cfg, str) else dict(cfg)
        cfg.setdefault("preset", name)
        base = dict(PRESETS.get(cfg["preset"], PRESETS["piano"]))
        if base.get("engine") == "drums":
            insts[name] = cfg
            continue
        spread = 0.5 + v
        for key, sigma in (("cutoff", 0.07), ("resonance", 0.05), ("attack", 0.15), ("release", 0.10)):
            cur = cfg.get(key, base.get(key))
            if cur is not None:
                cfg[key] = float(cur) * float(np.exp(rng.normal(0.0, sigma * spread)))
        cur = cfg.get("detune", base.get("detune"))
        if cur:
            cfg["detune"] = max(0.0, float(cur) + float(rng.normal(0.0, 1.5 * spread)))
        insts[name] = cfg

    # --- Генеративный мотивный слой ---
    arrangement = song.get("arrangement", [])
    if generative and arrangement:
        pat = build_generative_pattern(root_pc, scale_pcs, rng, v)
        song.setdefault("patterns", {})["gen_motif"] = pat
        insts["gen_motif"] = {
            "preset": str(rng.choice(["bell", "epiano", "flute", "pluck"])),
            "volume": 0.36,
            "pan": float(rng.uniform(-0.45, 0.45)),
            "reverb": 0.42,
            "delay_mix": 0.25,
            "delay_beats": 0.75,
            "delay_feedback": 0.35,
        }
        used = 0
        for i, sec in enumerate(arrangement):
            tracks = sec.setdefault("tracks", {})
            if i == 0 and len(arrangement) > 1:
                continue
            if float(sec.get("duration", 16.0)) < 8.0:
                continue
            if any(("lead" in k.lower() or "melod" in k.lower()) for k in tracks):
                continue
            tracks["gen_motif"] = "gen_motif"
            used += 1
        if used == 0:
            song["patterns"].pop("gen_motif", None)
            insts.pop("gen_motif", None)

    song["_uniqueness"] = {"key_root_pc": root_pc, "mode": mode, "variation": v}
    return song


# =============================================================================
# 6. ЭКСПОРТ В MP3 / WAV
# =============================================================================

def write_wav(path: str, audio: np.ndarray, sr: int) -> None:
    pcm = np.clip(audio, -1.0, 1.0)
    data = (pcm * 32767.0).astype("<i2")
    with wave.open(path, "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(data.tobytes())


def export_mp3(path: str, audio: np.ndarray, sr: int, bitrate: int = 192) -> str:
    pcm = np.clip(audio, -1.0, 1.0)
    pcm_bytes = (pcm * 32767.0).astype("<i2").tobytes()

    # Способ 1: lameenc (быстро, без внешних утилит)
    if HAS_LAMEENC:
        encoder = lameenc.Encoder()
        encoder.set_bit_rate(bitrate)
        encoder.set_in_sample_rate(sr)
        encoder.set_channels(2)
        encoder.set_quality(2)
        mp3_data = encoder.encode(pcm_bytes) + encoder.flush()
        with open(path, "wb") as f:
            f.write(mp3_data)
        return path

    # Способ 2: ffmpeg
    ffmpeg_bin = shutil.which("ffmpeg")
    if ffmpeg_bin:
        with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
            tmp_wav = tmp.name
        try:
            write_wav(tmp_wav, audio, sr)
            subprocess.run(
                [ffmpeg_bin, "-y", "-loglevel", "error", "-i", tmp_wav,
                 "-codec:a", "libmp3lame", "-b:a", f"{bitrate}k", path],
                check=True,
            )
            return path
        finally:
            if os.path.exists(tmp_wav):
                os.remove(tmp_wav)

    # Фоллбек: WAV с подсказкой по установке MP3-кодека
    wav_path = os.path.splitext(path)[0] + ".wav"
    write_wav(wav_path, audio, sr)
    print(
        "[ВНИМАНИЕ] Не найден lameenc или ffmpeg для кодирования MP3.\n"
        f"Аудио сохранено в WAV: {wav_path}\n"
        "Чтобы сохранять напрямую в MP3, выполните: pip install lameenc",
        file=sys.stderr,
    )
    return wav_path


def write_provenance(path: str, song: Dict[str, Any], audio: np.ndarray, sr: int, out_file: str) -> str:
    """Sidecar-файл с сидом и SHA-256 аудио: подтверждает происхождение и воспроизводимость."""
    pcm_bytes = (np.clip(audio, -1.0, 1.0) * 32767.0).astype("<i2").tobytes()
    meta = {
        "title": song.get("title", "Untitled"),
        "generator": "text2music.py (unique engine)",
        "created_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "seed": song.get("seed"),
        "sample_rate": sr,
        "pcm_sha256": hashlib.sha256(pcm_bytes).hexdigest(),
        "output_file": os.path.basename(out_file),
        "score": song,
    }
    side = os.path.splitext(path)[0] + ".provenance.json"
    with open(side, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=2, default=str)
    return side


# =============================================================================
# 7. ВСТРОЕННЫЙ ДЕМО-ТРЕК И CLI
# =============================================================================

DEMO_SONG: Dict[str, Any] = {
    "title": "Neon Horizon (Demo)",
    "bpm": 112,
    "swing": 0.05,
    "reverb_decay": 2.4,
    "master_reverb": 0.9,
    "instruments": {
        "drums": {"preset": "drums", "volume": 0.95, "reverb": 0.14},
        "bass": {"preset": "synth_bass", "volume": 0.85, "cutoff": 340, "filter_env": 1700},
        "pad": {"preset": "pad", "volume": 0.52, "reverb": 0.5, "highpass": 180},
        "arp": {"preset": "pluck", "volume": 0.55, "pan": -0.3, "delay_mix": 0.3, "delay_beats": 0.75},
        "lead": {"preset": "lead", "volume": 0.68, "pan": 0.18, "reverb": 0.35},
    },
    "patterns": {
        "chords_main": {
            "length": 16,
            "notes": [
                [0, "chord:Am7@3", 4, 0.78],
                [4, "chord:Fmaj7@3", 4, 0.78],
                [8, "chord:C@3", 4, 0.8],
                [12, "chord:G@3", 4, 0.76],
            ],
        },
        "arp_main": {
            "length": 16,
            "notes": [
                [0, "arp:Am7@4:up:0.5", 4, 0.75],
                [4, "arp:Fmaj7@4:up:0.5", 4, 0.75],
                [8, "arp:C@4:updown:0.5", 4, 0.78],
                [12, "arp:G@4:down:0.5", 4, 0.75],
            ],
        },
        "bass_groove": {
            "length": 16,
            "notes": [
                [0, "A1", 0.75, 0.95], [1, "A1", 0.75, 0.8], [2, "A1", 0.5, 0.9], [2.5, "A2", 0.5, 0.85], [3, "A1", 0.75, 0.85],
                [4, "F1", 0.75, 0.95], [5, "F1", 0.75, 0.8], [6, "F1", 0.5, 0.9], [6.5, "F2", 0.5, 0.85], [7, "F1", 0.75, 0.85],
                [8, "C2", 0.75, 0.95], [9, "C2", 0.75, 0.8], [10, "C2", 0.5, 0.9], [10.5, "C3", 0.5, 0.85], [11, "C2", 0.75, 0.85],
                [12, "G1", 0.75, 0.95], [13, "G1", 0.75, 0.8], [14, "G1", 0.5, 0.9], [14.5, "B1", 0.5, 0.85], [15, "G1", 0.75, 0.85],
            ],
        },
        "drums_intro": {
            "length": 4,
            "steps_per_beat": 4,
            "grid": {
                "kick": "x...|....|x...|....",
                "hh":   "..o.|..o.|..o.|..o.",
            },
        },
        "drums_main": {
            "length": 4,
            "steps_per_beat": 4,
            "grid": {
                "kick":  "x...|....|x...|..o.",
                "snare": "....|x...|....|x...",
                "clap":  "....|o...|....|o...",
                "hh":    "x.o.|x.o.|x.o.|x.o.",
                "oh":    "....|....|....|..o.",
            },
        },
        "drums_fill": {
            "length": 4,
            "steps_per_beat": 4,
            "grid": {
                "kick":     "x...|....|x...|....",
                "snare":    "....|x...|..o.|x.xx",
                "tom_high": "....|....|....|.x..",
                "tom_low":  "....|....|....|...x",
                "crash":    "x...|....|....|....",
            },
        },
        "lead_melody": {
            "length": 16,
            "notes": [
                [0, "E5", 1.5, 0.85], [1.5, "D5", 0.5, 0.75], [2, "C5", 1.0, 0.82], [3, "B4", 1.0, 0.75],
                [4, "C5", 1.5, 0.85], [5.5, "A4", 2.0, 0.8],
                [8, "G4", 1.0, 0.8], [9, "C5", 1.0, 0.85], [10, "E5", 1.5, 0.92], [11.5, "D5", 0.5, 0.8],
                [12, "D5", 2.5, 0.88], [14.5, "C5", 0.75, 0.8], [15.25, "B4", 0.75, 0.75],
            ],
        },
    },
    "arrangement": [
        {"section": "Intro", "duration": 16, "tracks": {"pad": "chords_main", "arp": "arp_main", "drums": "drums_intro"}},
        {"section": "Drop", "duration": 16, "tracks": {
            "pad": "chords_main", "arp": "arp_main", "bass": "bass_groove",
            "drums": ["drums_main", "drums_main", "drums_main", "drums_fill"],
            "lead": "lead_melody",
        }},
        {"section": "Outro", "duration": 16, "tracks": {"pad": {"pattern": "chords_main", "volume": 0.7}, "arp": "arp_main"}},
    ],
}


def main() -> None:
    parser = argparse.ArgumentParser(description="Генератор музыки из текста (JSON-партитуры) в MP3 с движком уникальности.")
    parser.add_argument("input", nargs="?", help="Путь к текстовому файлу с партитурой от ИИ")
    parser.add_argument("-o", "--output", default="output.mp3", help="Выходной MP3-файл (по умолчанию: output.mp3)")
    parser.add_argument("-b", "--bitrate", type=int, default=192, help="Битрейт MP3 в kbps (по умолчанию: 192)")
    parser.add_argument("--sr", type=int, default=44100, help="Частота дискретизации (по умолчанию: 44100)")
    parser.add_argument("--demo", action="store_true", help="Сгенерировать встроенный демо-трек")
    parser.add_argument("--seed", type=int, default=None, help="Сид уникальности (по умолчанию — случайный из энтропии ОС)")
    parser.add_argument("--variation", type=float, default=0.35, help="Сила мутации партитуры 0..1 (по умолчанию 0.35)")
    parser.add_argument("--humanize-ms", type=float, default=6.0, help="Разброс тайминга в мс (по умолчанию 6)")
    parser.add_argument("--no-generative", action="store_true", help="Не добавлять генеративный мотивный слой")
    parser.add_argument("--no-unique", action="store_true", help="Отключить движок уникальности (партитура 1-в-1)")
    parser.add_argument("--no-sidecar", action="store_true", help="Не создавать .provenance.json")
    args = parser.parse_args()

    if args.demo:
        song = DEMO_SONG
    else:
        if not args.input:
            parser.error("Укажите входной файл с партитурой или флаг --demo.")
        with open(args.input, "r", encoding="utf-8") as f:
            raw = f.read()
        cleaned = clean_ai_json(raw)
        try:
            song = json.loads(cleaned)
        except json.JSONDecodeError as exc:
            print(f"[ОШИБКА JSON] Не удалось разобрать файл: {exc}", file=sys.stderr)
            sys.exit(1)

    title = song.get("title", "Untitled")

    if not args.no_unique:
        seed = args.seed if args.seed is not None else int.from_bytes(os.urandom(4), "big")
        song = apply_uniqueness(
            song,
            seed=seed,
            variation=args.variation,
            humanize_ms=args.humanize_ms,
            generative=not args.no_generative,
        )
        info = song.get("_uniqueness", {})
        print(f"Уникальность: seed={seed}, variation={args.variation}, лад={info.get('mode')}")

    bpm = song.get("bpm", 120)
    print(f"Синтез трека: «{title}» ({bpm} BPM)...")
    audio = render_song(song, sr=args.sr)
    duration_sec = len(audio) / args.sr
    saved_path = export_mp3(args.output, audio, sr=args.sr, bitrate=args.bitrate)
    print(f"Готово! Длительность: {duration_sec:.1f} сек -> {saved_path}")

    if not args.no_unique and not args.no_sidecar:
        side = write_provenance(saved_path, song, audio, args.sr, saved_path)
        print(f"Файл происхождения (сид, SHA-256, партитура): {side}")


if __name__ == "__main__":
    main()
