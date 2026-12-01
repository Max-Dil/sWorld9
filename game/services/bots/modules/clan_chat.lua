-- game/services/bots/modules/clan_chat.lua
local exports = {}

exports.id = "clan_chat"
exports.title = "admin.bots.module.clan_chat"
exports.desc = "admin.bots.module.clan_chat.desc"

exports.prompt = [[# CLAN CHAT: Every clan has its own chat for clanmates ONLY (not the global chat, not private mail); it is free and the only place to coordinate with your clan.]]

exports.tools = {
    {
        id = "read",
        title = "admin.bots.tool.clan_chat.read",
        default = true,
        prompt = [[The situation JSON field "chats".clan lists the last 5 unread messages of YOUR CLAN chat as {"from":"name","text":"..."} (null when you have no clan or nothing unread). Read them and help your clanmates.]]
    },
    {
        id = "send",
        title = "admin.bots.tool.clan_chat.send",
        default = true,
        actions = { "clan_chat" },
        prompt = [[{"act":"clan_chat","text":"..."} (post to your CLAN chat seen only by clanmates, max 1000 chars, free, requires a clan, the field is "text"). For everyone use {"act":"chat"}; for one player use {"act":"mail","to":"name","text":"..."}.]]
    }
}

return exports