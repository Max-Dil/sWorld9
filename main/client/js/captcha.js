// client/js/captcha.js
(function () {
    const STATUS_URL = '/auth/captcha/status';
    const CLIENT_SCRIPT = '/captcha-client.js';

    let statusPromise = null;
    let scriptPromise = null;
    const widgets = new WeakMap();

    function fetchStatus() {
        if (!statusPromise) {
            statusPromise = fetch(STATUS_URL, { method: 'POST', cache: 'no-store' }).then(response => {
                if (!response.ok) throw new Error('captcha status ' + response.status);
                return response.json();
            }).then(data => {
                if (!data || typeof data.required !== 'boolean') throw new Error('captcha bad status');
                return { required: data.required, apiBase: data.api_base || null };
            }).catch(err => {
                console.error('[main/client/js/captcha.js] Error:', err);
                statusPromise = null;
                throw err;
            });
        }
        return statusPromise;
    }

    function loadScript(apiBase) {
        if (!scriptPromise) {
            scriptPromise = new Promise((resolve, reject) => {
                if (typeof window.root === 'undefined') {
                    window.root = window;
                }
                const script = document.createElement('script');
                script.src = apiBase + CLIENT_SCRIPT;
                script.onload = resolve;
                script.onerror = () => {
                    scriptPromise = null;
                    reject(new Error('captcha client not loaded'));
                };
                document.head.appendChild(script);
            });
        }
        return scriptPromise;
    }

    function setStatus(state, text, type) {
        state.status.textContent = text;
        state.status.className = type ? 'captcha-status ' + type : 'captcha-status';
    }

    function buildDom(root) {
        const block = document.createElement('div');
        block.className = 'captcha-block';

        const label = document.createElement('div');
        label.className = 'captcha-label';
        label.textContent = i18n.t('captcha.label');

        const row = document.createElement('div');
        row.className = 'captcha-row';

        const image = document.createElement('div');
        image.className = 'captcha-image';

        const refresh = document.createElement('button');
        refresh.type = 'button';
        refresh.className = 'captcha-refresh';
        refresh.title = i18n.t('captcha.refresh');
        refresh.textContent = '↻';

        const input = document.createElement('input');
        input.type = 'text';
        input.className = 'captcha-input';
        input.placeholder = i18n.t('captcha.placeholder');
        input.autocomplete = 'off';
        input.maxLength = 12;

        const status = document.createElement('div');
        status.className = 'captcha-status';

        row.appendChild(image);
        row.appendChild(refresh);
        block.appendChild(label);
        block.appendChild(row);
        block.appendChild(input);
        block.appendChild(status);
        root.appendChild(block);

        return { image, refresh, input, status };
    }

    function resetState(state) {
        state.result = null;
        state.input.disabled = false;
        state.input.value = '';
    }

    function failureText(err) {
        const code = err && err.code;
        if (code === 'incorrect_answer') return i18n.t('captcha.err_answer');
        if (code === 'suspicious_behavior') return i18n.t('captcha.err_suspicious');
        if (code === 'rate_limited') return i18n.t('captcha.err_rate');
        if (code) return i18n.t('captcha.err_retry');
        return i18n.t('captcha.err_network');
    }

    function onVerifyFailure(state, err) {
        const text = failureText(err);
        setStatus(state, text, 'error');
        if (err && err.permanent) {
            resetState(state);
            state.client.reset().catch(() => {});
        }
        return Promise.reject(new Error(text));
    }

    function prepare(state) {
        if (state.failed) return Promise.reject(new Error(i18n.t('captcha.err_load')));
        if (state.result) return Promise.resolve(state.result);
        const answer = state.input.value.trim();
        if (!answer) return Promise.reject(new Error(i18n.t('captcha.err_empty')));
        setStatus(state, i18n.t('captcha.checking'));
        return state.client.verify(answer).then(result => {
            state.result = { token: result.token, accessSignature: result.accessSignature };
            state.input.disabled = true;
            setStatus(state, i18n.t('captcha.solved'), 'success');
            return state.result;
        }, err => onVerifyFailure(state, err));
    }

    function wireEvents(state) {
        state.client.on('loading', () => {
            state.image.innerHTML = '';
            setStatus(state, i18n.t('captcha.loading'));
        });
        state.client.on('challenge', () => {
            const img = document.createElement('img');
            img.src = state.client.image;
            img.alt = 'captcha';
            state.image.innerHTML = '';
            state.image.appendChild(img);
            setStatus(state, '');
        });
        state.client.on('pow-start', () => setStatus(state, i18n.t('captcha.pow')));
        state.client.on('pow-done', () => setStatus(state, ''));
        state.client.on('error', () => {
            if (state.client.token) return;
            state.failed = true;
            setStatus(state, i18n.t('captcha.err_load'), 'error');
        });
        state.refresh.addEventListener('click', () => {
            resetState(state);
            state.failed = false;
            setStatus(state, i18n.t('captcha.loading'));
            state.client.reset().catch(() => {});
        });
    }

    function createWidget(root, apiBase, options) {
        const state = buildDom(root);
        const telemetry = !options || options.telemetry !== false;
        state.client = new CaptchaClient({ apiBase: apiBase, autoTelemetry: telemetry });
        state.result = null;
        state.failed = false;

        wireEvents(state);
        state.client.attachInput(state.input);
        state.client.start().catch(() => {});

        return {
            telemetry: telemetry,
            prepare: () => prepare(state),
            reset: () => {
                resetState(state);
                state.failed = false;
                return state.client.reset().catch(() => {});
            },
            destroy: () => {
                if (state.client && typeof state.client.destroy === 'function') {
                    state.client.destroy();
                }
                root.innerHTML = '';
            }
        };
    }

    async function createMounted(root, status, options) {
        if (typeof window.CaptchaClient !== 'function') {
            await loadScript(status.apiBase);
        }
        const widget = createWidget(root, status.apiBase, options);
        widgets.set(root, widget);
        return widget;
    }

    async function mount(root, always, options) {
        const telemetry = !options || options.telemetry !== false;
        const existing = widgets.get(root);
        if (existing) {
            if (existing.telemetry === telemetry) return existing;
            widgets.delete(root);
            existing.destroy();
        }
        const status = await fetchStatus();
        if (!status.apiBase) return null;
        if (!always && !status.required) return null;
        return createMounted(root, status, options);
    }

    async function ensure(root, options) {
        const existing = widgets.get(root);
        if (existing) return existing;
        const status = await fetchStatus();
        if (!status.apiBase) throw new Error(i18n.t('captcha.err_load'));
        return createMounted(root, status, options);
    }

    function removeStaleWorkers() {
        if (!navigator.serviceWorker) return;
        navigator.serviceWorker.getRegistrations().then(registrations => {
            for (let i = 0; i < registrations.length; i++) {
                registrations[i].unregister();
            }
        }).catch(() => {});
    }

    window.CaptchaWidget = { mount, ensure };

    removeStaleWorkers();
})();