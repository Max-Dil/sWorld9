-- game/rest/ws/handlers/messages/admin/bots_meta.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local ai_config_all = require("services.ai.config.all")
local states_models = require("states.ai.models")
local states_provider = require("states.ai.provider")
local bots_config = require("services.bots.config")
local bots_store_count = require("services.bots.store.count")
local bots_store_constants = require("services.bots.store.constants")
local bots_modules = require("services.bots.modules.init")

local bots_meta = function (result, data, ws)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_meta.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local models = {}

    for id, name in pairs(states_models) do
        local info = states_provider[id]

        if info then
            models[#models + 1] = {
                id = id,
                name = name,
                slug = info.model,
                provider = info.provider
            }
        end
    end

    table.sort(models, function (a, b)
        return a.id < b.id
    end)

    local providers = {}
    local count = 0

    for name in pairs(ai_config_all()) do
        if type(name) == "string" then
            count = count + 1
            providers[count] = name
        end
    end

    table.sort(providers)

    result.data = {
        models = models,
        providers = providers,
        modules = bots_modules.display(bots_modules.defaults()),
        max_bots = bots_config.max_bots(),
        max_run_every = bots_store_constants.max_run_every,
        count = bots_store_count()
    }

    logs:write("admin", string.format(
        "[rest/ws/handlers/messages/admin/bots_meta.lua] Администратор user_id: %d запросил метаданные ботов. моделей: %d, провайдеров: %d",
            admin_id, #models, count))
end

return bots_meta