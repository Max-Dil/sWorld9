-- game/services/user/admin/scripts/constants.lua
pcall(os.execute, "mkdir -p scripts")

local constants = {
    DIRECTORY = "scripts",
    SUFFIX = ".json"
}

return constants