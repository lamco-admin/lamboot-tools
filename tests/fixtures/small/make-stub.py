#!/usr/bin/env python3
"""Build a synthetic PE32+ EFI stub for the uki-build tests.

The real systemd stub has a nonzero image base (0x14df90000 on Debian 13), a
4 KiB section alignment and a handful of small sections. Tests need stubs that
differ in exactly those numbers, without shipping a real binary. The output is
a valid enough PE for binutils (`objdump -h`, `objcopy --add-section`) and for
the tool's own parser; its code is a single `ret`, so it never runs.

  make-stub.py OUT [--image-base 0x140000000] [--section-align 0x1000]
                   [--file-align 0x200] [--signed] [--machine x64|arm64]

--signed adds a certificate-table entry (a dummy blob after the last section),
the shape a distro's pre-signed stub has, so the tool's "remove the signature
first" step has something to find.
"""
import argparse
import struct
import sys

SECTIONS = [
    # name, characteristics, size of content
    (b".text", 0x60000020, 0x1800),
    (b".rdata", 0x40000040, 0x600),
    (b".data", 0xC0000040, 0x300),
    (b".sbat", 0x40000040, 0x80),
    (b".sdmagic", 0x40000040, 0x100),
    (b".reloc", 0x42000040, 0x40),
]


# The section table of Debian 12's systemd-boot-efi 252.x stub, rebuilt from
# the numbers the lab read (no byte of the real binary is copied): the stub
# declares 512-byte alignment for sections and file, and its own .sdmagic sits at
# RVA 0x19100, which is not a multiple of 512.
SECTIONS_252 = [
    (b".text", 0x60000020, 0x18000, 0x1000),
    (b".sdmagic", 0x40000040, 0x40, 0x19100),
    (b".data", 0xC0000040, 0x400, 0x19200),
    (b".sbat", 0x40000040, 0x80, 0x19600),
    (b".reloc", 0x42000040, 0x40, 0x19800),
]


def align_up(value: int, align: int) -> int:
    return (value + align - 1) // align * align


# The names a systemd stub of each release holds in its data.
NAMES_252 = ".linux .osrel .cmdline .initrd .splash .dtb .pcrsig .pcrpkey"
NAMES_254 = ".linux .osrel .cmdline .initrd .splash .dtb .uname .sbat .pcrsig .pcrpkey"
NAMES_256 = ".linux .osrel .cmdline .initrd .ucode .splash .dtb .uname .sbat .pcrsig .pcrpkey"
NAMES_257 = NAMES_256 + " .profile .dtbauto .hwids"
STUB_VERSION = "257.13-1~deb13u1"


def build(image_base: int, section_align: int, file_align: int, signed: bool, machine: str, layout: str = "default",
          version: str = STUB_VERSION, names: str = NAMES_257) -> bytes:
    machine_id = {"x64": 0x8664, "arm64": 0xAA64}[machine]
    dos = bytearray(0x80)
    dos[0:2] = b"MZ"
    struct.pack_into("<I", dos, 0x3C, 0x80)

    sections = SECTIONS
    fixed_rva = {}
    if layout == "bookworm-252":
        sections = [(n, f, sz) for n, f, sz, _ in SECTIONS_252]
        fixed_rva = {n: r for n, _, _, r in SECTIONS_252}
    magic = f"#### LoaderInfo: systemd-stub {version} ####".encode() + b"\0" if version else b""
    listed = b"".join(n.encode() + b"\0" for n in names.split())
    contents = {b".sdmagic": magic, b".data" if layout == "bookworm-252" else b".rdata": listed}
    nsec = len(sections)
    opt_size = 112 + 16 * 8
    headers_end = 0x80 + 4 + 20 + opt_size + 40 * nsec
    size_of_headers = align_up(headers_end, file_align)

    rva = align_up(size_of_headers, section_align)
    raw = size_of_headers
    table, bodies = [], []
    for i, (name, flags, size) in enumerate(sections):
        if name in fixed_rva:
            rva = fixed_rva[name]
        raw_size = align_up(size, file_align)
        body = bytes([0xC3]) + bytes((i * 7 + j) % 251 for j in range(1, size)) if name == b".text" else \
            bytes((i * 31 + j) % 251 for j in range(size))
        if name in contents:
            body = contents[name].ljust(size, b"\0")[:size]
        table.append((name, size, rva, raw_size, raw, flags))
        bodies.append(body.ljust(raw_size, b"\0"))
        rva += align_up(size, section_align)
        raw += raw_size
    size_of_image = align_up(max(r + max(sz, 1) for _n, sz, r, *_ in [(t[0], t[1], t[2]) for t in table]), section_align)
    file_end = raw

    cert_off = cert_len = 0
    tail = b""
    if signed:
        cert_off = align_up(file_end, 8)
        blob = b"LBT-SYNTHETIC-SIGNATURE" * 4
        cert_len = align_up(8 + len(blob), 8)
        tail = b"\0" * (cert_off - file_end) + struct.pack("<IHH", cert_len, 0x0200, 0x0002) + blob.ljust(cert_len - 8, b"\0")

    pe = b"PE\0\0" + struct.pack("<HHIIIHH", machine_id, nsec, 0x5F000000, 0, 0, opt_size, 0x0022)
    opt = struct.pack(
        "<HBBIIIIIQIIHHHHHHIIIIHHQQQQII",
        0x20B, 14, 0, sections[0][2], 0, 0, table[0][2], table[0][2],
        image_base, section_align, file_align,
        0, 0, 0, 0, 0, 0, 0,
        size_of_image, size_of_headers, 0, 10, 0, 0x100000, 0x1000, 0x100000, 0x1000, 0, 16,
    )
    assert len(opt) == 112, len(opt)
    dirs = bytearray(16 * 8)
    if signed:
        struct.pack_into("<II", dirs, 4 * 8, cert_off, cert_len)
    sec_table = b"".join(
        struct.pack("<8sIIIIIIHHI", name, size, rva_, raw_size, raw_ptr, 0, 0, 0, 0, flags)
        for name, size, rva_, raw_size, raw_ptr, flags in table
    )
    header = bytes(dos) + pe + opt + bytes(dirs) + sec_table
    out = header.ljust(size_of_headers, b"\0") + b"".join(bodies) + tail
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--image-base", default="0x140000000")
    ap.add_argument("--section-align", default="0x1000")
    ap.add_argument("--file-align", default="0x200")
    ap.add_argument("--signed", action="store_true")
    ap.add_argument("--machine", choices=("x64", "arm64"), default="x64")
    ap.add_argument("--layout", choices=("default", "bookworm-252"), default="default")
    ap.add_argument("--stub-version", default=STUB_VERSION, help="empty: no .sdmagic")
    ap.add_argument("--names", default=NAMES_257)
    a = ap.parse_args()
    data = build(int(a.image_base, 0), int(a.section_align, 0), int(a.file_align, 0), a.signed, a.machine, a.layout,
                 a.stub_version, a.names)
    with open(a.out, "wb") as fh:
        fh.write(data)
    return 0


if __name__ == "__main__":
    sys.exit(main())
