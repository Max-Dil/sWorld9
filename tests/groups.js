// tests/groups.js

export const groups = {
    all: {
        title: "Все сценарии",
        scenarios: [],
        areas: []
    },
    smoke: {
        title: "Стенд, транспорт, WS-вход, статика",
        scenarios: ["server", "http", "ws"],
        areas: [
            "tests/infra",
            "tests/lib",
            "tests/deploy",
            "tests/package.json",
            "main/main.lua",
            "game/main.lua",
            "main/rest/http/routers/server",
            "main/rest/http/routers/internal",
            "main/services/server",
            "main/services/liders",
            "game/rest/http",
            "game/rest/ws/handlers/handlers.lua",
            "game/rest/ws/handlers/messages/default",
            "game/services/main",
            "game/client",
            "main/client"
        ]
    },
    auth: {
        title: "Регистрация, вход, сессии, почта",
        scenarios: ["auth", "email"],
        areas: [
            "main/rest/http/routers/auth",
            "main/services/email",
            "main/services/captcha",
            "main/services/user/create.lua",
            "main/services/user/verify.lua",
            "main/services/user/session",
            "main/services/user/register_limit.lua",
            "main/services/user/guest_limit.lua",
            "main/services/user/set_email.lua",
            "main/services/user/get_email.lua",
            "main/services/user/constants.lua",
            "main/rest/http/routers/user/endpoints/email_bind_request.lua",
            "main/rest/http/routers/user/endpoints/email_bind_confirm.lua",
            "main/rest/http/routers/user/endpoints/email_get.lua",
            "main/rest/http/routers/user/endpoints/logout.lua"
        ]
    },
    user: {
        title: "Профиль, камера, туториал, вассалы",
        scenarios: ["user", "vassals"],
        areas: [
            "game/services/user",
            "game/services/vassals",
            "game/rest/ws/handlers/messages/user",
            "game/rest/ws/handlers/messages/vassals",
            "main/rest/http/routers/user/endpoints/profile.lua",
            "main/rest/http/routers/user/endpoints/telegram.lua",
            "main/services/user/get_data.lua",
            "main/services/user/get_id.lua",
            "main/services/user/telegram_update.lua",
            "main/services/user/set_flags.lua"
        ]
    },
    grid: {
        title: "Клетки, здания, юниты",
        scenarios: ["grid", "grid_build", "grid_unit"],
        areas: [
            "game/services/grid",
            "game/rest/ws/handlers/messages/grid",
            "game/states/grid",
            "game/states/build",
            "game/states/unit"
        ]
    },
    clans: {
        title: "Кланы и пакты",
        scenarios: ["clans", "pacts"],
        areas: [
            "game/services/clans",
            "game/services/pacts",
            "game/rest/ws/handlers/messages/clans",
            "game/rest/ws/handlers/messages/pacts",
            "game/states/clans",
            "game/states/pacts"
        ]
    },
    social: {
        title: "Чат и почта",
        scenarios: ["chat", "mail"],
        areas: [
            "game/services/chat",
            "game/services/mail",
            "game/rest/ws/handlers/messages/chat",
            "game/rest/ws/handlers/messages/mail"
        ]
    },
    market: {
        title: "Рынок",
        scenarios: ["market"],
        areas: [
            "game/services/market",
            "game/rest/ws/handlers/messages/market"
        ]
    },
    quests: {
        title: "Квесты",
        scenarios: ["quests"],
        areas: [
            "game/services/quests",
            "game/rest/ws/handlers/messages/quests",
            "game/states/quests"
        ]
    },
    tasks: {
        title: "Тик и фоновые задачи",
        scenarios: ["tasks"],
        areas: [
            "game/tasks",
            "game/services/stats",
            "game/states/liders",
            "game/states/resource"
        ]
    },
    admin: {
        title: "Админка game и main",
        scenarios: ["admin", "main_admin"],
        areas: [
            "game/services/user/admin",
            "game/rest/ws/handlers/messages/admin",
            "main/services/admin",
            "main/rest/http/routers/admin",
            "main/services/user/list.lua",
            "main/services/user/remove.lua"
        ]
    },
    ai: {
        title: "AI и боты",
        scenarios: ["quests", "ws", "admin"],
        areas: [
            "game/services/ai",
            "game/services/bots",
            "game/rest/ws/handlers/messages/ai",
            "game/states/ai",
            "game/states/bots"
        ]
    }
};

export const ignoredPrefixes = [
    "docs/",
    ".agents/",
    "captcha/",
    "email/",
    "sound_source/",
    "tests/tmp/",
    "tests/node_modules/"
];

export const ignoredExtensions = [".md", ".log", ".txt"];

export const groupNames = Object.keys(groups);

const isIgnored = (path) => {
    if (ignoredExtensions.some((extension) => path.endsWith(extension))) return true;
    return ignoredPrefixes.some((prefix) => path.startsWith(prefix));
};

const areaMatches = (path, area) => path === area || path.startsWith(area.endsWith("/") ? area : `${area}/`);

export const scenariosWithoutGroup = (scenarioNames) => {
    const assigned = new Set();
    for (const name of groupNames) {
        if (name === "all") continue;
        for (const scenario of groups[name].scenarios) assigned.add(scenario);
    }
    return scenarioNames.filter((name) => !assigned.has(name));
};

export const mapPathsToGroups = (paths, scenarioNames) => {
    const matchedGroups = new Set();
    const matchedScenarios = new Set();
    const unknown = [];
    const knownScenarios = new Set(scenarioNames);
    for (const raw of paths) {
        const path = raw.replaceAll("\\", "/");
        if (isIgnored(path)) continue;
        if (path.startsWith("tests/scenarios/") && path.endsWith(".test.js")) {
            const scenario = path.slice("tests/scenarios/".length, -".test.js".length);
            if (!knownScenarios.has(scenario)) {
                unknown.push(path);
                continue;
            }
            const owners = groupNames.filter((name) => name !== "all" && groups[name].scenarios.includes(scenario));
            if (owners.length === 0) matchedScenarios.add(scenario);
            else owners.forEach((name) => matchedGroups.add(name));
            continue;
        }
        let bestLength = 0;
        let bestGroups = [];
        for (const name of groupNames) {
            if (name === "all") continue;
            for (const area of groups[name].areas) {
                if (!areaMatches(path, area)) continue;
                if (area.length > bestLength) {
                    bestLength = area.length;
                    bestGroups = [name];
                } else if (area.length === bestLength && !bestGroups.includes(name)) {
                    bestGroups.push(name);
                }
            }
        }
        if (bestGroups.length === 0) unknown.push(path);
        else bestGroups.forEach((name) => matchedGroups.add(name));
    }
    return { groups: [...matchedGroups], scenarios: [...matchedScenarios], unknown };
};