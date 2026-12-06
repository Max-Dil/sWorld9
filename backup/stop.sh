# backup/stop.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${1:-all}"
UNIT_DIR="${BACKUP_UNIT_DIR:-/etc/systemd/system}"

SUDO=""

if [ "$(id -u)" -ne 0 ]; then
    SUDO="sudo"
fi

case "$TARGET" in
    all|service|agent) ;;
    *)
        printf 'usage: stop.sh [all|service|agent]\n' >&2
        exit 2
        ;;
esac

command -v systemctl >/dev/null 2>&1 || {
    printf 'systemctl не найден: systemd не запущен в этом окружении\n' >&2
    exit 1
}

stop_unit() {
    local name="$1"

    $SUDO systemctl disable --now "$name" 2>/dev/null || true
    $SUDO rm -f "$UNIT_DIR/$name"
    printf 'остановлен и удалён %s\n' "$name" >&2
}

if [ "$TARGET" = "all" ] || [ "$TARGET" = "agent" ]; then
    stop_unit "sworld-backup-agent.service"
fi

if [ "$TARGET" = "all" ] || [ "$TARGET" = "service" ]; then
    stop_unit "sworld-backup.service"
fi

$SUDO systemctl daemon-reload

printf 'остановлено: %s (каталог %s сохранён)\n' "$TARGET" "$ROOT" >&2