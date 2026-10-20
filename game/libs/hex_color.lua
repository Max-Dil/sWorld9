-- game/libs/hex_color.lua
local function random_color()
    return string.format("#%02x%02x%02x",
        math.random(0, 255),
        math.random(0, 255),
        math.random(0, 255))
end
return random_color