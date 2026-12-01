-- game/services/bots/modules/private_chats.lua
local exports = {}

exports.id = "private_chats"
exports.title = "admin.bots.module.private_chats"
exports.desc = "admin.bots.module.private_chats.desc"

exports.prompt = [[# PRIVATE CHATS: Apart from the public global chat and your clan chat you can talk to any player privately by mail; private messages cost money depending on the distance, so use them for important negotiations.]]

exports.tools = {
    {
        id = "read",
        title = "admin.bots.tool.private_chats.read",
        default = true,
        prompt = [[The situation JSON field "chats".direct lists your unread PRIVATE conversations, each as {"peer_id":N,"with":"name","messages":[{"from":"name","text":"..."}]} - the last 5 messages of the conversation. These are one-to-one mails, not the global chat. Read them and answer people who wrote to you.]]
    },
    {
        id = "send",
        title = "admin.bots.tool.private_chats.send",
        default = true,
        actions = { "mail" },
        prompt = [[{"act":"mail","to":"PlayerName","text":"..."} (PRIVATE one-to-one message to a player by username or id, max 1000 chars, costs money by distance, the field is "text"). For everyone use {"act":"chat"}; for clanmates use {"act":"clan_chat"}.]]
    }
}

return exports