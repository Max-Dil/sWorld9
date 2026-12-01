-- game/services/bots/modules/pacts.lua
local exports = {}

exports.id = "pacts"
exports.title = "admin.bots.module.pacts"
exports.desc = "admin.bots.module.pacts.desc"

exports.prompt = [[# PACTS: A non-aggression pact forbids both sides to attack each other for 1, 3 or 7 days. NEVER attack pact partners. Propose pacts to dangerous neighbours and accept fair offers.]]

exports.tools = {
    {
        id = "list",
        title = "admin.bots.tool.pacts.list",
        default = true,
        prompt = [[The situation JSON fields "pacts" and "pact_offers" show your active pacts and the incoming offers: {"peer_id":N,"peer":"name","days":N,"expires_at":T} and {"pact_id":N,"from_id":N,"from":"name","days":N,"expires_at":T}.]]
    },
    {
        id = "propose",
        title = "admin.bots.tool.pacts.propose",
        default = true,
        actions = { "pact" },
        prompt = [[{"act":"pact","target_id":5,"days":1} (send a non-aggression pact request, days may be 1, 3 or 7, costs 1 energy)]]
    },
    {
        id = "accept",
        title = "admin.bots.tool.pacts.accept",
        default = true,
        actions = { "pact_accept" },
        prompt = [[{"act":"pact_accept","pact_id":9} (accept an incoming offer from "pact_offers", costs 1 energy)]]
    },
    {
        id = "decline",
        title = "admin.bots.tool.pacts.decline",
        default = true,
        actions = { "pact_decline" },
        prompt = [[{"act":"pact_decline","pact_id":9} (decline an incoming offer from "pact_offers", free)]]
    }
}

return exports