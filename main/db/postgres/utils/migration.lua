-- main/db/postgres/utils/migration.lua
local migration = function (postgres)
    local ok, err, state = postgres:query([[
        CREATE TABLE IF NOT EXISTS users (
            id            BIGINT      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            username      TEXT        NOT NULL UNIQUE,
            password_hash TEXT        NOT NULL,
            salt          TEXT        NOT NULL,
            telegram      TEXT,
            email         TEXT,
            tg_chat_id    BIGINT,
            is_premium    BOOLEAN     NOT NULL DEFAULT FALSE,
            premium_until TIMESTAMPTZ,
            is_admin      BOOLEAN     NOT NULL DEFAULT FALSE,
            last_login    TIMESTAMPTZ,
            created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
        )
    ]])
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("ALTER TABLE users ADD COLUMN IF NOT EXISTS birth_date DATE")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("ALTER TABLE users ADD COLUMN IF NOT EXISTS consent_policy_version TEXT")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("ALTER TABLE users ADD COLUMN IF NOT EXISTS consent_at TIMESTAMPTZ")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query(
        "ALTER TABLE users ADD COLUMN IF NOT EXISTS consent_captcha_telemetry BOOLEAN NOT NULL DEFAULT FALSE")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_users_created_at ON users (created_at)")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_users_premium_until ON users (premium_until) WHERE premium_until IS NOT NULL")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_users_telegram ON users (telegram) WHERE telegram IS NOT NULL")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_users_tg_chat_id ON users (tg_chat_id) WHERE tg_chat_id IS NOT NULL")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email_unique ON users (lower(email)) WHERE email IS NOT NULL")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_users_last_login ON users (last_login) WHERE last_login IS NOT NULL")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query([[
        CREATE TABLE IF NOT EXISTS servers (
            id          BIGINT      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            mode        TEXT        NOT NULL,
            name        TEXT        NOT NULL,
            domain      TEXT,
            host        TEXT        NOT NULL,
            port        INTEGER     NOT NULL,
            max_players INTEGER     NOT NULL DEFAULT 5000,
            is_premium  BOOLEAN     NOT NULL DEFAULT FALSE,
            created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
            CONSTRAINT servers_mode_check CHECK (mode IN ('local', 'public'))
        )
    ]])
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_servers_mode ON servers (mode)")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE UNIQUE INDEX IF NOT EXISTS idx_servers_domain_unique ON servers (domain) WHERE domain IS NOT NULL AND domain <> ''")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query([[
        CREATE TABLE IF NOT EXISTS player_servers (
            player_id             BIGINT      NOT NULL,
            server_id             BIGINT      NOT NULL,
            value                 BIGINT      NOT NULL DEFAULT 0,
            captured_territories  INTEGER     NOT NULL DEFAULT 0,
            updated_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
            PRIMARY KEY (player_id, server_id)
        )
    ]])
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_player_servers_server_value ON player_servers (server_id, value DESC)")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_player_servers_server_updated ON player_servers (server_id, updated_at)")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query([[
        CREATE TABLE IF NOT EXISTS consents (
            id             BIGINT      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            user_id        BIGINT,
            policy_version TEXT        NOT NULL,
            kind           TEXT        NOT NULL,
            accepted       BOOLEAN     NOT NULL DEFAULT TRUE,
            accepted_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
            ip             TEXT,
            user_agent     TEXT,
            channel        TEXT        NOT NULL DEFAULT 'web'
        )
    ]])
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_consents_user_kind ON consents (user_id, kind, accepted_at DESC)")
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_consents_accepted_at ON consents (accepted_at)")
    if not ok then
        return nil, err, state
    end

    return true
end

return migration