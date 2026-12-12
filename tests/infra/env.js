// tests/infra/env.js
import { readFileSync, writeFileSync, copyFileSync, existsSync, mkdirSync, rmSync } from "node:fs";
import { spawnSync } from "node:child_process";
import net from "node:net";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const thisDir = dirname(fileURLToPath(import.meta.url));
export const testsRoot = join(thisDir, "..");
export const repoRoot = join(testsRoot, "..");
export const tmpRoot = join(testsRoot, "tmp");
export const logsDir = join(tmpRoot, "logs");
export const gameTmpDir = join(tmpRoot, "game");
export const envBackupDir = join(tmpRoot, "env-backup");

const deployDir = join(testsRoot, "deploy");
export const testEnvPath = join(deployDir, "docker.test.env");
export const composeFile = join(deployDir, "docker-compose.test.yml");

const envVars = {};
for (const line of readFileSync(testEnvPath, "utf8").split(/\r?\n/)) {
    const m = line.match(/^([A-Za-z0-9_]+)=(.*)$/);
    if (m) envVars[m[1]] = m[2];
}

export const ports = {
    mainHttp: Number(envVars.TEST_MAIN_HTTP_PORT),
    gameHttp: Number(envVars.TEST_GAME_HTTP_PORT),
    postgres: Number(envVars.TEST_POSTGRES_PORT),
    redis: Number(envVars.TEST_REDIS_PORT),
    captchaStub: Number(envVars.TEST_CAPTCHA_STUB_PORT),
    emailStub: Number(envVars.TEST_EMAIL_STUB_PORT),
    telegramStub: Number(envVars.TEST_TELEGRAM_STUB_PORT)
};

export const postgres = {
    db: envVars.TEST_POSTGRES_DB,
    user: envVars.TEST_POSTGRES_USER,
    password: envVars.TEST_POSTGRES_PASSWORD
};

export const secrets = {
    internal: envVars.TEST_INTERNAL_SECRET,
    admin: envVars.TEST_ADMIN_KEY
};

export const mainBaseUrl = `http://127.0.0.1:${ports.mainHttp}`;
export const gameBaseUrl = `http://127.0.0.1:${ports.gameHttp}`;
export const gameWsUrl = `ws://127.0.0.1:${ports.gameHttp}/game/connect`;

export const mainEnvFile = join(repoRoot, "main", "deploy", ".env");
export const gameEnvFile = join(repoRoot, "game", "deploy", ".env");

const relTmpGame = "../tests/tmp/game";

const mainEnvLines = [
    "HTTP_HOST=127.0.0.1",
    `HTTP_PORT=${ports.mainHttp}`,
    "HTTP_CORS=true",
    "RELEASE_CLIENT=false",
    "POSTGRES_HOST=127.0.0.1",
    `POSTGRES_PORT=${ports.postgres}`,
    `POSTGRES_DB=${postgres.db}`,
    `POSTGRES_USER=${postgres.user}`,
    `POSTGRES_PASSWORD=${postgres.password}`,
    "POSTGRES_SSLMODE=disable",
    "POSTGRES_CONNECT_TIMEOUT=5",
    "POSTGRES_MAX_CONNS=2",
    "REDIS_HOST=127.0.0.1",
    `REDIS_PORT=${ports.redis}`,
    "REDIS_TIMEOUT_MS=1500",
    "SESSION_TTL=86400",
    "GUEST_LIMIT_PER_HOUR=1000",
    "REGISTER_LIMIT_PER_DAY=1000",
    "SESSION_KEY_PREFIX_USER=session:user:",
    "SESSION_KEY_PREFIX_TOKEN=session:token:",
    "SERVER_AUTH_CODE_TTL=180",
    `ADMIN_KEY=${secrets.admin}`,
    `INTERNAL_SECRET=${secrets.internal}`,
    `CAPTCHA_URL=http://127.0.0.1:${ports.captchaStub}`,
    `CAPTCHA_PUBLIC_URL=http://127.0.0.1:${ports.captchaStub}`,
    "CAPTCHA_TIMEOUT_MS=3000",
    "CAPTCHA_TRUSTED_TTL_HOURS=256",
    `EMAIL_URL=http://127.0.0.1:${ports.emailStub}`,
    "EMAIL_TIMEOUT_MS=5000",
    "EMAIL_CODE_TTL_SECONDS=900",
    "EMAIL_MAX_CODE_ATTEMPTS=5",
    "EMAIL_BIND_LIMIT_PER_HOUR=3",
    "EMAIL_RESET_LIMIT_PER_HOUR=3",
    "EMAIL_TICKET_TTL_SECONDS=600",
    "CLEANUP_INTERVAL=3600",
    "CLEANUP_BATCH_SIZE=100",
    "CLEANUP_INACTIVE_DAYS=40"
];

const gameEnvLines = [
    "HTTP_HOST=127.0.0.1",
    `HTTP_PORT=${ports.gameHttp}`,
    "HTTP_CORS=true",
    "RELEASE_CLIENT=false",
    "MAIN_SERVER_PROTOCOL=http",
    "MAIN_SERVER_HOST=127.0.0.1",
    `MAIN_SERVER_PORT=${ports.mainHttp}`,
    "MAIN_SERVER_TIMEOUT_MS=5000",
    "SQLITE_SAVE_TIME=3",
    `SQLITE_DB_PATH=${relTmpGame}/game.db`,
    "SQLITE_PRAGMA_JOURNAL_MODE=wal",
    "SQLITE_PRAGMA_SYNCHRONOUS=NORMAL",
    "SQLITE_PRAGMA_CACHE_SIZE=-200000",
    "SQLITE_PRAGMA_TEMP_STORE=MEMORY",
    "SQLITE_PRAGMA_BUSY_TIMEOUT=10000",
    "SQLITE_PRAGMA_MMAP_SIZE=26214400",
    "SQLITE_PRAGMA_FOREIGN_KEYS=ON",
    "SQLITE_PRAGMA_AUTO_VACUUM=INCREMENTAL",
    "SQLITE_PRAGMA_OPTIMIZE=true",
    "WS_MAX_CONNECTIONS_PER_IP=16",
    "MOVE_DELAY_HOURS=2",
    "SPAWN_DISTANCE=12",
    "USER_INACTIVITY_DAYS=27",
    "USER_INACTIVITY_RATE_PERCENT=1",
    "NEUTRAL_REMOVE_RATE_PERCENT=1",
    "ADMIN_LOGIN_CODE_TTL=60",
    "UNIT_UNLOCK_INTERVAL_SEC=30",
    `UNIT_UNLOCK_STATE_PATH=${relTmpGame}/unit_unlocks.txt`,
    "BUILD_UNLOCK_INTERVAL_SEC=60",
    `BUILD_UNLOCK_STATE_PATH=${relTmpGame}/build_unlocks.txt`,
    `TICK_STATE_PATH=${relTmpGame}/tick.txt`,
    "PACTS_CLEANUP_INTERVAL_SEC=60",
    `PACTS_CLEANUP_STATE_PATH=${relTmpGame}/pacts.txt`,
    "MAIL_RETENTION_DAYS=7",
    "MAIL_COST_PER_CELL=0.1",
    "MAIL_MIN_PRICE=1",
    "MAIL_SEND_COOLDOWN=1",
    "STATS_INTERVAL_HOURS=24",
    `STATS_STATE_PATH=${relTmpGame}/stats.txt`,
    "CHAT_SEND_COOLDOWN=10",
    "CHAT_RETENTION_HOURS=24",
    "SERVER_ID=1",
    `INTERNAL_SECRET=${secrets.internal}`,
    "LIDERS_INTERVAL_HOURS=24",
    `LIDERS_STATE_PATH=${relTmpGame}/liders.txt`,
    "CLAN_MAINTENANCE_INTERVAL_SEC=604800",
    `CLAN_MAINTENANCE_STATE_PATH=${relTmpGame}/clan_maintenance.txt`,
    "CLAN_MAINTENANCE_RATE_PERCENT=10",
    "QUESTS_DAILY_INTERVAL_SEC=3600",
    `QUESTS_DAILY_STATE_PATH=${relTmpGame}/quests_daily.txt`,
    "AI_PROVIDERS=",
    "BOTS_MAX=20",
    "BOTS_ID_BASE=-2",
    "BOTS_RADIUS=5",
    "BOTS_MAX_CELLS=600",
    "BOTS_MAX_ACTIONS=30",
    "BOTS_MAX_PLAYERS=300",
    "BOTS_MAX_CLANS=30",
    "BOTS_TICK_BUDGET=5760",
    "BOTS_RESUME_DELAY=120",
    "AI_MAX_CONCURRENT=4",
    "AI_QUEUE_TIMEOUT=600",
    "BACKUP_ENABLED=true",
    `BACKUP_DIR=${relTmpGame}/backups`,
    `BACKUP_DATA_DIR=${relTmpGame}/data`,
    "BACKUP_INTERVAL_HOURS=1",
    "BACKUP_START_DELAY_SEC=1",
    "BACKUP_PAGE_STEP=64",
    "BACKUP_STEP_INTERVAL_MS=10",
    "BACKUP_KEEP=3",
    "BACKUP_ARCHIVE_KEEP=2",
    `BACKUP_STATE_PATH=${relTmpGame}/backup.txt`,
    `TELEGRAM_URL=http://127.0.0.1:${ports.telegramStub}`,
    "TELEGRAM_TIMEOUT_MS=5000",
    "TELEGRAM_TURN_DELAY_MS=10",
    "SOUND_ENABLED=true",
    "SOUND_PYTHON=python3",
    "SOUND_CLI=../sound/cli.py",
    `SOUND_OUTPUT_DIR=${relTmpGame}/studio_audio`,
    "SOUND_TIMEOUT_SEC=120"
];

const mainEnvText = mainEnvLines.join("\n");
const gameEnvText = gameEnvLines.join("\n");

export function prepareTmp() {
    restoreEnvs();
    rmSync(tmpRoot, { recursive: true, force: true });
    mkdirSync(logsDir, { recursive: true });
    mkdirSync(gameTmpDir, { recursive: true });
    mkdirSync(envBackupDir, { recursive: true });
}

const envStateFile = join(envBackupDir, "state.json");

export function writeTestEnvs() {
    const state = {};
    for (const [target, backupName, text] of [
        [mainEnvFile, "main.env.bak", mainEnvText],
        [gameEnvFile, "game.env.bak", gameEnvText]
    ]) {
        if (existsSync(target)) {
            copyFileSync(target, join(envBackupDir, backupName));
            state[backupName] = true;
        } else {
            state[backupName] = false;
        }
        writeFileSync(target, text);
    }
    writeFileSync(envStateFile, JSON.stringify(state));
}

export function restoreEnvs() {
    if (!existsSync(envStateFile)) return;
    let state;
    try {
        state = JSON.parse(readFileSync(envStateFile, "utf8"));
    } catch {
        return;
    }
    for (const [target, backupName] of [
        [mainEnvFile, "main.env.bak"],
        [gameEnvFile, "game.env.bak"]
    ]) {
        const backup = join(envBackupDir, backupName);
        if (state[backupName] === true && existsSync(backup)) {
            copyFileSync(backup, target);
        } else if (state[backupName] === false) {
            rmSync(target, { force: true });
        }
        rmSync(backup, { force: true });
    }
    rmSync(envStateFile, { force: true });
}

const isLinux = process.platform === "linux";
export const runningInsideWsl = isLinux;

export function wslPath(winPath) {
    if (winPath.startsWith("/")) return winPath;
    const disk = winPath[0].toLowerCase();
    return `/mnt/${disk}/${winPath.slice(3).replaceAll("\\", "/")}`;
}

export function runWsl(command, timeoutMs = 60000) {
    const r = isLinux
        ? spawnSync("bash", ["-c", command], { encoding: "utf8", timeout: timeoutMs, windowsHide: true })
        : spawnSync("wsl.exe", ["bash", "-c", command], { encoding: "utf8", timeout: timeoutMs, windowsHide: true });
    return { code: r.status, stdout: r.stdout || "", stderr: r.stderr || "" };
}

export function tcpProbe(port, timeoutMs = 1500) {
    return new Promise((resolve) => {
        const socket = net.connect({ port, host: "127.0.0.1", timeout: timeoutMs });
        const done = (value) => {
            socket.destroy();
            resolve(value);
        };
        socket.on("connect", () => done(true));
        socket.on("error", () => done(false));
        socket.on("timeout", () => done(false));
    });
}