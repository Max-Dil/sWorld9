-- game/services/backup/constants.lua
local exports = {
    DIR_DEFAULT = "data/backups",
    DATA_DIR_DEFAULT = "data",
    PREFIX = "game",
    DB_NAME = "game.db",
    META_NAME = "meta.json",
    DATA_PREFIX = "data/",
    INTERVAL_HOURS_DEFAULT = 6,
    START_DELAY_SEC_DEFAULT = 300,
    PAGE_STEP_DEFAULT = 64,
    PAGE_STEP_MAX = 4096,
    STEP_INTERVAL_MS_DEFAULT = 200,
    KEEP_DEFAULT = 7,
    ARCHIVE_KEEP_DEFAULT = 3,
    STATE_PATH_DEFAULT = "data/backup.txt",
    RETRIES_MAX = 100,
    SERVER_ID_DEFAULT = 1,
    NAME_PATTERN = "^game%-(%d+)%-(%d%d%d%d%d%d%d%d)%-(%d%d%d%d%d%d)%.db$",
    PART_PATTERN = "^game%-(%d+)%-(%d%d%d%d%d%d%d%d)%-(%d%d%d%d%d%d)%.db%.part$",
    ARCHIVE_PATTERN = "^game%-(%d+)%-(%d%d%d%d%d%d%d%d)%-(%d%d%d%d%d%d)%.zip$",
    PATH_PATTERN = "^[%w%._/%-]+$"
}

return exports