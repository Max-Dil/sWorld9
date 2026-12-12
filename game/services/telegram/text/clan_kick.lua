-- game/services/telegram/text/clan_kick.lua
local clan_kick = function (clan_name)
    return string.format(
        "Тебя изгнали из клана «%s».\nYou have been expelled from the clan \"%s\".",
        clan_name, clan_name)
end

return clan_kick