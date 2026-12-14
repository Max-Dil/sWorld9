// client/js/game/premium.js
import { createPanel, el, svgEl, t } from '/js/game/panels.js';

const PANEL_WIDTH = 420;
const PLANS_WIDTH = 470;
const BUY_URL = 'https://boosty.to/maxdil/single-payment/donation/639892/target?share=target_link';
const PLANS = [
    { months: 1, price: 100, nameKey: 'premium.plan.m1' },
    { months: 3, price: 250, nameKey: 'premium.plan.m3' },
    { months: 6, price: 500, nameKey: 'premium.plan.m6' },
    { months: 12, price: 1000, nameKey: 'premium.plan.m12' }
];

let ctrl = null;
let plansCtrl = null;

function glyph() {
    return [
        svgEl('path', { d: 'M3 12.5l3-7 4 4 3-5 3 5 4-4 3 7z', fill: '#f0b35a' }),
        svgEl('rect', { x: 3, y: 14, width: 20, height: 3, rx: 1.2, fill: '#e8e8e8' })
    ];
}

function crownIcon() {
    const svg = svgEl('svg', { viewBox: '0 0 44 32', 'aria-hidden': 'true' });
    svg.appendChild(svgEl('path', {
        d: 'M4 25 L8 9 L17 17 L22 4 L27 17 L36 9 L40 25 Z',
        fill: 'none',
        stroke: '#f0b35a',
        'stroke-width': 2.4,
        'stroke-linejoin': 'round'
    }));
    svg.appendChild(svgEl('rect', { x: 4, y: 27, width: 36, height: 3, rx: 1.5, fill: '#f0b35a' }));
    return svg;
}

function serverIcon() {
    const svg = svgEl('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true' });
    svg.appendChild(svgEl('rect', { x: 3.5, y: 3.5, width: 17, height: 7, rx: 2, fill: 'none', stroke: '#f0b35a', 'stroke-width': 1.6 }));
    svg.appendChild(svgEl('rect', { x: 3.5, y: 13.5, width: 17, height: 7, rx: 2, fill: 'none', stroke: '#f0b35a', 'stroke-width': 1.6 }));
    svg.appendChild(svgEl('circle', { cx: 7.5, cy: 7, r: 1.3, fill: '#f0b35a' }));
    svg.appendChild(svgEl('circle', { cx: 7.5, cy: 17, r: 1.3, fill: '#f0b35a' }));
    return svg;
}

function aiIcon() {
    const svg = svgEl('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true' });
    svg.appendChild(svgEl('path', { d: 'M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z', fill: 'none', stroke: '#f0b35a', 'stroke-width': 1.6, 'stroke-linejoin': 'round' }));
    svg.appendChild(svgEl('path', { d: 'M17.5 15.5l.9 2.1 2.1.9-2.1.9-.9 2.1-.9-2.1-2.1-.9 2.1-.9z', fill: '#f0b35a' }));
    return svg;
}

function resourcesIcon() {
    const svg = svgEl('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true' });
    svg.appendChild(svgEl('rect', { x: 4, y: 15, width: 16, height: 4.5, rx: 1.4, fill: 'none', stroke: '#f0b35a', 'stroke-width': 1.6 }));
    svg.appendChild(svgEl('rect', { x: 6.5, y: 9.5, width: 11, height: 4, rx: 1.2, fill: 'none', stroke: '#f0b35a', 'stroke-width': 1.6 }));
    svg.appendChild(svgEl('path', { d: 'M12 3.5v4', stroke: '#e8e8e8', 'stroke-width': 1.8, 'stroke-linecap': 'round' }));
    svg.appendChild(svgEl('path', { d: 'M9.5 5.5L12 3l2.5 2.5', fill: 'none', stroke: '#e8e8e8', 'stroke-width': 1.8, 'stroke-linejoin': 'round', 'stroke-linecap': 'round' }));
    return svg;
}

function paletteIcon() {
    const svg = svgEl('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true' });
    svg.appendChild(svgEl('path', { d: 'M12 3.5a8.5 8.5 0 1 0 0 17h1.4a2.1 2.1 0 0 0 1.6-3.4 2 2 0 0 1 1.5-3.3h1.8a3.2 3.2 0 0 0 3.2-3.2A7.8 7.8 0 0 0 12 3.5z', fill: 'none', stroke: '#f0b35a', 'stroke-width': 1.6, 'stroke-linejoin': 'round' }));
    svg.appendChild(svgEl('circle', { cx: 8.2, cy: 9.2, r: 1.2, fill: '#f0b35a' }));
    svg.appendChild(svgEl('circle', { cx: 12.4, cy: 7.2, r: 1.2, fill: '#e8e8e8' }));
    svg.appendChild(svgEl('circle', { cx: 16.2, cy: 9.4, r: 1.2, fill: '#6fd08c' }));
    svg.appendChild(svgEl('circle', { cx: 7.4, cy: 13.4, r: 1.2, fill: '#e8e8e8' }));
    return svg;
}

function perkCard(icon, titleKey, descKey) {
    const card = el('div', 'premium-perk');
    const iconWrap = el('div', 'premium-perk-icon');
    iconWrap.appendChild(icon());
    const text = el('div', 'premium-perk-text');
    text.appendChild(el('div', 'premium-perk-title', t(titleKey)));
    text.appendChild(el('div', 'premium-perk-desc', t(descKey)));
    card.appendChild(iconWrap);
    card.appendChild(text);
    return card;
}

function planCard(plan, index) {
    const saving = PLANS[0].price * plan.months - plan.price;
    const card = el('div', index === PLANS.length - 1 ? 'premium-plan premium-plan-featured' : 'premium-plan');
    const head = el('div', 'premium-plan-head');
    head.appendChild(el('span', 'premium-plan-name', t(plan.nameKey)));
    if (index === PLANS.length - 1) head.appendChild(el('span', 'premium-plan-badge', t('premium.plan.best')));
    card.appendChild(head);
    card.appendChild(el('div', 'premium-plan-price', t('premium.plan.price', { price: plan.price })));
    const meta = el('div', 'premium-plan-meta');
    meta.appendChild(el('span', null, t('premium.plan.per_month', { price: Math.round(plan.price / plan.months) })));
    if (saving > 0) meta.appendChild(el('span', 'premium-plan-saving', t('premium.plan.saving', { amount: saving })));
    else meta.appendChild(el('span', 'premium-plan-saving-none', t('premium.plan.no_saving')));
    card.appendChild(meta);
    const buy = el('a', 'premium-plan-buy', t('premium.plan.buy'));
    buy.href = BUY_URL;
    buy.target = '_blank';
    buy.rel = 'noopener noreferrer';
    card.appendChild(buy);
    return card;
}

function buildPlansScreen() {
    const screen = el('div', 'panel-screen premium-plans-screen');
    screen.appendChild(el('p', 'premium-plans-lead', t('premium.plans.lead')));
    const grid = el('div', 'premium-plans-grid');
    for (let i = 0; i < PLANS.length; i++) grid.appendChild(planCard(PLANS[i], i));
    screen.appendChild(grid);
    screen.appendChild(el('p', 'premium-plans-note', t('premium.plans.note')));
    const refund = el('a', 'premium-plans-refund', t('premium.plans.refund'));
    refund.href = 'https://nesworld.ru/term.html#s7';
    refund.target = '_blank';
    refund.rel = 'noopener';
    screen.appendChild(refund);
    const back = el('button', 'premium-plans-back', t('premium.plans.back'));
    back.type = 'button';
    back.addEventListener('click', function () {
        if (plansCtrl) plansCtrl.close();
    });
    screen.appendChild(back);
    return screen;
}

function resetPlans() {
    plansCtrl = null;
}

function openPlans() {
    if (plansCtrl) return;
    plansCtrl = createPanel({
        width: PLANS_WIDTH,
        title: t('premium.plans.title'),
        subtitle: t('premium.plans.subtitle'),
        id: 'premium-plans-title',
        glyph,
        onClose: resetPlans
    });
    plansCtrl.addScreen(buildPlansScreen());
    plansCtrl.open();
}

function buildScreen() {
    const screen = el('div', 'panel-screen premium-screen');

    const hero = el('div', 'premium-hero');
    const crown = el('div', 'premium-crown');
    crown.appendChild(crownIcon());
    hero.appendChild(crown);
    hero.appendChild(el('div', 'premium-hero-title', t('premium.hero_title')));
    hero.appendChild(el('div', 'premium-hero-text', t('premium.hero_text')));
    screen.appendChild(hero);

    const perks = el('div', 'premium-perks');
    perks.appendChild(perkCard(serverIcon, 'premium.server_title', 'premium.server_desc'));
    perks.appendChild(perkCard(aiIcon, 'premium.ai_title', 'premium.ai_desc'));
    perks.appendChild(perkCard(resourcesIcon, 'premium.resources_title', 'premium.resources_desc'));
    perks.appendChild(perkCard(paletteIcon, 'premium.custom_title', 'premium.custom_desc'));
    screen.appendChild(perks);

    screen.appendChild(el('p', 'premium-note', t('premium.note')));

    const actions = el('div', 'premium-actions');
    const buyBtn = el('button', 'premium-buy', t('premium.buy'));
    buyBtn.type = 'button';
    buyBtn.addEventListener('click', openPlans);
    actions.appendChild(buyBtn);
    const closeBtn = el('button', 'premium-close', t('premium.close'));
    closeBtn.type = 'button';
    closeBtn.addEventListener('click', function () {
        if (ctrl) ctrl.close();
    });
    actions.appendChild(closeBtn);
    screen.appendChild(actions);

    return screen;
}

function reset() {
    ctrl = null;
}

export function openPremiumAd() {
    if (ctrl || !document.body) return;

    ctrl = createPanel({
        width: PANEL_WIDTH,
        title: t('premium.title'),
        subtitle: t('premium.subtitle'),
        id: 'premium-title',
        scene: 'premium',
        glyph,
        onClose: reset
    });

    ctrl.addScreen(buildScreen());
    ctrl.open();
}