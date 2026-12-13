// tests/infra/compose.js
import { runWsl, tcpProbe, testEnvPath, composeFile, postgres, wslPath, ports } from "./env.js";

const project = "sworld_test";

const composeCommand = (args) =>
    `docker compose -p ${project} --env-file "${wslPath(testEnvPath)}" -f "${wslPath(composeFile)}" ${args}`;

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export async function startDb(timeoutMs = 90000) {
    runWsl(composeCommand("down -v --remove-orphans"), 120000);
    const up = runWsl(composeCommand("up -d"), 120000);
    if (up.code !== 0) {
        throw new Error(
            `Не удалось поднять контейнеры БД (postgres:${ports.postgres}, redis:${ports.redis}).\n` +
            `stdout: ${up.stdout}\nstderr: ${up.stderr}`
        );
    }

    const deadline = Date.now() + timeoutMs;
    let pgReady = false;
    let redisReady = false;
    while (Date.now() < deadline) {
        pgReady = pgReady || await tcpProbe(ports.postgres);
        redisReady = redisReady || await tcpProbe(ports.redis);
        if (pgReady && redisReady) {
            const check = runWsl(
                `docker exec sworld_test_db pg_isready -h 127.0.0.1 -U ${postgres.user} -d ${postgres.db} && docker exec sworld_test_redis redis-cli ping | grep -q PONG`
            );
            if (check.code === 0) return;
        }
        await sleep(500);
    }

    const logs = runWsl(composeCommand("logs --tail 40"), 30000);
    throw new Error(
        `Стенд БД не готов за ${timeoutMs / 1000} с. ` +
        `postgres(${ports.postgres}): ${pgReady ? "порт открыт" : "порт закрыт"}, ` +
        `redis(${ports.redis}): ${redisReady ? "порт открыт" : "порт закрыт"}.\n` +
        `Логи контейнеров:\n${logs.stdout || logs.stderr}`
    );
}

export function stopDb() {
    const down = runWsl(composeCommand("down --remove-orphans"), 120000);
    if (down.code !== 0) {
        throw new Error(`Не удалось остановить контейнеры БД: ${down.stderr || down.stdout}`);
    }
}