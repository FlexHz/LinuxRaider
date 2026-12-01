#!/usr/bin/env bash
set -euo pipefail

REPO_URL="https://github.com/FlexHz/LinuxRaider.git"
DEFAULT_REF="${LINUXRAIDER_REF:-main}"

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
INSTALL_DIR="$DATA_HOME/linuxraider"
BIN_DIR="$HOME/.local/bin"
APP_DIR="$DATA_HOME/applications"
ICON_PATH="$DATA_HOME/icons/hicolor/256x256/apps/linuxraider.png"

ACTION="install"
FORCE_VENV=0
REF="$DEFAULT_REF"
TMP_DIR=""

cleanup() {
    if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then
        rm -rf "$TMP_DIR"
    fi
}
trap cleanup EXIT

usage() {
    cat <<EOF
Instalador de LinuxRaider

Uso:
  ./install.sh [opciones]
  curl -fsSL https://raw.githubusercontent.com/FlexHz/LinuxRaider/main/install.sh | bash

Opciones:
  --ref <rama|tag>   Rama o etiqueta de GitHub a descargar (por defecto: $DEFAULT_REF)
  --venv             Forzar instalación en un entorno virtual aislado (pip)
  --uninstall, -u    Desinstalar LinuxRaider del usuario actual
  --help, -h         Mostrar esta ayuda
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --uninstall|-u)
            ACTION="uninstall"
            shift
            ;;
        --venv)
            FORCE_VENV=1
            shift
            ;;
        --ref)
            if [[ $# -lt 2 ]]; then
                echo "Error: --ref requiere un argumento." >&2
                exit 1
            fi
            REF="$2"
            shift 2
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            echo "Opción desconocida: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

uninstall_linuxraider() {
    if [[ -x "$BIN_DIR/linuxraider" ]]; then
        "$BIN_DIR/linuxraider" uninstall-desktop >/dev/null 2>&1 || true
    fi

    rm -f "$BIN_DIR/linuxraider" \
          "$APP_DIR/linuxraider.desktop" \
          "$ICON_PATH"
    rm -rf "$INSTALL_DIR"

    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$APP_DIR" >/dev/null 2>&1 || true
    fi
    if command -v gtk-update-icon-cache >/dev/null 2>&1; then
        gtk-update-icon-cache -f -t "$DATA_HOME/icons/hicolor" >/dev/null 2>&1 || true
    fi
    if command -v kbuildsycoca6 >/dev/null 2>&1; then
        kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
    fi

    echo "✓ LinuxRaider desinstalado correctamente."
    if [[ -d "$HOME/.config/linuxraider" ]]; then
        echo "  Nota: tus perfiles y ajustes en $HOME/.config/linuxraider se conservaron."
    fi
}

if [[ "$ACTION" == "uninstall" ]]; then
    uninstall_linuxraider
    exit 0
fi

# Detect Python >= 3.10
PYTHON_BIN="$(command -v python3 || true)"
if [[ -z "$PYTHON_BIN" ]]; then
    echo "Error: python3 no está instalado. Se requiere Python 3.10 o superior." >&2
    exit 1
fi

if ! "$PYTHON_BIN" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 10) else 1)'; then
    PY_VER="$("$PYTHON_BIN" -c 'import sys; print(".".join(map(str, sys.version_info[:3])))')"
    echo "Error: Se requiere Python 3.10 o superior (encontrado: $PY_VER)." >&2
    exit 1
fi

# Determine source directory (local checkout or download from GitHub)
SCRIPT_PATH="${BASH_SOURCE[0]:-}"
SOURCE_DIR=""
if [[ -n "$SCRIPT_PATH" && -f "$SCRIPT_PATH" ]]; then
    CANDIDATE_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
    if [[ -f "$CANDIDATE_DIR/pyproject.toml" && -d "$CANDIDATE_DIR/linuxraider" ]]; then
        SOURCE_DIR="$CANDIDATE_DIR"
    fi
fi

if [[ -z "$SOURCE_DIR" ]]; then
    TMP_DIR="$(mktemp -d)"
    SOURCE_DIR="$TMP_DIR/source"
    mkdir -p "$SOURCE_DIR"
    echo "Descargando LinuxRaider ($REF) desde GitHub..."

    if command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
        ARCHIVE_URL="https://github.com/FlexHz/LinuxRaider/archive/${REF}.tar.gz"
        curl -fsSL "$ARCHIVE_URL" | tar -xz --strip-components=1 -C "$SOURCE_DIR"
    elif command -v git >/dev/null 2>&1; then
        git clone --depth 1 --branch "$REF" "$REPO_URL" "$SOURCE_DIR"
    else
        echo "Error: se requiere 'curl' + 'tar' o 'git' para descargar LinuxRaider desde GitHub." >&2
        exit 1
    fi
fi

mkdir -p "$BIN_DIR" "$INSTALL_DIR"

# Install either using system PyQt6 (ideal for Arch/CachyOS/Fedora/Ubuntu packages)
# or an isolated virtualenv with pip.
if [[ "$FORCE_VENV" -eq 0 ]] && "$PYTHON_BIN" -c "import PyQt6.QtWidgets, PyQt6.QtDBus" >/dev/null 2>&1; then
    echo "Usando PyQt6 del sistema ($PYTHON_BIN)..."
    rm -rf "$INSTALL_DIR/venv" "$INSTALL_DIR/app"
    mkdir -p "$INSTALL_DIR/app"
    cp -a "$SOURCE_DIR/linuxraider" "$INSTALL_DIR/app/"
    find "$INSTALL_DIR/app" -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
    find "$INSTALL_DIR/app" -type f -name "*.py[co]" -delete 2>/dev/null || true

    cat > "$BIN_DIR/linuxraider" <<EOF
#!/usr/bin/env bash
set -euo pipefail
export PYTHONPATH="$INSTALL_DIR/app\${PYTHONPATH:+:\$PYTHONPATH}"
exec "$PYTHON_BIN" -m linuxraider "\$@"
EOF
    chmod +x "$BIN_DIR/linuxraider"
else
    echo "Creando entorno virtual aislado en $INSTALL_DIR/venv..."
    rm -rf "$INSTALL_DIR/app" "$INSTALL_DIR/venv"

    if ! "$PYTHON_BIN" -m venv "$INSTALL_DIR/venv"; then
        echo "Error: no se pudo crear el entorno virtual de Python." >&2
        echo "Instala PyQt6 del sistema o el módulo venv:" >&2
        echo "  - Arch / CachyOS: sudo pacman -S python-pyqt6" >&2
        echo "  - Fedora:         sudo dnf install python3-pyqt6" >&2
        echo "  - Debian/Ubuntu:  sudo apt install python3-pyqt6 python3-venv" >&2
        exit 1
    fi

    VENV_PY="$INSTALL_DIR/venv/bin/python"
    if ! "$VENV_PY" -m pip --version >/dev/null 2>&1; then
        "$VENV_PY" -m ensurepip --upgrade >/dev/null 2>&1 || true
    fi

    if ! "$VENV_PY" -m pip --version >/dev/null 2>&1; then
        echo "Error: pip no está disponible dentro del entorno virtual." >&2
        echo "Instala python-pyqt6 del sistema o python3-pip/python3-venv." >&2
        exit 1
    fi

    "$VENV_PY" -m pip install --no-cache-dir "$SOURCE_DIR"
    ln -sf "$INSTALL_DIR/venv/bin/linuxraider" "$BIN_DIR/linuxraider"
fi

# Register desktop launcher & icon
"$BIN_DIR/linuxraider" install-desktop --exec "$BIN_DIR/linuxraider"

echo ""
echo "✓ LinuxRaider instalado correctamente:"
echo "  - CLI / GUI: $BIN_DIR/linuxraider"
echo "  - Lanzador:  $APP_DIR/linuxraider.desktop"

# Runtime dependency warnings (non-fatal)
if ! command -v kscreen-doctor >/dev/null 2>&1; then
    echo ""
    echo "⚠ Aviso: 'kscreen-doctor' no está en el PATH."
    echo "  LinuxRaider requiere KDE Plasma 6 Wayland (paquete 'kscreen' / 'libkscreen')."
fi

if ! "$PYTHON_BIN" -c 'import ctypes, ctypes.util; lib = ctypes.util.find_library("lcms2") or "liblcms2.so.2"; ctypes.CDLL(lib)' >/dev/null 2>&1; then
    echo ""
    echo "⚠ Aviso: no se detectó 'liblcms2' (LittleCMS 2)."
    echo "  Instálalo con tu gestor de paquetes:"
    echo "  - Arch / CachyOS: sudo pacman -S lcms2"
    echo "  - Fedora:         sudo dnf install lcms2"
    echo "  - Debian/Ubuntu:  sudo apt install liblcms2-2"
fi

case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *)
        echo ""
        echo "ℹ Añade '$BIN_DIR' a tu PATH si el comando 'linuxraider' no se reconoce:"
        echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
        ;;
esac
