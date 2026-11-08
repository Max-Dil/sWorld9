-- services/transaction.lua
local db = require("db.init")

local in_transaction = false
local transaction = function (name, callback, ...)
    if in_transaction then
        return pcall(callback, ...)
    end

    in_transaction = true
    db:exec('SAVEPOINT "' .. name .. '"')

    local ok, err = pcall(callback, ...)
    if not ok then
        db:exec('ROLLBACK TO SAVEPOINT "' .. name .. '"')
    end
    db:exec('RELEASE SAVEPOINT "' .. name .. '"')
    in_transaction = false

    return ok, err
end

return transaction