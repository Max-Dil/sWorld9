# sound/up.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UNIT_DIR="${SOUND_UNIT_DIR:-/etc/systemd/system}"
SERVICE_USER="${SOUND_USER:-$(id -un)}"
PORT="${SOUND_PORT:-8090}"

SUDO=""

if [ "$(id -u)" -ne 0 ]; then
    SUDO="sudo"
fi

command -v python3 >/dev/null 2>&1 || {
    printf 'python3 не найден: установите Python 3.11+\n' >&2
    exit 1
}

if [ "${SOUND_SKIP_INSTALL:-0}" != "1" ]; then
    "$ROOT/install_deps.sh"
fi

mkdir -p "$ROOT/storage"

command -v systemctl >/dev/null 2>&1 || {
    printf 'systemctl не найден: запустите вручную python3 %s/server.py\n' "$ROOT" >&2
    exit 0
}

sed -e "s|@SOUND_ROOT@|$ROOT|g" -e "s|@SOUND_USER@|$SERVICE_USER|g" -e "s|@SOUND_PORT@|$PORT|g" \
    "$ROOT/deploy/sworld-sound.service.in" | $SUDO tee "$UNIT_DIR/sworld-sound.service" >/dev/null

$SUDO systemctl daemon-reload
$SUDO systemctl enable --now sworld-sound.service
$SUDO systemctl restart sworld-sound.service
$SUDO systemctl --no-pager --lines=0 status sworld-sound.service || true

printf 'готово: http://127.0.0.1:%s\n' "$PORT" >&2