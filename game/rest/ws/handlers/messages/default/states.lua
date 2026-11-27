-- game/rest/ws/handlers/messages/default/states.lua
local states_build_defend = require("states.build.defend")
local states_build_energy = require("states.build.energy")
local states_build_factory = require("states.build.factory")
local states_build_growth = require("states.build.growth")
local states_build_id_type = require("states.build.id_type")
local states_build_limit = require("states.build.limit")
local states_build_price = require("states.build.price")
local states_build_type_id = require("states.build.type_id")
local states_build_unit = require("states.build.unit")

local states_resource_id_type = require("states.resource.id_type")
local states_resource_price = require("states.resource.price")
local states_resource_type_id = require("states.resource.type_id")

local states_unit_ability = require("states.unit.ability")
local states_unit_growth = require("states.unit.growth")
local states_unit_id_type = require("states.unit.id_type")
local states_unit_limit = require("states.unit.limit")
local states_unit_price = require("states.unit.price")
local states_unit_shell = require("states.unit.shell")
local states_unit_stat = require("states.unit.stat")
local states_unit_type_id = require("states.unit.type_id")

local states_ai_id_type = require("states.ai.id_type")
local states_ai_limit = require("states.ai.limit")
local states_ai_models = require("states.ai.models")
local states_ai_premium = require("states.ai.premium")
local states_ai_price = require("states.ai.price")
local states_ai_type_id = require("states.ai.type_id")

local states_data = {
    build = {
        defend = states_build_defend,
        energy = states_build_energy,
        factory = states_build_factory,
        growth = states_build_growth,
        id_type = states_build_id_type,
        limit = states_build_limit,
        price = states_build_price,
        type_id = states_build_type_id,
        unit = states_build_unit,
    },
    resource = {
        id_type = states_resource_id_type,
        price = states_resource_price,
        type_id = states_resource_type_id,
    },
    unit = {
        ability = states_unit_ability,
        growth = states_unit_growth,
        id_type = states_unit_id_type,
        limit = states_unit_limit,
        price = states_unit_price,
        shell = states_unit_shell,
        stat = states_unit_stat,
        type_id = states_unit_type_id,
    },
    ai = {
        id_type = states_ai_id_type,
        limit = states_ai_limit,
        models = states_ai_models,
        premium = states_ai_premium,
        price = states_ai_price,
        type_id = states_ai_type_id,
    },
}

local states = function (result, _, _)
    result.data = states_data
end

return states