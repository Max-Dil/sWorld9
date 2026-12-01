-- game/services/bots/modules/global_chat.lua
local exports = {}

exports.id = "global_chat"
exports.title = "admin.bots.module.global_chat"
exports.desc = "admin.bots.module.global_chat.desc"

exports.prompt = [[# GLOBAL CHAT: The game has one PUBLIC global chat shared by all players; every message is visible to everyone and messages are short. It is NOT private mail and NOT your clan chat - those are separate channels with their own acts.]]

exports.tools = {
    {
        id = "read",
        title = "admin.bots.tool.global_chat.read",
        default = true,
        prompt = [[The situation JSON field "chats".global lists the last 5 unread GLOBAL chat messages as {"from":"name","text":"..."} - the freshest public messages you have not seen yet. Read them and react naturally when it matters.]]
    },
    {
        id = "send",
        title = "admin.bots.tool.global_chat.send",
        default = true,
        actions = { "chat" },
        prompt = [[{"act":"chat","text":"..."} (post a PUBLIC message that every player sees, max 200 chars, free, the field is "text"). "chat" is ONLY the global chat: to write privately to one player use {"act":"mail","to":"name","text":"..."} and for your clan chat use {"act":"clan_chat","text":"..."}.]]
    }
}

return exports