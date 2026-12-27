#!/usr/bin/env python3
"""Build a small PE32+ file that carries what a loader's identity is made of.

  make-loader.py OUT [--sbat TEXT] [--ascii TEXT]... [--utf16 TEXT]...

--sbat becomes the .sbat section (the text a real loader carries there, with
\\n for a new line); --ascii and --utf16 are strings placed in the code
section, the way a loader's messages sit in the binary. The file is never run,
only read by the scan, so the code is a single return.
"""
import argparse
import struct


def align(n, a):
    return (n + a - 1) // a * a


def build(sbat, ascii_strings, utf16_strings):
    text = b"\xc3" + b"\0" * 15
    for s in ascii_strings:
        text += s.encode() + b"\0"
    for s in utf16_strings:
        text += s.encode("utf-16-le") + b"\0\0"
    sections = [(b".text", 0x60000020, text)]
    if sbat is not None:
        sections.append((b".sbat", 0x40000040, sbat.replace("\\n", "\n").encode() + b"\0"))
    file_align, sect_align = 0x200, 0x1000
    dos = bytearray(0x80)
    dos[0:2] = b"MZ"
    struct.pack_into("<I", dos, 0x3C, 0x80)
    opt_size = 112 + 16 * 8
    headers_end = 0x80 + 4 + 20 + opt_size + 40 * len(sections)
    raw = align(headers_end, file_align)
    table = b""
    body = b""
    va = sect_align
    for name, chars, data in sections:
        size = align(len(data), file_align)
        table += struct.pack("<8sIIIIIIHHI", name, len(data), va, size, raw + len(body), 0, 0, 0, 0, chars)
        body += data + b"\0" * (size - len(data))
        va += align(len(data), sect_align)
    coff = struct.pack("<HHIIIHH", 0x8664, len(sections), 0, 0, 0, opt_size, 0x2022)
    opt = struct.pack("<HBBIIIIIQIIHHHHHHIIIIHHQQQQII", 0x20B, 14, 0, 0, 0, 0, sect_align, sect_align,
                      0x140000000, sect_align, file_align, 0, 0, 0, 0, 0, 0, 0, va, raw, 0, 10, 0,
                      0x100000, 0x1000, 0x100000, 0x1000, 0, 16)
    opt += b"\0" * (opt_size - len(opt))
    head = bytes(dos) + b"PE\0\0" + coff + opt + table
    return head + b"\0" * (raw - len(head)) + body


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--sbat")
    ap.add_argument("--ascii", action="append", default=[])
    ap.add_argument("--utf16", action="append", default=[])
    a = ap.parse_args()
    with open(a.out, "wb") as f:
        f.write(build(a.sbat, a.ascii, a.utf16))


main()
