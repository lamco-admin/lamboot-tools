"""Shared exit-code table — SPEC-LAMBOOT-TOOLKIT-V1 §6.

Identical to ``lib/lamboot-toolkit-lib.sh``'s ``EXIT_*`` constants, so a consumer
scripting the suite gets the same semantics from every tool, bash or Python.
Code 8 is EXIT_BUSY (another run holds the lock); 9 and up are reserved for
tool-specific use (documented in the tool's man). A usage error is
EXIT_ERROR (1), never argparse's default 2, which would read as EXIT_PARTIAL.
"""
from __future__ import annotations

import argparse
import sys

EXIT_OK = 0
EXIT_ERROR = 1
EXIT_PARTIAL = 2
EXIT_NOOP = 3
EXIT_UNSAFE = 4
EXIT_ABORT = 5
EXIT_NOT_APPLICABLE = 6
EXIT_PREREQUISITE = 7
EXIT_BUSY = 8
EXIT_MISSING_LIB = 127  # shell convention; the bash tools' library guard


class ToolkitArgumentParser(argparse.ArgumentParser):
    """argparse with the suite's usage-error code: exit 1, not 2."""

    def error(self, message: str):  # type: ignore[override]
        self.print_usage(sys.stderr)
        self.exit(EXIT_ERROR, f"{self.prog}: error: {message}\n")
