// client/js/pages/admin-bots.js
import { sendAsyncMessage, connectWebSocket } from "/js/game/websockets.js";
import { showNotification } from "/js/game/notifications.js";

const SEARCH_DEBOUNCE_MS = 400;
const LOGS_PAGE_LIMIT = 30;
const ACTIONS_PAGE_LIMIT = 30;

document.addEventListener('DOMContentLoaded', async function () {
    const state = {
        bots: [],
        selected: null,
        meta: null,
        query: "",
        logsPage: 1,
        logsPages: 1,
        logsPagesTotal: 0,
        logsEntries: [],
        modulesDraft: null,
        actionsEntries: [],
        actionsPage: 1,
        actionsPages: 1,
        actionsTotal: 0
    };

    const botsTable = document.getElementById('botsTable');
    const navBotsCount = document.getElementById('navBotsCount');
    const botsTotal = document.getElementById('botsTotal');
    const searchInput = document.getElementById('searchInput');
    const refreshBtn = document.getElementById('refreshBtn');
    const createBtn = document.getElementById('createBtn');
    const editorName = document.getElementById('editorName');
    const editorMeta = document.getElementById('editorMeta');
    const editorForm = document.getElementById('editorForm');
    const createForm = document.getElementById('createForm');
    const fieldName = document.getElementById('fieldName');
    const fieldModel = document.getElementById('fieldModel');
    const fieldModelSlug = document.getElementById('fieldModelSlug');
    const fieldProvider = document.getElementById('fieldProvider');
    const fieldThinking = document.getElementById('fieldThinking');
    const fieldRunEvery = document.getElementById('fieldRunEvery');
    const fieldNotes = document.getElementById('fieldNotes');
    const fieldEnabled = document.getElementById('fieldEnabled');
    const saveBtn = document.getElementById('saveBtn');
    const modulesBtn = document.getElementById('modulesBtn');
    const runBtn = document.getElementById('runBtn');
    const deleteBtn = document.getElementById('deleteBtn');
    const createName = document.getElementById('createName');
    const createModel = document.getElementById('createModel');
    const createModelSlug = document.getElementById('createModelSlug');
    const createProvider = document.getElementById('createProvider');
    const createThinking = document.getElementById('createThinking');
    const createRunEvery = document.getElementById('createRunEvery');
    const createNotes = document.getElementById('createNotes');
    const createSubmitBtn = document.getElementById('createSubmitBtn');
    const createCancelBtn = document.getElementById('createCancelBtn');
    const logsList = document.getElementById('logsList');
    const logsMeta = document.getElementById('logsMeta');
    const logsMoreBtn = document.getElementById('logsMoreBtn');
    const modulesModal = document.getElementById('modulesModal');
    const modulesMeta = document.getElementById('modulesMeta');
    const modulesList = document.getElementById('modulesList');
    const modulesCloseBtn = document.getElementById('modulesCloseBtn');
    const modulesSaveBtn = document.getElementById('modulesSaveBtn');
    const modulesResetBtn = document.getElementById('modulesResetBtn');
    const modulesCancelBtn = document.getElementById('modulesCancelBtn');
    const actionsBtn = document.getElementById('actionsBtn');
    const actionsModal = document.getElementById('actionsModal');
    const actionsMeta = document.getElementById('actionsMeta');
    const actionsList = document.getElementById('actionsList');
    const actionsUndoBtn = document.getElementById('actionsUndoBtn');
    const actionsUndoCount = document.getElementById('actionsUndoCount');
    const actionsRefreshBtn = document.getElementById('actionsRefreshBtn');
    const actionsCloseBtn = document.getElementById('actionsCloseBtn');
    const actionsCloseFooterBtn = document.getElementById('actionsCloseFooterBtn');

    const currentToken = localStorage.getItem('authToken') || sessionStorage.getItem('authToken');

    if (!currentToken) {
        window.location.href = 'index.html';
        return;
    }

    function formatTimeAgo(seconds) {
        if (!seconds) return '—';
        const diff = Math.floor(Date.now() / 1000) - seconds;
        if (diff < 60) return window.i18n.t('admin.bots.time_now');
        const minutes = Math.floor(diff / 60);
        if (minutes < 60) return window.i18n.t('admin.bots.time_min', { m: minutes });
        const hours = Math.floor(minutes / 60);
        return window.i18n.t('admin.bots.time_hour', { h: hours });
    }

    function formatDateTime(seconds) {
        if (!seconds) return '—';
        const date = new Date(seconds * 1000);
        const pad = (n) => String(n).padStart(2, '0');
        return pad(date.getDate()) + '.' + pad(date.getMonth() + 1) + ' ' +
            pad(date.getHours()) + ':' + pad(date.getMinutes());
    }

    function modelLabel(bot) {
        if (bot.model_provider) return bot.model_slug + ' @ ' + bot.model_provider;
        return bot.model_slug;
    }

    function statusText(status) {
        if (status === 'ok') return window.i18n.t('admin.bots.status_ok');
        if (status === 'paused') return window.i18n.t('admin.bots.status_paused');
        return status;
    }

    function statusBadge(bot) {
        const span = document.createElement('span');
        if (bot.busy) {
            span.className = 'status-badge busy';
            span.textContent = window.i18n.t('admin.bots.status_busy');
        } else if (bot.enabled) {
            span.className = 'status-badge on';
            span.textContent = window.i18n.t('admin.bots.status_on');
        } else {
            span.className = 'status-badge off';
            span.textContent = window.i18n.t('admin.bots.status_off');
        }
        return span;
    }

    function renderBots() {
        const fragment = document.createDocumentFragment();

        if (state.bots.length === 0) {
            const tr = document.createElement('tr');
            tr.className = 'empty';
            const td = document.createElement('td');
            td.colSpan = 8;
            td.textContent = window.i18n.t('admin.bots.no_bots');
            tr.appendChild(td);
            fragment.appendChild(tr);
        }

        for (let i = 0; i < state.bots.length; i++) {
            const bot = state.bots[i];
            const tr = document.createElement('tr');
            tr.dataset.botId = String(bot.id);

            const nameTd = document.createElement('td');
            nameTd.className = 'player-name-cell';
            const dot = document.createElement('span');
            dot.className = 'status-dot';
            nameTd.appendChild(dot);
            nameTd.appendChild(document.createTextNode(bot.username || ('bot_' + bot.id)));
            const idSpan = document.createElement('span');
            idSpan.className = 'incognito-flag';
            idSpan.textContent = ' · u_' + bot.user_id;
            nameTd.appendChild(idSpan);

            const modelTd = document.createElement('td');
            modelTd.className = 'cell-col';
            modelTd.textContent = modelLabel(bot);

            const runEveryTd = document.createElement('td');
            runEveryTd.className = 'cell-col';
            runEveryTd.textContent = window.i18n.t('admin.bots.run_every_value', { n: bot.run_every || 1 });

            const statusTd = document.createElement('td');
            statusTd.appendChild(statusBadge(bot));

            const energyTd = document.createElement('td');
            energyTd.className = 'cell-col';
            energyTd.textContent = bot.energy != null ? String(bot.energy) : '—';

            const moneyTd = document.createElement('td');
            moneyTd.className = 'cell-col';
            moneyTd.textContent = bot.money != null ? String(bot.money) : '—';

            const cellsTd = document.createElement('td');
            cellsTd.className = 'cell-col';
            cellsTd.textContent = bot.count_cells != null ? String(bot.count_cells) : '—';

            const tickTd = document.createElement('td');
            tickTd.className = 'cell-col';
            const tickText = bot.last_tick_at ? formatTimeAgo(bot.last_tick_at) : '—';
            const tickInfo = bot.last_error
                ? tickText + ' · ' + window.i18n.t('admin.bots.tick_error')
                : (bot.last_status ? tickText + ' · ' + statusText(bot.last_status) : tickText);
            tickTd.textContent = tickInfo;
            if (bot.last_error) tickTd.classList.add('incognito-flag');

            tr.append(nameTd, modelTd, runEveryTd, statusTd, energyTd, moneyTd, cellsTd, tickTd);

            if (state.selected && state.selected.id === bot.id) {
                tr.classList.add('selected');
            }

            fragment.appendChild(tr);
        }

        botsTable.replaceChildren(fragment);
    }

    function fillSelects() {
        const meta = state.meta;
        if (!meta) return;

        const models = meta.models || [];
        const providers = meta.providers || [];

        for (const select of [fieldModel, createModel]) {
            while (select.options.length > 1) select.remove(1);
            for (let i = 0; i < models.length; i++) {
                const option = document.createElement('option');
                option.value = models[i].slug;
                option.dataset.provider = models[i].provider;
                option.textContent = models[i].name + ' (' + models[i].slug + ')';
                select.appendChild(option);
            }
        }

        for (const select of [fieldProvider, createProvider]) {
            while (select.options.length > 1) select.remove(1);
            for (let i = 0; i < providers.length; i++) {
                const option = document.createElement('option');
                option.value = providers[i];
                option.textContent = providers[i];
                select.appendChild(option);
            }
        }
    }

    const THINKING_MODES = ['low', 'medium', 'high'];

    function thinkingValue(value) {
        return THINKING_MODES.includes(value) ? value : '';
    }

    function renderEditor() {
        const bot = state.selected;
        if (!bot) {
            editorForm.classList.add('locked');
            editorName.textContent = '—';
            editorMeta.textContent = '—';
            return;
        }
        editorForm.classList.remove('locked');
        editorName.textContent = bot.username || ('bot_' + bot.id);
        editorMeta.textContent = 'bot_' + bot.id + ' · u_' + bot.user_id +
            (bot.last_error ? (' · ' + bot.last_error) : '');
        fieldName.value = bot.username || '';
        fieldModelSlug.value = bot.model_slug || '';
        fieldProvider.value = bot.model_provider || '';
        fieldThinking.value = thinkingValue(bot.thinking);
        fieldRunEvery.value = String(bot.run_every || 1);
        fieldNotes.value = bot.notes || '';
        fieldEnabled.checked = !!bot.enabled;

        let matched = false;
        for (const option of fieldModel.options) {
            if (option.value && option.value === bot.model_slug) {
                fieldModel.value = option.value;
                matched = true;
            }
        }
        if (!matched) fieldModel.value = '';
    }

    function modulesToDraft(modules) {
        const draft = {};
        for (let i = 0; i < modules.length; i++) {
            const module = modules[i];
            const tools = {};
            for (let j = 0; j < module.tools.length; j++) {
                tools[module.tools[j].id] = !!module.tools[j].value;
            }
            draft[module.id] = { on: !!module.on, tools };
        }
        return draft;
    }

    function draftToPayload(draft, modules) {
        const payload = {};
        for (let i = 0; i < modules.length; i++) {
            const module = modules[i];
            const entry = draft[module.id];
            if (!entry) continue;
            const tools = {};
            for (let j = 0; j < module.tools.length; j++) {
                const id = module.tools[j].id;
                tools[id] = !!entry.tools[id];
            }
            payload[module.id] = { on: !!entry.on, tools };
        }
        return payload;
    }

    function renderModules() {
        const draft = state.modulesDraft;
        if (!draft) return;

        const fragment = document.createDocumentFragment();

        for (const module of state.meta?.modules || []) {
            const entry = draft[module.id];
            if (!entry) continue;

            const card = document.createElement('div');
            card.className = 'module-card';
            card.classList.toggle('off', !entry.on);

            const head = document.createElement('label');
            head.className = 'module-head';

            const check = document.createElement('input');
            check.type = 'checkbox';
            check.checked = entry.on;
            check.dataset.module = module.id;

            const text = document.createElement('span');
            text.className = 'module-title';
            text.textContent = window.i18n.t(module.title);

            head.append(check, text);

            const desc = document.createElement('p');
            desc.className = 'module-desc';
            desc.textContent = window.i18n.t(module.desc);

            const tools = document.createElement('div');
            tools.className = 'module-tools';

            for (const tool of module.tools) {
                const label = document.createElement('label');
                label.className = 'module-tool';

                const toolCheck = document.createElement('input');
                toolCheck.type = 'checkbox';
                toolCheck.checked = !!entry.tools[tool.id];
                toolCheck.disabled = !entry.on;
                toolCheck.dataset.module = module.id;
                toolCheck.dataset.tool = tool.id;

                const toolText = document.createElement('span');
                toolText.textContent = window.i18n.t(tool.title);

                label.append(toolCheck, toolText);
                tools.appendChild(label);
            }

            card.append(head, desc, tools);
            fragment.appendChild(card);
        }

        modulesList.replaceChildren(fragment);
    }

    function fillModules(modules) {
        state.modulesDraft = modulesToDraft(modules || []);
        renderModules();
    }

    function openModules() {
        const bot = state.selected;
        if (!bot) return;

        const modules = bot.modules || state.meta?.modules || [];
        fillModules(modules);
        modulesMeta.textContent = (bot.username || ('bot_' + bot.id)) + ' · bot_' + bot.id;
        modulesModal.classList.remove('hidden');
    }

    function closeModules() {
        modulesModal.classList.add('hidden');
        state.modulesDraft = null;
    }

    async function saveModules() {
        const bot = state.selected;
        if (!bot || !state.modulesDraft) return;

        const modules = bot.modules || state.meta?.modules || [];
        const payload = draftToPayload(state.modulesDraft, modules);

        try {
            await sendAsyncMessage('admin_bots_update', { id: bot.id, modules: payload });
            showNotification(window.i18n.t('admin.bots.modules_saved'), 'success');
            closeModules();
            await loadBots();
        } catch (err) {
            console.error('[game/client/js/pages/admin-bots.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.bots.save_failed')), 'error');
        }
    }

    async function resetModules() {
        const bot = state.selected;
        if (!bot) return;

        const modules = bot.modules || state.meta?.modules || [];
        fillModules(modules);
    }

    function actionTitle(action) {
        const key = 'admin.bots.act.' + action.act;
        const translated = window.i18n.t(key);
        return translated === key ? action.act : translated;
    }

    function actionDetails(action) {
        const payload = action.payload || {};
        const parts = [];
        for (const key of Object.keys(payload)) {
            const value = payload[key];
            if (value === null || value === undefined) continue;
            parts.push(key + '=' + (typeof value === 'object' ? JSON.stringify(value) : String(value)));
        }
        return parts.join(', ');
    }

    function renderActions() {
        const fragment = document.createDocumentFragment();

        if (state.actionsEntries.length === 0) {
            const empty = document.createElement('p');
            empty.className = 'logs-empty';
            empty.textContent = window.i18n.t('admin.bots.actions_empty');
            actionsList.replaceChildren(empty);
            actionsMeta.textContent = '';
            return;
        }

        for (let i = 0; i < state.actionsEntries.length; i++) {
            const action = state.actionsEntries[i];
            const div = document.createElement('div');
            div.className = 'log-entry action-entry' + (action.undone ? ' undone' : '');

            const head = document.createElement('div');
            head.className = 'log-head';
            const left = document.createElement('span');
            left.textContent = '#' + action.seq + ' · ' + actionTitle(action);
            const right = document.createElement('span');
            right.textContent = action.ts || '';
            head.append(left, right);

            const body = document.createElement('div');
            body.textContent = actionDetails(action) || '—';

            div.append(head, body);
            fragment.appendChild(div);
        }

        actionsList.replaceChildren(fragment);
        actionsMeta.textContent = '(' + state.actionsEntries.length + '/' + state.actionsTotal + ')';
    }

    async function loadActions() {
        const bot = state.selected;
        if (!bot) return;

        try {
            const response = await sendAsyncMessage('admin_bot_actions', {
                id: bot.id,
                op: 'list',
                page: 1,
                limit: ACTIONS_PAGE_LIMIT * state.actionsPage
            });
            const data = response.data || {};
            state.actionsEntries = data.actions || [];
            state.actionsPages = data.pages || 1;
            state.actionsTotal = data.total || 0;
            renderActions();
        } catch (err) {
            console.error('[game/client/js/pages/admin-bots.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.bots.actions_failed')), 'error');
        }
    }

    function openActions() {
        const bot = state.selected;
        if (!bot) return;

        state.actionsPage = 1;
        actionsMeta.textContent = (bot.username || ('bot_' + bot.id)) + ' · bot_' + bot.id;
        actionsModal.classList.remove('hidden');
        loadActions();
    }

    function closeActions() {
        actionsModal.classList.add('hidden');
        state.actionsEntries = [];
    }

    async function undoActions() {
        const bot = state.selected;
        if (!bot) return;

        const count = Math.max(1, Math.min(50, parseInt(actionsUndoCount.value, 10) || 1));

        if (!window.confirm(window.i18n.t('admin.bots.actions_undo_confirm', { n: count }))) return;

        actionsUndoBtn.disabled = true;

        try {
            const response = await sendAsyncMessage('admin_bot_actions', {
                id: bot.id,
                op: 'undo',
                count: count
            });
            const data = response.data || { undone: 0, failed: [] };
            if (data.undone > 0) {
                showNotification(window.i18n.t('admin.bots.actions_undone', { n: data.undone }), 'success');
            }
            if (data.failed && data.failed.length > 0) {
                showNotification(window.i18n.t('admin.bots.actions_undo_failed', { n: data.failed.length }), 'error');
            }
            if (data.undone === 0 && (!data.failed || data.failed.length === 0)) {
                showNotification(window.i18n.t('admin.bots.actions_nothing'), 'warning');
            }
            state.actionsPage = 1;
            await loadActions();
        } catch (err) {
            console.error('[game/client/js/pages/admin-bots.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.bots.actions_failed')), 'error');
        } finally {
            actionsUndoBtn.disabled = false;
        }
    }

    function selectBot(bot) {
        state.selected = bot;
        for (const tr of botsTable.children) {
            tr.classList.toggle('selected', tr.dataset.botId === String(bot.id));
        }
        renderEditor();
        state.logsPage = 1;
        state.logsEntries = [];
        loadLogs(false);
    }

    async function loadMeta() {
        try {
            const response = await sendAsyncMessage('admin_bots_meta', {});
            state.meta = response.data || null;
            fillSelects();
        } catch (err) {
            console.error('[game/client/js/pages/admin-bots.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('ws.connection_error')), 'error');
        }
    }

    async function loadBots() {
        const payload = {};
        if (state.query) payload.query = state.query;

        try {
            const response = await sendAsyncMessage('admin_bots_list', payload);
            const data = response.data || {};
            state.bots = data.bots || [];

            navBotsCount.textContent = String(data.total ?? 0);
            botsTotal.textContent = String(data.total ?? 0);

            if (state.selected) {
                const fresh = state.bots.find(item => item.id === state.selected.id);
                state.selected = fresh || null;
            }

            renderBots();
            renderEditor();
        } catch (err) {
            console.error('[game/client/js/pages/admin-bots.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('ws.connection_error')), 'error');
        }
    }

    function renderLogs(append) {
        const fragment = document.createDocumentFragment();

        if (!append) logsList.replaceChildren();

        if (state.logsEntries.length === 0) {
            const empty = document.createElement('p');
            empty.className = 'logs-empty';
            empty.textContent = window.i18n.t('admin.bots.logs_empty');
            logsList.replaceChildren(empty);
            logsMeta.textContent = '';
            logsMoreBtn.classList.add('hidden');
            return;
        }

        for (let i = 0; i < state.logsEntries.length; i++) {
            const entry = state.logsEntries[i];
            const div = document.createElement('div');
            div.className = 'log-entry level-' + (entry.level || 'info');

            const head = document.createElement('div');
            head.className = 'log-head';
            const left = document.createElement('span');
            left.textContent = '#' + entry.id + ' · s' + entry.stage + ' · ' + entry.level;
            const right = document.createElement('span');
            right.textContent = formatDateTime(entry.created_at);
            head.append(left, right);

            const body = document.createElement('div');
            body.textContent = entry.text;

            div.append(head, body);
            fragment.appendChild(div);
        }

        logsList.appendChild(fragment);
        logsMeta.textContent = '(' + state.logsEntries.length + '/' + state.logsPagesTotal + ')';
        logsMoreBtn.classList.toggle('hidden', state.logsPage >= state.logsPages);
    }

    async function loadLogs(append) {
        const bot = state.selected;
        if (!bot) {
            logsList.replaceChildren();
            logsMeta.textContent = '';
            logsMoreBtn.classList.add('hidden');
            return;
        }

        try {
            const response = await sendAsyncMessage('admin_bots_logs', {
                id: bot.id,
                page: state.logsPage,
                limit: LOGS_PAGE_LIMIT
            });
            const data = response.data || {};
            const entries = data.logs || [];

            if (append) {
                for (let i = 0; i < entries.length; i++) state.logsEntries.push(entries[i]);
            } else {
                state.logsEntries = entries;
            }

            state.logsPages = data.pages || 1;
            state.logsPagesTotal = data.total || 0;

            renderLogs(append);
        } catch (err) {
            console.error('[game/client/js/pages/admin-bots.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.bots.logs_failed')), 'error');
        }
    }

    function resolveModel(sourceSelect, slugInput, providerSelect) {
        const option = sourceSelect.selectedOptions[0];
        if (option && option.value) {
            slugInput.value = option.value;
            providerSelect.value = option.dataset.provider || '';
        }
    }

    async function createBot() {
        const name = createName.value.trim();
        const slug = createModelSlug.value.trim();
        const runEvery = Number.parseInt(createRunEvery.value, 10);
        const maxRunEvery = state.meta?.max_run_every || 1000;

        if (!name) {
            showNotification(window.i18n.t('admin.bots.name_required'), 'warning');
            return;
        }
        if (!slug) {
            showNotification(window.i18n.t('admin.bots.model_required'), 'warning');
            return;
        }
        if (!Number.isInteger(runEvery) || runEvery < 1 || runEvery > maxRunEvery) {
            showNotification(window.i18n.t('admin.bots.run_every_invalid'), 'warning');
            return;
        }

        try {
            await sendAsyncMessage('admin_bots_create', {
                name: name,
                model_slug: slug,
                model_provider: createProvider.value || null,
                thinking: createThinking.value,
                run_every: runEvery,
                notes: createNotes.value
            });
            showNotification(window.i18n.t('admin.bots.created'), 'success');
            createName.value = '';
            createNotes.value = '';
            createRunEvery.value = '1';
            createForm.classList.add('hidden');
            editorForm.classList.remove('hidden');
            await loadBots();
        } catch (err) {
            console.error('[game/client/js/pages/admin-bots.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.bots.create_failed')), 'error');
        }
    }

    async function saveBot() {
        const bot = state.selected;
        if (!bot) return;

        const name = fieldName.value.trim();
        const slug = fieldModelSlug.value.trim();
        const runEvery = Number.parseInt(fieldRunEvery.value, 10);
        const maxRunEvery = state.meta?.max_run_every || 1000;

        if (!name) {
            showNotification(window.i18n.t('admin.bots.name_required'), 'warning');
            return;
        }
        if (!slug) {
            showNotification(window.i18n.t('admin.bots.model_required'), 'warning');
            return;
        }
        if (!Number.isInteger(runEvery) || runEvery < 1 || runEvery > maxRunEvery) {
            showNotification(window.i18n.t('admin.bots.run_every_invalid'), 'warning');
            return;
        }

        try {
            await sendAsyncMessage('admin_bots_update', {
                id: bot.id,
                name: name,
                model_slug: slug,
                model_provider: fieldProvider.value || null,
                thinking: fieldThinking.value,
                run_every: runEvery,
                notes: fieldNotes.value,
                enabled: fieldEnabled.checked
            });
            showNotification(window.i18n.t('admin.bots.saved'), 'success');
            await loadBots();
        } catch (err) {
            console.error('[game/client/js/pages/admin-bots.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.bots.save_failed')), 'error');
        }
    }

    async function runBot() {
        const bot = state.selected;
        if (!bot) return;

        try {
            await sendAsyncMessage('admin_bots_run', { id: bot.id });
            showNotification(window.i18n.t('admin.bots.run_started'), 'success');
            await loadBots();
        } catch (err) {
            console.error('[game/client/js/pages/admin-bots.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.bots.run_failed')), 'error');
        }
    }

    async function deleteBot() {
        const bot = state.selected;
        if (!bot) return;

        if (!window.confirm(window.i18n.t('admin.bots.delete_confirm'))) return;

        try {
            await sendAsyncMessage('admin_bots_delete', { id: bot.id });
            showNotification(window.i18n.t('admin.bots.deleted'), 'success');
            state.selected = null;
            renderEditor();
            logsList.replaceChildren();
            await loadBots();
        } catch (err) {
            console.error('[game/client/js/pages/admin-bots.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.bots.delete_failed')), 'error');
        }
    }

    botsTable.addEventListener('click', (event) => {
        const tr = event.target.closest('tr[data-bot-id]');
        if (!tr) return;
        const botId = Number(tr.dataset.botId);
        const bot = state.bots.find(item => item.id === botId);
        if (bot) selectBot(bot);
    });

    refreshBtn.addEventListener('click', () => {
        loadBots();
        if (state.selected) loadLogs(false);
    });

    createBtn.addEventListener('click', () => {
        editorForm.classList.add('hidden');
        createForm.classList.remove('hidden');
        createName.focus();
    });

    createCancelBtn.addEventListener('click', () => {
        createForm.classList.add('hidden');
        editorForm.classList.remove('hidden');
    });

    createSubmitBtn.addEventListener('click', createBot);
    saveBtn.addEventListener('click', saveBot);
    modulesBtn.addEventListener('click', openModules);
    actionsBtn.addEventListener('click', openActions);
    actionsCloseBtn.addEventListener('click', closeActions);
    actionsCloseFooterBtn.addEventListener('click', closeActions);
    actionsUndoBtn.addEventListener('click', undoActions);
    actionsRefreshBtn.addEventListener('click', loadActions);
    actionsModal.addEventListener('click', (event) => {
        if (event.target === actionsModal) closeActions();
    });
    modulesCloseBtn.addEventListener('click', closeModules);
    modulesCancelBtn.addEventListener('click', closeModules);
    modulesSaveBtn.addEventListener('click', saveModules);
    modulesResetBtn.addEventListener('click', resetModules);
    modulesList.addEventListener('change', (event) => {
        const input = event.target;
        if (!input || !state.modulesDraft) return;

        const moduleId = input.dataset.module;
        const toolId = input.dataset.tool;
        const entry = state.modulesDraft[moduleId];
        if (!entry) return;

        if (toolId) {
            entry.tools[toolId] = input.checked;
        } else {
            entry.on = input.checked;
            renderModules();
        }
    });
    modulesModal.addEventListener('click', (event) => {
        if (event.target === modulesModal) closeModules();
    });
    runBtn.addEventListener('click', runBot);
    deleteBtn.addEventListener('click', deleteBot);
    logsMoreBtn.addEventListener('click', () => {
        if (state.logsPage < state.logsPages) {
            state.logsPage += 1;
            loadLogs(true);
        }
    });

    fieldModel.addEventListener('change', () => resolveModel(fieldModel, fieldModelSlug, fieldProvider));
    createModel.addEventListener('change', () => resolveModel(createModel, createModelSlug, createProvider));

    let searchTimer = null;
    searchInput.addEventListener('input', () => {
        clearTimeout(searchTimer);
        searchTimer = setTimeout(() => {
            state.query = searchInput.value.trim();
            loadBots();
        }, SEARCH_DEBOUNCE_MS);
    });

    searchInput.addEventListener('keydown', (event) => {
        if (event.key !== 'Enter') return;
        clearTimeout(searchTimer);
        state.query = searchInput.value.trim();
        loadBots();
    });

    window.i18n.apply(document);
    renderEditor();

    try {
        await connectWebSocket((data) => {}, currentToken);
        await loadMeta();
        await loadBots();
    } catch (err) {
        console.error('[game/client/js/pages/admin-bots.js] Error:', err);
        showNotification(window.i18n.t('ws.connection_error'), 'error');
    }
});