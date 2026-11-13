// client/js/i18n/i18n.js
(function () {
    const KEY_LANG = 'lang';
    const defaultLang = 'en';
    const locales = window.I18N_LOCALES || {};

    let lang = (function () {
        try {
            const saved = localStorage.getItem(KEY_LANG);
            if (saved && locales[saved]) return saved;
        } catch (err) { }
        const candidates = navigator.languages || [navigator.language || defaultLang];
        for (const tag of candidates) {
            if (!tag) continue;
            const short = String(tag).toLowerCase().split('-')[0];
            if (locales[short]) return short;
        }
        return defaultLang;
    })();

    function t(key, params) {
        const dict = locales[lang] || locales[defaultLang] || {};
        let text = dict[key];
        if (text === undefined) text = (locales[defaultLang] || {})[key];
        if (text === undefined) {
            console.warn('[i18n] missing key:', key);
            return key;
        }
        if (params) {
            text = text.replace(/\{(\w+)\}/g, (match, name) => {
                const value = params[name];
                return value === undefined || value === null ? '' : String(value);
            });
        }
        return text;
    }

    function apply(root) {
        const scope = root || document;
        document.documentElement.lang = lang;
        scope.querySelectorAll('[data-i18n]').forEach(el => {
            el.textContent = t(el.getAttribute('data-i18n'));
        });
        scope.querySelectorAll('[data-i18n-html]').forEach(el => {
            el.innerHTML = t(el.getAttribute('data-i18n-html'));
        });
        scope.querySelectorAll('[data-i18n-placeholder]').forEach(el => {
            el.setAttribute('placeholder', t(el.getAttribute('data-i18n-placeholder')));
        });
        scope.querySelectorAll('[data-i18n-title]').forEach(el => {
            el.setAttribute('title', t(el.getAttribute('data-i18n-title')));
        });
        scope.querySelectorAll('[data-i18n-content]').forEach(el => {
            el.setAttribute('content', t(el.getAttribute('data-i18n-content')));
        });
    }

    function setLang(newLang) {
        if (!locales[newLang]) return;
        lang = newLang;
        try {
            localStorage.setItem(KEY_LANG, newLang);
        } catch (err) { }
        document.documentElement.lang = lang;
    }

    window.i18n = {
        get lang() {
            return lang;
        },
        t,
        apply,
        setLang
    };

    document.head.appendChild(Object.assign(document.createElement('style'), {
        textContent: '.lang-switch{background:transparent;color:inherit;border:1px solid rgba(255,255,255,.25);border-radius:8px;padding:6px 10px;font:inherit;cursor:pointer;outline:none}.lang-switch option{color:#111}'
    }));

    function setupSwitcher() {
        const switcher = document.getElementById('lang-switch');
        if (!switcher) return;
        switcher.value = lang;
        switcher.addEventListener('change', function () {
            setLang(switcher.value);
            window.location.reload();
        });
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', function () {
            apply();
            setupSwitcher();
        });
    } else {
        apply();
        setupSwitcher();
    }
})();