-- game/services/user/admin/list.lua
local logs = require("luhtp.logs")
local online = require("services.user.admin.online")

local DEFAULT_LIMIT = 50
local MAX_LIMIT = 100
local MAX_QUERY_LENGTH = 64

local compare_users = function (a, b)
    if a.user_id ~= b.user_id then
        return a.user_id < b.user_id
    end
    return (a.online_since or 0) < (b.online_since or 0)
end

local list = function (page, limit, query)
    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        logs:write("warning", string.format(
            "[services/user/admin/list.lua] Некорректный номер страницы. page: %s, тип: %s",
                tostring(page), type(page)))
        return nil, "admin.page_invalid"
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > MAX_LIMIT) then
        logs:write("warning", string.format(
            "[services/user/admin/list.lua] Некорректный лимит страницы. limit: %s, тип: %s",
                tostring(limit), type(limit)))
        return nil, "admin.limit_invalid"
    end

    if query ~= nil and (type(query) ~= "string" or #query > MAX_QUERY_LENGTH) then
        logs:write("warning", string.format(
            "[services/user/admin/list.lua] Некорректная строка поиска. размер: %s, тип: %s",
                tostring(query and #query), type(query)))
        return nil, "admin.query_invalid"
    end

    page = page or 1
    limit = limit or DEFAULT_LIMIT

    local filter_query, filter_lower
    if query ~= nil and query ~= "" then
        filter_query = query
        filter_lower = query:lower()
    end

    local sessions = online.get_sessions()
    local now = os.time()

    local matched, l_matched = {}, 0

    for ws in pairs(sessions) do
        local take

        if ws.is_admin == true and ws.original_user_id == nil then
            take = false
        elseif not filter_query then
            take = true
        else
            take = tostring(ws.user_id):find(filter_query, 1, true) ~= nil
                or (ws.host ~= nil and ws.host:find(filter_query, 1, true) ~= nil)
                or (ws.username_lower ~= nil and ws.username_lower:find(filter_lower, 1, true) ~= nil)
        end

        if take then
            l_matched = l_matched + 1
            matched[l_matched] = ws
        end
    end

    table.sort(matched, compare_users)

    local total = l_matched
    local pages = math.max(1, math.ceil(total / limit))

    if page > pages then
        page = pages
    end

    local offset = (page - 1) * limit
    local finish = math.min(offset + limit, total)

    local users, l_users = {}, 0

    for i = offset + 1, finish do
        local ws = matched[i]
        l_users = l_users + 1
        users[l_users] = {
            user_id = ws.user_id,
            username = ws.username,
            ip = ws.host,
            online = now - (ws.online_since or now),
            impersonating = ws.incognito and (ws.original_user_id or true) or nil
        }
    end

    return {
        count = online.count(),
        total = total,
        pages = pages,
        page = page,
        limit = limit,
        users = users
    }
end

return list