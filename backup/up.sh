# backup/up.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${1:-all}"
UNIT_DIR="${BACKUP_UNIT_DIR:-/etc/systemd/system}"
SERVICE_USER="${BACKUP_USER:-$(id -un)}"

SUDO=""

if [ "$(id -u)" -ne 0 ]; then
    SUDO="sudo"
fi

case "$TARGET" in
    all|service|agent) ;;
    *)
        printf 'usage: up.sh [all|service|agent]\n' >&2
        exit 2
        ;;
esac

command -v systemctl >/dev/null 2>&1 || {
    printf 'systemctl не найден: systemd не запущен в этом окружении\n' >&2
    exit 1
}

command -v cargo >/dev/null 2>&1 || {
    printf 'cargo не найден: установите Rust\n' >&2
    exit 1
}

if [ ! -f "$ROOT/service/config.env" ]; then
    cp "$ROOT/service/config.env.example" "$ROOT/service/config.env"
    printf 'создан %s/service/config.env, задайте token перед запуском\n' "$ROOT" >&2
fi

if [ ! -f "$ROOT/agent/config.env" ]; then
    cp "$ROOT/agent/config.env.example" "$ROOT/agent/config.env"
    printf 'создан %s/agent/config.env, задайте token и пути перед запуском\n' "$ROOT" >&2
fi

printf 'сборка релизных бинарников\n' >&2
cargo build --release --manifest-path "$ROOT/Cargo.toml"

install_unit() {
    local name="$1"
    sed -e "s|@BACKUP_ROOT@|$ROOT|g" -e "s|@BACKUP_USER@|$SERVICE_USER|g" \
        "$ROOT/deploy/$name.in" | $SUDO tee "$UNIT_DIR/$name" >/dev/null
    printf 'установлен %s\n' "$UNIT_DIR/$name" >&2
}

if [ "$TARGET" = "all" ] || [ "$TARGET" = "service" ]; then
    install_unit "sworld-backup.service"
fi

if [ "$TARGET" = "all" ] || [ "$TARGET" = "agent" ]; then
    install_unit "sworld-backup-agent.service"
fi

$SUDO systemctl daemon-reload

if [ "$TARGET" = "all" ] || [ "$TARGET" = "service" ]; then
    $SUDO systemctl enable --now sworld-backup.service
    $SUDO systemctl restart sworld-backup.service
    $SUDO systemctl --no-pager --lines=0 status sworld-backup.service || true
fi

if [ "$TARGET" = "all" ] || [ "$TARGET" = "agent" ]; then
    $SUDO systemctl enable --now sworld-backup-agent.service
    $SUDO systemctl restart sworld-backup-agent.service
    $SUDO systemctl --no-pager --lines=0 status sworld-backup-agent.service || true
fi

printf 'готово: %s\n' "$TARGET" >&2