// client/js/game/audio.js
import { audioCacheReady, readAudioBlob, writeAudioBlob } from '/js/game/audio_cache.js';

const SOUND_DIR = 'res/sounds/';
const SFX_COOLDOWN = 120;
const STINGER_COOLDOWN = 1200;
const CROSSFADE_MS = 1000;
const PANEL_DUCK_IN_MS = 180;
const PANEL_DUCK_OUT_MS = 700;
const HOLD_IN_MS = 320;
const HOLD_MIN_MS = 600;
const HOLD_OUT_MS = 2000;
const HOLD_MAX_MS = 4000;
const HOLD_TOTAL_MAX_MS = 6000;
const STOP_FADE_MS = 400;
const VOLUME_FADE_MS = 200;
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
            'theme_worlds', 'theme_ember', 'theme_ashen_sky', 'theme_first_light', 'theme_drift'
        ],
        silence: [15, 25]
    },
    field_war: { tracks: ['field_march', 'field_warfront', 'field_siege', 'field_watch'], silence: [8, 16] },
    mail: { tracks: ['dip_court', 'eco_ledger'], silence: [15, 20] },
    market: { tracks: ['eco_market', 'eco_ledger', 'dip_court'], silence: [12, 20] },
    clans: { tracks: ['dip_banners', 'dip_alliance', 'eco_quest'], silence: [12, 20] },
    pacts: { tracks: ['dip_banners', 'dip_court', 'dip_alliance'], silence: [12, 20] },
    vassals: { tracks: ['dip_vassal', 'dip_court'], silence: [15, 20] },
    leaders: { tracks: ['dip_court', 'field_long_road'], silence: [15, 22] },
    quests: { tracks: ['eco_quest', 'dip_banners'], silence: [12, 18] }
};

const QUIET_SFX = new Set([
    'sfx_ui_open', 'sfx_ui_close', 'sfx_ui_confirm', 'sfx_cancel', 'sfx_select', 'sfx_tab',
    'sfx_toggle', 'sfx_refresh', 'sfx_info', 'sfx_progress', 'sfx_msg_in', 'sfx_msg_out'
]);

const PAGE_NAME = (window.location.pathname.split('/').pop() || 'index.html').replace('.html', '') || 'index';
const MUSIC_PAGE = PAGE_NAME === 'game';
const BASE_SCENE = MUSIC_PAGE ? 'field_peace' : null;

let ctx = null;
let sfxGain = null;
let musicMaster = null;
let unlocked = false;
let musicEnabled = MUSIC_PAGE;
let sfxEnabled = true;
let musicVolume = 0.5;
let sfxVolume = 0.7;
let holdActive = false;
let holdTimer = 0;
let holdDeadline = 0;
let holdEl = null;
let warMode = false;
let warTimer = 0;
let hiddenPaused = false;
let ending = false;
let musicIndex = 0;
let silenceTimer = 0;
let activeScene = BASE_SCENE;

const sfxBuffers = new Map();
const sfxLoading = new Map();
const sfxPlayedAt = new Map();
const recentTracks = [];
const sceneStack = [];
const duckStack = [];

function clamp01(value) {
    if (!Number.isFinite(value)) return 0;
    return value < 0 ? 0 : value > 1 ? 1 : value;
}

function randomBetween(min, max) {
    return min + Math.random() * (max - min);
}

function createMusicEl() {
    const el = new Audio();
    el.preload = 'auto';
    el.loop = false;
    el.volume = 1;
    el._pauseTimer = 0;
    el.addEventListener('timeupdate', onMusicTime);
    el.addEventListener('ended', onMusicEnded);
    el.addEventListener('error', onMusicError);
    return el;
}

const musicEls = [createMusicEl(), createMusicEl()];
const musicGains = [null, null];

function setGain(gain, value) {
    if (!gain || !ctx) return;
    const now = ctx.currentTime;
    gain.gain.cancelScheduledValues(now);
    gain.gain.setValueAtTime(value, now);
}

function rampGain(gain, target, duration) {
    if (!gain || !ctx) return;
    const now = ctx.currentTime;
    gain.gain.cancelScheduledValues(now);
    gain.gain.setValueAtTime(gain.gain.value, now);
    gain.gain.linearRampToValueAtTime(target, now + Math.max(0.02, duration / 1000));
}

function duckFactor() {
    if (holdActive) return 0;
    return duckStack.length ? duckStack[duckStack.length - 1] : 1;
}

function masterTarget() {
    if (!musicEnabled || hiddenPaused) return 0;
    return clamp01(musicVolume * duckFactor());
}

function updateMusicVolume(duration) {
    rampGain(musicMaster, masterTarget(), duration);
}

function fadeOutAndPause(index, duration) {
    const el = musicEls[index];
    clearTimeout(el._pauseTimer);
    rampGain(musicGains[index], 0, duration);
    el._pauseTimer = window.setTimeout(() => {
        el._pauseTimer = 0;
        el.pause();
    }, duration + 30);
}

function clearHold() {
    clearTimeout(holdTimer);
    holdTimer = 0;
    holdActive = false;
    holdDeadline = 0;
    holdEl = null;
}

function resolveScene() {
    if (sceneStack.length) return sceneStack[sceneStack.length - 1];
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

function scheduleNext(seconds) {
    clearTimeout(silenceTimer);
    silenceTimer = window.setTimeout(playNextTrack, Math.max(1000, Math.round(seconds * 1000)));
}

function playNextTrack() {
    silenceTimer = 0;
    if (!unlocked || hiddenPaused || !musicEnabled || musicVolume <= 0) return;
    if (holdActive) return;
    if (!ending) {
        const current = musicEls[musicIndex];
        if (!current.paused && current.src) return;
    }
    const scene = resolveScene();
    if (!scene) return;
    const config = SCENES[scene];
    if (!config) return;
    const name = pickTrack(config.tracks);
    if (!name) return;

    const nextIndex = musicIndex === 0 ? 1 : 0;
    const el = musicEls[nextIndex];
    const prevIndex = musicIndex;
    const prev = musicEls[prevIndex];
    clearTimeout(el._pauseTimer);
    el._pauseTimer = 0;
    ending = false;
    activeScene = scene;
    recentTracks.push(name);
    if (recentTracks.length > RECENT_TRACKS) recentTracks.shift();

    el.src = SOUND_DIR + name + '.mp3';
    el.currentTime = 0;
    setGain(musicGains[nextIndex], 0);

    const begin = function () {
        if (el.paused) return;
        rampGain(musicGains[nextIndex], 1, CROSSFADE_MS);
        if (prev !== el && !prev.paused) fadeOutAndPause(prevIndex, CROSSFADE_MS);
        musicIndex = nextIndex;
    };

    const promise = el.play();
    if (promise && typeof promise.then === 'function') {
        promise.then(begin).catch(() => {
            if (hiddenPaused || !musicEnabled) return;
            scheduleNext(6);
        });
    } else {
        begin();
    }
}

function onMusicTime(event) {
    const el = event.currentTarget;
    if (el !== musicEls[musicIndex] || ending) return;
    if (holdActive) return;
    const duration = el.duration;
    if (!Number.isFinite(duration) || duration <= 0) return;
    if (duration - el.currentTime > CROSSFADE_MS / 1000 + 0.15) return;
    const config = SCENES[activeScene] || SCENES.field_peace;
    ending = true;
    fadeOutAndPause(musicIndex, CROSSFADE_MS);
    scheduleNext(randomBetween(config.silence[0], config.silence[1]));
}

function onMusicEnded(event) {
    if (event.currentTarget !== musicEls[musicIndex]) return;
    if (ending || holdActive) return;
    const config = SCENES[activeScene] || SCENES.field_peace;
    ending = true;
    scheduleNext(randomBetween(config.silence[0], config.silence[1]));
}

function onMusicError(event) {
    const el = event.currentTarget;
    if (el !== musicEls[musicIndex]) return;
    if (ending || holdActive) return;
    const config = SCENES[activeScene] || SCENES.field_peace;
    ending = true;
    scheduleNext(randomBetween(config.silence[0], config.silence[1]));
}

function refreshScene() {
    const scene = resolveScene();
    if (!scene || scene === activeScene) return;
    if (!unlocked || !musicEnabled) {
        activeScene = scene;
        return;
    }
    if (holdActive) {
        holdEl = null;
        activeScene = scene;
        return;
    }
    const el = musicEls[musicIndex];
    if (!el.paused && el.src) {
        clearTimeout(silenceTimer);
        ending = true;
        activeScene = scene;
        fadeOutAndPause(musicIndex, CROSSFADE_MS);
        silenceTimer = window.setTimeout(() => {
            silenceTimer = 0;
            ending = false;
            playNextTrack();
        }, CROSSFADE_MS + 80);
        return;
    }
    activeScene = scene;
    clearTimeout(silenceTimer);
    silenceTimer = window.setTimeout(playNextTrack, 300);
}

function stopMusic() {
    clearTimeout(silenceTimer);
    silenceTimer = 0;
    ending = false;
    clearHold();
    for (let i = 0; i < musicEls.length; i++) {
        if (musicEls[i].paused) setGain(musicGains[i], 0);
        else fadeOutAndPause(i, STOP_FADE_MS);
    }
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

function startBuffer(name, volume) {
    const buffer = sfxBuffers.get(name);
    if (!buffer) {
        loadSfx(name);
        return 0;
    }
    const source = ctx.createBufferSource();
    source.buffer = buffer;
    if (volume === undefined) {
        source.connect(sfxGain);
    } else {
        const gain = ctx.createGain();
        gain.gain.value = clamp01(volume);
        source.connect(gain);
        gain.connect(sfxGain);
    }
    source.start();
    return buffer.duration;
}

function suspendHeldTrack() {
    holdEl = null;
    const el = musicEls[musicIndex];
    if (el.paused || !el.src || ending || el.ended) return;
    const left = el.duration - el.currentTime;
    if (Number.isFinite(left) && left <= CROSSFADE_MS / 1000 + 0.3) return;
    holdEl = el;
    clearTimeout(el._pauseTimer);
    el._pauseTimer = window.setTimeout(() => {
        el._pauseTimer = 0;
        if (holdActive && holdEl === el) el.pause();
    }, HOLD_IN_MS + 20);
}

function resumeHeldTrack(el) {
    if (!el || !el.paused || el.ended || !el.src) return false;
    if (hiddenPaused || !musicEnabled || musicVolume <= 0) return false;
    clearTimeout(el._pauseTimer);
    el._pauseTimer = 0;
    const promise = el.play();
    if (promise && typeof promise.then === 'function') promise.catch(() => {
        if (!silenceTimer && musicEnabled && !hiddenPaused) scheduleNext(2);
    });
    return true;
}

function endHold() {
    holdTimer = 0;
    holdActive = false;
    holdDeadline = 0;
    const held = holdEl;
    holdEl = null;
    updateMusicVolume(HOLD_OUT_MS);
    if (!musicEnabled || hiddenPaused) return;
    if (resumeHeldTrack(held)) return;
    if (silenceTimer) return;
    const current = musicEls[musicIndex];
    if (!current.paused) return;
    silenceTimer = window.setTimeout(playNextTrack, 700);
}

function holdMusic(duration) {
    const now = performance.now();
    if (!holdActive) {
        holdActive = true;
        holdDeadline = now + HOLD_TOTAL_MAX_MS;
        updateMusicVolume(HOLD_IN_MS);
        suspendHeldTrack();
    }
    const holdUntil = Math.min(holdDeadline, now + Math.max(HOLD_MIN_MS, Math.min(HOLD_MAX_MS, Math.round(duration * 1000))));
    clearTimeout(holdTimer);
    holdTimer = window.setTimeout(endHold, Math.max(0, holdUntil - now));
}

function playBuffer(name, volume, hold) {
    if (!sfxEnabled || !unlocked || !ctx) return;
    const now = performance.now();
    if (now - (sfxPlayedAt.get(name) || 0) < SFX_COOLDOWN) return;
    sfxPlayedAt.set(name, now);
    const duration = startBuffer(name, volume);
    if (!duration || !hold) return;
    holdMusic(duration);
}

export function playSfx(name) {
    playBuffer(name, undefined, !QUIET_SFX.has(name));
}

export function playWorldSound(name, volume) {
    playBuffer(name, volume, true);
}

export function playStinger(name) {
    if (!sfxEnabled || !unlocked || !ctx) return;
    const now = performance.now();
    if (now - (sfxPlayedAt.get(name) || 0) < STINGER_COOLDOWN) return;
    sfxPlayedAt.set(name, now);
    const duration = startBuffer(name);
    if (!duration) return;
    holdMusic(duration);
}

export function pushScene(name) {
    if (!SCENES[name]) return;
    sceneStack.push(name);
    refreshScene();
}

export function popScene(name) {
    const index = sceneStack.lastIndexOf(name);
    if (index === -1) return;
    sceneStack.splice(index, 1);
    refreshScene();
}

export function pushDuck(level) {
    duckStack.push(clamp01(level));
    updateMusicVolume(PANEL_DUCK_IN_MS);
}

export function popDuck() {
    if (!duckStack.length) return;
    duckStack.pop();
    updateMusicVolume(PANEL_DUCK_OUT_MS);
}

export function setWarMode(enabled) {
    if (enabled) {
        clearTimeout(warTimer);
        warTimer = window.setTimeout(() => {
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
    if (sfxGain) sfxGain.gain.value = sfxEnabled ? sfxVolume : 0;
    if (!musicEnabled || musicVolume <= 0) {
        stopMusic();
        return;
    }
    updateMusicVolume(VOLUME_FADE_MS);
    if (!unlocked || hiddenPaused || holdActive || silenceTimer) return;
    const el = musicEls[musicIndex];
    if (!el.paused && el.src) return;
    silenceTimer = window.setTimeout(playNextTrack, VOLUME_FADE_MS);
}

function unlock() {
    if (unlocked) return;
    const Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) return;
    try {
        ctx = new Ctx();
    } catch (err) {
        ctx = null;
        return;
    }
    sfxGain = ctx.createGain();
    sfxGain.gain.value = sfxEnabled ? sfxVolume : 0;
    sfxGain.connect(ctx.destination);
    musicMaster = ctx.createGain();
    musicMaster.gain.value = masterTarget();
    musicMaster.connect(ctx.destination);
    for (let i = 0; i < musicEls.length; i++) {
        const gain = ctx.createGain();
        gain.gain.value = 0;
        ctx.createMediaElementSource(musicEls[i]).connect(gain);
        gain.connect(musicMaster);
        musicGains[i] = gain;
    }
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
    if (musicEnabled) playNextTrack();
}

function onVisibility() {
    if (!unlocked) return;
    if (document.hidden) {
        hiddenPaused = true;
        clearTimeout(silenceTimer);
        silenceTimer = 0;
        ending = false;
        clearHold();
        for (let i = 0; i < musicEls.length; i++) {
            clearTimeout(musicEls[i]._pauseTimer);
            musicEls[i]._pauseTimer = 0;
            setGain(musicGains[i], 0);
            musicEls[i].pause();
        }
        if (ctx && ctx.state === 'running') ctx.suspend().catch(() => { });
        return;
    }
    hiddenPaused = false;
    if (ctx && ctx.state === 'suspended') ctx.resume().catch(() => { });
    setGain(musicMaster, masterTarget());
    if (musicEnabled && !silenceTimer) {
        silenceTimer = window.setTimeout(playNextTrack, 800);
    }
}

document.addEventListener('pointerdown', unlock, true);
document.addEventListener('keydown', unlock, true);
document.addEventListener('touchstart', unlock, true);
document.addEventListener('visibilitychange', onVisibility);
window.addEventListener('pagehide', function () {
    stopMusic();
    for (let i = 0; i < musicEls.length; i++) musicEls[i].pause();
});

window.sworldAudio = { playSfx, playStinger, setWarMode };