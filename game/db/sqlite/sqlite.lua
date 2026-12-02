-- game/db/sqlite/sqlite.lua
local config = require("libs.config")
local luhtp = require("luhtp.init")
local lsqlite3 = require("lsqlite3")
local logs = require("luhtp.logs")
local migration = require("db.sqlite.utils.migration")

local errmsg = function (self)
    return self.db:errmsg() or "unknown error"
end

local prepare = function (self, sql)
    if not self.db then
        luhtp.sleep(1)
        error("database is not open", 2)
    end
    local stmt = self.prepared[sql]
    if stmt then
        stmt:reset()
        return stmt
    end
    stmt = self.db:prepare(sql)
    if not stmt then
        return stmt, errmsg(self)
    end
    self.prepared[sql] = stmt
    return stmt
end

local exec = function (self, sql)
    local stmt, err = prepare(self, sql)
    if not stmt then
        return stmt, err
    end
    return stmt:step()
end

local execute = function (self, sql, ...)
    local stmt, err = prepare(self, sql)
    if not stmt then
        return stmt, err
    end
    stmt:bind_values(...)
    return stmt:step()
end

local changes = function (self)
    return self.db:changes()
end

local init = function (self)
    self.prepared = {}
    self.save_timer = 0

    self.NOLFS = 22
    self.FORMAT = 24
    self.NOTADB = 26
    self.ROW = 100
    self.DONE = 101
    self.INTEGER = 1
    self.FLOAT = 2
    self.DROP_VTABLE = 30
    self.FUNCTION = 31
    self.SAVEPOINT = 32
    self.OPEN_READONLY = 1
    self.OPEN_READWRITE = 2
    self.OPEN_CREATE = 4
    self.OPEN_URI = 64
    self.OPEN_MEMORY = 128
    self.OPEN_NOMUTEX = 32768
    self.OPEN_FULLMUTEX = 65536
    self.OPEN_SHAREDCACHE = 131072
    self.OPEN_PRIVATECACHE = 262144
    self.CREATE_VTABLE = 29
    self.ANALYZE = 28
    self.REINDEX = 27
    self.ALTER_TABLE = 26
    self.DETACH = 25
    self.ATTACH = 24
    self.UPDATE = 23
    self.MISUSE = 21
    self.MISMATCH = 20
    self.CONSTRAINT = 19
    self.TOOBIG = 18
    self.SCHEMA = 17
    self.EMPTY = 16
    self.PROTOCOL = 15
    self.CANTOPEN = 14
    self.FULL = 13
    self.NOTFOUND = 12
    self.CORRUPT = 11
    self.IOERR = 10
    self.INTERRUPT = 9
    self.READONLY = 8
    self.NOMEM = 7
    self.LOCKED = 6
    self.BUSY = 5
    self.ABORT = 4
    self.PERM = 3
    self.INTERNAL = 2
    self.ERROR = 1
    self.OK = 0
    self.TRANSACTION = 22
    self.RANGE = 25
    self.TEXT = 3
    self.BLOB = 4
    self.NULL = 5
    self.CREATE_INDEX = 1
    self.CREATE_TABLE = 2
    self.CREATE_TEMP_INDEX = 3
    self.CREATE_TEMP_TABLE = 4
    self.CREATE_TEMP_TRIGGER = 5
    self.CREATE_TEMP_VIEW = 6
    self.CREATE_TRIGGER = 7
    self.CREATE_VIEW = 8
    self.DELETE = 9
    self.DROP_INDEX = 10
    self.DROP_TABLE = 11
    self.DROP_TEMP_INDEX = 12
    self.DROP_TEMP_TABLE = 13
    self.DROP_TEMP_TRIGGER = 14
    self.DROP_TEMP_VIEW = 15
    self.DROP_TRIGGER = 16
    self.DROP_VIEW = 17
    self.INSERT = 18
    self.PRAGMA = 19
    self.READ = 20
    self.SELECT = 21

    local db_path = config.get("SQLITE_DB_PATH")
    logs:write("info",
        string.format("[db/sqlite/sqlite.lua] sqlite open database: %s",
            tostring(db_path)))

    local db, err = lsqlite3.open(db_path)

    if not db then
        logs:write("error",
            string.format("[db/sqlite/sqlite.lua] sqlite open error: %s",
                tostring(err)))
        error(err) -- FATAL ERROR
    end

    self.db = db

    do
        local defaults = {
            journal_mode  = "WAL",
            synchronous   = "NORMAL",
            cache_size    = "-200000",
            temp_store    = "MEMORY",
            busy_timeout  = "10000",
            mmap_size     = "26214400",
            foreign_keys  = "ON",
            auto_vacuum   = "INCREMENTAL",
        }

        local function get_str(name, default)
            local v = config.get(name)
            if v == nil or v == "" then return default end
            return v
        end

        local function get_num(name, default)
            local v = config.get_number(name)
            if v == nil then return default end
            return tostring(math.floor(v))
        end

        local function get_onoff(name, default)
            local v = config.get_bool(name)
            if v == nil then return default end
            return v and "ON" or "OFF"
        end

        local settings = {
            "PRAGMA journal_mode=" .. get_str("SQLITE_PRAGMA_JOURNAL_MODE", defaults.journal_mode) .. ";",
            "PRAGMA synchronous=" .. get_str("SQLITE_PRAGMA_SYNCHRONOUS", defaults.synchronous) .. ";",
            "PRAGMA cache_size=" .. get_num("SQLITE_PRAGMA_CACHE_SIZE", defaults.cache_size) .. ";",
            "PRAGMA temp_store=" .. get_str("SQLITE_PRAGMA_TEMP_STORE", defaults.temp_store) .. ";",
            "PRAGMA busy_timeout=" .. get_num("SQLITE_PRAGMA_BUSY_TIMEOUT", defaults.busy_timeout) .. ";",
            "PRAGMA mmap_size=" .. get_num("SQLITE_PRAGMA_MMAP_SIZE", defaults.mmap_size) .. ";",
            "PRAGMA foreign_keys=" .. get_onoff("SQLITE_PRAGMA_FOREIGN_KEYS", true) .. ";",
            "PRAGMA auto_vacuum=" .. get_str("SQLITE_PRAGMA_AUTO_VACUUM", defaults.auto_vacuum) .. ";",
        }

        for i = 1, #settings do
            local setting = settings[i]
            local res = db:execute(setting)
            logs:write("info",
                string.format("[db/sqlite/sqlite.lua] sqlite setting appled: %s, code: %d",
                    tostring(setting), tonumber(res)))
        end
    end

    self.optimize = config.get_bool("SQLITE_PRAGMA_OPTIMIZE")
    if self.optimize == nil then
        self.optimize = true
    end

    migration(self)

    exec(self, "BEGIN;")

    local save_time_ms = (config.get_number("SQLITE_SAVE_TIME") or 3) * 1000
    luhtp.spawn(function ()
        while self.db do
            luhtp.sleep(save_time_ms)
            exec(self, "COMMIT;")
            exec(self, "BEGIN;")
        end
    end)
end

local close = function (self)
    pcall(exec, self, "COMMIT;")
    if self.optimize then
        local ok, res = pcall(exec, self, "PRAGMA optimize;")
        logs:write("info",
            string.format("[db/sqlite/sqlite.lua] sqlite optimize applied, code: %d, ok: %s",
                tonumber(res) or -1, tostring(ok)))
    end
    if self.prepared then
        for _, stmt in pairs(self.prepared) do
            stmt:finalize()
        end
    end
    table.clear(self.prepared)
    if self.db then
        self.db:close()
        self.db = nil
    end
end

local exports = {}

exports.init = init
exports.close = close
exports.prepare = prepare
exports.execute = execute
exports.exec = exec
exports.errmsg = errmsg
exports.changes = changes

return exports