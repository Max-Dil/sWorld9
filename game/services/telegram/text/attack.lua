-- game/services/telegram/text/attack.lua
local attack = function (attacker_name, x, y)
    return string.format(
        "Тебя атаковали: клетка (%d, %d), игрок %s.\nYou have been attacked: cell (%d, %d), player %s.",
        x, y, attacker_name, x, y, attacker_name)
end

return attack