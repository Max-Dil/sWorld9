// client/js/game/studio/player.js
const SNAPSHOT_INTERVAL = 100;

export const createPlayer = (renderer) => {
    const state = {
        steps: [],
        duration: 0,
        time: 0,
        speed: 1,
        playing: false,
        raf: null,
        lastFrame: 0
    };

    const onFrame = () => {
        if (!state.playing) return;
        const now = performance.now();
        const delta = now - state.lastFrame;
        state.lastFrame = now;
        state.time += delta * state.speed;

        if (state.time >= state.duration) {
            state.time = state.duration;
            state.playing = false;
            renderer.render(state.steps, state.time);
            if (state.onEnd) state.onEnd();
            return;
        }

        renderer.render(state.steps, state.time);
        state.raf = requestAnimationFrame(onFrame);
    };

    const load = (steps, duration) => {
        state.steps = steps || [];
        state.duration = duration || 0;
        state.time = 0;
        renderer.render(state.steps, 0);
    };

    const play = () => {
        if (state.playing || state.duration <= 0) return;
        if (state.time >= state.duration) state.time = 0;
        state.playing = true;
        state.lastFrame = performance.now();
        state.raf = requestAnimationFrame(onFrame);
    };

    const pause = () => {
        state.playing = false;
        if (state.raf !== null) {
            cancelAnimationFrame(state.raf);
            state.raf = null;
        }
    };

    const stop = () => {
        pause();
        state.time = 0;
        renderer.render(state.steps, 0);
    };

    const seek = (time) => {
        state.time = Math.max(0, Math.min(state.duration, time));
        renderer.render(state.steps, state.time);
    };

    const setSpeed = (speed) => {
        state.speed = speed;
    };

    const renderAt = (time) => {
        renderer.render(state.steps, time);
    };

    const snapshotTimes = () => {
        const times = [0];
        for (let t = SNAPSHOT_INTERVAL; t < state.duration; t += SNAPSHOT_INTERVAL) {
            times.push(t);
        }
        return times;
    };

    return {
        load,
        play,
        pause,
        stop,
        seek,
        setSpeed,
        renderAt,
        snapshotTimes,
        get time() { return state.time; },
        get duration() { return state.duration; },
        get playing() { return state.playing; },
        get steps() { return state.steps; },
        set onEnd(fn) { state.onEnd = fn; }
    };
};