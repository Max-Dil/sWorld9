-- game/services/quests/grant/eligible.lua
local logs = require("luhtp.logs")
local read_clan = require("services.quests.grant.read_clan")
local read_captured = require("services.quests.grant.read_captured")

local eligible = function (user_id, ctx, condition)
    if condition == nil then
        return true
    end

    if condition == "in_clan" or condition == "not_in_clan" then
        if ctx.clan == nil then
            ctx.clan = read_clan(user_id)
        end

        if ctx.clan == nil then
            return false
        end

        if condition == "in_clan" then
            return ctx.clan == 1
        end

        return ctx.clan == 0
    end

    if condition == "has_captured" then
        if ctx.captured == nil then
            ctx.captured = read_captured(user_id)
        end

        return ctx.captured == 1
    end

    logs:write("warning", string.format(
        "[services/quests/grant/eligible.lua] Неизвестное условие квеста. user_id: %d, condition: %s",
            user_id, tostring(condition)))

    return false
end

return eligible