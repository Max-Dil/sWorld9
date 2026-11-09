// client/js/game/ui.js
(function () {
    let activeDropdown = null;

    function positionDropdown(menu, toggle) {
        const rect = toggle.getBoundingClientRect();
        const menuWidth = menu.offsetWidth;
        if (rect.left + menuWidth > window.innerWidth - 10) {
            menu.classList.add('right-align');
        } else {
            menu.classList.remove('right-align');
        }
    }

    function toggleMenu(menu, toggle) {
        if (activeDropdown && activeDropdown !== menu) {
            activeDropdown.classList.remove('active');
        }
        const willBeActive = !menu.classList.contains('active');
        if (willBeActive) {
            positionDropdown(menu, toggle);
        }
        menu.classList.toggle('active');
        activeDropdown = willBeActive ? menu : null;
    }

    document.querySelectorAll('.dropdown-toggle').forEach(toggle => {
        const menu = document.getElementById('dropdown-' + toggle.dataset.dropdown);
        if (!menu) return;

        const handler = function (e) {
            e.preventDefault();
            e.stopPropagation();
            toggleMenu(menu, toggle);
        };

        toggle.addEventListener('click', handler);
        toggle.addEventListener('touchend', handler);
    });

    document.addEventListener('click', function (e) {
        if (activeDropdown && !e.target.closest('.dropdown')) {
            activeDropdown.classList.remove('active');
            activeDropdown = null;
        }
    });
    document.addEventListener('touchend', function (e) {
        if (activeDropdown && !e.target.closest('.dropdown')) {
            activeDropdown.classList.remove('active');
            activeDropdown = null;
        }
    });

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
            if (chat.classList.contains('collapsed')) {
                chat.classList.remove('collapsed');
                toggleIcon.textContent = 'v';
            } else {
                chat.classList.add('collapsed');
                toggleIcon.textContent = '^';
            }
        });
    }
})();
