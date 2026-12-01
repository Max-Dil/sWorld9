-- game/services/bots/modules/init.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")

local global_chat = require("services.bots.modules.global_chat")
local private_chats = require("services.bots.modules.private_chats")
local clans = require("services.bots.modules.clans")
local clan_chat = require("services.bots.modules.clan_chat")
local pacts = require("services.bots.modules.pacts")
local market = require("services.bots.modules.market")
local quick_sell = require("services.bots.modules.quick_sell")
local trade = require("services.bots.modules.trade")
local good = require("services.bots.modules.good")

local MAX_STATE = 4000
local MAX_ID = 40
local MAX_TOOLS = 64

local registered = {
    global_chat,
    private_chats,
    clans,
    clan_chat,
    pacts,
    market,
    quick_sell,
    trade,
    good
}

local modules = {}
local order = {}

local valid_id = function (id)
    return type(id) == "string" and id ~= "" and #id <= MAX_ID
        and id:match("^[%a_][%w_]*$") ~= nil
end

local register = function (module)
    if type(module) ~= "table" or not valid_id(module.id) then
        logs:write("error", string.format(
            "[services/bots/modules/init.lua] Некорректный модуль бота пропущен. id: %s",
                tostring(type(module) == "table" and module.id or nil)))
        return
    end

    if modules[module.id] then
        logs:write("error", string.format(
            "[services/bots/modules/init.lua] Модуль бота уже зарегистрирован. id: %s",
                tostring(module.id)))
        return
    end

    if type(module.tools) ~= "table" or #module.tools == 0 then
        logs:write("error", string.format(
            "[services/bots/modules/init.lua] У модуля бота нет инструментов. id: %s",
                tostring(module.id)))
        return
    end

    local tools = {}

    for i = 1, math.min(#module.tools, MAX_TOOLS) do
        local tool = module.tools[i]

        if type(tool) ~= "table" or not valid_id(tool.id) then
            logs:write("error", string.format(
                "[services/bots/modules/init.lua] Некорректный инструмент модуля. модуль: %s, id: %s",
                    tostring(module.id), tostring(type(tool) == "table" and tool.id or nil)))
        else
            tools[#tools + 1] = {
                id = tool.id,
                title = tool.title,
                actions = type(tool.actions) == "table" and tool.actions or nil,
                handler = type(tool.handler) == "function" and tool.handler or nil,
                default = tool.default ~= false,
                prompt = type(tool.prompt) == "string" and tool.prompt or nil
            }
        end
    end

    if #tools == 0 then
        logs:write("error", string.format(
            "[services/bots/modules/init.lua] Все инструменты модуля некорректны. id: %s",
                tostring(module.id)))
        return
    end

    modules[module.id] = {
        id = module.id,
        title = module.title,
        desc = module.desc,
        default = module.default ~= false,
        prompt = type(module.prompt) == "string" and module.prompt or nil,
        tools = tools
    }

    order[#order + 1] = module.id
end

for i = 1, #registered do
    register(registered[i])
end

local get = function (module_id)
    return modules[module_id]
end

local list = function ()
    return order
end

local defaults = function ()
    local state = {}

    for i = 1, #order do
        local module = modules[order[i]]
        local tools = {}

        for j = 1, #module.tools do
            tools[module.tools[j].id] = module.tools[j].default
        end

        state[module.id] = {
            on = module.default,
            tools = tools
        }
    end

    return state
end

local tool_ids = function (module)
    local ids = {}

    for i = 1, #module.tools do
        ids[#ids + 1] = module.tools[i].id
    end

    return ids
end

local sanitize_state = function (state)
    local clean = {}

    for i = 1, #order do
        local module = modules[order[i]]
        local ids = tool_ids(module)
        local on = module.default
        local tools_raw = {}

        if type(state) == "table" and type(state[module.id]) == "table" then
            on = state[module.id].on ~= false

            local raw = state[module.id].tools

            if type(raw) == "table" then
                for j = 1, #ids do
                    if raw[ids[j]] ~= nil then
                        tools_raw[ids[j]] = raw[ids[j]] == true
                    end
                end
            end
        end

        local tools = {}

        for j = 1, #module.tools do
            local tool = module.tools[j]
            local value = tools_raw[tool.id]

            if value == nil then
                value = tool.default
            end

            tools[tool.id] = value
        end

        clean[module.id] = {
            on = on,
            tools = tools
        }
    end

    return clean
end

local encode = function (state)
    local clean = sanitize_state(state)

    local ok, encoded = pcall(cjson.encode, clean)

    if not ok or type(encoded) ~= "string" then
        logs:write("error", string.format(
            "[services/bots/modules/init.lua] Не удалось закодировать состояние модулей. ошибка: %s",
                tostring(encoded)))
        return ""
    end

    if #encoded > MAX_STATE then
        logs:write("warning", string.format(
            "[services/bots/modules/init.lua] Состояние модулей слишком большое. размер: %d",
                #encoded))
    end

    return encoded
end

local decode = function (raw)
    if type(raw) ~= "string" or raw == "" then
        return sanitize_state(nil)
    end

    if #raw > MAX_STATE then
        logs:write("warning", string.format(
            "[services/bots/modules/init.lua] Состояние модулей обрезано. размер: %d",
                #raw))
        raw = raw:sub(1, MAX_STATE)
    end

    local ok, state = pcall(cjson.decode, raw)

    if not ok or type(state) ~= "table" then
        logs:write("warning", string.format(
            "[services/bots/modules/init.lua] Состояние модулей не декодируется. ошибка: %s",
                tostring(state)))
        return sanitize_state(nil)
    end

    return sanitize_state(state)
end

local enabled = function (state, module_id)
    if type(state) ~= "table" then
        return false
    end

    local module = modules[module_id]

    if not module then
        return false
    end

    local entry = state[module_id]

    if type(entry) ~= "table" then
        return module.default
    end

    return entry.on ~= false
end

local tool_value = function (state, module_id, tool_id)
    local module = modules[module_id]

    if not module then
        return false
    end

    for i = 1, #module.tools do
        local tool = module.tools[i]

        if tool.id == tool_id then
            local entry = state[module_id]

            if type(entry) ~= "table" or type(entry.tools) ~= "table"
                or entry.tools[tool_id] == nil then
                return tool.default
            end

            return entry.tools[tool_id] == true
        end
    end

    return false
end

local tool_enabled = function (state, module_id, tool_id)
    if not enabled(state, module_id) then
        return false
    end

    return tool_value(state, module_id, tool_id)
end

local action_allowed = function (state, act)
    if type(act) ~= "string" or type(state) ~= "table" then
        return false
    end

    for i = 1, #order do
        local module = modules[order[i]]

        if enabled(state, module.id) then
            for j = 1, #module.tools do
                local tool = module.tools[j]

                if tool.actions and tool_enabled(state, module.id, tool.id) then
                    for k = 1, #tool.actions do
                        if tool.actions[k] == act then
                            return true
                        end
                    end
                end
            end
        end
    end

    return false
end

local action_handler = function (state, act)
    if type(act) ~= "string" or type(state) ~= "table" then
        return nil
    end

    for i = 1, #order do
        local module = modules[order[i]]

        if enabled(state, module.id) then
            for j = 1, #module.tools do
                local tool = module.tools[j]

                if tool.actions and tool.handler and tool_enabled(state, module.id, tool.id) then
                    for k = 1, #tool.actions do
                        if tool.actions[k] == act then
                            return tool.handler
                        end
                    end
                end
            end
        end
    end

    return nil
end

local prompt = function (state)
    local parts = {}

    for i = 1, #order do
        local module = modules[order[i]]

        if enabled(state, module.id) then
            if module.prompt then
                parts[#parts + 1] = module.prompt
            end

            for j = 1, #module.tools do
                local tool = module.tools[j]

                if tool.prompt and tool_enabled(state, module.id, tool.id) then
                    parts[#parts + 1] = tool.prompt
                end
            end
        end
    end

    if #parts == 0 then
        return ""
    end

    return table.concat(parts, " ")
end

local display = function (state)
    local out = {}

    for i = 1, #order do
        local module = modules[order[i]]
        local tools = {}

        for j = 1, #module.tools do
            local tool = module.tools[j]

            tools[#tools + 1] = {
                id = tool.id,
                title = tool.title,
                on = tool_enabled(state, module.id, tool.id),
                value = tool_value(state, module.id, tool.id)
            }
        end

        out[#out + 1] = {
            id = module.id,
            title = module.title,
            desc = module.desc,
            on = enabled(state, module.id),
            tools = tools
        }
    end

    return out
end

local exports = {}

exports.list = list
exports.get = get
exports.defaults = defaults
exports.encode = encode
exports.decode = decode
exports.sanitize = sanitize_state
exports.enabled = enabled
exports.tool_enabled = tool_enabled
exports.action_allowed = action_allowed
exports.action_handler = action_handler
exports.prompt = prompt
exports.display = display

return exports