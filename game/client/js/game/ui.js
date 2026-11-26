// client/js/game/ui.js
(function () {
    let activeDropdown = null;

    const sfx = function (name) {
        if (window.sworldAudio) window.sworldAudio.playSfx(name);
    };

    document.querySelectorAll('.dropdown-toggle').forEach(toggle => {
        const menu = document.getElementById('dropdown-' + toggle.dataset.dropdown);
        if (!menu) return;

        const handler = function (e) {
            e.preventDefault();
            e.stopPropagation();
            sfx('sfx_tab');
            if (activeDropdown && activeDropdown !== menu) activeDropdown.classList.remove('active');
            const willBeActive = !menu.classList.contains('active');
            if (willBeActive && toggle.getBoundingClientRect().left + menu.offsetWidth > window.innerWidth - 10) {
                menu.classList.add('right-align');
            } else {
                menu.classList.remove('right-align');
            }
            menu.classList.toggle('active');
            activeDropdown = willBeActive ? menu : null;
        };

        toggle.addEventListener('click', handler);
        toggle.addEventListener('touchend', handler);
    });

    const closeDropdown = function (e) {
        if (activeDropdown && !e.target.closest('.dropdown')) {
            activeDropdown.classList.remove('active');
            activeDropdown = null;
        }
    };

    document.addEventListener('click', closeDropdown);
    document.addEventListener('touchend', closeDropdown);

    document.addEventListener('keydown', function (e) {
        if (e.key === 'Escape' && activeDropdown) {
            activeDropdown.classList.remove('active');
            activeDropdown = null;
        }
    });

    document.querySelectorAll('.grp').forEach(group => {
        group.addEventListener('click', function () {
            const section = document.getElementById('sec-' + this.dataset.section);
            if (!section) return;
            sfx('sfx_tab');
            if (section.classList.contains('open')) {
                section.classList.remove('open');
                section.classList.add('closed');
                this.classList.add('collapsed');
            } else {
                section.classList.remove('closed');
                section.classList.add('open');
                this.classList.remove('collapsed');
            }
        });
    });

    const chat = document.getElementById('chat');
    const chatHead = document.getElementById('chat-head');
    const toggleIcon = document.getElementById('chat-toggle-icon');
    if (chatHead) {
        chatHead.addEventListener('click', function () {
            sfx('sfx_toggle');
            if (chat.classList.contains('collapsed')) {
                chat.classList.remove('collapsed');
                toggleIcon.textContent = 'v';
                const msgs = document.getElementById('chat-msgs');
                if (msgs) msgs.scrollTop = msgs.scrollHeight;
            } else {
                chat.classList.add('collapsed');
                toggleIcon.textContent = '^';
            }
        });
    }
})();