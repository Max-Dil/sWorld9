-- main/db/postgres/postgres.lua
local psql = require("luhtp.psql")
local config = require("libs.config")
local logs = require("luhtp.logs")
local migration = require("db.postgres.utils.migration")

local not_connected = function ()
    logs:write("error", "db.postgres_not_connected")
    return nil, "db.postgres_not_connected"
end

local build_options = function ()
    local opts = {}
    opts.host = config.get("POSTGRES_HOST")
    opts.port = config.get_number("POSTGRES_PORT")
    opts.dbname = config.get("POSTGRES_DB")
    opts.user = config.get("POSTGRES_USER")
    opts.password = config.get("POSTGRES_PASSWORD")
    opts.sslmode = config.get("POSTGRES_SSLMODE")
    opts.connect_timeout = config.get_number("POSTGRES_CONNECT_TIMEOUT")
    opts.max_conns = config.get_number("POSTGRES_MAX_CONNS")
    return opts
end

local init = function (self)
    if self.pool then
        return true
    end

    local conf = build_options()
    local pool, err = psql.pool(conf)
    if not pool then
        logs:write("error",
            string.format("[main/db/postgres/postgres.lua] Error create postgres pool. error: %s, host: %s, port: %s, dbname: %s, user: %s, max_conns: %s",
                tostring(err), tostring(conf.host), tostring(conf.port), tostring(conf.dbname), tostring(conf.user), tostring(conf.max_conns)))
        return nil, err
    end

    self.pool= pool

    return migration(self)
end

local query = function (self, sql, ...)
    if not self.pool then
        return not_connected()
    end

    local rows, a, b = self.pool:query(sql, ...)
    if not rows then
        logs:write("error",
            string.format("[main/db/postgres/postgres.lua] query failed. error: %s, sqlstate: %s, sql: %s",
                tostring(a), tostring(b), tostring(sql)))
        return nil, a, b
    end

    return rows, a
end

local query_one = function (self, sql, ...)
    local rows, err, state = self:query(sql, ...)
    if not rows then
        return nil, err, state
    end

    return rows[1]
end

local prepare = function (self, name, sql)
    if not self.pool then
        return not_connected()
    end

    local ok, err = self.pool:prepare(name, sql)
    if not ok then
        logs:write("error",
            string.format("[main/db/postgres/postgres.lua] prepare failed. name: %s, error: %s",
                tostring(name), tostring(err)))
        return nil, err
    end

    return true
end

local execute = function (self, name, ...)
    if not self.pool then
        return not_connected()
    end

    local rows, a, b = self.pool:execute(name, ...)
    if not rows then
        logs:write("error",
            string.format("[main/db/postgres/postgres.lua] execute failed. name: %s, error: %s, sqlstate: %s",
                tostring(name), tostring(a), tostring(b)))
        return nil, a, b
    end

    return rows, a
end

local acquire = function (self)
    if not self.pool then
        return not_connected()
    end

    local conn, err = self.pool:acquire()
    if not conn then
        logs:write("error",
            string.format("[main/db/postgres/postgres.lua] acquire failed. error: %s",
                tostring(err)))
        return nil, err
    end

    return conn
end

local transaction = function (self, fn)
    if not self.pool then
        return not_connected()
    end

    local conn, err = self.pool:acquire()
    if not conn then
        logs:write("error",
            string.format("[main/db/postgres/postgres.lua] transaction: acquire failed. error: %s",
                tostring(err)))
        return nil, err
    end

    local ok, berr, bstate = conn:query("BEGIN")
    if not ok then
        logs:write("error",
            string.format("[main/db/postgres/postgres.lua] transaction: BEGIN failed. error: %s, sqlstate: %s",
                tostring(berr), tostring(bstate)))
        conn:release()
        return nil, berr, bstate
    end

    local pok, res, ferr, fstate = pcall(fn, conn)
    if not pok then
        logs:write("error",
            string.format("[main/db/postgres/postgres.lua] transaction: exception in fn. error: %s", tostring(res)))
        conn:query("ROLLBACK")
        conn:release()
        return nil, tostring(res)
    end

    if not res then
        conn:query("ROLLBACK")
        conn:release()
        return nil, ferr or "transaction aborted", fstate
    end

    local cok, cerr, cstate = conn:query("COMMIT")
    if not cok then
        logs:write("error",
            string.format("[main/db/postgres/postgres.lua] transaction: COMMIT failed. error: %s, sqlstate: %s",
                tostring(cerr), tostring(cstate)))
        conn:query("ROLLBACK")
        conn:release()
        return nil, cerr, cstate
    end

    conn:release()
    return res
end

local ping = function (self)
    local rows, err, state = self:query("SELECT 1 AS ok")
    if not rows then
        return nil, err, state
    end

    return true
end

local close = function (self)
    if self.pool then
        self.pool:close()
        self.pool = nil
    end

    return true
end

local exports = {}

exports.init = init
exports.query = query
exports.query_one = query_one
exports.prepare = prepare
exports.execute = execute
exports.acquire = acquire
exports.transaction = transaction
exports.ping = ping
exports.close = close

return exports