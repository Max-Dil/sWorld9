-- game/services/transaction.lua
local sqlite = require("db.sqlite.sqlite")

local in_transaction = false
local transaction = function (name, callback, ...)
    if in_transaction then
        return pcall(callback, ...)
    end

    in_transaction = true
    sqlite:exec('SAVEPOINT "' .. name .. '"')

    local ok, err = pcall(callback, ...)
    if not ok then
        sqlite:exec('ROLLBACK TO SAVEPOINT "' .. name .. '"')
    end
    sqlite:exec('RELEASE SAVEPOINT "' .. name .. '"')
    in_transaction = false

    return ok, err
end

return transaction