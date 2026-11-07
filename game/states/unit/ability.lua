-- states/unit/ability.lua
local type_id = require("states.unit.type_id")

--[[
    nuclear        - Клетка уничтожается атакой
    nuclear_died   - При смерти ядерный взрыв на месте юнита
    fortress       - При обороне дальность атаки +300%, урон +500%
    aim            - Чем дальше враг, тем выше урон (за каждую клетку
                    дистанции кроме 1, +50% урона)
    no_occupation  - Юнит не может захватывать клетки
]]

local exports = {}

-- exports[type_id.sniper]            = { "aim" }
-- exports[type_id.spetsnaz]          = { "fortress" }
exports[type_id.artillery]         = { "no_occupation" }
exports[type_id.nuclear_artillery] = { "nuclear", "nuclear_died", "no_occupation" }

return exports