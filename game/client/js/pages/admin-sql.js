// client/js/pages/admin-sql.js
import { sendAsyncMessage, connectWebSocket } from "/js/game/websockets.js";
import { showNotification } from "/js/game/notifications.js";

document.addEventListener('DOMContentLoaded', async function () {
    const state = {
        scripts: [],
        selectedId: null,
        saving: false,
        running: false
    };

    const usersNavCount = document.getElementById('navOnlineCount');
    const adminName = document.getElementById('adminName');
    const saveBtn = document.getElementById('saveBtn');
    const runBtn = document.getElementById('runBtn');
    const newScriptBtn = document.getElementById('newScriptBtn');
    const scriptsList = document.getElementById('scriptsList');
    const scriptName = document.getElementById('scriptName');
    const scriptDesc = document.getElementById('scriptDesc');
    const codeInput = document.getElementById('codeInput');
    const resultBox = document.getElementById('resultBox');
    const resultLabel = document.getElementById('resultLabel');

    const currentToken = localStorage.getItem('authToken') || sessionStorage.getItem('authToken');

    if (!currentToken) {
        window.location.href = 'index.html';
        return;
    }

    function nowTime() {
        const now = new Date();
        return now.toTimeString().slice(0, 8);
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

            const del = document.createElement('button');
            del.className = 'script-item-delete';
            del.type = 'button';
            del.textContent = '×';
            del.setAttribute('aria-label', window.i18n.t('admin.query_delete_confirm'));

            item.appendChild(name);
            item.appendChild(desc);
            item.appendChild(del);

            fragment.appendChild(item);
        }

        scriptsList.replaceChildren(fragment);
    }

    function applyScript(script) {
        state.selectedId = script.id;

        scriptName.value = script.name || '';
        scriptDesc.value = script.description || '';
        codeInput.value = script.code || '';
    }

    function resetEditor() {
        state.selectedId = null;

        scriptName.value = '';
        scriptDesc.value = '';
        codeInput.value = '';

        for (const item of scriptsList.children) {
            item.classList.remove('selected');
        }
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
            const response = await sendAsyncMessage('admin_scripts_list', { kind: 'sql' });

            state.scripts = response.data || [];
            renderScripts();
        } catch (err) {
            console.error('[game/client/js/pages/admin-sql.js] Error:', err);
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
                kind: 'sql',
                name,
                description: scriptDesc.value.trim(),
                code
            };

            const response = await sendAsyncMessage('admin_scripts_save', payload);
            const data = response.data || {};

            state.selectedId = data.id || state.selectedId;

            showNotification(window.i18n.t('admin.query_saved_ok'), 'success');
            await loadScripts();

            for (const item of scriptsList.children) {
                item.classList.toggle('selected', item.dataset.scriptId === state.selectedId);
            }
        } catch (err) {
            console.error('[game/client/js/pages/admin-sql.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.saved_failed')), 'error');
        } finally {
            state.saving = false;
            saveBtn.disabled = false;
        }
    }

    function renderTable(columns, rows) {
        const table = document.createElement('table');
        table.className = 'result-table';

        const thead = document.createElement('thead');
        const headRow = document.createElement('tr');

        for (let i = 0; i < columns.length; i++) {
            const th = document.createElement('th');
            th.textContent = columns[i];
            headRow.appendChild(th);
        }

        thead.appendChild(headRow);
        table.appendChild(thead);

        const tbody = document.createElement('tbody');

        for (let r = 0; r < rows.length; r++) {
            const tr = document.createElement('tr');
            const row = rows[r];

            for (let c = 0; c < columns.length; c++) {
                const td = document.createElement('td');
                const value = row[c];
                td.textContent = value === null || value === undefined ? 'NULL' : String(value);
                tr.appendChild(td);
            }

            tbody.appendChild(tr);
        }

        table.appendChild(tbody);

        return table;
    }

    function renderResult(data) {
        const fragment = document.createDocumentFragment();

        if (!data.ok && data.error) {
            const meta = document.createElement('p');
            meta.className = 'result-meta fail';
            meta.textContent = window.i18n.t('admin.result_fail') + ' ' + nowTime() + ' · '
                + window.i18n.t('admin.exec_time', { ms: data.duration });
            fragment.appendChild(meta);

            const error = document.createElement('p');
            error.className = 'result-error';
            error.textContent = data.error;
            fragment.appendChild(error);
            resultBox.replaceChildren(fragment);
            return;
        }

        const columns = data.columns || [];
        const rows = data.rows || [];

        if (columns.length > 0) {
            fragment.appendChild(renderTable(columns, rows));
        } else if ((data.changes || 0) > 0) {
            const changes = document.createElement('p');
            changes.className = 'result-line';
            changes.textContent = window.i18n.t('admin.result_changes', { changes: data.changes });
            fragment.appendChild(changes);
        } else {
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
            const response = await sendAsyncMessage('admin_sql_run', { code }, 60000);

            const data = response.data || { ok: false, duration: 0, error: 'admin.run_failed' };

            if (data.ok) {
                resultLabel.textContent = window.i18n.t('admin.result_label') + ' · '
                    + window.i18n.t('admin.result_rows', { rows: data.n_rows || 0 }) + ' · '
                    + window.i18n.t('admin.exec_time', { ms: data.duration });
            } else {
                resultLabel.textContent = window.i18n.t('admin.result_label');
            }

            renderResult(data);
        } catch (err) {
            console.error('[game/client/js/pages/admin-sql.js] Error:', err);
            resultLabel.textContent = window.i18n.t('admin.result_label');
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
            if (!window.confirm(window.i18n.t('admin.query_delete_confirm'))) return;

            sendAsyncMessage('admin_scripts_delete', { id })
                .then(() => {
                    showNotification(window.i18n.t('admin.query_deleted_ok'), 'success');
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

    saveBtn.addEventListener('click', saveScript);
    runBtn.addEventListener('click', runScript);

    window.i18n.apply(document);

    try {
        await connectWebSocket(handlePush, currentToken);
        loadMeta();
        loadScripts();
    } catch (err) {
        console.error('[game/client/js/pages/admin-sql.js] Error:', err);
        showNotification(window.i18n.t('ws.connection_error'), 'error');
    }
});