// client/js/pages/admin-studio.js
import { sendAsyncMessage, connectWebSocket } from "/js/game/websockets.js";
import { showNotification } from "/js/game/notifications.js";
import { loadAllImages } from "/js/game/images.js";
import { createRenderer } from "/js/game/studio/renderer.js";
import { createPlayer } from "/js/game/studio/player.js";
import { createRecorder, isRecordingSupported, downloadBlob } from "/js/game/studio/recorder.js";

const DEFAULT_CODE = [
    "background color:#0a0a0a",
    "camera x:512 y:512 zoom:3",
    "cell_create x:510 y:510 user_id:1 city_name:\"Рим\"",
    "build_create x:510 y:510 type:capital level:3",
    "cell_create x:511 y:511 user_id:1",
    "unit_create x:511 y:511 type:unit count:120 user_id:1",
    "wait ms:600",
    "camera_pan x:520 y:512 zoom:4.5 ms:1200",
    "cell_create x:520 y:512 user_id:-1",
    "unit_create x:520 y:512 type:tank count:8 user_id:2",
    "wait ms:400",
    "unit_attack x:511 y:511 tx:520 ty:512",
    "unit_attack x:520 y:512 tx:511 ty:511 counter:1",
    "effect type:nuke x:520 y:512",
    "text text:\"Перелом\" ms:2500 pos:bottom",
    "wait ms:2500"
].join("\n");

const STEPS_PAGE = 100;

document.addEventListener('DOMContentLoaded', async function () {
    const state = {
        scenarios: [],
        selectedId: null,
        steps: [],
        duration: 0,
        dirty: false,
        saving: false,
        recording: false,
        ready: false
    };

    const navOnlineCount = document.getElementById('navOnlineCount');
    const adminName = document.getElementById('adminName');
    const scenarioList = document.getElementById('scenarioList');
    const newScenarioBtn = document.getElementById('newScenarioBtn');
    const deleteScenarioBtn = document.getElementById('deleteScenarioBtn');
    const saveBtn = document.getElementById('saveBtn');
    const scenarioName = document.getElementById('scenarioName');
    const scenarioDescription = document.getElementById('scenarioDescription');
    const codeInput = document.getElementById('codeInput');
    const compileMeta = document.getElementById('compileMeta');
    const errorList = document.getElementById('errorList');
    const studioCanvas = document.getElementById('studioCanvas');
    const playBtn = document.getElementById('playBtn');
    const pauseBtn = document.getElementById('pauseBtn');
    const stopBtn = document.getElementById('stopBtn');
    const seekBar = document.getElementById('seekBar');
    const speedHalfBtn = document.getElementById('speedHalfBtn');
    const speedOneBtn = document.getElementById('speedOneBtn');
    const speedTwoBtn = document.getElementById('speedTwoBtn');
    const timeLabel = document.getElementById('timeLabel');
    const stepsLabel = document.getElementById('stepsLabel');
    const resolutionSelect = document.getElementById('resolutionSelect');
    const recordBtn = document.getElementById('recordBtn');
    const downloadBtn = document.getElementById('downloadBtn');
    const previewVideo = document.getElementById('previewVideo');

    const currentToken = localStorage.getItem('authToken') || sessionStorage.getItem('authToken');

    if (!currentToken) {
        window.location.href = 'index.html';
        return;
    }

    const renderer = createRenderer(studioCanvas);
    const player = createPlayer(renderer);
    const recorder = createRecorder(studioCanvas, player);
    let states = null;
    let seekDragging = false;

    const t = (key, params) => window.i18n.t(key, params);

    function formatTime(ms) {
        return Math.round(ms) + ' / ' + Math.round(player.duration) + ' ' + t('admin.studio.ms');
    }

    function updateTimeLabel() {
        timeLabel.textContent = formatTime(player.time);
        if (!seekDragging && player.duration > 0) {
            seekBar.value = String(Math.round((player.time / player.duration) * 1000));
        }
    }

    function updateButtons() {
        playBtn.disabled = player.duration <= 0 || player.playing;
        pauseBtn.disabled = !player.playing;
        stopBtn.disabled = player.duration <= 0;
        recordBtn.disabled = state.recording || player.duration <= 0;
        downloadBtn.disabled = recorder.blob === null || state.recording;
    }

    function tickLabels() {
        if (player.playing) {
            updateTimeLabel();
            requestAnimationFrame(tickLabels);
        }
    }

    player.onEnd = function () {
        updateTimeLabel();
        updateButtons();
    };

    function renderScenarios() {
        const fragment = document.createDocumentFragment();

        if (state.scenarios.length === 0) {
            const empty = document.createElement('p');
            empty.className = 'scripts-empty';
            empty.textContent = t('admin.studio.no_scenarios');
            fragment.appendChild(empty);
        }

        for (let i = 0; i < state.scenarios.length; i++) {
            const item = state.scenarios[i];
            const row = document.createElement('div');
            row.className = 'script-item';
            row.dataset.id = String(item.id);

            if (state.selectedId === item.id) {
                row.classList.add('selected');
            }

            const name = document.createElement('div');
            name.className = 'script-item-name';
            name.textContent = item.name;

            const desc = document.createElement('div');
            desc.className = 'script-item-desc';
            desc.textContent = item.description || '—';

            const badge = document.createElement('span');
            badge.className = item.compiled_at ? 'script-item-type' : 'script-item-type plain';
            badge.textContent = item.compiled_at
                ? t('admin.studio.badge_compiled')
                : t('admin.studio.badge_draft');

            row.append(name, desc, badge);
            row.addEventListener('click', () => selectScenario(item.id));
            fragment.appendChild(row);
        }

        scenarioList.replaceChildren(fragment);
    }

    function renderErrors(errors, warnings, meta) {
        const fragment = document.createDocumentFragment();

        compileMeta.textContent = meta || '—';
        compileMeta.classList.remove('ok', 'fail');

        if (meta) {
            compileMeta.classList.add(errors.length === 0 ? 'ok' : 'fail');
        }

        if (errors.length === 0 && warnings.length === 0) {
            const empty = document.createElement('p');
            empty.className = 'result-empty';
            empty.textContent = t('admin.studio.no_errors');
            fragment.appendChild(empty);
        }

        for (let i = 0; i < errors.length; i++) {
            const item = errors[i];
            const line = document.createElement('p');
            line.className = 'result-error';
            line.textContent = t('admin.studio.error_line', {
                line: item.line,
                code: t(item.code)
            });
            fragment.appendChild(line);
        }

        for (let i = 0; i < warnings.length; i++) {
            const item = warnings[i];
            const line = document.createElement('p');
            line.className = 'result-line';
            line.textContent = t('admin.studio.error_line', {
                line: item.line,
                code: t(item.code)
            });
            fragment.appendChild(line);
        }

        errorList.replaceChildren(fragment);
    }

    function loadTimeline(steps, duration) {
        state.steps = steps;
        state.duration = duration;
        player.load(steps, duration);
        seekBar.max = '1000';
        seekBar.value = '0';
        stepsLabel.textContent = String(steps.length);
        updateTimeLabel();
        updateButtons();
    }

    async function fetchAllSteps(id, firstPage, total) {
        const steps = firstPage.slice();

        while (steps.length < total) {
            const response = await sendAsyncMessage('admin_studio_steps', {
                id,
                offset: steps.length,
                limit: STEPS_PAGE
            });

            const page = response.data;

            if (!page || !page.steps || page.steps.length === 0) break;

            for (let i = 0; i < page.steps.length; i++) {
                steps.push(page.steps[i]);
            }
        }

        return steps;
    }

    function applyCompileResult(data, keepTime) {
        const errors = data.errors || [];
        const warnings = data.warnings || [];

        const meta = data.compiled
            ? t('admin.studio.compile_ok', { total: data.total, ms: data.duration_ms })
            : t('admin.studio.compile_fail', { count: errors.length });

        renderErrors(errors, warnings, meta);

        if (!data.compiled) {
            state.steps = [];
            state.duration = 0;
            player.load([], 0);
            stepsLabel.textContent = '0';
            updateTimeLabel();
            updateButtons();
            return;
        }

        fetchAllSteps(data.id, data.steps || [], data.total)
            .then((steps) => {
                loadTimeline(steps, data.duration || 0);
                if (keepTime && state.duration > 0) {
                    player.seek(Math.min(player.time, state.duration));
                }
                updateTimeLabel();
            })
            .catch((err) => {
                showNotification(String(err?.message || t('admin.studio.compile_failed')), 'error');
            });
    }

    function fillEditor(record) {
        scenarioName.value = record.name || '';
        scenarioDescription.value = record.description || '';
        codeInput.value = record.code || '';
        state.selectedId = record.id;
        state.dirty = false;
        renderScenarios();
    }

    async function selectScenario(id) {
        try {
            const response = await sendAsyncMessage('admin_studio_get', { id });
            const record = response.data;
            if (!record) return;

            fillEditor(record);

            if (record.compiled_at) {
                const compiled = await sendAsyncMessage('admin_studio_compile', { id });
                applyCompileResult(compiled.data, false);
            } else {
                renderErrors([], [], t('admin.studio.not_compiled'));
                loadTimeline([], 0);
            }
        } catch (err) {
            showNotification(String(err?.message || t('admin.studio.load_failed')), 'error');
        }
    }

    async function loadScenarios() {
        try {
            const response = await sendAsyncMessage('admin_studio_list');
            state.scenarios = response.data || [];
            renderScenarios();
        } catch (err) {
            showNotification(String(err?.message || t('admin.studio.list_failed')), 'error');
        }
    }

    async function loadMeta() {
        try {
            const response = await sendAsyncMessage('admin_online', { page: 1, limit: 1 });
            const data = response.data || {};
            navOnlineCount.textContent = String(data.count ?? 0);
            adminName.textContent = data.admin_username || '—';
        } catch (err) {
            console.error('Failed to load meta:', err?.message);
        }
    }

    async function saveScenario() {
        if (state.saving) return;

        const name = scenarioName.value.trim();
        const code = codeInput.value;

        if (!name) {
            showNotification(t('admin.studio.name_required'), 'warning');
            return;
        }

        if (!code.trim()) {
            showNotification(t('admin.studio.code_required'), 'warning');
            return;
        }

        state.saving = true;
        saveBtn.disabled = true;

        try {
            const payload = {
                name,
                description: scenarioDescription.value.trim(),
                code
            };

            if (state.selectedId !== null) {
                payload.id = state.selectedId;
            }

            const response = await sendAsyncMessage('admin_studio_save', payload);
            const data = response.data;

            if (!data) throw new Error(t('admin.studio.save_failed'));

            state.selectedId = data.id;
            state.dirty = false;
            applyCompileResult(data, false);
            await loadScenarios();
            renderScenarios();

            if (data.compiled) {
                showNotification(t('admin.studio.saved'), 'success');
            } else {
                showNotification(t('admin.studio.saved_with_errors'), 'warning');
            }
        } catch (err) {
            showNotification(String(err?.message || t('admin.studio.save_failed')), 'error');
        } finally {
            state.saving = false;
            saveBtn.disabled = false;
        }
    }

    function newScenario() {
        state.selectedId = null;
        scenarioName.value = '';
        scenarioDescription.value = '';
        codeInput.value = DEFAULT_CODE;
        state.dirty = true;
        renderScenarios();
        renderErrors([], [], t('admin.studio.not_compiled'));
        loadTimeline([], 0);
    }

    async function deleteScenario() {
        if (state.selectedId === null) {
            showNotification(t('admin.studio.nothing_selected'), 'warning');
            return;
        }

        if (!window.confirm(t('admin.studio.delete_confirm'))) return;

        try {
            await sendAsyncMessage('admin_studio_delete', { id: state.selectedId });
            state.selectedId = null;
            scenarioName.value = '';
            scenarioDescription.value = '';
            codeInput.value = '';
            loadTimeline([], 0);
            renderErrors([], [], '—');
            await loadScenarios();
            showNotification(t('admin.studio.deleted'), 'success');
        } catch (err) {
            showNotification(String(err?.message || t('admin.studio.delete_failed')), 'error');
        }
    }

    function applyResolution() {
        const parts = resolutionSelect.value.split('x');
        studioCanvas.width = Number(parts[0]);
        studioCanvas.height = Number(parts[1]);
        player.renderAt(player.time);
    }

    function setSpeed(speed) {
        player.setSpeed(speed);
        speedHalfBtn.classList.toggle('active', speed === 0.5);
        speedOneBtn.classList.toggle('active', speed === 1);
        speedTwoBtn.classList.toggle('active', speed === 2);
    }

    async function recordVideo() {
        if (state.recording || player.duration <= 0) return;

        if (!isRecordingSupported()) {
            showNotification(t('admin.studio.record_unsupported'), 'warning');
            return;
        }

        state.recording = true;
        updateButtons();
        player.pause();
        player.seek(0);
        previewVideo.hidden = true;

        const started = recorder.start(30);

        if (!started) {
            state.recording = false;
            updateButtons();
            showNotification(t('admin.studio.record_unsupported'), 'warning');
            return;
        }

        showNotification(t('admin.studio.recording'), 'info');

        try {
            await recorder.recordTimeline(state.steps, player.duration);
            const blob = await recorder.stop();

            if (blob) {
                previewVideo.src = URL.createObjectURL(blob);
                previewVideo.hidden = false;
                downloadBtn.disabled = false;
                showNotification(t('admin.studio.record_done'), 'success');
            } else {
                showNotification(t('admin.studio.record_failed'), 'error');
            }
        } catch (err) {
            showNotification(String(err?.message || t('admin.studio.record_failed')), 'error');
        } finally {
            state.recording = false;
            updateButtons();
        }
    }

    function downloadVideo() {
        const blob = recorder.blob;
        if (!blob) return;
        const stamp = new Date().toISOString().slice(0, 19).replaceAll(':', '-');
        const id = state.selectedId === null ? 'draft' : String(state.selectedId);
        downloadBlob(blob, 'studio-' + id + '-' + stamp + '.webm');
    }

    saveBtn.addEventListener('click', saveScenario);
    newScenarioBtn.addEventListener('click', newScenario);
    deleteScenarioBtn.addEventListener('click', deleteScenario);

    codeInput.addEventListener('input', () => {
        state.dirty = true;
    });

    playBtn.addEventListener('click', () => {
        player.play();
        updateButtons();
        tickLabels();
    });

    pauseBtn.addEventListener('click', () => {
        player.pause();
        updateButtons();
        updateTimeLabel();
    });

    stopBtn.addEventListener('click', () => {
        player.stop();
        updateButtons();
        updateTimeLabel();
    });

    seekBar.addEventListener('input', () => {
        seekDragging = true;
        if (player.duration > 0) {
            player.seek((Number(seekBar.value) / 1000) * player.duration);
            updateTimeLabel();
        }
    });

    seekBar.addEventListener('change', () => {
        seekDragging = false;
    });

    speedHalfBtn.addEventListener('click', () => setSpeed(0.5));
    speedOneBtn.addEventListener('click', () => setSpeed(1));
    speedTwoBtn.addEventListener('click', () => setSpeed(2));

    resolutionSelect.addEventListener('change', applyResolution);

    recordBtn.addEventListener('click', recordVideo);
    downloadBtn.addEventListener('click', downloadVideo);

    setSpeed(1);
    updateButtons();

    if (!isRecordingSupported()) {
        recordBtn.disabled = true;
        recordBtn.title = t('admin.studio.record_unsupported');
    }

    try {
        await connectWebSocket(() => { }, currentToken);

        const statesResponse = await sendAsyncMessage('default_states');
        states = statesResponse && statesResponse.data ? statesResponse.data : null;
        renderer.setStates(states);

        await loadAllImages();
        state.ready = true;
        renderer.render([], 0);
    } catch (err) {
        showNotification(String(err?.message || t('admin.studio.init_failed')), 'error');
    }

    loadMeta();
    loadScenarios();
    applyResolution();
});