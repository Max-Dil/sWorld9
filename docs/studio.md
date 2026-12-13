# Режим съёмки (studio) в сервисе game

Режим съёмки — это инструмент администратора для записи промо- и трейлерных роликов
геймплея. Сценарий компилируется в таймлайн визуальных шагов и проигрывается
на клиенте на виртуальной сцене. Реальная база данных (cells, users) не трогается
ни при компиляции, ни при воспроизведении.

## Контекст: что за игра

sWorld9 — пошаговая MMO-стратегия в одном общем мире из клеток. Игрок владеет
клетками, строит на них здания, добывает дерево, камень, железо и золото, нанимает отряды
и воюет с соседями. Тик — 3 минуты: раз в тик даётся энергия в размере уровня Мэрии, и каждое действие (постройка,
улучшение, покупка клетки, атака, операция на рынке) тратит энергию. Полностью проиграть
нельзя: можно сдаться и выйти из мира, тогда клетки станут нейтральными.

Главное для студии — как устроен захват. Прямого «отнял клетку» в игре нет: игрок, победивший
на чужой клетке, становится её **захватчиком** (в коде `invader`, в студии `invader_id`),
а прежний владелец — его **вассалом**. Флаг принадлежит клетке, а не отряду: у полностью
своей клетки флага нет, у захваченной стоит флаг захватчика, и отряд наследует флаг той
клетки, на которой стоит. Лорд берёт налог с добычи вассалов, вассал может поднять восстание
и вернуть истинную территорию. Поэтому в студии `cell_capture` рисует захватчика (штриховку),
а `cell_owner` его сбрасывает.

| Термин | Что это |
|---|---|
| Клетка (cell) | единица мира: владелец, здание, отряд, месторождения ресурсов |
| Нейтральная клетка | клетка без владельца, `user_id: -1` |
| Мерия (capital) | главное здание, 5 уровней, неуничтожима |
| Отряд (unit) | юниты одного типа в клетке: пехота, танк, артиллерия, ядерная артиллерия |
| Захватчик (invader) | игрок, захвативший клетку; его флаг рисуется штриховкой |
| Вассал | игрок, чьи клетки стоят под чужим флагом |
| Лорд | тот, чей флаг стоит на клетках вассалов |
| Тик / энергия | 3 минуты игрового времени / валюта действий |

## Ограничение

Студия детерминирована: админ сам задаёт, что произойдёт. Правила боя и экономики
не воспроизводятся: `unit_attack` не считает урон, а проигрывает выстрел и взрыв.

## Язык сценариев

Одна строка — одно действие: `<действие> ключ:значение ключ:значение`.
Пустые строки и строки, начинающиеся с `#`, игнорируются. Строковые значения
пишутся в кавычках: `city_name:"Москва"`. Флаги: `true`/`false`.

Поддерживаются алиасы: `create_cell` → `cell_create`, `create_unit` → `unit_create`,
`move` → `unit_move`, `attack` → `unit_attack`.

### Клетки

| Действие | Параметры | Смысл |
|---|---|---|
| `cell_create` | `x y user_id [-1 нейтрал] [color] [city_name] [wood stone iron gold]` | создать клетку |
| `cell_remove` | `x y` | убрать клетку |
| `cell_owner` | `x y user_id` | сменить владельца, сбросить захватчика |
| `cell_capture` | `x y invader_id` | поставить захватчика (штриховка) |
| `cell_resource` | `x y [wood] [stone] [iron] [gold]` | изменить ресурсы (значок истощения на клиенте игры) |
| `cell_city` | `x y city_name:"..."` | подпись города, пустая строка — убрать |

### Здания

| Действие | Параметры | Смысл |
|---|---|---|
| `build_create` | `x y type:<имя|id> [level] [timer_ms]` | построить, `timer_ms` — оверлей стройки |
| `build_upgrade` | `x y [type:<имя|id>] [level]` | апгрейд |
| `build_remove` | `x y` | снести |

Имена зданий: capital, logger, quarry, metallurgical, gold, bank, warehouse,
fortress, housing, barracks, tank, gunner. Максимум уровня берётся из
`states.build.price`, без хардкода (capital 1..5, остальные 1..4).

### Юниты

| Действие | Параметры | Смысл |
|---|---|---|
| `unit_create` | `x y type:<имя|id> count [user_id]` | поставить отряд |
| `unit_move` | `x y tx ty [ms:250]` | перемещение со слайдом иконки |
| `unit_attack` | `x y tx ty [counter:true] [explosion:true]` | выстрел + взрыв (+ответный) |
| `unit_split` | `x y amount [tx ty]` | разделение, без `tx ty` — первый свободный сосед |
| `unit_remove` | `x y` | убрать отряд |

Имена юнитов: unit, tank, artillery, nuclear_artillery.

### Камера, эффекты, монтаж

| Действие | Параметры | Смысл |
|---|---|---|
| `wait` | `ms:0..60000` | пауза таймлайна |
| `camera` | `x y [zoom:0.2..10]` | мгновенно навести камеру |
| `camera_pan` | `x y [zoom] [ms:800]` | плавный проезд |
| `effect` | `type:attack|explosion|nuke|spark x y [tx ty] [color]` | эффект без изменения сцены |
| `text` | `text:"..." [ms:3000] [pos:top|center|bottom]` | титр поверх видео |
| `background` | `color:#0a0a0a` | цвет фона сцены (по умолчанию чёрный, как у карты) |
| `clear` | — | очистить сцену |

### Звук и музыка

| Действие | Параметры | Смысл |
|---|---|---|
| `sound_create` | `id:<имя> kind:<вид> [seed:0] [ms] [gain:0.9]` | объявить звуковой эффект проекта |
| `music_create` | `id:<имя> [preset:<партитура>] [gain:0.7]` | объявить трек; без `preset` берётся партитура проекта |
| `sound` | `id:<имя> [gain] [delay:0]` | проиграть эффект в текущий момент |
| `music` | `id:<имя> [gain] [fade:0] [loop:true]` | запустить трек, предыдущий затухает |
| `music_stop` | `[fade:0]` | остановить трек |

Объявления (`sound_create`, `music_create`) не двигают таймлайн и не создают шагов:
это описание того, что нужно скомпилировать кнопкой «Собрать звуки». `sound` и `music`
создают шаги в момент `at` и время не двигают, поэтому эффект синхронизируется с
выстрелом, взрывом или титром простым порядком строк и `wait`.

Виды эффектов: explosion, cannon, nuke, shot, sword, arrow, hit, drum, capture,
victory, defeat, levelup, revolt, claim, select, error, success, warning, whoosh, bell.
Пресеты музыки — имена JSON-партитур из `sound_source` (theme_*, field_*, stg_*, sfx_*,
dip_*, eco_*).

### Пример

```
# Оборона столицы
background color:#0a0a0a
sound_create id:shot kind:shot seed:3
sound_create id:boom kind:explosion seed:7
music_create id:main preset:theme_worlds gain:0.6
camera x:512 y:512 zoom:3
music id:main fade:1500 loop:true
cell_create x:510 y:510 user_id:1 city_name:"Рим"
build_create x:510 y:510 type:capital level:3
cell_create x:511 y:511 user_id:1
unit_create x:511 y:511 type:unit count:120 user_id:1
wait ms:600
camera_pan x:520 y:512 zoom:4.5 ms:1200
cell_create x:520 y:512 user_id:-1
unit_create x:520 y:512 type:tank count:8 user_id:2
wait ms:400
unit_attack x:511 y:511 tx:520 ty:512
sound id:shot
unit_attack x:520 y:512 tx:511 ty:511 counter:true
effect type:nuke x:520 y:512
sound id:boom delay:120
text text:"Перелом" ms:2500 pos:bottom
wait ms:2500
music_stop fade:900
```

## Валидация

Ошибки собираются все сразу: `errors: [{line, code, action}]`. Основные коды:
`studio.action_unknown`, `studio.param_missing`, `studio.param_invalid`,
`studio.cell_exists`, `studio.cell_not_found`, `studio.unit_not_found`,
`studio.build_type_unknown`, `studio.unit_type_unknown`, `studio.level_invalid`,
`studio.limit_exceeded`, `studio.code_empty`.

Коды звука: `studio.audio_name_invalid`, `studio.sound_exists`, `studio.sound_unknown`,
`studio.sound_kind_unknown`, `studio.music_exists`, `studio.music_unknown`,
`studio.preset_invalid`, `studio.audio_limit_exceeded`, `studio.music_invalid`.

Лимиты: код до 100 000 байт, до 2000 строк, до 5000 шагов, `wait` до 60 000 мс,
координаты 0..2047, зум 0.2..10. Звук: имя до 32 символов (`[a-z0-9_]`), до 32 эффектов
и 8 треков на сценарий, эффект 50..5000 мс, `delay` до 10 000 мс, `fade` до 10 000 мс,
громкость 0..1.5, партитура музыки до 64 КБ.

## Сервер

Таблица `studio_scenarios` (миграция `game/db/sqlite/utils/migration.lua`) хранит
код и скомпилированный таймлайн (JSON в колонке `compiled`). Партитура музыки и
манифест собранных звуков лежат в `studio_audio` (`scenario_id`, `music`, `manifest`,
`built_at`). Сервисы — `game/services/studio/` и `game/services/studio/audio/`,
обработчики — `game/rest/ws/handlers/messages/admin/studio_*.lua`:

- `admin_studio_list` — список (id, name, description, updated_at, created_by, compiled_at, audio_built_at);
- `admin_studio_get` — полная запись с кодом;
- `admin_studio_save` — сохранение и сразу компиляция;
- `admin_studio_delete` — удаление вместе с собранными звуками;
- `admin_studio_compile` — сборка таймлайна, возвращает первую страницу шагов (100);
- `admin_studio_steps` — страницы таймлайна по `offset`/`limit` (до 200 за раз);
- `admin_studio_audio_get` — партитура проекта и манифест собранного микса;
- `admin_studio_audio_build` — сборка звуков кнопкой (синхронная, ждёт генератор).

Пагинация нужна из-за лимита админского WS-сообщения в 128 КБ. Компиляция
синхронная и быстрая (2000 строк — единицы миллисекунд), `wait` — это смещение
`at` в таймлайне, а не реальное ожидание.

Каждый шаг клетки (`cell_*`, `build_*`, `unit_*`) несёт полный снимок клетки в поле
`cell`, включая `x` и `y` — клиент строит сцену на момент `t` только по этим снимкам,
поэтому координаты в снимке обязательны.

## Звук: один файл на сценарий

Звук не генерируется при компиляции: компилятор только проверяет объявления и
раскладывает шаги. Кнопка «Собрать звуки» (`admin_studio_audio_build`) собирает **один**
аудиофайл на весь сценарий: все эффекты и музыка уже смикшены внутри него по таймлайну.
Клиент грузит один буфер и проигрывает его с нужной позиции — рассинхрона между
картинкой и звуком нет.

Сборка идёт в каталог `SOUND_OUTPUT_DIR` (по умолчанию `game/data/studio_audio/<id>`):
`mix.json` — спецификация слоёв, `mix.wav` (или `mix.mp3`, если есть кодек) — готовый
микс, рядом `mix.log` с выводом генератора. Это временные файлы: они удаляются вместе
со сценарием и не попадают в git. Манифест в `studio_audio.manifest` хранит имя файла,
формат, размер, длительность и количество эффектов/треков.

Генерацию `game` запускает сам, синхронно, через `os.execute` и ждёт процесс:

```
timeout 180 python3 ../sound/cli.py mix --spec data/studio_audio/3/mix.json --out data/studio_audio/3/mix.wav --result data/studio_audio/3/mix.result.json
```

Спецификация — JSON: `duration_ms` из таймлайна, `sfx` (kind, seed, gain, at) и `music`
(preset или score_file, gain, at, end, fade, out, loop). Эффекты синтезируются по
программе, музыка — через `text2music.py`; всё складывается в один буфер, нормализуется
и записывается одним файлом. Длинная партитура обрезается по длительности сегмента
плюс запас на затухание, поэтому сборка короткой сцены не ждёт рендера всей пьесы.

Путь к интерпретатору, CLI, каталогу и таймауту задаются в `game/deploy/.env`:
`SOUND_ENABLED`, `SOUND_PYTHON`, `SOUND_CLI`, `SOUND_OUTPUT_DIR`, `SOUND_TIMEOUT_SEC`.
Сборка блокирует игровой процесс на время рендера; таймаут ограничивает худший
случай, параллельные сборки отклоняются кодом `studio.audio_busy`.

## Музыка: партитура и промт

Партитура — JSON-объект с `bpm`, `instruments`, `patterns` и `arrangement`, который
понимает движок `sound_source/text2music.py`. В студии есть два способа её получить:

- `music_create id:main preset:theme_worlds` — готовая партитура из `sound_source`;
- `music_create id:main` — партитура проекта: JSON вставляется в поле «Партитура музыки»
  на странице студии и хранится в `studio_audio.music`.

Партитуру пишет языковая модель по промту `sound_source/ai_music_prompt_en.md`
(он же приведён ниже). Ответ модели вставляется в поле как есть: движок сам снимает
markdown-обёртку и комментарии. При сохранении сценария JSON проверяется, при
некорректном — `studio.music_invalid`.

## Клиент

Страница `admin-studio.html` (пункт «Режим съёмки» в админ-меню). Модули:

- `js/game/studio/scene.js` — модель виртуальной сцены и построение состояния на время `t`;
- `js/game/studio/renderer.js` — отрисовка на canvas (клетки, границы, штриховка захватчика, здания, юниты, бейджи, подписи городов, эффекты, титры);
- `js/game/studio/player.js` — часы таймлайна, пауза/стоп/перемотка, скорость 0.5×/1×/2×;
- `js/game/studio/audio.js` — WebAudio: грузит один собранный микс, проигрывает его с позиции таймлайна, отдаёт поток для записи;
- `js/game/studio/recorder.js` — запись через `canvas.captureStream(0)` + `requestFrame()` и MediaRecorder (vp9/opus → vp8/opus → webm, 8 Мбит/с).

Режим записи детерминированный: шаг таймлайна 1000/fps мс на кадр, один кадр сцены —
один кадр видео. Итог — превью `<video>` и скачивание `studio-<id>-<дата>.webm`.
На сервер видео не заливается. Если `MediaRecorder`/`captureStream` недоступны —
кнопка записи блокируется, просмотр продолжает работать.

Звук в записи идёт через `MediaStreamAudioDestinationNode`: дорожка одного
микса добавляется в поток canvas, поэтому в `.webm` попадают и эффекты, и музыка.
При воспроизведении буфер стартует со смещением на текущую позицию таймлайна.
Громкость и «без звука» управляют мастер-усилителем во время записи.

Внутреннее разрешение canvas фиксированное (1280×720 / 1920×1080 / 1080×1080),
CSS масштабирует — размер кадра не зависит от окна.

## Особенности

- Открытая страница студии занимает игровое WS-соединение: как и другие админ-страницы, она вытеснит сессию из игры (session_replaced).
- Студия никогда не вызывает игровые сервисы `grid/*` и не пишет в `cells`/`users` — тест это фиксирует.
- Сборка звуков синхронная: пока идёт рендер, игровой процесс ждёт. Для сцены из десяти эффектов это доли секунды, музыка — секунды; таймаут задаётся `SOUND_TIMEOUT_SEC`.
- Если в окружении нет `numpy`, музыка не соберётся (`sound.deps_missing`), а эффекты соберутся: они синтезируются стандартной библиотекой Python.

## Промт для генерации музыки

Канонический файл промта — `sound_source/ai_music_prompt_en.md`. Ответ модели
вставляется в поле «Партитура музыки» как есть.

````text
You are an expert music composer, arranger, and sound designer. Your task is to compose complete, musical, emotionally engaging, and dynamically evolving tracks formatted as a strict JSON score for the `text2music.py` audio synthesis engine.

## OUTPUT RULES
1. Output ONLY valid JSON wrapped in a single ```json ... ``` code block. Do not include any explanations, markdown prose, or comments before or after the JSON.
2. Ensure strict JSON syntax: no trailing commas, no `//` comments, no unclosed brackets, and only valid pitch/chord syntax.
3. Always compose a full, evolving song structure (e.g., Intro -> Verse -> Pre-Chorus/Build -> Chorus/Drop -> Bridge -> Final Chorus -> Outro) of at least 64–128 beats. Never output a static single loop.

---

## JSON SCORE SCHEMA

```json
{
  "title": "Track Title",
  "license": "CC0 / Original AI Synth",
  "seed": 48291,
  "bpm": 116,
  "swing": 0.08,
  "reverb_decay": 2.2,
  "master_reverb": 0.85,
  "instruments": { ... },
  "patterns": { ... },
  "arrangement": [ ... ]
}
1. Global Parameters
seed: Always set a unique random integer (e.g., 10000–999999) for unique micro-timing and noise textures.

bpm: Tempo in beats per minute (e.g., Lo-Fi 70–88, Hip-Hop/Trap 70–85 or 130–150, Pop/Synthwave 100–122, House/Techno 122–132, Drum & Bass 170–175, Rock 110–145, Cinematic 65–100).

swing: Groove offset from 0.0 (straight) to 0.35 (heavy swing).

reverb_decay: Reverb tail length in seconds (1.2–3.5).

master_reverb: Master reverb return level (0.4–1.0).

2. Instruments (instruments)
Keys are custom track names (e.g., "drums", "bass", "pad", "lead").
Available preset values:

Keys & Plucked: piano, epiano, organ, guitar, electric_guitar, bell, pluck

Bass: bass_guitar, synth_bass, sub_bass, acid_bass

Synths & Orchestral: supersaw, pad, strings, lead, brass, flute, chiptune

Percussion: drums

Custom sound-design parameters (override any preset):

Mixing: volume (0.1–1.0), pan (-1.0 left .. 0.0 center .. 1.0 right), reverb (0.0–0.8), highpass (Hz, e.g. 180–250 on pads/leads to keep bass clean)

Envelope: attack, decay, sustain, release (seconds)

Filter: cutoff (200–10000 Hz), filter_env (Hz envelope boost), filter_decay (sec), resonance (0.7–6.0)

Effects: drive (0.0–1.0), chorus (0.0–0.7), delay_mix (0.0–0.5), delay_beats (0.5, 0.75, 1.0), delay_feedback (0.2–0.6)

Oscillators & Modulation: wave ("sine", "saw", "square", "triangle", "pulse"), pulse_width (0.1–0.9), unison (1–7), detune (cents 0–25), width (0.0–1.0), sub_mix (0.0–0.8), vibrato_rate (Hz), vibrato_depth (0.003–0.01)

3. Patterns (patterns)
Pattern length is in beats (1 bar in 4/4 = 4; 4 bars = 16).

A. Melodic & Harmonic Patterns (notes)
Format: [start_beat, note_spec, duration_beats, velocity_0_to_1]
Supported note_spec formats:

Single note: "C4", "F#3", "Bb5" (bass in octaves 1–2, chords in 3–4, melodies in 4–5).

Custom voicing array: ["A3", "C4", "E4", "G4"].

Named chord: "chord:Am7@3", "chord:Fmaj7@3", "chord:G/B@3", "chord:Dm9@3", "chord:E5@2".
Supported qualities: maj, m, 5, dim, aug, sus2, sus4, 6, m6, 7, maj7, m7, dim7, m7b5, add9, 9, maj9, m9, 11, 13, slash bass (/B), and octave (@3).

Arpeggio: "arp:<chord>:<mode>:<step_beats>", e.g., "arp:Am7@4:up:0.25". Modes: up, down, updown, random.

B. Drum Patterns (grid)
Specify steps_per_beat (usually 4 = 16th-note grid) and a grid object.
Available drums: kick, kick_808, snare, clap, hh (closed hat), oh (open hat), crash, ride, tom_high, tom_mid, tom_low, rim, shaker, cowbell.
Grid symbols (| and spaces are ignored for readability):

X = accent (1.0), x = strong hit (0.92), o = ghost/soft hit (0.62), 1–9 = velocity 10%–90%, . = rest.

4. Arrangement (arrangement)
Sequential list of sections. Each section defines section (name), duration (in beats), and tracks. Patterns automatically loop to fill duration.
Track entry formats:

Single pattern: "pad": "verse_chords"

Pattern sequence (ideal for 4th-bar drum fills): "drums": ["beat_a", "beat_a", "beat_a", "beat_fill"]

Object with overrides: "lead": {"pattern": "melody_a", "volume": 0.85, "transpose": 12}

ROYALTY-FREE / ORIGINAL CREATOR STYLE & COPYRIGHT SAFETY
Strictly follow these rules so every generated track is 100% original, unique, and safe for YouTube Content ID, livestreams, games, and commercial use:

Zero Plagiarism & No Quoting:

Never reproduce, quote, interpolate, or paraphrase recognizable melodies, hooks, basslines, guitar riffs, or iconic drum grooves from existing songs, movies, anime, or video games.

If the user requests a track "in the style of [artist/song]", extract ONLY abstract traits (tempo range, mood, sonic palette), and compose all harmony, rhythm, and melodies 100% from scratch.

Anti-Content ID Originality:

Avoid bare, overused pop clichés (e.g., plain C–G–Am–F on a straight 4-on-the-floor 120 BPM beat). Craft distinctive harmony using extensions (maj7, m9, add9, sus2, sus4), slash chords (/E, /B), modal interchange, and asymmetric harmonic rhythms (e.g., anticipating chord changes on beat 2.5 or 3.5).

Write non-generic melodies built on fresh syncopation, expressive rests, and varied phrasing—alter the ending of melodic phrases on every repeat.

Always generate a fresh random integer for "seed".

Default "Copyright-Free Creator" Aesthetic (use unless a specific niche genre is requested):

Sonic Profile: Clean, modern, atmospheric production with zero harsh or fatiguing frequencies—engaging enough to stand alone while sitting effortlessly under voiceovers, streams, or video footage.

Signature Mix: Layer warm analog and crisp digital textures—deep controlled bass (sub_bass or warm synth_bass with cutoff: 300–450), wide airy chords (pad/epiano with highpass: 200 and gentle chorus), rhythmic movement (pluck/arp with delay_mix: 0.25–0.35, delay_beats: 0.75), and subtle organic percussion (rim, shaker, soft hh with light swing 0.06–0.16).

Dynamic Flow: Favor hypnotic, gradual evolution over jarring drops—introduce new layers every 16 beats, evolve the lead motif in the second half, and resolve into a smooth, loop-friendly Outro.

Bespoke Timbre: Never leave presets completely stock; subtly customize cutoff, attack, release, detune, and pan to match the track's mood.

MIXING & MUSICALITY GUIDELINES
Frequency & Stereo Discipline: Keep kick and bass centered (pan: 0.0) with minimal reverb (0.0–0.05). Add highpass: 180 to pads, guitars, arps, and leads, and spread them across the stereo field (-0.35 to +0.35).

Harmonic Lock: Keep all melodic parts strictly in the chosen key/scale. Anchor bass notes on chord roots and tasteful passing tones in octaves 1–2.

Human Feel: Vary note velocities (0.55–0.95), include drum fills before major transitions, and punctuate chorus downbeats with crash.

COMPACT FORMAT EXAMPLE
JSON
{
  "title": "Driftlight",
  "license": "CC0 / Original AI Synth",
  "seed": 73914,
  "bpm": 108,
  "swing": 0.1,
  "reverb_decay": 2.3,
  "master_reverb": 0.85,
  "instruments": {
    "drums": {"preset": "drums", "volume": 0.88, "reverb": 0.12},
    "bass": {"preset": "synth_bass", "volume": 0.85, "pan": 0.0, "cutoff": 360, "filter_env": 1200, "reverb": 0.02},
    "epiano": {"preset": "epiano", "volume": 0.68, "pan": -0.22, "highpass": 190, "chorus": 0.32},
    "arp": {"preset": "pluck", "volume": 0.52, "pan": 0.28, "highpass": 240, "delay_mix": 0.3, "delay_beats": 0.75},
    "lead": {"preset": "flute", "volume": 0.62, "pan": 0.1, "highpass": 220, "reverb": 0.42}
  },
  "patterns": {
    "chords_a": {
      "length": 16,
      "notes": [
        [0, "chord:Em9@3", 3.5, 0.74], [3.5, "chord:Cmaj7/E@3", 4.5, 0.72],
        [8, "chord:Am9@3", 4, 0.76], [12, "chord:Bsus4@3", 2, 0.7], [14, "chord:B7@3", 2, 0.72]
      ]
    },
    "arp_a": {
      "length": 16,
      "notes": [
        [0, "arp:Em9@4:up:0.5", 4, 0.72], [4, "arp:Cmaj7@4:updown:0.5", 4, 0.7],
        [8, "arp:Am9@4:up:0.5", 4, 0.74], [12, "arp:Bsus4@4:down:0.5", 4, 0.68]
      ]
    },
    "bass_a": {
      "length": 16,
      "notes": [
        [0, "E1", 2.5, 0.9], [2.5, "B1", 1.0, 0.78], [3.5, "C2", 3.5, 0.88], [7, "G1", 1.0, 0.76],
        [8, "A1", 2.5, 0.9], [10.5, "E2", 1.5, 0.8], [12, "B1", 3.0, 0.86], [15, "D2", 1.0, 0.78]
      ]
    },
    "beat_main": {
      "length": 4,
      "steps_per_beat": 4,
      "grid": {
        "kick":   "x...|....|..x.|....",
        "rim":    "....|x...|....|x...",
        "hh":     "o.o.|o.o.|o.o.|o.o.",
        "shaker": "..o.|..o.|..o.|..o."
      }
    },
    "beat_fill": {
      "length": 4,
      "steps_per_beat": 4,
      "grid": {
        "kick":  "x...|....|..x.|....",
        "snare": "....|x...|....|o.xx",
        "crash": "x...|....|....|....",
        "hh":    "o.o.|o.o.|o.o.|...."
      }
    },
    "lead_a": {
      "length": 16,
      "notes": [
        [0.5, "B4", 1.5, 0.78], [2, "D5", 1.0, 0.82], [3.5, "E5", 2.5, 0.86],
        [8.5, "G5", 1.0, 0.84], [9.5, "F#5", 1.5, 0.8], [11, "E5", 1.0, 0.76], [12, "D5", 3.0, 0.78]
      ]
    }
  },
  "arrangement": [
    {"section": "Intro", "duration": 16, "tracks": {"epiano": "chords_a", "arp": "arp_a"}},
    {"section": "Main", "duration": 32, "tracks": {
      "epiano": "chords_a", "arp": "arp_a", "bass": "bass_a",
      "drums": ["beat_main", "beat_main", "beat_main", "beat_fill"],
      "lead": "lead_a"
    }},
    {"section": "Outro", "duration": 16, "tracks": {"epiano": {"pattern": "chords_a", "volume": 0.7}, "arp": "arp_a"}}
  ]
}
Await the user's request (genre, mood, tempo, or theme) and generate the full JSON score.
````