# sound/constants.py
import os

SERVICE_ROOT = os.path.dirname(os.path.abspath(__file__))

SAMPLE_RATE = 44100
CHANNELS = 2
BIT_DEPTH = 16

MIN_SFX_MS = 50
MAX_SFX_MS = 5000
DEFAULT_SFX_MS = 900

MAX_MUSIC_SECONDS = 300
MAX_MIX_SECONDS = 300
MAX_SCORE_BYTES = 262144
DEFAULT_BITRATE = 192
MIN_BITRATE = 64
MAX_BITRATE = 320

DEFAULT_GAIN = 1.0
MAX_GAIN = 1.5
MIN_GAIN = 0.0

SFX_KINDS = {
    "explosion": 1200,
    "cannon": 900,
    "nuke": 3000,
    "shot": 320,
    "sword": 420,
    "arrow": 300,
    "hit": 380,
    "capture": 1400,
    "victory": 2600,
    "defeat": 2400,
    "levelup": 1200,
    "revolt": 1800,
    "claim": 900,
    "select": 140,
    "error": 500,
    "success": 900,
    "warning": 700,
    "whoosh": 700,
    "bell": 1600,
    "drum": 700
}

NAME_PATTERN = "abcdefghijklmnopqrstuvwxyz0123456789_"
NAME_MAX_LENGTH = 40

STORAGE_DIR = os.environ.get("SOUND_STORAGE") or os.path.join(SERVICE_ROOT, "storage")
SOURCE_DIR = os.environ.get("SOUND_SOURCE_DIR") or os.path.join(SERVICE_ROOT, "..", "sound_source")
TTL_HOURS = int(os.environ.get("SOUND_TTL_HOURS") or "24")
MAX_FILES = int(os.environ.get("SOUND_MAX_FILES") or "200")
TOKEN = os.environ.get("SOUND_TOKEN") or ""
HOST = os.environ.get("SOUND_HOST") or "127.0.0.1"
PORT = int(os.environ.get("SOUND_PORT") or "8090")


def is_name(value):
    if not isinstance(value, str):
        return False

    if not value or len(value) > NAME_MAX_LENGTH:
        return False

    for char in value:
        if char not in NAME_PATTERN:
            return False

    return True


def clamp_gain(value):
    if value is None:
        return DEFAULT_GAIN

    gain = float(value)

    if gain < MIN_GAIN:
        return MIN_GAIN

    if gain > MAX_GAIN:
        return MAX_GAIN

    return gain