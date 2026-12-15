// client/js/pages/admin-lua.js
import { sendAsyncMessage, connectWebSocket } from "/js/game/websockets.js";
import { showNotification } from "/js/game/notifications.js";

const PARAMS_PATTERN = /params\.([A-Za-z_][A-Za-z0-9_]*)|params\["([A-Za-z_][A-Za-z0-9_]*)"\]/g;

document.addEventListener('DOMContentLoaded', async function () {
    const state = {
        scripts: [],
        selectedId: null,
        mode: 'script',
        params: [],
        running: false,
        saving: false
    };

    const paramInputs = new Map();

    const usersNavCount = document.getElementById('navOnlineCount');
    const adminName = document.getElementById('adminName');
    const saveBtn = document.getElementById('saveBtn');
    const runBtn = document.getElementById('runBtn');
    const newScriptBtn = document.getElementById('newScriptBtn');
    const scriptsList = document.getElementById('scriptsList');
    const scriptName = document.getElementById('scriptName');
    const scriptDesc = document.getElementById('scriptDesc');
    const typeBlockBtn = document.getElementById('typeBlockBtn');
    const typeScriptBtn = document.getElementById('typeScriptBtn');
    const paramsBox = document.getElementById('paramsBox');
    const paramsGrid = document.getElementById('paramsGrid');
    const codeInput = document.getElementById('codeInput');
    const resultBox = document.getElementById('resultBox');

    const currentToken = localStorage.getItem('authToken') || sessionStorage.getItem('authToken');

    if (!currentToken) {
        window.location.href = 'index.html';
        return;
    }

    function nowTime() {
        const now = new Date();
        return now.toTimeString().slice(0, 8);
    }

    function extractParams(code) {
        const names = [];
        const seen = new Set();
        PARAMS_PATTERN.lastIndex = 0;

        let match = PARAMS_PATTERN.exec(code);
        while (match !== null) {
            const name = match[1] || match[2];
            if (name && !seen.has(name)) {
                seen.add(name);
                names.push(name);
            }
            match = PARAMS_PATTERN.exec(code);
        }

        return names;
    }

    function renderScripts() {
        const fragment = document.createDocumentFragment();

        if (state.scripts.length === 0) {
            const empty = document.createElement('p');
            empty.className = 'scripts-empty';
            empty.textContent = window.i18n.t('admin.scripts_empty');
            fragment.appendChild(empty);
        }

        for (let i = 0; i < state.scripts.length; i++) {
            const script = state.scripts[i];
            const item = document.createElement('div');
            item.className = 'script-item' + (script.id === state.selectedId ? ' selected' : '');
            item.dataset.scriptId = script.id;

            const name = document.createElement('p');
            name.className = 'script-item-name';
            name.textContent = script.name || '—';

            const desc = document.createElement('p');
            desc.className = 'script-item-desc';
            desc.textContent = script.description || '';

            item.appendChild(name);
            item.appendChild(desc);

            if (script.type === 'block') {
                const badge = document.createElement('span');
                badge.className = 'script-item-type';
                badge.textContent = window.i18n.t('admin.type_block').toLowerCase();
                item.appendChild(badge);
            } else {
                const badge = document.createElement('span');
                badge.className = 'script-item-type plain';
                badge.textContent = window.i18n.t('admin.type_script').toLowerCase();
                item.appendChild(badge);
            }

            const del = document.createElement('button');
            del.className = 'script-item-delete';
            del.type = 'button';
            del.textContent = '×';
            del.setAttribute('aria-label', window.i18n.t('admin.delete_confirm'));
            item.appendChild(del);

            fragment.appendChild(item);
        }

        scriptsList.replaceChildren(fragment);
    }

    function renderParams() {
        paramInputs.clear();

        if (state.params.length === 0) {
            paramsBox.classList.add('hidden');
            paramsGrid.replaceChildren();
            return;
        }

        const fragment = document.createDocumentFragment();

        for (let i = 0; i < state.params.length; i++) {
            const name = state.params[i];

            const field = document.createElement('div');
            field.className = 'param-field';

            const label = document.createElement('p');
            label.className = 'panel-label';
            label.textContent = name.toUpperCase();

            const input = document.createElement('input');
            input.className = 'field-input';
            input.type = 'text';
            input.autocomplete = 'off';
            input.spellcheck = false;
            input.dataset.paramName = name;

            field.appendChild(label);
            field.appendChild(input);
            fragment.appendChild(field);

            paramInputs.set(name, input);
        }

        paramsBox.classList.remove('hidden');
        paramsGrid.replaceChildren(fragment);
    }

    function setMode(mode) {
        state.mode = mode;

        if (mode === 'block') {
            state.params = extractParams(codeInput.value);
            codeInput.readOnly = true;
            codeInput.classList.add('locked');
            renderParams();
        } else {
            state.params = [];
            codeInput.readOnly = false;
            codeInput.classList.remove('locked');
            renderParams();
        }

        typeBlockBtn.classList.toggle('active', mode === 'block');
        typeScriptBtn.classList.toggle('active', mode === 'script');
    }

    function applyScript(script) {
        state.selectedId = script.id;

        scriptName.value = script.name || '';
        scriptDesc.value = script.description || '';
        codeInput.value = script.code || '';

        setMode(script.type === 'block' ? 'block' : 'script');
    }

    function resetEditor() {
        state.selectedId = null;
        state.params = [];

        scriptName.value = '';
        scriptDesc.value = '';
        codeInput.value = '';

        setMode('script');
        renderParams();
    }

    function collectParams() {
        const params = {};

        for (let i = 0; i < state.params.length; i++) {
            const name = state.params[i];
            const input = paramInputs.get(name);
            const raw = input ? input.value.trim() : '';

            if (raw !== '') {
                const num = Number(raw);
                if (Number.isFinite(num)) {
                    params[name] = num;
                } else {
                    params[name] = raw;
                }
            } else {
                params[name] = '';
            }
        }

        return params;
    }

    function selectScript(id) {
        const exists = state.scripts.some(item => item.id === id);
        if (!exists) return;

        for (const item of scriptsList.children) {
            item.classList.toggle('selected', item.dataset.scriptId === id);
        }

        sendAsyncMessage('admin_scripts_get', { id })
            .then(response => {
                const script = response.data;
                if (script) applyScript(script);
            })
            .catch(err => {
                showNotification(String(err?.message || window.i18n.t('admin.script_load_failed')), 'error');
            });
    }

    async function loadScripts() {
        try {
            const response = await sendAsyncMessage('admin_scripts_list', { kind: 'lua' });

            state.scripts = response.data || [];
            renderScripts();
        } catch (err) {
            console.error('[game/client/js/pages/admin-lua.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.scripts_load_failed')), 'error');
        }
    }

    async function loadMeta() {
        try {
            const response = await sendAsyncMessage('admin_online', { page: 1, limit: 1 });
            const data = response.data || {};

            usersNavCount.textContent = String(data.count ?? 0);
            adminName.textContent = data.admin_username || '—';
        } catch (err) {
            console.error('Failed to load meta:', err?.message);
        }
    }

    async function saveScript() {
        const name = scriptName.value.trim();

        if (!name) {
            showNotification(window.i18n.t('admin.name_required'), 'warning');
            return;
        }

        const code = codeInput.value;
        if (!code.trim()) {
            showNotification(window.i18n.t('admin.run_empty'), 'warning');
            return;
        }

        state.saving = true;
        saveBtn.disabled = true;

        try {
            const payload = {
                id: state.selectedId,
                kind: 'lua',
                script_type: state.mode,
                name,
                description: scriptDesc.value.trim(),
                code
            };

            const response = await sendAsyncMessage('admin_scripts_save', payload);
            const data = response.data || {};

            state.selectedId = data.id || state.selectedId;

            if (state.mode === 'block' && data.params) {
                state.params = data.params;
            }

            showNotification(window.i18n.t('admin.saved_ok'), 'success');
            await loadScripts();

            for (const item of scriptsList.children) {
                item.classList.toggle('selected', item.dataset.scriptId === state.selectedId);
            }
        } catch (err) {
            console.error('[game/client/js/pages/admin-lua.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.saved_failed')), 'error');
        } finally {
            state.saving = false;
            saveBtn.disabled = false;
        }
    }

    function renderResult(data) {
        const fragment = document.createDocumentFragment();

        const meta = document.createElement('p');
        meta.className = 'result-meta ' + (data.ok ? 'ok' : 'fail');
        meta.textContent = (data.ok ? window.i18n.t('admin.result_ok') : window.i18n.t('admin.result_fail'))
            + ' ' + nowTime() + ' · ' + window.i18n.t('admin.exec_time', { ms: data.duration });
        fragment.appendChild(meta);

        if (!data.ok && data.error) {
            const error = document.createElement('p');
            error.className = 'result-error';
            error.textContent = data.error;
            fragment.appendChild(error);
        }

        const output = data.output || [];
        for (let i = 0; i < output.length; i++) {
            const line = document.createElement('p');
            line.className = 'result-line';
            line.textContent = output[i];
            fragment.appendChild(line);
        }

        if (output.length === 0 && data.ok && !data.error) {
            const empty = document.createElement('p');
            empty.className = 'result-empty';
            empty.textContent = window.i18n.t('admin.result_empty');
            fragment.appendChild(empty);
        }

        resultBox.replaceChildren(fragment);
    }

    async function runScript() {
        const code = codeInput.value;

        if (!code.trim()) {
            showNotification(window.i18n.t('admin.run_empty'), 'warning');
            return;
        }

        state.running = true;
        runBtn.disabled = true;

        try {
            const response = await sendAsyncMessage('admin_lua_run', {
                code,
                params: collectParams()
            }, 60000);

            renderResult(response.data || { ok: false, error: 'admin.run_failed' });
        } catch (err) {
            console.error('[game/client/js/pages/admin-lua.js] Error:', err);
            renderResult({ ok: false, duration: 0, error: String(err?.message || window.i18n.t('admin.run_failed')) });
        } finally {
            state.running = false;
            runBtn.disabled = false;
        }
    }

    function handlePush(data) {
        switch (data.type) {
            case 'admin_notify':
                showNotification(String(data.data || window.i18n.t('admin.notify_received')), 'warning');
                break;
            default:
                break;
        }
    }

    scriptsList.addEventListener('click', (event) => {
        const delBtn = event.target.closest('button.script-item-delete');
        const item = event.target.closest('div.script-item');
        if (!item) return;

        const id = item.dataset.scriptId;

        if (delBtn) {
            if (!window.confirm(window.i18n.t('admin.delete_confirm'))) return;

            sendAsyncMessage('admin_scripts_delete', { id })
                .then(() => {
                    showNotification(window.i18n.t('admin.deleted_ok'), 'success');
                    if (state.selectedId === id) {
                        resetEditor();
                    }
                    loadScripts();
                })
                .catch(err => {
                    showNotification(String(err?.message || window.i18n.t('admin.deleted_failed')), 'error');
                });
            return;
        }

        selectScript(id);
    });

    newScriptBtn.addEventListener('click', resetEditor);

    typeBlockBtn.addEventListener('click', () => setMode('block'));
    typeScriptBtn.addEventListener('click', () => setMode('script'));

    saveBtn.addEventListener('click', saveScript);
    runBtn.addEventListener('click', runScript);

    window.i18n.apply(document);
    renderParams();

    try {
        await connectWebSocket(handlePush, currentToken);
        loadMeta();
        loadScripts();
    } catch (err) {
        console.error('[game/client/js/pages/admin-lua.js] Error:', err);
        showNotification(window.i18n.t('ws.connection_error'), 'error');
    }
});