#!/usr/bin/env python3
"""LinuxRaider entry point.

- If launched without arguments (or with --gui): Launches the graphical user interface.
- If launched with CLI subcommands (e.g. toggle, apply, status): Executes CLI action.
"""

from linuxraider.app import main

if __name__ == "__main__":
    main()
