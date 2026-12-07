# Сервис sound

Микросервис генерации звука для sWorld9. Делает две вещи:

- **звуковые эффекты** — процедурный синтез коротких WAV (выстрел, взрыв, захват клетки, фанфары);
- **музыку** — рендер фоновых треков из JSON-партитуры движком `sound_source/text2music.py`;
- **микс сценария** — один аудиофайл, внутри которого все эффекты и музыка разложены по таймлайну.

Сервис нужен режиму съёмки (`docs/studio.md`): админ описывает мини-звуки в сценарии,
нажимает «Собрать звуки», сервис собирает **один** файл в `game/data`, клиент
подмешивает его в видео.

## Зачем отдельный сервис

- Синтез музыки требует `numpy`, `scipy` и MP3-кодек. Держать это в `game` нельзя:
  игровой сервис на LuaJIT, зависимости тяжёлые, а рендер трека занимает секунды.
- Сборка микса живёт дольше одного запроса: она идёт отдельным процессом, а игра
  ждёт результат и отдаёт готовый файл браузеру по HTTP.
- Сервис можно перезапускать и обновлять независимо от игры.

## Состав

```
sound/
├── cli.py          — командный интерфейс (его вызывает game через os.execute)
├── server.py       — HTTP API для внешних клиентов
├── music.py        — обёртка над sound_source/text2music.py, партитуры, лимиты
├── mix.py          — сборка одного аудиофайла из эффектов и музыки по таймлайну
├── sfx.py          — процедурный синтез эффектов, запись WAV
├── constants.py    — лимиты, список эффектов, пути, переменные окружения
├── requirements.txt
├── install_deps.sh — установка зависимостей Python (numpy, scipy, lameenc)
├── up.sh, stop.sh  — установка и снятие systemd-юнита
├── deploy/
│   ├── sworld-sound.service.in
│   └── sound.env.example
└── storage/        — готовые файлы HTTP-режима (в git не попадает)
```

Партитуры и движок лежат в `sound_source/`: там же `ai_music_prompt_en.md` — промт
для генерации партитуры языковой моделью.

## Установка

```
sound/install_deps.sh
```

Скрипт проверяет `numpy`, `scipy` и `lameenc`, ставит их через `pip`, а если окружение
помечено как внешне управляемое (PEP 668, типично для WSL Ubuntu) — повторяет установку
с `--user --break-system-packages`. Интерпретатор можно задать переменной `SOUND_PYTHON`.

Эквивалентные команды вручную:

```
python3 -m pip install -r sound/requirements.txt
python3 -m pip install --user --break-system-packages -r sound/requirements.txt
```

`lameenc` нужен для MP3. Если его нет, движок пробует `ffmpeg`, а при отсутствии
обоих сохраняет WAV — сервис продолжит работать, но музыка будет в WAV.
Звуковые эффекты работают на стандартной библиотеке и внешних зависимостей не требуют.

## CLI

CLI — единственная точка входа для игры. Каждая команда печатает одну строку JSON
и всегда пишет её же в файл `--result`, если он передан.

```
python3 sound/cli.py sfx --kind explosion --out game/data/studio_audio/3/boom.wav --seed 12 --gain 0.9
python3 sound/cli.py music --preset theme_ember --out game/data/studio_audio/3/main.mp3 --seed 4242
python3 sound/cli.py music --score game/data/studio_audio/3/score.json --out .../main.mp3
python3 sound/cli.py music --score - --out .../main.mp3          # партитура из stdin
python3 sound/cli.py mix --spec data/studio_audio/3/mix.json --out data/studio_audio/3/mix.wav --result data/studio_audio/3/mix.result.json
python3 sound/cli.py kinds
python3 sound/cli.py presets
python3 sound/cli.py probe game/data/studio_audio/3/main.mp3
```

Успех:

```json
{"ok": true, "type": "mix", "path": "/abs/mix.wav", "format": "wav", "bytes": 882044, "duration_ms": 5000, "layers": 2}
```

Ошибка:

```json
{"ok": false, "error": "sound.deps_missing", "exit": 4}
```

Коды возврата: `0` — успех, `2` — ошибка аргументов, `4` — ошибка рендера,
`5` — ошибка записи файла.

`music` принимает ровно один источник партитуры: `--preset <имя>` (файл
`sound_source/<имя>.json`), `--score <путь>` или `--score-text <json>`. Партитура
чистится от markdown-обёртки и комментариев тем же кодом, что и в движке, поэтому
вставлять ответ модели можно как есть.

`mix` принимает JSON-спецификацию:

```json
{"duration_ms": 5000, "sfx": [{"kind": "shot", "seed": 3, "at": 1000}], "music": [{"preset": "theme_worlds", "gain": 0.6, "at": 0, "end": 5000, "fade": 500, "out": 500, "loop": false}]}
```

`sfx` задаёт эффекты (`kind`, `seed`, `ms`, `gain`, `at`), `music` — сегменты
(`preset` или `score_file`, `gain`, `at`, `end`, `fade`, `out`, `loop`). Стерео
музыки сводится в моно, слои складываются в один буфер, итог нормализуется.
Длинная партитура обрезается по длительности сегмента плюс 4 секунды на хвост:
короткая сцена не ждёт рендера всей пьесы.

## Звуковые эффекты

Синтез детерминированный: одинаковые `kind`, `ms` и `seed` дают одинаковый файл.
Формат — WAV 44.1 кГц, 16 бит, стерео.

| kind | По умолчанию, мс | Что это |
|---|---|---|
| `explosion` | 1200 | взрыв: низкий свип, шумовая атака, хвост |
| `cannon` | 900 | пушечный выстрел, глубже и длиннее взрыва |
| `nuke` | 3000 | ядерный удар: щелчок, суб-свип, длинная реверберация |
| `shot` | 320 | короткий выстрел отряда |
| `sword` | 420 | металлический лязг |
| `arrow` | 300 | свист стрелы |
| `hit` | 380 | удар по цели |
| `drum` | 700 | барабан, тимпан |
| `capture` | 1400 | захват клетки: восходящий аккорд и удар |
| `victory` | 2600 | фанфары победы |
| `defeat` | 2400 | нисходящая минорная фраза |
| `levelup` | 1200 | рост уровня, восходящее арпеджио |
| `revolt` | 1800 | восстание: нарастающий шум и барабаны |
| `claim` | 900 | покупка клетки, короткий звон |
| `select` | 140 | клик интерфейса |
| `error` | 500 | двойной низкий сигнал |
| `success` | 900 | подтверждение |
| `warning` | 700 | предупреждение |
| `whoosh` | 700 | проход камеры, свист воздуха |
| `bell` | 1600 | колокол с негармоническими обертонами |

Длительность задаётся в диапазоне 50…5000 мс, `gain` — 0…1.5.

## Музыка

Партитура — JSON из промта `sound_source/ai_music_prompt_en.md`. Обязательные поля:
`bpm`, `arrangement` (непустой список секций с `duration` в битах), `instruments`,
`patterns`. Длительность оценивается до рендера как `сумма(duration) * 60 / bpm`;
треки длиннее 300 секунд отклоняются (`sound.score_too_long`).

`--seed` включает движок уникальности: партитура мутируется, тайминг
«очеловечивается». Без `--seed` трек рендерится ровно по партитуре.

Готовые партитуры в `sound_source`:

- `theme_*` — основные темы (5 шт.);
- `field_*` — поле, поход, осада, дозор (9 шт.);
- `stg_*` — стингеры событий (атака, захват, победа, поражение, бунт, уровень);
- `sfx_*` — короткие интерфейсные партитуры;
- `dip_*`, `eco_*` — дипломатия и экономика.

## HTTP API

```
python3 sound/server.py
```

Переменные окружения: `SOUND_HOST` (127.0.0.1), `SOUND_PORT` (8090),
`SOUND_TOKEN` (пусто — без авторизации), `SOUND_STORAGE` (`storage`),
`SOUND_SOURCE_DIR` (`../sound_source`), `SOUND_TTL_HOURS` (24), `SOUND_MAX_FILES` (200).

| Метод | Путь | Тело / параметры | Ответ |
|---|---|---|---|
| GET | `/health` | — | статус, готовность движка музыки |
| GET | `/kinds` | — | список эффектов и длительностей по умолчанию |
| GET | `/presets` | — | список партитур |
| POST | `/sfx` | `{"kind","ms","seed","gain"}` | `{"file","format","bytes","duration_ms"}` |
| POST | `/music` | `{"score_text"}` или `{"preset"}`, опционально `seed`, `gain`, `bitrate` | то же |
| GET | `/files/<имя>` | — | готовый WAV/MP3 |

Если задан `SOUND_TOKEN`, POST-запросы и `/files` требуют заголовок
`X-Sound-Token`. Имена файлов генерируются сервисом, произвольные пути не принимаются.
Раз в 10 минут сервис удаляет файлы старше `SOUND_TTL_HOURS` и держит не больше
`SOUND_MAX_FILES` файлов.

## Как сервис использует game

`game` не ходит в HTTP: ему нужен синхронный результат, поэтому
`game/services/studio/audio/render_mix.lua` запускает CLI через `os.execute` и ждёт
завершения процесса:

```
timeout 180 python3 ../sound/cli.py mix --spec data/studio_audio/3/mix.json --out data/studio_audio/3/mix.wav --result data/studio_audio/3/mix.result.json
```

Путь к интерпретатору, CLI и каталогу вывода настраиваются в `game/deploy/.env`:
`SOUND_ENABLED`, `SOUND_PYTHON`, `SOUND_CLI`, `SOUND_OUTPUT_DIR`, `SOUND_TIMEOUT_SEC`.

Результат читается из `--result`-файла, вывод процесса пишется в `mix.log`.
Так `game` получает код ошибки и параметры готового файла, не разбирая stdout.

## Ограничения и коды ошибок

Лимиты: 20 видов эффектов, 32 эффекта и 8 треков на сценарий, партитура до 256 КБ,
музыка до 300 секунд, эффект до 5 секунд, один микс до 300 секунд.

| Код | Причина |
|---|---|
| `sound.kind_unknown` | неизвестный вид эффекта |
| `sound.ms_invalid` | длительность эффекта вне 50…5000 мс |
| `sound.preset_invalid` | некорректное имя партитуры |
| `sound.preset_not_found` | партитуры нет в `sound_source` |
| `sound.score_missing` | не передан источник партитуры |
| `sound.score_invalid` | JSON не разобрался или нет `arrangement` |
| `sound.score_too_large` | партитура больше 256 КБ |
| `sound.score_too_long` | трек длиннее 300 секунд |
| `sound.deps_missing` | нет `numpy`/движка: установите `requirements.txt` |
| `sound.render_failed` | движок упал на синтезе |
| `sound.encode_failed` | не удалось записать MP3/WAV |
| `sound.write_failed` | нет прав на каталог вывода |
| `sound.mix_invalid` | некорректная спецификация микса |
| `sound.mix_empty` | в спецификации нет звучащих слоёв |
| `sound.mix_too_long` | микс длиннее 300 секунд |
| `studio.audio_timeout` | процесс не уложился в `SOUND_TIMEOUT_SEC` (код `game`) |
| `sound.not_authorized` | неверный `SOUND_TOKEN` |

## Развёртывание

```
sound/up.sh        # ставит зависимости, юнит systemd и запускает сервис
sound/stop.sh      # снимает юнит и останавливает сервис
```

Скрипт подставляет в `deploy/sworld-sound.service.in` путь, пользователя и порт.
Без systemd сервис запускается вручную: `python3 sound/server.py`.

## Проверка

```
python3 sound/cli.py kinds
python3 sound/cli.py sfx --kind nuke --seed 1 --out /tmp/nuke.wav
python3 sound/cli.py probe /tmp/nuke.wav
python3 sound/cli.py music --preset theme_ember --seed 7 --out /tmp/theme.mp3
```

Первые три команды работают без внешних зависимостей, четвёртая требует `numpy`.