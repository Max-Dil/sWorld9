-- game/services/telegram/notify/turn.lua
local luhtp = require("luhtp.init")
local logs = require("luhtp.logs")
local enabled = require("services.telegram.enabled")
local get_turn_delay = require("services.telegram.get_turn_delay")
local send_to_user = require("services.telegram.send_to_user")
local text_turn = require("services.telegram.text.turn")
local list_ids = require("services.user.admin.online.list_ids")

local turn = function ()
    if not enabled() then
        return 0
    end

    local ids = list_ids()

    if #ids == 0 then
        return 0
    end

    local text = text_turn()
    local delay_ms = get_turn_delay()

    luhtp.spawn(function ()
        local sent = 0
        local failed = 0

        for i = 1, #ids do
            local ok, err = send_to_user(ids[i], text)

            if ok then
                sent = sent + 1
            else
                failed = failed + 1

                if err then
                    logs:write("warning",
                        string.format("[services/telegram/notify/turn.lua] Не удалось отправить уведомление о новом ходе. user_id: %d, ошибка: %s",
                            ids[i], tostring(err)))
                end
            end

            if delay_ms > 0 and i < #ids then
                luhtp.sleep(delay_ms)
            end
        end

        logs:write("info",
            string.format("[services/telegram/notify/turn.lua] Рассылка нового хода завершена. получателей: %d, отправлено: %d, не отправлено: %d",
                #ids, sent, failed))
    end)

    logs:write("info",
        string.format("[services/telegram/notify/turn.lua] Запущена рассылка нового хода. получателей: %d, пауза: %d мс",
            #ids, delay_ms))

    return #ids
end

return turn