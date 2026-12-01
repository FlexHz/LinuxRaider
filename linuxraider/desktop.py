"""Desktop entry, icon resource resolution, and XDG integration for LinuxRaider."""

from importlib import resources
import os
import shlex
import shutil
import subprocess
import sys
from typing import Optional, Tuple


DESKTOP_ENTRY_TEMPLATE = """[Desktop Entry]
Name=LinuxRaider
GenericName=Game Visual Enhancer
Comment=Control de brillo, gamma y ecualización de sombras para juegos
Exec={exec_cmd}
Icon={icon_path}
Terminal=false
Type=Application
Categories=Game;Utility;Settings;
Keywords=gamma;brightness;contrast;shadow;gaming;raider;
StartupNotify=true
StartupWMClass=linuxraider
"""


def get_icon_path() -> str:
    """Return an existing filesystem path to the packaged LinuxRaider icon."""
    try:
        pkg_icon = resources.files("linuxraider.resources").joinpath("linuxraider.png")
        pkg_icon_str = os.fspath(pkg_icon)
        if os.path.isfile(pkg_icon_str):
            return pkg_icon_str
    except Exception:
        pass

    fallback_candidates = [
        os.path.join(os.path.dirname(__file__), "resources", "linuxraider.png"),
        os.path.join(os.path.dirname(__file__), "..", "resources", "linuxraider.png"),
        os.path.expanduser("~/.local/share/icons/hicolor/256x256/apps/linuxraider.png"),
    ]
    for candidate in fallback_candidates:
        if os.path.isfile(candidate):
            return os.path.abspath(candidate)
    return os.path.abspath(fallback_candidates[0])


def _xdg_data_home() -> str:
    return os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")


def _desktop_paths() -> Tuple[str, str, str, str]:
    data_home = _xdg_data_home()
    app_dir = os.path.join(data_home, "applications")
    icon_dir = os.path.join(data_home, "icons", "hicolor", "256x256", "apps")
    desktop_path = os.path.join(app_dir, "linuxraider.desktop")
    icon_path = os.path.join(icon_dir, "linuxraider.png")
    return app_dir, icon_dir, desktop_path, icon_path


def _refresh_desktop_caches(app_dir: str, icon_theme_dir: str) -> None:
    commands = [
        ["update-desktop-database", app_dir],
        ["gtk-update-icon-cache", "-f", "-t", icon_theme_dir],
        ["kbuildsycoca6", "--noincremental"],
    ]
    for cmd in commands:
        if shutil.which(cmd[0]):
            subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def _resolve_exec_cmd(exec_path: Optional[str] = None) -> str:
    if exec_path:
        return shlex.quote(os.path.abspath(os.path.expanduser(exec_path)))

    which_bin = shutil.which("linuxraider")
    if which_bin:
        return shlex.quote(which_bin)

    local_bin = os.path.expanduser("~/.local/bin/linuxraider")
    if os.path.isfile(local_bin) and os.access(local_bin, os.X_OK):
        return shlex.quote(local_bin)

    return f"{shlex.quote(sys.executable)} -m linuxraider"


def install_desktop(exec_path: Optional[str] = None) -> Tuple[str, str]:
    """Install the user-level .desktop launcher and application icon."""
    app_dir, icon_dir, desktop_path, icon_dest = _desktop_paths()
    os.makedirs(app_dir, exist_ok=True)
    os.makedirs(icon_dir, exist_ok=True)

    icon_src = get_icon_path()
    if not os.path.isfile(icon_src):
        raise FileNotFoundError(f"No se encontró el ícono en '{icon_src}'.")
    shutil.copy2(icon_src, icon_dest)

    exec_cmd = _resolve_exec_cmd(exec_path)
    desktop_content = DESKTOP_ENTRY_TEMPLATE.format(exec_cmd=exec_cmd, icon_path=icon_dest)
    with open(desktop_path, "w", encoding="utf-8") as f:
        f.write(desktop_content)
    os.chmod(desktop_path, 0o755)

    icon_theme_dir = os.path.join(_xdg_data_home(), "icons", "hicolor")
    _refresh_desktop_caches(app_dir, icon_theme_dir)
    return desktop_path, icon_dest


def uninstall_desktop() -> Tuple[bool, bool]:
    """Remove the user-level .desktop launcher and application icon."""
    app_dir, _, desktop_path, icon_dest = _desktop_paths()
    removed_desktop = False
    removed_icon = False

    if os.path.exists(desktop_path):
        os.remove(desktop_path)
        removed_desktop = True
    if os.path.exists(icon_dest):
        os.remove(icon_dest)
        removed_icon = True

    icon_theme_dir = os.path.join(_xdg_data_home(), "icons", "hicolor")
    _refresh_desktop_caches(app_dir, icon_theme_dir)
    return removed_desktop, removed_icon
