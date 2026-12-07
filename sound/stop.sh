# sound/stop.sh
set -euo pipefail

UNIT_DIR="${SOUND_UNIT_DIR:-/etc/systemd/system}"
SUDO=""

if [ "$(id -u)" -ne 0 ]; then
    SUDO="sudo"
fi

command -v systemctl >/dev/null 2>&1 || {
    printf 'systemctl не найден: остановите процесс вручную\n' >&2
    exit 1
}

$SUDO systemctl disable --now sworld-sound.service 2>/dev/null || true
$SUDO rm -f "$UNIT_DIR/sworld-sound.service"
$SUDO systemctl daemon-reload

printf 'остановлено: sworld-sound.service\n' >&2