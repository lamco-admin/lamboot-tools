#!/usr/bin/env python3
"""Regenerate the copies of the two library constants that other files carry,
from their one source each:

  * the envelope schema: lib/lamboot-envelope.schema.json is copied into
    print_json_schema (lib/lamboot-toolkit-lib.sh) and into
    tools/lamboot_toolkit/envelope.py (the inlined and packaged forms of the
    library ship only two files, so the text must live inside the library);
  * the finding documentation base: LAMBOOT_DOC_BASE in
    lib/lamboot-toolkit-lib.sh is copied into envelope.DOC_BASE.

usage: embed-schema.py [--check] [--root DIR]
  --check   change nothing; exit 1 and name each stale file (for CI and tests)
  --root    the tree to work on (default: this repository)
"""
import argparse
import pathlib
import re
import sys

ap = argparse.ArgumentParser()
ap.add_argument("--check", action="store_true")
ap.add_argument("--root", default=str(pathlib.Path(__file__).resolve().parents[2]))
args = ap.parse_args()

root = pathlib.Path(args.root)
schema = (root / "lib" / "lamboot-envelope.schema.json").read_text()
lib_path = root / "lib" / "lamboot-toolkit-lib.sh"
py_path = root / "tools" / "lamboot_toolkit" / "envelope.py"
lib = lib_path.read_text()
py = py_path.read_text()

begin = "# BEGIN EMBEDDED SCHEMA\n"
end = "# END EMBEDDED SCHEMA\n"
pat = re.compile(re.escape(begin) + r".*?" + re.escape(end), re.S)

lib_body = "    cat <<'LAMBOOT_ENVELOPE_SCHEMA'\n" + schema + "LAMBOOT_ENVELOPE_SCHEMA\n"
py_body = "_ENVELOPE_SCHEMA_JSON = r'''\n" + schema + "'''\n"
if not pat.search(lib) or not pat.search(py):
    sys.exit("embedded-schema markers not found")
new_lib = pat.sub(lambda m: begin + lib_body + end, lib, count=1)
new_py = pat.sub(lambda m: begin + py_body + end, py, count=1)

m = re.search(r'^LAMBOOT_DOC_BASE="([^"]+)"$', lib, re.M)
if not m:
    sys.exit("LAMBOOT_DOC_BASE not found in the library")
base = m.group(1)
py_base_pat = re.compile(r'^DOC_BASE = "[^"]*"$', re.M)
if not py_base_pat.search(new_py):
    sys.exit("DOC_BASE not found in envelope.py")
new_py = py_base_pat.sub(lambda _m: 'DOC_BASE = "%s"' % base, new_py, count=1)

stale = []
if new_lib != lib:
    stale.append(str(lib_path))
if new_py != py:
    stale.append(str(py_path))
if args.check:
    if stale:
        sys.exit("stale generated text in: " + ", ".join(stale) + " (run tests/support/embed-schema.py)")
    sys.exit(0)
lib_path.write_text(new_lib)
py_path.write_text(new_py)
