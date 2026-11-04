-- main/db/postgres/migration.lua
local migration = function (postgres)
    local ok, err, state = postgres:query([[
        CREATE TABLE IF NOT EXISTS users (
            id            BIGINT      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            username      TEXT        NOT NULL UNIQUE,
            password_hash TEXT        NOT NULL,
            salt          TEXT        NOT NULL,
            telegram      TEXT,
            tg_chat_id    BIGINT,
            is_premium    BOOLEAN     NOT NULL DEFAULT FALSE,
            created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
        )
    ]])
    if not ok then
        return nil, err, state
    end

    ok, err, state = postgres:query("CREATE INDEX IF NOT EXISTS idx_users_created_at ON users (created_at)")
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

    return true
end

return migration