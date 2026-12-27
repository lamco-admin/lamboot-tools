"""LamBootState and LamBootCrashCount: one reader of the efivar byte layout.

An efivarfs file is a 4-byte little-endian attribute word followed by the
value; both variables are one byte. This is the Python twin of
``lamboot_efivar_u8`` / ``lamboot_boot_state`` in ``lib/lamboot-toolkit-lib.sh``;
``tests/lib-efivars.bats`` feeds both the same bytes.
"""
from __future__ import annotations

STATE_NAMES = {0: "Fresh", 1: "Booting", 2: "BootedOK", 3: "CrashLoop"}

_ATTRIBUTE_BYTES = 4


def state_code(data: bytes) -> int:
    """The one-byte value after the attribute word. A variable shorter than 5
    bytes raises ValueError; it is never read as 0."""
    if len(data) < _ATTRIBUTE_BYTES + 1:
        raise ValueError(f"efivar is {len(data)} bytes; need at least {_ATTRIBUTE_BYTES + 1}")
    return data[_ATTRIBUTE_BYTES]


def state_name(code: int) -> str:
    return STATE_NAMES.get(code, "Unknown")
