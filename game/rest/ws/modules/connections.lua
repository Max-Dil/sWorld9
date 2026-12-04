-- game/rest/ws/modules/connections.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local messages = require("rest.ws.modules.messages")
local admin_online_unregister = require("services.user.admin.online.unregister")

local max_connections_per_ip = config.get_number("WS_MAX_CONNECTIONS_PER_IP") or 4

local sessions = {}
local ip_connections = {}

local inc_ip = function (host)
    ip_connections[host] = (ip_connections[host] or 0) + 1
end

local dec_ip = function (host)
    if not host then return end
    local count = ip_connections[host]
    if count and count > 0 then
        count = count - 1
        if count <= 0 then
            ip_connections[host] = nil
        else
            ip_connections[host] = count
        end
    end
end

local close = function (self, code, reason)
    if self.user_id then
        admin_online_unregister(self)
        messages.close_client(self, self.user_id)
        if self.token then
            sessions[self.token] = nil
        end
    end

    if not self.__ip_released then
        self.__ip_released = true
        dec_ip(self.host)
    end

    self:close(code, reason)
    logs:write("info",
        string.format("[game/rest/ws/modules/connections.lua] WS disconnected: %s",
            tostring(self.host)))
end

local limit_reached = function (host)
    return host ~= "unknown" and (ip_connections[host] or 0) >= max_connections_per_ip
end

local drop = function (token)
    local ws = sessions[token]
    if not ws then
        return
    end
    ws:__close_handler(1000, "session_replaced")
    sessions[token] = nil
end

local set = function (token, ws)
    sessions[token] = ws
end

local exports = {}

exports.inc_ip = inc_ip
exports.dec_ip = dec_ip
exports.close = close
exports.limit_reached = limit_reached
exports.drop = drop
exports.set = set

return exports