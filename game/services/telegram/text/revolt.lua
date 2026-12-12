-- game/services/telegram/text/revolt.lua
local revolt = function (vassal_name, x, y)
    return string.format(
        "Твой вассал восстал: игрок %s вернул клетку (%d, %d).\nYour vassal has revolted: player %s has retaken cell (%d, %d).",
        vassal_name, x, y, vassal_name, x, y)
end

return revolt