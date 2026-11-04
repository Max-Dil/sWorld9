-- main/rest/middleware/log.lua
local logs = require("luhtp.logs")

local type = type
local tostring = tostring
local s_format = string.format
local s_gsub = string.gsub
local s_find = string.find
local s_sub = string.sub
local os_date = os.date
local os_time = os.time
local t_concat = table.concat
local pairs = pairs
local next_fn = next

local MONTHS = {"Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"}

local cached_ts = 0
local cached_ts_str = ""

local function get_time_local()
    local now = os_time()
    if now ~= cached_ts then
        cached_ts = now
        local t = os_date("*t", now)
        cached_ts_str = s_format("%02d/%s/%04d:%02d:%02d:%02d %s",
            t.day, MONTHS[t.month], t.year, t.hour, t.min, t.sec, os_date("%z", now))
    end
    return cached_ts_str
end

local function extract_ip(c)
    local tc = type(c)
    if tc == "string" then
        local colon = s_find(c, ":", 1, true)
        return colon and s_sub(c, 1, colon - 1) or c
    elseif tc == "table" then
        return c.ip or c.address or c.addr or c.host or "-"
    elseif c == nil then
        return "-"
    end
    return tostring(c)
end

local function safe_field(v)
    if v == nil or v == "" then return "-" end
    if type(v) ~= "string" then v = tostring(v) end
    if s_find(v, '[%c"]') then
        return (s_gsub(v, '[%c"]', " "))
    end
    return v
end

local function build_request_line(req)
    local rl = req.request_line
    if type(rl) == "string" and #rl > 0 then
        return safe_field(rl)
    end

    local path = req.path or "/"
    local q = req.query
    if q and next_fn(q) then
        local parts, n = {}, 1
        for k, v in pairs(q) do
            parts[n] = tostring(k) .. "=" .. tostring(v)
            n = n + 1
        end
        path = path .. "?" .. t_concat(parts, "&")
    end
    return safe_field((req.method or "-") .. " " .. path .. " HTTP/1.1")
end

local function resolve_user(req)
    local u = req.user
    if u == nil then return "-" end
    local tu = type(u)
    if tu == "string" then return safe_field(u) end
    if tu == "table" then
        return safe_field(u.username or u.name or u.login or u.email or "-")
    end
    return safe_field(tostring(u))
end

return function(req, res, next_mw)
    next_mw()

    local ip = extract_ip(req.client_data)
    local user = resolve_user(req)
    local ts = get_time_local()
    local request_line = build_request_line(req)
    local status = res.status_code or 200

    local body = res.body
    local bytes = 0
    if body ~= nil then
        bytes = type(body) == "string" and #body or #tostring(body)
    end

    local headers = req.headers
    local referer = "-"
    local user_agent = "-"
    if type(headers) == "table" then
        referer = safe_field(headers.referer)
        user_agent = safe_field(headers["user-agent"])
    end

    logs:write("access", s_format(
        '%s - %s [%s] "%s" %d %d "%s" "%s"',
        ip, user, ts, request_line, status, bytes, referer, user_agent
    ))
end