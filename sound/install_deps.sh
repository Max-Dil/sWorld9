# sound/install_deps.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON="${SOUND_PYTHON:-python3}"

command -v "$PYTHON" >/dev/null 2>&1 || {
    printf 'интерпретатор %s не найден: установите Python 3.11+\n' "$PYTHON" >&2
    exit 1
}

if "$PYTHON" -c 'import numpy, scipy, lameenc' >/dev/null 2>&1; then
    printf 'зависимости sound уже установлены\n' >&2
    exit 0
fi

if ! "$PYTHON" -m pip --version >/dev/null 2>&1; then
    printf 'pip не найден у %s: установите python3-pip\n' "$PYTHON" >&2
    exit 1
fi

printf 'установка зависимостей sound: %s\n' "$PYTHON" >&2

if ! "$PYTHON" -m pip install --upgrade -r "$ROOT/requirements.txt"; then
    printf 'повторная попытка с --user --break-system-packages (PEP 668)\n' >&2
    "$PYTHON" -m pip install --user --break-system-packages --upgrade -r "$ROOT/requirements.txt"
fi

if ! "$PYTHON" -c 'import numpy, scipy, lameenc' >/dev/null 2>&1; then
    printf 'зависимости sound не установлены: проверьте pip и права\n' >&2
    exit 1
fi

printf 'готово: numpy, scipy, lameenc\n' >&2