// client/js/i18n/i18n.js
(function () {
    const KEY_LANG = 'lang';
    const defaultLang = 'en';
    const locales = window.I18N_LOCALES || {};

    function detectLang() {
        try {
            const saved = localStorage.getItem(KEY_LANG);
            if (saved && locales[saved]) return saved;
        } catch (err) {}

        const candidates = navigator.languages || [navigator.language || defaultLang];
        for (const tag of candidates) {
            if (!tag) continue;
            const lang = String(tag).toLowerCase().split('-')[0];
            if (locales[lang]) return lang;
        }
        return defaultLang;
    }

    let lang = detectLang();

    function t(key, params) {
        const dict = locales[lang] || locales[defaultLang] || {};
        let text = dict[key];
        if (text === undefined) text = (locales[defaultLang] || {})[key];
        if (text === undefined) {
            console.warn('[i18n] missing key:', key);
            return key;
        }
        if (params) {
            text = text.replace(/\{(\w+)\}/g, function (match, name) {
                const value = params[name];
                return value === undefined || value === null ? '' : String(value);
            });
        }
        return text;
    }

    function apply(root) {
        const scope = root || document;
        document.documentElement.lang = lang;

        scope.querySelectorAll('[data-i18n]').forEach(function (el) {
            el.textContent = t(el.getAttribute('data-i18n'));
        });
        scope.querySelectorAll('[data-i18n-html]').forEach(function (el) {
            el.innerHTML = t(el.getAttribute('data-i18n-html'));
        });
        scope.querySelectorAll('[data-i18n-placeholder]').forEach(function (el) {
            el.setAttribute('placeholder', t(el.getAttribute('data-i18n-placeholder')));
        });
        scope.querySelectorAll('[data-i18n-title]').forEach(function (el) {
            el.setAttribute('title', t(el.getAttribute('data-i18n-title')));
        });
        scope.querySelectorAll('[data-i18n-content]').forEach(function (el) {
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

    function injectStyle() {
        const style = document.createElement('style');
        style.textContent = '.lang-switch{background:transparent;color:inherit;border:1px solid rgba(255,255,255,.25);border-radius:8px;padding:6px 10px;font:inherit;cursor:pointer;outline:none}.lang-switch option{color:#111}';
        document.head.appendChild(style);
    }

    function injectSwitcher() {
        const switcher = document.getElementById('lang-switch');
        if (!switcher) return;
        switcher.value = lang;
        switcher.addEventListener('change', function () {
            setLang(switcher.value);
            window.location.reload();
        });
    }

    window.i18n = {
        get lang() {
            return lang;
        },
        t: t,
        apply: apply,
        setLang: setLang
    };

    injectStyle();

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', function () {
            apply();
            injectSwitcher();
        });
    } else {
        apply();
        injectSwitcher();
    }
})();