# sound/cli.py
import argparse
import json
import os
import sys
import wave

import constants
import mix
import music
import sfx


def emit(result, result_path):
    text = json.dumps(result, ensure_ascii=False)

    print(text)
    sys.stdout.flush()

    if result_path:
        handle = open(result_path, "w", encoding="utf-8")
        try:
            handle.write(text)
        finally:
            handle.close()

    if result.get("ok"):
        return 0

    return result.get("exit", 4)


def ensure_dir(path):
    directory = os.path.dirname(os.path.abspath(path))

    if directory and not os.path.isdir(directory):
        os.makedirs(directory, exist_ok=True)


def probe_wav(path):
    handle = wave.open(path, "rb")
    try:
        frames = handle.getnframes()
        rate = handle.getframerate()
    finally:
        handle.close()

    if rate <= 0:
        return 0

    return int(round(frames * 1000.0 / rate))


def probe_mp3(path, bitrate):
    size = os.path.getsize(path)

    if bitrate <= 0:
        bitrate = constants.DEFAULT_BITRATE

    return int(round(size * 8.0 * 1000.0 / (bitrate * 1000.0)))


def probe(path):
    if not os.path.isfile(path):
        return None, "sound.file_not_found"

    extension = os.path.splitext(path)[1].lower()

    if extension == ".wav":
        return {"path": path, "format": "wav", "bytes": os.path.getsize(path),
                "duration_ms": probe_wav(path)}, None

    if extension == ".mp3":
        return {"path": path, "format": "mp3", "bytes": os.path.getsize(path),
                "duration_ms": probe_mp3(path, constants.DEFAULT_BITRATE)}, None

    return None, "sound.format_unknown"


def run_sfx(args):
    if not constants.is_name(args.kind) or args.kind not in constants.SFX_KINDS:
        return {"ok": False, "error": "sound.kind_unknown", "exit": 2}

    ms = args.ms if args.ms is not None else constants.SFX_KINDS[args.kind]

    samples, err = sfx.render(args.kind, ms, args.seed, args.gain)

    if samples is None:
        return {"ok": False, "error": err, "exit": 4}

    ensure_dir(args.out)

    try:
        size = sfx.write_wav(args.out, samples)
    except OSError as exc:
        return {"ok": False, "error": "sound.write_failed", "message": str(exc), "exit": 5}

    return {
        "ok": True,
        "type": "sfx",
        "kind": args.kind,
        "path": os.path.abspath(args.out),
        "format": "wav",
        "bytes": size,
        "duration_ms": sfx.duration_ms(samples)
    }


def read_score_text(args):
    if args.score_text:
        return args.score_text, None

    if args.score == "-":
        return sys.stdin.read(), None

    if args.score:
        return music.read_score_file(args.score)

    if args.preset:
        return music.read_preset(args.preset)

    return None, "sound.score_missing"


def run_music(args):
    text, err = read_score_text(args)

    if text is None:
        return {"ok": False, "error": err, "exit": 2}

    if args.bitrate < constants.MIN_BITRATE or args.bitrate > constants.MAX_BITRATE:
        return {"ok": False, "error": "sound.bitrate_invalid", "exit": 2}

    ensure_dir(args.out)

    rendered, render_err = music.render(text, args.out, args.seed, args.gain, args.bitrate, args.sr)

    if rendered is None:
        return {"ok": False, "error": render_err, "exit": 4}

    extension = os.path.splitext(rendered["path"])[1].lower().lstrip(".")

    return {
        "ok": True,
        "type": "music",
        "preset": args.preset or "",
        "path": rendered["path"],
        "format": extension,
        "bytes": rendered["bytes"],
        "duration_ms": rendered["duration_ms"]
    }


def main():
    parser = argparse.ArgumentParser(description="sWorld sound: генерация музыки и звуковых эффектов")
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--result", default="", help="Файл для JSON-результата")

    commands = parser.add_subparsers(dest="command")

    sfx_parser = commands.add_parser("sfx", parents=[common], help="Синтез звукового эффекта в WAV")
    sfx_parser.add_argument("--kind", required=True)
    sfx_parser.add_argument("--out", required=True)
    sfx_parser.add_argument("--ms", type=int, default=None)
    sfx_parser.add_argument("--seed", type=int, default=None)
    sfx_parser.add_argument("--gain", type=float, default=constants.DEFAULT_GAIN)

    music_parser = commands.add_parser("music", parents=[common], help="Синтез музыки из JSON-партитуры")
    music_parser.add_argument("--out", required=True)
    music_parser.add_argument("--preset", default="")
    music_parser.add_argument("--score", default="")
    music_parser.add_argument("--score-text", default="")
    music_parser.add_argument("--seed", type=int, default=None)
    music_parser.add_argument("--gain", type=float, default=constants.DEFAULT_GAIN)
    music_parser.add_argument("--bitrate", type=int, default=constants.DEFAULT_BITRATE)
    music_parser.add_argument("--sr", type=int, default=constants.SAMPLE_RATE)

    mix_parser = commands.add_parser("mix", parents=[common], help="Сборка одного микса сценария")
    mix_parser.add_argument("--spec", required=True)
    mix_parser.add_argument("--out", required=True)
    mix_parser.add_argument("--gain", type=float, default=constants.DEFAULT_GAIN)
    mix_parser.add_argument("--bitrate", type=int, default=constants.DEFAULT_BITRATE)

    commands.add_parser("kinds", parents=[common], help="Список звуковых эффектов")
    commands.add_parser("presets", parents=[common], help="Список партитур в sound_source")

    probe_parser = commands.add_parser("probe", parents=[common], help="Длительность готового файла")
    probe_parser.add_argument("path")

    args = parser.parse_args()
    result_path = args.result

    if args.command == "sfx":
        return emit(run_sfx(args), result_path)

    if args.command == "music":
        return emit(run_music(args), result_path)

    if args.command == "mix":
        raw, read_err = music.read_score_file(args.spec)

        if raw is None:
            return emit({"ok": False, "error": read_err, "exit": 2}, result_path)

        try:
            spec = json.loads(raw)
        except json.JSONDecodeError:
            return emit({"ok": False, "error": "sound.mix_invalid", "exit": 2}, result_path)

        if args.bitrate < constants.MIN_BITRATE or args.bitrate > constants.MAX_BITRATE:
            return emit({"ok": False, "error": "sound.bitrate_invalid", "exit": 2}, result_path)

        ensure_dir(args.out)

        try:
            rendered, mix_err = mix.render(spec, args.out, args.gain, args.bitrate)
        except Exception as exc:
            print("mix failed: %s" % exc)
            rendered, mix_err = None, "sound.render_failed"

        if rendered is None:
            return emit({"ok": False, "error": mix_err, "exit": 4}, result_path)

        return emit({
            "ok": True,
            "type": "mix",
            "path": rendered["path"],
            "format": rendered["format"],
            "bytes": rendered["bytes"],
            "duration_ms": rendered["duration_ms"],
            "layers": rendered["layers"]
        }, result_path)

    if args.command == "kinds":
        return emit({"ok": True, "kinds": sfx.kinds(), "defaults": constants.SFX_KINDS}, result_path)

    if args.command == "presets":
        return emit({"ok": True, "presets": music.presets()}, result_path)

    if args.command == "probe":
        data, err = probe(args.path)

        if data is None:
            return emit({"ok": False, "error": err, "exit": 4}, result_path)

        data["ok"] = True
        return emit(data, result_path)

    parser.print_help()
    return 2


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
    except Exception as error:
        print("unexpected failure: %s" % error, file=sys.stderr)
        sys.exit(4)