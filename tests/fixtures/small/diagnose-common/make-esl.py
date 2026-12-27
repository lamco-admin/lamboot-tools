#!/usr/bin/env python3
"""make-esl.py OUT SPEC...: write an efivarfs file holding EFI signature lists.

A SPEC is x509:NAME (one list with the fixture certificate certs/NAME.der.b64)
or sha256:N (one list of N SHA-256 hashes). The file starts with the four
attribute bytes efivarfs shows, then the lists.
"""
import base64, os, struct, sys, uuid

X509 = uuid.UUID("a5c059a1-94e4-4aa7-87b5-ab155c2bf072").bytes_le
SHA256 = uuid.UUID("c1c41626-504c-4092-aca9-41f936934328").bytes_le
OWNER = uuid.UUID("77fa9abd-0359-4d32-bd60-28f4e78f784b").bytes_le
here = os.path.dirname(os.path.abspath(__file__))


def esl(kind, sig_data):
    size = 16 + len(sig_data[0])
    body = b"".join(OWNER + d for d in sig_data)
    return kind + struct.pack("<III", 28 + len(body), 0, size) + body


out = b"\x07\x00\x00\x00"
for spec in sys.argv[2:]:
    kind, _, arg = spec.partition(":")
    if kind == "x509":
        der = base64.b64decode(open(os.path.join(here, "certs", arg + ".der.b64")).read())
        out += esl(X509, [der])
    elif kind == "sha256":
        out += esl(SHA256, [bytes([i % 251]) * 32 for i in range(int(arg))])
    else:
        sys.exit("make-esl: unknown spec " + spec)
open(sys.argv[1], "wb").write(out)
