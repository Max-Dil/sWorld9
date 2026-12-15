-- game/db/sqlite/utils/migration.lua
local logs = require("luhtp.logs")

local migration = function (sqlite)
    local run = function (sql)
        local res, err = sqlite:execute(sql)
        if res ~= sqlite.DONE then
            local msg = string.format(
                "[db/sqlite/utils/migration.lua] migration error: code=%s, errmsg=%s, sql=%s",
                    tostring(res), tostring(err or sqlite:errmsg()), tostring(sql))
            print(msg)
            logs:write("error", msg)
            error(msg) -- FATAL ERROR
        end
        return res
    end

    local has_column = function (table_name, column_name)
        local stmt, err = sqlite:prepare("PRAGMA table_info(" .. table_name .. ");")

        if not stmt then
            local msg = string.format(
                "[db/sqlite/utils/migration.lua] не удалось прочитать схему таблицы %s: %s",
                    table_name, tostring(err or sqlite:errmsg()))
            logs:write("error", msg)
            error(msg)
        end

        local found = false

        while true do
            local res = stmt:step()

            if res == sqlite.DONE then
                break
            elseif res ~= sqlite.ROW then
                local msg = string.format(
                    "[db/sqlite/utils/migration.lua] ошибка чтения схемы таблицы %s: %s",
                        table_name, tostring(sqlite:errmsg()))
                logs:write("error", msg)
                error(msg)
            end

            if stmt:get_value(1) == column_name then
                found = true
                break
            end
        end

        stmt:reset()

        return found
    end

    run([[
        CREATE TABLE IF NOT EXISTS users (
            id                        INTEGER PRIMARY KEY NOT NULL, -- сам индекс создаст
            telegram                  TEXT,
            tg_chat_id                BIGINT,
            is_admin                  INTEGER NOT NULL DEFAULT 0,
            is_premium                INTEGER NOT NULL DEFAULT 0,
            premium_until             INTEGER, -- время окончания премиума, NULL если срок не задан
            username                  TEXT,
            is_bot                    INTEGER NOT NULL DEFAULT 0,

            creation_cost             REAL,
            color                     TEXT,

            capital_X                 INTEGER,
            capital_Y                 INTEGER,

            money                     INTEGER,
            limit_money               INTEGER,

            energy                    INTEGER, -- лимит 72

            wood                      INTEGER,
            stone                     INTEGER,
            iron                      INTEGER,
            gold                      INTEGER,
            limit_resources           INTEGER,

            military                  INTEGER,
            limit_military            INTEGER,

            count_cells               INTEGER,
            ideology                  INTEGER, -- номер идеологии

            count_squads              INTEGER NOT NULL DEFAULT 0, -- количество отрядов
            limit_squads              INTEGER NOT NULL DEFAULT 1, -- лимит отрядов, четверть от клеток, минимум 1

            captured_territories      INTEGER NOT NULL DEFAULT 0, -- количество захваченных чужих клеток
            value                     INTEGER NOT NULL DEFAULT 0, -- ценность страны для лидерборда

            count_unit                INTEGER, -- количество пехоты
            count_tank                INTEGER, -- количество танков
            count_artillery           INTEGER, -- количество артиллерий
            count_nuclear_artillery   INTEGER, -- количество ядерных артиллерий

            count_build_capital       INTEGER,
            count_build_logger        INTEGER,
            count_build_quarry        INTEGER,
            count_build_metallurgical INTEGER,
            count_build_gold          INTEGER,
            count_build_bank          INTEGER,
            count_build_warehouse     INTEGER,
            count_build_housing       INTEGER,
            count_build_fortress      INTEGER,
            count_build_barracks      INTEGER,
            count_build_tank          INTEGER,
            count_build_gunner        INTEGER,

            cell_remove_at            INTEGER,

            protect_until             INTEGER, -- до какого времени действует защита новичка

            last_active_at            INTEGER, -- время последнего подключения к игре

            tutorial                  INTEGER NOT NULL DEFAULT 0, -- стадия обучения
            tutorial_step             INTEGER NOT NULL DEFAULT 0 -- шаг внутри стадии обучения
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS cells (
            user_id     INTEGER, -- id игрока
            invader_id  INTEGER, -- id захватчика если есть
            army_id     INTEGER, -- id игрока которому принадлежит армия в клетке

            x           INTEGER,
            y           INTEGER,

            wood        INTEGER, -- дерево
            stone       INTEGER, -- камень
            iron        INTEGER, -- железо
            gold        INTEGER, -- золото

            build_type  INTEGER, -- тип здания
            build_level INTEGER, -- уровень создания

            army_type   INTEGER, -- тип армии
            army_count  REAL,    -- количество юнитов в армии

            build_timer INTEGER,
            unit_timer  INTEGER,

            PRIMARY     KEY (x, y)
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_cells_user_id     ON cells (user_id);")
    run("CREATE INDEX IF NOT EXISTS idx_cells_invader_id  ON cells (invader_id);")
    run("CREATE INDEX IF NOT EXISTS idx_cells_army_id     ON cells (army_id);")
    run("CREATE INDEX IF NOT EXISTS idx_cells_build_timer ON cells (build_timer) WHERE build_timer IS NOT NULL;")
    run("CREATE INDEX IF NOT EXISTS idx_cells_unit_timer  ON cells (unit_timer)  WHERE unit_timer  IS NOT NULL;")
    run("CREATE INDEX IF NOT EXISTS idx_cells_build_mine  ON cells (build_type)  WHERE build_type IS NOT NULL;")

    run([[
        CREATE TABLE IF NOT EXISTS cities (
            x         INTEGER NOT NULL,
            y         INTEGER NOT NULL,
            city_name TEXT    NOT NULL,
            PRIMARY   KEY (x, y)
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS spawn_places (
            x INTEGER NOT NULL,
            y INTEGER NOT NULL,
            PRIMARY KEY (x, y)
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS conversations (
            id          INTEGER PRIMARY KEY AUTOINCREMENT,
            kind        TEXT NOT NULL,
            created_at  INTEGER NOT NULL
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS conversation_members (
            conversation_id INTEGER NOT NULL,
            user_id         INTEGER NOT NULL,
            unread          INTEGER NOT NULL DEFAULT 0,
            last_read_at    INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (conversation_id, user_id)
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_conv_members_user ON conversation_members (user_id);")

    run([[
        CREATE TABLE IF NOT EXISTS messages (
            id              INTEGER PRIMARY KEY AUTOINCREMENT,
            conversation_id INTEGER NOT NULL,
            sender_id       INTEGER,
            from_name       TEXT,
            kind            TEXT NOT NULL,
            subject         TEXT,
            body            TEXT,
            data            TEXT,
            created_at      INTEGER NOT NULL,
            expires_at      INTEGER NOT NULL
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_messages_conv    ON messages (conversation_id, id);")
    run("CREATE INDEX IF NOT EXISTS idx_messages_expires ON messages (expires_at);")

    run([[
        CREATE TABLE IF NOT EXISTS chat_messages (
            id         INTEGER PRIMARY KEY AUTOINCREMENT,
            sender_id  INTEGER,
            message    TEXT NOT NULL,
            type       TEXT NOT NULL,
            created_at INTEGER NOT NULL
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_chat_messages_created ON chat_messages (created_at);")
    run("CREATE INDEX IF NOT EXISTS idx_chat_messages_sender ON chat_messages (sender_id, id);")

    run([[
        CREATE TABLE IF NOT EXISTS chat_restrictions (
            user_id    INTEGER PRIMARY KEY,
            kind       TEXT NOT NULL,
            until      INTEGER NOT NULL,
            admin_id   INTEGER NOT NULL,
            created_at INTEGER NOT NULL
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_chat_restrictions_until ON chat_restrictions (until);")

    run([[
        CREATE TABLE IF NOT EXISTS user_stats (
            id            INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id       INTEGER NOT NULL,
            day           INTEGER NOT NULL,
            count_cells   INTEGER NOT NULL,
            money         INTEGER NOT NULL,
            wealth        INTEGER NOT NULL,
            military      INTEGER NOT NULL,
            created_at    INTEGER NOT NULL,
            UNIQUE (user_id, day)
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_user_stats_user ON user_stats (user_id, day DESC);")

    run([[
        CREATE TABLE IF NOT EXISTS vassal_taxes (
            lord_id   INTEGER NOT NULL,
            vassal_id INTEGER NOT NULL,
            tax       INTEGER NOT NULL,
            PRIMARY   KEY (lord_id, vassal_id)
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS market_lots (
            id          INTEGER PRIMARY KEY AUTOINCREMENT,
            seller_id   INTEGER NOT NULL,
            resource_id INTEGER NOT NULL,
            price       INTEGER NOT NULL,
            amount      INTEGER NOT NULL,
            created_at  INTEGER NOT NULL,
            UNIQUE (seller_id, resource_id, price)
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_market_lots_resource ON market_lots (resource_id, price, amount);")
    run("CREATE INDEX IF NOT EXISTS idx_market_lots_seller   ON market_lots (seller_id);")

    run([[
        CREATE TABLE IF NOT EXISTS pact_requests (
            id              INTEGER PRIMARY KEY AUTOINCREMENT,
            sender_id       INTEGER NOT NULL,
            target_id       INTEGER NOT NULL,
            days            INTEGER NOT NULL,
            status          TEXT NOT NULL DEFAULT 'pending',
            created_at      INTEGER NOT NULL,
            expires_at      INTEGER NOT NULL,
            accepted_at     INTEGER,
            pact_expires_at INTEGER
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_pact_requests_sender ON pact_requests (sender_id, id);")
    run("CREATE INDEX IF NOT EXISTS idx_pact_requests_target ON pact_requests (target_id, id);")
    run("CREATE INDEX IF NOT EXISTS idx_pact_requests_expires ON pact_requests (expires_at);")
    run("CREATE INDEX IF NOT EXISTS idx_pact_requests_pact ON pact_requests (pact_expires_at) WHERE pact_expires_at IS NOT NULL;")

    run([[
        CREATE TABLE IF NOT EXISTS clans (
            id                   INTEGER PRIMARY KEY AUTOINCREMENT,
            name                 TEXT NOT NULL UNIQUE COLLATE NOCASE,
            leader_id            INTEGER NOT NULL,
            color                TEXT NOT NULL,
            bank                 INTEGER NOT NULL DEFAULT 0,
            private              INTEGER NOT NULL DEFAULT 0,
            chat_conversation_id INTEGER NOT NULL,
            created_at           INTEGER NOT NULL
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS clan_members (
            clan_id      INTEGER NOT NULL,
            user_id      INTEGER NOT NULL,
            role         TEXT NOT NULL DEFAULT 'member',
            contribution INTEGER NOT NULL DEFAULT 0,
            joined_at    INTEGER NOT NULL,
            PRIMARY KEY (clan_id, user_id)
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_clan_members_user ON clan_members (user_id);")

    run([[
        CREATE TABLE IF NOT EXISTS clan_quests (
            clan_id   INTEGER NOT NULL,
            quest_key TEXT NOT NULL,
            level     INTEGER NOT NULL DEFAULT 0,
            progress  REAL NOT NULL DEFAULT 0,
            PRIMARY KEY (clan_id, quest_key)
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS clan_bans (
            clan_id   INTEGER NOT NULL,
            user_id   INTEGER NOT NULL,
            kicker_id INTEGER NOT NULL,
            banned_at INTEGER NOT NULL,
            PRIMARY KEY (clan_id, user_id)
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_clan_bans_user ON clan_bans (user_id);")

    run([[
        CREATE TABLE IF NOT EXISTS clan_invites (
            id         INTEGER PRIMARY KEY AUTOINCREMENT,
            clan_id    INTEGER NOT NULL,
            token      TEXT NOT NULL UNIQUE,
            creator_id INTEGER NOT NULL,
            created_at INTEGER NOT NULL,
            expires_at INTEGER NOT NULL
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_clan_invites_clan   ON clan_invites (clan_id, id);")
    run("CREATE INDEX IF NOT EXISTS idx_clan_invites_expires ON clan_invites (expires_at);")

    run([[
        CREATE TABLE IF NOT EXISTS ai_conversations (
            conversation_id  INTEGER PRIMARY KEY NOT NULL,
            user_id          INTEGER NOT NULL,
            model_id         INTEGER NOT NULL,
            include_userdata INTEGER NOT NULL DEFAULT 1,
            spent            INTEGER NOT NULL DEFAULT 0,
            created_at       INTEGER NOT NULL
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_ai_conversations_user ON ai_conversations (user_id);")

    run([[
        CREATE TABLE IF NOT EXISTS ai_usage (
            user_id  INTEGER NOT NULL,
            day      INTEGER NOT NULL,
            bytes    INTEGER NOT NULL DEFAULT 0,
            spent    INTEGER NOT NULL DEFAULT 0,
            requests INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (user_id, day)
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS ai_usage_ip (
            ip    TEXT    NOT NULL,
            day   INTEGER NOT NULL,
            bytes INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (ip, day)
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS user_quest_state (
            user_id    INTEGER PRIMARY KEY NOT NULL,
            daily_day  INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS user_quests (
            id         INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id    INTEGER NOT NULL,
            quest_key  TEXT NOT NULL,
            level      INTEGER NOT NULL,
            progress   REAL NOT NULL DEFAULT 0,
            target     INTEGER NOT NULL,
            done       INTEGER NOT NULL DEFAULT 0,
            notified   INTEGER NOT NULL DEFAULT 0,
            is_daily   INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_user_quests_user ON user_quests (user_id, is_daily);")

    run([[
        CREATE TABLE IF NOT EXISTS user_quests_used (
            user_id   INTEGER NOT NULL,
            quest_key TEXT NOT NULL,
            level     INTEGER NOT NULL,
            PRIMARY KEY (user_id, quest_key, level)
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS user_quests_once (
            user_id   INTEGER NOT NULL,
            quest_key TEXT NOT NULL,
            PRIMARY KEY (user_id, quest_key)
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS bots (
            id             INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id        INTEGER NOT NULL UNIQUE,
            enabled        INTEGER NOT NULL DEFAULT 1,
            model_slug     TEXT NOT NULL,
            model_provider TEXT,
            thinking       TEXT NOT NULL DEFAULT '',
            run_every      INTEGER NOT NULL DEFAULT 1,
            notes          TEXT NOT NULL DEFAULT '',
            last_turn      TEXT,
            last_tick_at   INTEGER,
            last_status    TEXT,
            last_error     TEXT,
            chat_seen_id   INTEGER NOT NULL DEFAULT 0,
            modules        TEXT NOT NULL DEFAULT '',
            created_at     INTEGER NOT NULL
        );
    ]])

    if not has_column("bots", "run_every") then
        run("ALTER TABLE bots ADD COLUMN run_every INTEGER NOT NULL DEFAULT 1;")
        logs:write("info", "[db/sqlite/utils/migration.lua] Добавлена колонка bots.run_every")
    end

    run([[
        CREATE TABLE IF NOT EXISTS bot_logs (
            id         INTEGER PRIMARY KEY AUTOINCREMENT,
            bot_id     INTEGER NOT NULL,
            tick_at    INTEGER NOT NULL,
            stage      INTEGER NOT NULL,
            level      TEXT NOT NULL,
            text       TEXT NOT NULL,
            created_at INTEGER NOT NULL
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_bot_logs_bot ON bot_logs (bot_id, id);")

    run([[
        CREATE TABLE IF NOT EXISTS bot_state (
            bot_id     INTEGER PRIMARY KEY,
            tick_at    INTEGER NOT NULL,
            next_stage INTEGER NOT NULL,
            data       TEXT NOT NULL,
            created_at INTEGER NOT NULL
        );
    ]])

    run([[
        CREATE TABLE IF NOT EXISTS studio_scenarios (
            id          INTEGER PRIMARY KEY AUTOINCREMENT,
            name        TEXT    NOT NULL,
            description TEXT    NOT NULL DEFAULT '',
            code        TEXT    NOT NULL,
            compiled    TEXT,
            compiled_at INTEGER,
            created_by  INTEGER NOT NULL,
            created_at  INTEGER NOT NULL,
            updated_at  INTEGER NOT NULL
        );
    ]])
    run("CREATE INDEX IF NOT EXISTS idx_studio_scenarios_updated ON studio_scenarios (updated_at DESC);")

    run([[
        CREATE TABLE IF NOT EXISTS studio_audio (
            scenario_id INTEGER PRIMARY KEY,
            music       TEXT,
            manifest    TEXT,
            built_at    INTEGER,
            updated_at  INTEGER NOT NULL
        );
    ]])

    return true
end

return migration