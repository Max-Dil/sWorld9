-- game/services/bots/modules/clans.lua
local exports = {}

exports.id = "clans"
exports.title = "admin.bots.module.clans"
exports.desc = "admin.bots.module.clans.desc"

exports.prompt = [[# CLANS: Clans are groups of up to 20 players. Clanmates cannot attack each other and may walk each other's cells. The clan treasury gives an extraction bonus of +5%..+20% and grows from deposits. Joining a clan is instant and free; leaving is free too.]]

exports.tools = {
    {
        id = "list",
        title = "admin.bots.tool.clans.list",
        default = true,
        prompt = [[The situation JSON field "clans" lists the largest clans as {"id":N,"name":"...","members":N,"bank":N}. Your own clan (when you are in one) is "you".clan with id, name, bank, my_role and my_contribution.]]
    },
    {
        id = "join",
        title = "admin.bots.tool.clans.join",
        default = true,
        actions = { "join_clan" },
        prompt = [[{"act":"join_clan","clan_id":3} (join a clan from the "clans" list, instant, free)]]
    },
    {
        id = "leave",
        title = "admin.bots.tool.clans.leave",
        default = true,
        actions = { "leave_clan" },
        prompt = [[{"act":"leave_clan"} (leave your current clan)]]
    },
    {
        id = "create",
        title = "admin.bots.tool.clans.create",
        default = true,
        actions = { "create_clan" },
        prompt = [[{"act":"create_clan","name":"ClanName"} (found your own clan, costs 1000 gold and 1 energy)]]
    },
    {
        id = "deposit",
        title = "admin.bots.tool.clans.deposit",
        default = true,
        actions = { "clan_deposit" },
        prompt = [[{"act":"clan_deposit","amount":1000} (put money into your clan treasury, 1 energy; clanmates and the treasury bonus benefit)]]
    }
}

return exports