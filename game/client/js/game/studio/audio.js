// client/js/game/studio/audio.js
const AUDIO_URL = '/studio/audio/';
const START_DELAY = 0.06;

export const createAudio = (token) => {
    const state = {
        context: null,
        master: null,
        destination: null,
        buffer: null,
        source: null,
        scenarioId: null,
        file: null,
        playing: false,
        volume: 0.8,
        muted: false
    };

    const ensureContext = () => {
        if (state.context) return state.context;
        const Context = window.AudioContext || window.webkitAudioContext;
        if (!Context) return null;
        state.context = new Context();
        state.master = state.context.createGain();
        state.master.gain.value = state.muted ? 0 : state.volume;
        state.destination = state.context.createMediaStreamDestination();
        state.master.connect(state.context.destination);
        state.master.connect(state.destination);
        return state.context;
    };

    const applyVolume = () => {
        if (!state.master) return;
        state.master.gain.value = state.muted ? 0 : state.volume;
    };

    const stop = () => {
        if (state.source) {
            try {
                state.source.stop();
            } catch (error) {
                console.error('studio audio stop:', error?.message);
            }
            try {
                state.source.disconnect();
            } catch (error) {
                console.error('studio audio disconnect:', error?.message);
            }
            state.source = null;
        }
        state.playing = false;
    };

    const load = async (scenarioId, file) => {
        const context = ensureContext();
        stop();
        state.buffer = null;
        state.scenarioId = scenarioId;
        state.file = file || null;

        if (!context || !file) return false;

        try {
            const response = await fetch(AUDIO_URL + scenarioId + '/' + file, {
                headers: { Authorization: 'Bearer ' + token },
                cache: 'no-store'
            });

            if (!response.ok) return false;

            const data = await response.arrayBuffer();
            state.buffer = await context.decodeAudioData(data);

            return true;
        } catch (error) {
            console.error('studio audio load:', error?.message);
            return false;
        }
    };

    const play = (fromTime) => {
        if (!state.buffer) return false;
        stop();

        const context = ensureContext();
        if (!context) return false;

        if (context.state === 'suspended') context.resume();

        const offset = Math.max(0, fromTime || 0) / 1000;
        if (offset >= state.buffer.duration - 0.01) return false;

        const source = context.createBufferSource();

        source.buffer = state.buffer;
        source.connect(state.master);
        source.start(context.currentTime + START_DELAY, offset);

        state.source = source;
        state.playing = true;

        return true;
    };

    const getStream = () => {
        const context = ensureContext();
        if (!context) return null;
        return state.destination.stream;
    };

    const setVolume = (value) => {
        const volume = Number(value);
        if (!Number.isFinite(volume)) return;
        state.volume = Math.max(0, Math.min(1, volume));
        applyVolume();
    };

    const setMuted = (muted) => {
        state.muted = muted === true;
        applyVolume();
    };

    return {
        load,
        play,
        stop,
        getStream,
        setVolume,
        setMuted,
        get playing() { return state.playing; },
        get loaded() { return state.buffer !== null; },
        get duration() { return state.buffer ? state.buffer.duration * 1000 : 0; },
        get muted() { return state.muted; },
        get volume() { return state.volume; }
    };
};