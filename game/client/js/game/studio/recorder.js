// client/js/game/studio/recorder.js
const MIME_CANDIDATES = [
    'video/webm;codecs=vp9,opus',
    'video/webm;codecs=vp8,opus',
    'video/webm;codecs=vp9',
    'video/webm;codecs=vp8',
    'video/webm'
];

const DEFAULT_FPS = 30;

export const isRecordingSupported = () => {
    return typeof MediaRecorder !== 'undefined' &&
        typeof HTMLCanvasElement !== 'undefined' &&
        typeof HTMLCanvasElement.prototype.captureStream === 'function';
};

const pickMime = () => {
    for (let i = 0; i < MIME_CANDIDATES.length; i++) {
        if (MediaRecorder.isTypeSupported(MIME_CANDIDATES[i])) {
            return MIME_CANDIDATES[i];
        }
    }
    return '';
};

export const createRecorder = (canvas, player, audio) => {
    const state = {
        recorder: null,
        chunks: [],
        stream: null,
        track: null,
        fps: DEFAULT_FPS,
        recording: false,
        blob: null
    };

    const attachAudio = (stream) => {
        if (!audio || typeof audio.getStream !== 'function') return false;

        const audioStream = audio.getStream();
        if (!audioStream) return false;

        const tracks = audioStream.getAudioTracks();
        if (tracks.length === 0) return false;

        for (let i = 0; i < tracks.length; i++) stream.addTrack(tracks[i]);

        return true;
    };

    const start = (fps) => {
        if (!isRecordingSupported()) return null;
        if (state.recording) return null;

        state.fps = fps || DEFAULT_FPS;
        state.chunks = [];
        state.blob = null;
        state.stream = canvas.captureStream(0);
        state.track = state.stream.getVideoTracks()[0];

        const withAudio = attachAudio(state.stream);
        const mimeType = pickMime();
        const options = { videoBitsPerSecond: 8000000 };

        if (withAudio) {
            options.audioBitsPerSecond = 128000;
        }

        if (mimeType) {
            options.mimeType = mimeType;
        }

        try {
            state.recorder = new MediaRecorder(state.stream, options);
        } catch (err) {
            console.error('[game/client/js/game/studio/recorder.js] Error:', err);
            return null;
        }

        state.recorder.ondataavailable = (event) => {
            if (event.data && event.data.size > 0) {
                state.chunks.push(event.data);
            }
        };

        state.recorder.start();
        state.recording = true;
        return true;
    };

    const recordFrame = (time) => {
        player.renderAt(time);
        if (state.track && typeof state.track.requestFrame === 'function') {
            state.track.requestFrame();
        }
    };

    const stop = () => {
        return new Promise((resolve) => {
            if (!state.recorder || !state.recording) {
                resolve(null);
                return;
            }

            state.recorder.onstop = () => {
                const mimeType = state.recorder.mimeType || 'video/webm';
                state.blob = new Blob(state.chunks, { type: mimeType });
                state.recording = false;

                if (state.stream) {
                    const tracks = state.stream.getVideoTracks();
                    for (let i = 0; i < tracks.length; i++) tracks[i].stop();
                }

                resolve(state.blob);
            };

            state.recorder.stop();
        });
    };

    const recordTimeline = async (steps, duration) => {
        const frameCount = Math.max(1, Math.ceil(duration / (1000 / state.fps)));

        if (audio && typeof audio.play === 'function') audio.play(0);

        for (let i = 0; i <= frameCount; i++) {
            const time = Math.min(duration, (i * 1000) / state.fps);
            recordFrame(time);
            await new Promise((resolve) => setTimeout(resolve, 1000 / state.fps));
        }

        if (audio && typeof audio.stop === 'function') audio.stop();
    };

    return {
        start,
        stop,
        recordFrame,
        recordTimeline,
        get blob() { return state.blob; },
        get recording() { return state.recording; }
    };
};

export const downloadBlob = (blob, filename) => {
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = filename;
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
};