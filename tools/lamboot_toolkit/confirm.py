"""The typed-word confirmation of ``confirm_destructive``.

Only the exact token, typed as one whole line on standard input, passes. No
flag answers it: ``--yes``, ``--auto`` and ``--force`` have no effect, so the
caller doesn't pass them in. The rule is the shell library's, down to its
corners: the reply is compared whole (no stripping), end of input, a last line
with no newline and an empty token all decline, and under ``--dry-run`` nothing
is asked.
"""
from __future__ import annotations

import sys
from typing import Optional, TextIO

TYPED = 0       # the token was typed: the caller may proceed
DECLINED = 1    # declined, wrong, end of input, or no token: the caller stops
DRY_RUN = 2     # nothing asked, nothing may run: the caller prints its plan


def terminal_safe(text: str, multi: bool = True) -> str:
    """``text`` with control characters (and DEL and the C1 range) replaced by
    ``?``; newline and tab stay when ``multi``."""
    out = []
    for ch in text:
        code = ord(ch)
        keep = multi and ch in "\n\t"
        if not keep and (code < 0x20 or code == 0x7F or 0x80 <= code <= 0x9F):
            out.append("?")
        else:
            out.append(ch)
    return "".join(out)


def confirm_destructive(
    question: str,
    token: str,
    *,
    dry_run: bool = False,
    stdin: "Optional[TextIO]" = None,
    stderr: "Optional[TextIO]" = None,
) -> int:
    """Ask before a step that destroys or rewrites data. Returns ``TYPED``,
    ``DECLINED`` or ``DRY_RUN``; anything but ``TYPED`` means stop."""
    stdin = stdin if stdin is not None else sys.stdin
    stderr = stderr if stderr is not None else sys.stderr
    if dry_run:
        print(f"DRY-RUN: would ask: {terminal_safe(question)} (type {token})", file=stderr)
        return DRY_RUN
    if not token:
        return DECLINED
    print(f"{terminal_safe(question)}: type {token} to proceed > ", end="", file=stderr, flush=True)
    try:
        line = stdin.readline()
    except (OSError, ValueError):
        print("", file=stderr)
        return DECLINED
    if not line.endswith("\n"):
        # Shell `read` returns failure for a last line without a newline, so the
        # shell library declines it; the twin does the same.
        print("", file=stderr)
        return DECLINED
    return TYPED if line[:-1] == token else DECLINED


def confirm_explicit(
    question: str,
    token: str,
    *,
    yes: bool = False,
    dry_run: bool = False,
    stdin: "Optional[TextIO]" = None,
    stderr: "Optional[TextIO]" = None,
) -> int:
    """The confirmation for the operation the user named on the command line
    (the shell's ``confirm_explicit``). ``yes`` is True only when ``--yes`` was
    given: ``--auto`` and ``--force`` are not parameters, because they must never
    authorize a destructive main operation by themselves. A ``--yes`` answer is
    logged on stderr and returns ``TYPED``; under ``dry_run`` nothing is asked or
    read (``DRY_RUN``); otherwise the token must be typed as in
    ``confirm_destructive``."""
    stderr = stderr if stderr is not None else sys.stderr
    if dry_run:
        print(f"DRY-RUN: would ask: {terminal_safe(question)} (type {token})", file=stderr)
        return DRY_RUN
    if yes:
        print(f"confirmed: {terminal_safe(question)} (confirmation given by --yes)", file=stderr)
        return TYPED
    return confirm_destructive(question, token, stdin=stdin, stderr=stderr)
