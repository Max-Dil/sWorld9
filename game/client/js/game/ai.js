// client/js/game/ai.js
import { el, t } from '/js/game/panels.js';

let aiStates = null;
let userPremium = false;
let pickerScreen = null;
let pickerListEl = null;

function toObject(collection) {
    if (collection instanceof Map) {
        const out = {};
        for (const entry of collection.entries()) out[entry[0]] = entry[1];
        return out;
    }
    if (Array.isArray(collection)) {
        const out = {};
        for (let i = 0; i < collection.length; i++) out[i + 1] = collection[i];
        return out;
    }
    return collection && typeof collection === 'object' ? collection : {};
}

export function initAiStates(states) {
    if (!states || typeof states !== 'object') {
        aiStates = null;
        return;
    }
    aiStates = {
        models: toObject(states.models),
        price: toObject(states.price),
        premium: toObject(states.premium),
        limit: states.limit && typeof states.limit === 'object' ? states.limit : {}
    };
}

export function setUserPremium(value) {
    userPremium = value === true || value === 1;
}

export function contextLimit() {
    return aiStates && aiStates.limit && typeof aiStates.limit.context === 'number'
        ? aiStates.limit.context
        : 12000;
}

function modelsMap() {
    return aiStates ? aiStates.models : {};
}

function priceMap() {
    return aiStates ? aiStates.price : {};
}

function premiumMap() {
    return aiStates ? aiStates.premium : {};
}

export function getModelName(modelId) {
    const name = modelsMap()[modelId];
    return typeof name === 'string' ? name : 'AI';
}

export function isPremiumModel(modelId) {
    return premiumMap()[modelId] === true;
}

function modelIdList() {
    const map = modelsMap();
    const ids = [];
    for (const key in map) {
        const id = Number(key);
        if (Number.isFinite(id)) ids.push(id);
    }
    ids.sort((a, b) => a - b);
    return ids;
}

function formatNumber(value) {
    if (typeof value !== 'number' || !Number.isFinite(value)) return '—';
    if (value >= 1000000) return (value / 1000000).toFixed(1) + 'M';
    if (value >= 1000) return (value / 1000).toFixed(value % 1000 === 0 ? 0 : 1) + 'K';
    return String(value);
}

function limitText(value) {
    return typeof value === 'number' && Number.isFinite(value) ? formatNumber(value) : '—';
}

function buildAiInfo() {
    const limit = aiStates && aiStates.limit ? aiStates.limit : {};
    const wrap = el('div', 'ai-info');
    const lines = [
        t('ai.info_how'),
        t('ai.info_limits', {
            daily: limitText(limit.daily),
            premium: limitText(limit.daily_premium),
            ip: limitText(limit.daily_ip)
        }),
        t('ai.info_context', {
            context: limitText(limit.context),
            message: limitText(limit.max_message)
        }),
        t('ai.info_data'),
        t('ai.info_advisor')
    ];
    for (let i = 0; i < lines.length; i++) {
        wrap.appendChild(el('p', 'ai-info-line', lines[i]));
    }
    return wrap;
}

function modelPriceLine(modelId) {
    const price = priceMap()[modelId];
    if (!price) return '';
    return t('ai.price_request', { value: price.request })
        + ' · ' + t('ai.price_input', { value: price.input })
        + ' · ' + t('ai.price_output', { value: price.output });
}

function buildModelRow(modelId, currentModelId, onPick) {
    const row = el('button', 'ai-model-row');
    row.type = 'button';
    if (modelId === currentModelId) row.classList.add('ai-model-row-active');

    const nameRow = el('div', 'ai-model-name-row');
    nameRow.appendChild(el('span', 'ai-model-name', getModelName(modelId)));
    if (isPremiumModel(modelId)) {
        nameRow.appendChild(el('span', 'ai-premium-badge', t('ai.premium_badge')));
        if (!userPremium) row.classList.add('ai-model-row-locked');
    }
    row.appendChild(nameRow);
    row.appendChild(el('div', 'ai-model-price', modelPriceLine(modelId)));

    row.addEventListener('click', () => onPick(modelId));
    return row;
}

export function isPickerVisible() {
    return pickerScreen != null && pickerScreen.hidden === false;
}

export function pickerBack(listScreen, showScreen) {
    if (pickerScreen) showScreen(listScreen);
}

function ensurePickerScreen(ctrl) {
    if (pickerScreen) return;
    pickerScreen = el('div', 'panel-screen mail-screen ai-picker-screen');
    pickerListEl = el('div', 'mail-list ai-model-list');
    pickerScreen.appendChild(pickerListEl);
    ctrl.addScreen(pickerScreen);
}

export function openModelPicker(ctrl, listScreen, showScreen, currentModelId, onPick) {
    ensurePickerScreen(ctrl);
    pickerListEl.replaceChildren();
    const frag = document.createDocumentFragment();
    const infoBtn = el('button', 'ai-model-row ai-info-row', t('ai.info_btn'));
    infoBtn.type = 'button';
    const infoBlock = buildAiInfo();
    infoBlock.hidden = true;
    infoBtn.addEventListener('click', () => {
        infoBlock.hidden = !infoBlock.hidden;
    });
    frag.appendChild(infoBtn);
    frag.appendChild(infoBlock);
    const ids = modelIdList();
    if (ids.length === 0) {
        frag.appendChild(el('p', 'mail-empty', t('ai.no_models')));
    }
    for (let i = 0; i < ids.length; i++) {
        frag.appendChild(buildModelRow(ids[i], currentModelId, onPick));
    }
    pickerListEl.appendChild(frag);
    showScreen(pickerScreen);
}

export function resetPicker() {
    pickerScreen = null;
    pickerListEl = null;
}

export function buildAiHeader(callbacks) {
    const root = el('div', 'ai-header');
    const topRow = el('div', 'ai-header-top');
    const modelBtn = el('button', 'ai-model-btn');
    modelBtn.type = 'button';
    modelBtn.addEventListener('click', () => callbacks.onModel());
    topRow.appendChild(modelBtn);
    root.appendChild(topRow);

    const statsRow = el('div', 'ai-header-stats');
    const contextEl = el('span', 'ai-stat');
    const spentEl = el('span', 'ai-stat');
    const usageEl = el('span', 'ai-stat');
    statsRow.appendChild(contextEl);
    statsRow.appendChild(spentEl);
    statsRow.appendChild(usageEl);
    root.appendChild(statsRow);

    const toggleLabel = el('label', 'ai-data-toggle');
    const checkbox = document.createElement('input');
    checkbox.type = 'checkbox';
    checkbox.checked = true;
    checkbox.addEventListener('change', () => callbacks.onToggleData(checkbox.checked));
    const toggleText = el('span', 'ai-data-toggle-text', t('ai.include_data'));
    toggleLabel.appendChild(checkbox);
    toggleLabel.appendChild(toggleText);
    root.appendChild(toggleLabel);

    const update = function (info) {
        if (!info) return;
        modelBtn.textContent = getModelName(info.model_id) + ' ▾';
        contextEl.textContent = t('ai.context_size', {
            size: formatNumber(info.context_bytes),
            limit: formatNumber(info.context_limit)
        });
        spentEl.textContent = t('ai.spent', { value: formatNumber(info.spent) });
        usageEl.textContent = t('ai.usage_today', {
            size: formatNumber(info.usage_bytes),
            limit: formatNumber(info.usage_limit)
        });
        if (typeof info.include_userdata === 'boolean') checkbox.checked = info.include_userdata;
    };

    return { root, update };
}