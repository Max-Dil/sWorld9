# main/scripts/backup.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
ENV_FILE="${BACKUP_ENV_FILE:-$ROOT/deploy/.env}"

ROTATE=1

for arg in "$@"; do
    case "$arg" in
        --no-rotate) ROTATE=0 ;;
        --help|-h)
            printf 'usage: backup.sh [--no-rotate]\n' >&2
            exit 0
            ;;
        *)
            printf 'unknown argument: %s\n' "$arg" >&2
            exit 2
            ;;
    esac
done

fail() {
    printf '{"status":"error","source":"main","code":"%s"}\n' "$1"
    printf 'backup failed: %s\n' "$1" >&2
    exit 1
}

[ -f "$ENV_FILE" ] || fail "env_file_missing"

set -a
. "$ENV_FILE"
set +a

POSTGRES_HOST="${POSTGRES_HOST:-127.0.0.1}"
POSTGRES_PORT="${POSTGRES_PORT:-5432}"
POSTGRES_DB="${POSTGRES_DB:-sworld}"
POSTGRES_USER="${POSTGRES_USER:-sworld_admin}"
POSTGRES_PASSWORD="${POSTGRES_PASSWORD:-}"
BACKUP_DIR="${BACKUP_DIR:-$ROOT/backups}"
BACKUP_KEEP="${BACKUP_KEEP:-7}"
BACKUP_PG_CONTAINER="${BACKUP_PG_CONTAINER:-sworld_db}"

case "$BACKUP_KEEP" in
    ''|*[!0-9]*) fail "keep_invalid" ;;
esac

[ "$BACKUP_KEEP" -ge 1 ] || fail "keep_invalid"

mkdir -p "$BACKUP_DIR"

STAGE="$(mktemp -d)"
cleanup() {
    rm -rf "$STAGE"
}
trap cleanup EXIT

TIMESTAMP="$(date -u +%Y%m%d-%H%M%S)"
CREATED_AT="$(date -u +%s)"
ARCHIVE="$BACKUP_DIR/main-$TIMESTAMP.tar.gz"
PART="$ARCHIVE.part"

DUMP_MODE="local"

if command -v docker >/dev/null 2>&1; then
    if [ "$(docker inspect -f '{{.State.Running}}' "$BACKUP_PG_CONTAINER" 2>/dev/null || true)" = "true" ]; then
        DUMP_MODE="docker"
    fi
fi

printf 'dumping postgres via %s into %s\n' "$DUMP_MODE" "$STAGE/postgres.dump" >&2

if [ "$DUMP_MODE" = "docker" ]; then
    if ! docker exec -e PGPASSWORD="$POSTGRES_PASSWORD" "$BACKUP_PG_CONTAINER" \
        pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc > "$STAGE/postgres.dump" 2>"$STAGE/dump.err"; then
        printf '%s\n' "$(cat "$STAGE/dump.err")" >&2
        fail "postgres_dump_failed"
    fi
else
    command -v pg_dump >/dev/null 2>&1 || fail "pg_dump_not_found"

    if ! PGPASSWORD="$POSTGRES_PASSWORD" pg_dump -h "$POSTGRES_HOST" -p "$POSTGRES_PORT" \
        -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc > "$STAGE/postgres.dump" 2>"$STAGE/dump.err"; then
        printf '%s\n' "$(cat "$STAGE/dump.err")" >&2
        fail "postgres_dump_failed"
    fi
fi

[ -s "$STAGE/postgres.dump" ] || fail "postgres_dump_empty"

if [ -d "$ROOT/data" ]; then
    tar -czf "$STAGE/data.tar.gz" -C "$ROOT" data
else
    printf 'data directory not found, archive contains database only\n' >&2
fi

if [ -f "$STAGE/data.tar.gz" ]; then
    tar -czf "$PART" -C "$STAGE" postgres.dump data.tar.gz
else
    tar -czf "$PART" -C "$STAGE" postgres.dump
fi

[ -s "$PART" ] || fail "archive_empty"

mv -f "$PART" "$ARCHIVE"

if [ "$ROTATE" -eq 1 ]; then
    ls -1t "$BACKUP_DIR"/main-*.tar.gz 2>/dev/null | tail -n +$((BACKUP_KEEP + 1)) | while read -r old; do
        rm -f "$old"
    done || true
fi

SIZE="$(stat -c %s "$ARCHIVE")"

printf 'archive ready: %s (%s bytes)\n' "$ARCHIVE" "$SIZE" >&2

printf '{"status":"ok","source":"main","path":"%s","size":%s,"created_at":%s,"dump":"%s"}\n' \
    "$ARCHIVE" "$SIZE" "$CREATED_AT" "$DUMP_MODE"