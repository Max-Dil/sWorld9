// client/js/game/audio.js
import { audioCacheReady, readAudioBlob, writeAudioBlob } from '/js/game/audio_cache.js';

const SOUND_DIR = 'res/sounds/';
const SFX_COOLDOWN = 120;
const STINGER_COOLDOWN = 1200;
const TRACK_FADE_MS = 1200;
const SCENE_FADE_OUT_MS = 1000;
const SCENE_FADE_IN_MS = 1400;
const SCENE_GAP_MS = 220;
const FADE_PAUSE_BUFFER_MS = 80;
const RAMP_STEPS = 16;
const DUCK_IN_MS = 320;
const DUCK_OUT_MS = 900;
const STOP_FADE_MS = 800;
const VOLUME_FADE_MS = 250;
const STINGER_BG_FADE_OUT_MS = 350;
const STINGER_BG_FADE_IN_MS = 900;
const STINGER_FADE_IN_MS = 180;
const STINGER_FADE_OUT_MS = 400;
const STINGER_SWITCH_FADE_MS = 180;
const ERROR_RETRY_SEC = 3;
const WAR_DURATION = 180000;
const RECENT_TRACKS = 2;

const AUTH_PRELOAD = ['sfx_select', 'sfx_error', 'sfx_info', 'sfx_success'];

const SFX_PRELOAD = [
    'sfx_ui_open', 'sfx_ui_close', 'sfx_ui_confirm', 'sfx_confirm_heavy', 'sfx_cancel',
    'sfx_success', 'sfx_error', 'sfx_warning', 'sfx_info', 'sfx_select', 'sfx_tab',
    'sfx_toggle', 'sfx_refresh', 'sfx_recruit', 'sfx_split', 'sfx_demolish', 'sfx_progress',
    'sfx_claim', 'sfx_mail_new', 'sfx_msg_in', 'sfx_msg_out'
];

const COMBAT_PRELOAD = ['unit', 'tank', 'artillery', 'nuclear'];

const STINGER_PRELOAD = [
    'stg_attack_send', 'stg_battle_hit', 'stg_damage_taken', 'stg_victory', 'stg_defeat',
    'stg_cell_captured', 'stg_cell_lost', 'stg_revolt', 'stg_levelup', 'stg_claim',
    'eco_milestone'
];

const SCENES = {
    field_peace: {
        tracks: [
            'field_steppe', 'field_rivers', 'field_hearth', 'field_green', 'field_long_road',
            'theme_worlds', 'theme_ember', 'theme_ashen_sky', 'theme_first_light', 'theme_drift',
            'dip_court', 'dip_banners', 'dip_alliance', 'dip_vassal',
            'eco_ledger', 'eco_market', 'eco_quest'
        ],
        silence: [15, 25]
    },
    field_war: {
        tracks: ['field_march', 'field_warfront', 'field_siege', 'field_watch'],
        silence: [8, 16]
    }
};

const PAGE_NAME = (window.location.pathname.split('/').pop() || 'index.html').replace('.html', '') || 'index';
const MUSIC_PAGE = PAGE_NAME === 'game';
const BASE_SCENE = MUSIC_PAGE ? 'field_peace' : null;

let ctx = null;
let sfxGain = null;
let musicMaster = null;
let musicStingerGain = null;
let musicGain = null;
let unlocked = false;
let musicEnabled = MUSIC_PAGE;
let sfxEnabled = true;
let musicVolume = 0.5;
let sfxVolume = 0.7;
let warMode = false;
let warTimer = 0;
let hiddenPaused = false;
let trackPlaying = false;
let trackEnding = false;
let silenceTimer = 0;
let fadeTimer = 0;
let stingerStopTimer = 0;
let stingerTimer = 0;
let stingerToken = 0;
let stingerActive = false;
let pausedForStinger = false;
let pendingTrackAfterStinger = false;
let currentStinger = null;
let musicToken = 0;
let activeScene = BASE_SCENE;

const sfxBuffers = new Map();
const sfxLoading = new Map();
const sfxPlayedAt = new Map();
const activeStingers = new Set();
const gainStates = new WeakMap();
const recentTracks = [];
const duckStack = [];

function clamp01(value) {
    if (!Number.isFinite(value)) return 0;
    return value < 0 ? 0 : value > 1 ? 1 : value;
}

function randomBetween(min, max) {
    return min + Math.random() * (max - min);
}

const musicEl = new Audio();
musicEl.preload = 'auto';
musicEl.loop = false;
musicEl.volume = 1;
musicEl._scene = null;

function evalCurve(start, target, u) {
    const s = 0.5 - 0.5 * Math.cos(Math.PI * u);
    if (target < start) {
        const k = 1 - s;
        return target + (start - target) * k * k;
    }
    return start + (target - start) * s * s;
}

function getGainValue(gain, now = ctx ? ctx.currentTime : 0) {
    if (!gain) return 0;
    const state = gainStates.get(gain);
    if (!state) return clamp01(gain.gain.value);
    if (now >= state.endTime) return state.targetVal;
    if (now <= state.startTime) return state.startVal;
    const u = (now - state.startTime) / (state.endTime - state.startTime);
    return evalCurve(state.startVal, state.targetVal, u);
}

function setGain(gain, value) {
    if (!gain || !ctx) return;
    const v = clamp01(value);
    const now = ctx.currentTime;
    gain.gain.cancelScheduledValues(now);
    gain.gain.setValueAtTime(v, now);
    gainStates.set(gain, { startVal: v, targetVal: v, startTime: now, endTime: now });
}

function rampGain(gain, target, duration) {
    if (!gain || !ctx) return;
    const now = ctx.currentTime;
    const end = clamp01(target);
    const start = getGainValue(gain, now);
    const dur = Math.max(0.02, duration / 1000);

    if (typeof gain.gain.cancelAndHoldAtTime === 'function') {
        gain.gain.cancelAndHoldAtTime(now);
    } else {
        gain.gain.cancelScheduledValues(now);
        gain.gain.setValueAtTime(start, now);
    }

    if (Math.abs(end - start) < 0.0005) {
        gain.gain.setValueAtTime(end, now);
        gainStates.set(gain, { startVal: end, targetVal: end, startTime: now, endTime: now });
        return;
    }

    for (let i = 1; i <= RAMP_STEPS; i++) {
        const u = i / RAMP_STEPS;
        gain.gain.linearRampToValueAtTime(evalCurve(start, end, u), now + dur * u);
    }

    gainStates.set(gain, { startVal: start, targetVal: end, startTime: now, endTime: now + dur });
}

function duckFactor() {
    return duckStack.length ? duckStack[duckStack.length - 1] : 1;
}

function masterTarget() {
    if (!musicEnabled || hiddenPaused) return 0;
    return clamp01(musicVolume * duckFactor());
}

function updateMusicVolume(duration) {
    rampGain(musicMaster, masterTarget(), duration);
}

function resolveScene() {
    if (!BASE_SCENE) return null;
    if (BASE_SCENE === 'field_peace' && warMode) return 'field_war';
    return BASE_SCENE;
}

function pickTrack(pool) {
    const available = [];
    for (let i = 0; i < pool.length; i++) {
        if (recentTracks.indexOf(pool[i]) === -1) available.push(pool[i]);
    }
    const source = available.length ? available : pool;
    return source.length ? source[Math.floor(Math.random() * source.length)] : null;
}

function clearMusicTimers() {
    clearTimeout(silenceTimer);
    silenceTimer = 0;
    clearTimeout(fadeTimer);
    fadeTimer = 0;
}

function evalStingerGain(entry, now) {
    if (now <= entry.startTime || now >= entry.endTime) return 0;
    if (entry.fadeIn > 0 && now < entry.startTime + entry.fadeIn) {
        return evalCurve(0, 1, (now - entry.startTime) / entry.fadeIn);
    }
    if (entry.fadeOut > 0 && now > entry.fadeOutStart) {
        return evalCurve(1, 0, (now - entry.fadeOutStart) / entry.fadeOut);
    }
    return 1;
}

function fadeOutStinger(entry, durationMs) {
    if (!entry || !ctx) return;
    const now = ctx.currentTime;
    const start = evalStingerGain(entry, now);
    const dur = Math.max(0.02, durationMs / 1000);

    if (typeof entry.gain.gain.cancelAndHoldAtTime === 'function') {
        entry.gain.gain.cancelAndHoldAtTime(now);
    } else {
        entry.gain.gain.cancelScheduledValues(now);
        entry.gain.gain.setValueAtTime(start, now);
    }

    for (let i = 1; i <= RAMP_STEPS; i++) {
        const u = i / RAMP_STEPS;
        entry.gain.gain.linearRampToValueAtTime(evalCurve(start, 0, u), now + dur * u);
    }

    clearTimeout(entry.stopTimer);
    entry.stopTimer = window.setTimeout(() => {
        entry.stopTimer = 0;
        try {
            entry.source.stop();
        } catch (err) { }
    }, durationMs + 30);
}

function stopActiveStingers() {
    clearTimeout(stingerStopTimer);
    stingerStopTimer = 0;
    clearTimeout(stingerTimer);
    stingerTimer = 0;
    stingerToken++;
    stingerActive = false;
    pausedForStinger = false;
    pendingTrackAfterStinger = false;
    currentStinger = null;

    for (const entry of activeStingers) {
        clearTimeout(entry.stopTimer);
        entry.stopTimer = 0;
        try {
            entry.source.stop();
        } catch (err) { }
    }
    activeStingers.clear();
}

function scheduleNext(seconds, token = musicToken) {
    clearTimeout(silenceTimer);
    silenceTimer = window.setTimeout(() => {
        silenceTimer = 0;
        if (token !== musicToken) return;
        playNextTrack(TRACK_FADE_MS);
    }, Math.max(1000, Math.round(seconds * 1000)));
}

function fadeOutAndPause(duration, onDone) {
    clearTimeout(fadeTimer);
    fadeTimer = 0;
    const token = musicToken;
    const current = getGainValue(musicGain);
    if (musicEl.paused || !ctx || !musicGain || current <= 0.001) {
        setGain(musicGain, 0);
        trackPlaying = false;
        if (!musicEl.paused) musicEl.pause();
        if (onDone) onDone(token);
        return;
    }
    const fadeMs = Math.max(150, Math.round(duration * current));
    rampGain(musicGain, 0, fadeMs);
    fadeTimer = window.setTimeout(() => {
        fadeTimer = 0;
        if (token !== musicToken) return;
        setGain(musicGain, 0);
        trackPlaying = false;
        musicEl.pause();
        if (onDone) onDone(token);
    }, fadeMs + FADE_PAUSE_BUFFER_MS);
}

function playNextTrack(fadeInMs = TRACK_FADE_MS) {
    clearMusicTimers();
    if (!unlocked || hiddenPaused || !musicEnabled || musicVolume <= 0) return;
    if (!activeScene) return;
    if (stingerActive) {
        pendingTrackAfterStinger = true;
        return;
    }
    const config = SCENES[activeScene];
    if (!config) return;

    const name = pickTrack(config.tracks);
    if (!name) return;

    if (ctx && ctx.state === 'suspended') ctx.resume().catch(() => { });

    const token = ++musicToken;
    trackPlaying = false;
    trackEnding = false;
    pausedForStinger = false;

    recentTracks.push(name);
    if (recentTracks.length > RECENT_TRACKS) recentTracks.shift();

    musicEl.pause();
    musicEl.src = SOUND_DIR + name + '.mp3';
    musicEl._scene = activeScene;
    musicEl.currentTime = 0;
    setGain(musicStingerGain, 1);
    setGain(musicGain, 0);

    const begin = () => {
        if (token !== musicToken || stingerActive || hiddenPaused || !musicEnabled || musicVolume <= 0 || !activeScene) {
            trackPlaying = false;
            musicEl.pause();
            return;
        }
        trackPlaying = true;
        rampGain(musicGain, 1, fadeInMs);
    };

    const promise = musicEl.play();
    if (promise && typeof promise.then === 'function') {
        promise.then(begin).catch(() => {
            if (token !== musicToken || hiddenPaused || !musicEnabled || !activeScene) return;
            trackPlaying = false;
            scheduleNext(ERROR_RETRY_SEC, token);
        });
    } else {
        begin();
    }
}

function resumeMusicAfterStinger() {
    if (!musicEnabled || musicVolume <= 0 || hiddenPaused || !activeScene) {
        pausedForStinger = false;
        pendingTrackAfterStinger = false;
        setGain(musicStingerGain, 1);
        return;
    }

    if (pausedForStinger && !pendingTrackAfterStinger && !trackEnding && musicEl.src && musicEl._scene === activeScene) {
        pausedForStinger = false;
        const token = musicToken;
        if (ctx && ctx.state === 'suspended') ctx.resume().catch(() => { });
        setGain(musicStingerGain, 0);

        const resume = () => {
            if (token !== musicToken || stingerActive || hiddenPaused || !musicEnabled || musicVolume <= 0 || !activeScene) {
                musicEl.pause();
                return;
            }
            trackPlaying = true;
            rampGain(musicStingerGain, 1, STINGER_BG_FADE_IN_MS);
        };

        const promise = musicEl.play();
        if (promise && typeof promise.then === 'function') {
            promise.then(resume).catch(() => {
                if (token !== musicToken || stingerActive) return;
                trackPlaying = false;
                setGain(musicStingerGain, 1);
                scheduleNext(ERROR_RETRY_SEC, token);
            });
        } else {
            resume();
        }
        return;
    }

    pausedForStinger = false;
    setGain(musicStingerGain, 1);
    if (pendingTrackAfterStinger) {
        pendingTrackAfterStinger = false;
        playNextTrack(SCENE_FADE_IN_MS);
    }
}

function onMusicTime() {
    if (trackEnding || !activeScene || musicEl.paused) return;
    const duration = musicEl.duration;
    if (!Number.isFinite(duration) || duration <= 0) return;
    if (duration - musicEl.currentTime > (TRACK_FADE_MS + FADE_PAUSE_BUFFER_MS) / 1000 + 0.15) return;

    const config = SCENES[activeScene];
    if (!config) return;

    trackEnding = true;
    fadeOutAndPause(TRACK_FADE_MS, (token) => {
        if (token !== musicToken) return;
        scheduleNext(randomBetween(config.silence[0], config.silence[1]), token);
    });
}

function onMusicEnded() {
    trackPlaying = false;
    if (trackEnding || !activeScene) return;
    const config = SCENES[activeScene];
    if (!config) return;

    trackEnding = true;
    scheduleNext(randomBetween(config.silence[0], config.silence[1]));
}

function onMusicError() {
    trackPlaying = false;
    if (hiddenPaused || !musicEnabled || !activeScene || !musicEl.src) return;
    const token = musicToken;
    clearMusicTimers();
    trackEnding = false;
    musicEl.pause();
    scheduleNext(ERROR_RETRY_SEC, token);
}

function refreshScene() {
    const scene = resolveScene();
    if (scene === activeScene) return;
    activeScene = scene;
    if (!unlocked || !musicEnabled || musicVolume <= 0) return;

    clearMusicTimers();
    trackEnding = false;
    musicToken++;

    if (stingerActive) {
        pausedForStinger = false;
        pendingTrackAfterStinger = Boolean(scene);
        if (!musicEl.paused) musicEl.pause();
        trackPlaying = false;
        setGain(musicGain, 0);
        return;
    }

    if (!scene) {
        fadeOutAndPause(SCENE_FADE_OUT_MS);
        return;
    }

    if (!musicEl.paused && musicEl.src) {
        if (trackPlaying && musicEl._scene === scene) {
            const remaining = 1 - getGainValue(musicGain);
            const fadeInMs = Math.max(250, Math.round(SCENE_FADE_IN_MS * remaining));
            rampGain(musicGain, 1, fadeInMs);
            return;
        }
        fadeOutAndPause(SCENE_FADE_OUT_MS, (token) => {
            silenceTimer = window.setTimeout(() => {
                silenceTimer = 0;
                if (token !== musicToken) return;
                playNextTrack(SCENE_FADE_IN_MS);
            }, SCENE_GAP_MS);
        });
        return;
    }

    playNextTrack(SCENE_FADE_IN_MS);
}

function stopMusic() {
    clearMusicTimers();
    clearTimeout(stingerStopTimer);
    stingerStopTimer = 0;
    clearTimeout(stingerTimer);
    stingerTimer = 0;
    if (!currentStinger) {
        stingerActive = false;
        stingerToken++;
    }
    pausedForStinger = false;
    pendingTrackAfterStinger = false;
    trackEnding = false;
    musicToken++;
    if (activeStingers.size) {
        stingerStopTimer = window.setTimeout(() => {
            stingerStopTimer = 0;
            if (!musicEnabled || musicVolume <= 0 || hiddenPaused) {
                stopActiveStingers();
            }
        }, STOP_FADE_MS + FADE_PAUSE_BUFFER_MS);
    }
    fadeOutAndPause(STOP_FADE_MS);
}

function startMusic() {
    clearTimeout(stingerStopTimer);
    stingerStopTimer = 0;
    if (!unlocked || hiddenPaused || !musicEnabled || musicVolume <= 0 || !activeScene) return;
    if (stingerActive) {
        pendingTrackAfterStinger = true;
        return;
    }
    setGain(musicStingerGain, 1);
    if (!musicEl.paused && trackPlaying && musicEl.src && musicEl._scene === activeScene && !trackEnding) {
        clearTimeout(fadeTimer);
        fadeTimer = 0;
        musicToken++;
        rampGain(musicGain, 1, VOLUME_FADE_MS);
        return;
    }
    if (silenceTimer) return;
    const token = musicToken;
    silenceTimer = window.setTimeout(() => {
        silenceTimer = 0;
        if (token !== musicToken) return;
        playNextTrack(SCENE_FADE_IN_MS);
    }, VOLUME_FADE_MS);
}

async function fetchSfxData(name) {
    await audioCacheReady;
    const cached = await readAudioBlob(name);
    if (cached) return cached.arrayBuffer();
    const response = await fetch(SOUND_DIR + name + '.mp3');
    if (!response.ok) throw new Error('audio ' + name);
    const blob = await response.blob();
    writeAudioBlob(name, blob);
    return blob.arrayBuffer();
}

function loadSfx(name) {
    if (!ctx || sfxBuffers.has(name) || sfxLoading.has(name)) return;
    const request = fetchSfxData(name)
        .then(data => ctx.decodeAudioData(data))
        .then(buffer => {
            sfxBuffers.set(name, buffer);
            sfxLoading.delete(name);
        })
        .catch(() => {
            sfxLoading.delete(name);
        });
    sfxLoading.set(name, request);
}

function startBuffer(name, volume, destination = sfxGain) {
    const buffer = sfxBuffers.get(name);
    if (!buffer) {
        loadSfx(name);
        return 0;
    }
    if (ctx.state === 'suspended') ctx.resume().catch(() => { });
    const source = ctx.createBufferSource();
    source.buffer = buffer;
    if (volume === undefined) {
        source.connect(destination);
    } else {
        const gain = ctx.createGain();
        gain.gain.value = clamp01(volume);
        source.connect(gain);
        gain.connect(destination);
    }
    source.start();
    return buffer.duration;
}

function playBuffer(name, volume, cooldown) {
    if (!sfxEnabled || !unlocked || !ctx) return;
    const now = performance.now();
    if (now - (sfxPlayedAt.get(name) || 0) < cooldown) return;
    sfxPlayedAt.set(name, now);
    startBuffer(name, volume, sfxGain);
}

export function playSfx(name) {
    playBuffer(name, undefined, SFX_COOLDOWN);
}

let combatDuckTimer = 0;
function duckForCombat(durationMs = 700, level = 0.35) {
    if (!combatDuckTimer) pushDuck(level);
    clearTimeout(combatDuckTimer);
    combatDuckTimer = window.setTimeout(() => {
        combatDuckTimer = 0;
        popDuck();
    }, durationMs);
}

export function playWorldSound(name, volume) {
    if (volume >= 0.5) duckForCombat(700, 0.35);
    playBuffer(name, volume, SFX_COOLDOWN);
}

export function playStinger(name) {
    if (!musicEnabled || musicVolume <= 0 || hiddenPaused || !unlocked || !ctx || !musicMaster) return;
    const nowMs = performance.now();
    if (nowMs - (sfxPlayedAt.get(name) || 0) < STINGER_COOLDOWN) return;

    const buffer = sfxBuffers.get(name);
    if (!buffer) {
        loadSfx(name);
        return;
    }
    sfxPlayedAt.set(name, nowMs);

    const token = ++stingerToken;
    clearTimeout(stingerTimer);
    stingerTimer = 0;
    stingerActive = true;

    let delayMs = 0;

    if (currentStinger) {
        fadeOutStinger(currentStinger, STINGER_SWITCH_FADE_MS);
        currentStinger = null;
        delayMs = Math.max(delayMs, STINGER_SWITCH_FADE_MS);
    }

    const bgGain = getGainValue(musicStingerGain);
    const bgAudible = !musicEl.paused && trackPlaying && getGainValue(musicGain) > 0.001 && bgGain > 0.001;
    if (bgAudible) {
        const fadeMs = Math.max(120, Math.round(STINGER_BG_FADE_OUT_MS * bgGain));
        rampGain(musicStingerGain, 0, fadeMs);
        delayMs = Math.max(delayMs, fadeMs);
    } else if (bgGain > 0.001) {
        setGain(musicStingerGain, 0);
    }

    const launchStinger = () => {
        if (token !== stingerToken || !musicEnabled || musicVolume <= 0 || hiddenPaused || !ctx || !musicMaster) return;

        if (!musicEl.paused && trackPlaying && !trackEnding) {
            musicEl.pause();
            pausedForStinger = true;
        }
        setGain(musicStingerGain, 0);

        if (ctx.state === 'suspended') ctx.resume().catch(() => { });

        const source = ctx.createBufferSource();
        source.buffer = buffer;

        const gain = ctx.createGain();
        const now = ctx.currentTime;
        const durationSec = Math.max(0.05, buffer.duration);
        const fadeIn = Math.min(STINGER_FADE_IN_MS / 1000, durationSec * 0.25);
        const fadeOut = Math.min(STINGER_FADE_OUT_MS / 1000, durationSec * 0.35);
        const fadeOutStart = Math.max(fadeIn, durationSec - fadeOut);
        const actualFadeOut = durationSec - fadeOutStart;

        gain.gain.setValueAtTime(0, now);
        if (fadeIn > 0.005) {
            for (let i = 1; i <= RAMP_STEPS; i++) {
                const u = i / RAMP_STEPS;
                gain.gain.linearRampToValueAtTime(evalCurve(0, 1, u), now + fadeIn * u);
            }
        } else {
            gain.gain.setValueAtTime(1, now);
        }

        gain.gain.setValueAtTime(1, now + fadeOutStart);

        if (actualFadeOut > 0.005) {
            for (let i = 1; i <= RAMP_STEPS; i++) {
                const u = i / RAMP_STEPS;
                gain.gain.linearRampToValueAtTime(evalCurve(1, 0, u), now + fadeOutStart + actualFadeOut * u);
            }
        } else {
            gain.gain.setValueAtTime(0, now + durationSec);
        }

        source.connect(gain);
        gain.connect(musicMaster);

        const entry = {
            source,
            gain,
            startTime: now,
            fadeIn,
            fadeOut: actualFadeOut,
            fadeOutStart: now + fadeOutStart,
            endTime: now + durationSec,
            stopTimer: 0
        };

        activeStingers.add(entry);
        currentStinger = entry;

        source.onended = () => {
            clearTimeout(entry.stopTimer);
            entry.stopTimer = 0;
            activeStingers.delete(entry);
            if (currentStinger === entry) currentStinger = null;
            if (token !== stingerToken) return;
            stingerActive = false;
            resumeMusicAfterStinger();
        };

        source.start(now);
    };

    if (delayMs > 0) {
        stingerTimer = window.setTimeout(() => {
            stingerTimer = 0;
            launchStinger();
        }, delayMs + 20);
    } else {
        launchStinger();
    }
}

export function pushScene() { }

export function popScene() { }

export function pushDuck(level) {
    duckStack.push(clamp01(level));
    updateMusicVolume(DUCK_IN_MS);
}

export function popDuck() {
    if (!duckStack.length) return;
    duckStack.pop();
    updateMusicVolume(DUCK_OUT_MS);
}

export function setWarMode(enabled) {
    clearTimeout(warTimer);
    warTimer = 0;
    if (enabled) {
        warTimer = window.setTimeout(() => {
            warTimer = 0;
            warMode = false;
            refreshScene();
        }, WAR_DURATION);
    }
    if (warMode === enabled) return;
    warMode = enabled;
    refreshScene();
}

export function applyAudioSettings(options) {
    if (!options) return;
    if (typeof options.music === 'boolean') musicEnabled = options.music && MUSIC_PAGE;
    if (typeof options.sound === 'boolean') sfxEnabled = options.sound;
    if (Number.isFinite(options.musicVolume)) musicVolume = clamp01(options.musicVolume);
    if (Number.isFinite(options.sfxVolume)) sfxVolume = clamp01(options.sfxVolume);
    if (sfxGain) setGain(sfxGain, sfxEnabled ? sfxVolume : 0);
    if (!musicEnabled || musicVolume <= 0) {
        updateMusicVolume(STOP_FADE_MS);
        stopMusic();
        return;
    }
    updateMusicVolume(VOLUME_FADE_MS);
    startMusic();
}

function unlock() {
    if (unlocked) return;
    const Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) return;
    try {
        ctx = new Ctx();
    } catch (err) {
        console.error('[game/client/js/game/audio.js] Error:', err);
        ctx = null;
        return;
    }

    sfxGain = ctx.createGain();
    setGain(sfxGain, sfxEnabled ? sfxVolume : 0);
    sfxGain.connect(ctx.destination);

    musicMaster = ctx.createGain();
    setGain(musicMaster, masterTarget());
    musicMaster.connect(ctx.destination);

    musicStingerGain = ctx.createGain();
    setGain(musicStingerGain, 1);
    musicStingerGain.connect(musicMaster);

    musicGain = ctx.createGain();
    setGain(musicGain, 0);
    ctx.createMediaElementSource(musicEl).connect(musicGain);
    musicGain.connect(musicStingerGain);

    if (ctx.state === 'suspended') ctx.resume().catch(() => { });
    unlocked = true;

    document.removeEventListener('pointerdown', unlock, true);
    document.removeEventListener('keydown', unlock, true);
    document.removeEventListener('touchstart', unlock, true);

    for (let i = 0; i < AUTH_PRELOAD.length; i++) loadSfx(AUTH_PRELOAD[i]);
    if (MUSIC_PAGE) {
        for (let i = 0; i < SFX_PRELOAD.length; i++) loadSfx(SFX_PRELOAD[i]);
        for (let i = 0; i < STINGER_PRELOAD.length; i++) loadSfx(STINGER_PRELOAD[i]);
        for (let i = 0; i < COMBAT_PRELOAD.length; i++) loadSfx(COMBAT_PRELOAD[i]);
    }

    activeScene = resolveScene();
    if (musicEnabled && musicVolume > 0 && activeScene) playNextTrack(SCENE_FADE_IN_MS);
}

function onVisibility() {
    if (!unlocked) return;
    if (document.hidden) {
        hiddenPaused = true;
        clearMusicTimers();
        stopActiveStingers();
        trackPlaying = false;
        trackEnding = false;
        musicToken++;
        setGain(musicMaster, 0);
        setGain(musicStingerGain, 1);
        setGain(musicGain, 0);
        musicEl.pause();
        if (ctx && ctx.state === 'running') ctx.suspend().catch(() => { });
        return;
    }
    hiddenPaused = false;
    if (ctx && ctx.state === 'suspended') ctx.resume().catch(() => { });
    setGain(musicMaster, masterTarget());
    setGain(musicStingerGain, 1);
    activeScene = resolveScene();
    if (musicEnabled && musicVolume > 0 && activeScene) {
        const token = ++musicToken;
        silenceTimer = window.setTimeout(() => {
            silenceTimer = 0;
            if (token !== musicToken) return;
            playNextTrack(SCENE_FADE_IN_MS);
        }, 800);
    }
}

musicEl.addEventListener('timeupdate', onMusicTime);
musicEl.addEventListener('ended', onMusicEnded);
musicEl.addEventListener('error', onMusicError);

document.addEventListener('pointerdown', unlock, true);
document.addEventListener('keydown', unlock, true);
document.addEventListener('touchstart', unlock, true);
document.addEventListener('visibilitychange', onVisibility);
window.addEventListener('pagehide', function () {
    stopActiveStingers();
    setGain(musicMaster, 0);
    stopMusic();
    trackPlaying = false;
    musicEl.pause();
});

window.sworldAudio = { playSfx, playStinger, setWarMode };