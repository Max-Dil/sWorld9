// tests/lib/db.js
import assert from "node:assert/strict";
import { writeFileSync, rmSync } from "node:fs";
import { join } from "node:path";
import { postgres, runWsl, tmpRoot, wslPath } from "../infra/env.js";

let queryCounter = 0;

export function postgresExec(sql) {
    queryCounter += 1;
    const file = join(tmpRoot, `pg_query_${process.pid}_${queryCounter}.sql`);
    writeFileSync(file, `${sql.trim().replaceAll("\r", "")}\n`);
    try {
        const command = `docker exec -i sworld_test_db psql -U ${postgres.user} -d ${postgres.db} -v ON_ERROR_STOP=1 -t -A < "${wslPath(file)}"`;
        const result = runWsl(command, 30000);
        if (result.code !== 0) {
            throw new Error(`postgres: запрос не выполнен. SQL: ${sql}. stdout: ${result.stdout.trim()} stderr: ${result.stderr.trim()}`);
        }
        return result.stdout;
    } finally {
        rmSync(file, { force: true });
    }
}

export function postgresUpdate(sql) {
    const output = postgresExec(sql).trim();
    const match = /^(?:INSERT 0 \d+|UPDATE \d+|DELETE \d+)$/.exec(output);
    assert.ok(match !== null, `postgres: не получен отчёт об изменении строк. SQL: ${sql}, вывод: ${output}`);
    return Number(output.split(" ").pop());
}