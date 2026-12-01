"""Application entry point for LinuxRaider."""

import sys


def main():
    """Launch GUI when called with no arguments (or --gui/-g), otherwise run CLI."""
    if len(sys.argv) == 1 or (len(sys.argv) == 2 and sys.argv[1] in ("--gui", "-g")):
        from .ui.main_window import run_gui

        run_gui()
    else:
        from .cli import main as cli_main

        cli_main()
