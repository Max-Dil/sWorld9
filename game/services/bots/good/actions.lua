-- game/services/bots/good/actions.lua
local good_energy = require("services.bots.good.good_energy")
local good_coins = require("services.bots.good.good_coins")
local good_wood = require("services.bots.good.good_wood")
local good_stone = require("services.bots.good.good_stone")
local good_iron = require("services.bots.good.good_iron")
local good_gold = require("services.bots.good.good_gold")
local good_all = require("services.bots.good.good_all")
local reset_cell_price = require("services.bots.good.reset_cell_price")
local read_cell = require("services.bots.good.read_cell")
local nearest_enemy_cell = require("services.bots.good.nearest_enemy_cell")
local nearest_enemy_capital = require("services.bots.good.nearest_enemy_capital")
local read_chunk = require("services.bots.good.read_chunk")
local create_cell = require("services.bots.good.create_cell")
local create_unit = require("services.bots.good.create_unit")
local create_building = require("services.bots.good.create_building")
local upgrade_building = require("services.bots.good.upgrade_building")
local downgrade_building = require("services.bots.good.downgrade_building")
local demolish_building = require("services.bots.good.demolish_building")
local remove_cell = require("services.bots.good.remove_cell")
local create_city = require("services.bots.good.create_city")
local remove_city = require("services.bots.good.remove_city")

return {
    good_energy = good_energy,
    good_coins = good_coins,
    good_wood = good_wood,
    good_stone = good_stone,
    good_iron = good_iron,
    good_gold = good_gold,
    good_all = good_all,
    reset_cell_price = reset_cell_price,
    read_cell = read_cell,
    nearest_enemy_cell = nearest_enemy_cell,
    nearest_enemy_capital = nearest_enemy_capital,
    read_chunk = read_chunk,
    create_cell = create_cell,
    create_unit = create_unit,
    create_building = create_building,
    upgrade_building = upgrade_building,
    downgrade_building = downgrade_building,
    demolish_building = demolish_building,
    remove_cell = remove_cell,
    create_city = create_city,
    remove_city = remove_city
}