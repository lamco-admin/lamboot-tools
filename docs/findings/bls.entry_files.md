# bls.entry_files

<!-- finding-meta
{"id": "bls.entry_files", "kind": "finding", "title": "BLS entry <conf>: its files weren't all checked", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bls", "severities": ["warning", "info"], "statuses": ["skip", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/bls.entry_files/", "needs_review": false}
-->

A BLS entry names a kernel, initrd or UKI file that isn't on disk. The boot manager lists the entry and fails when it's selected.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bls`
- Severities it can have: warning, info
- Statuses it can have: skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `BLS entry <conf> names a file that doesn't exist` | `Not found under the entry's own filesystem, the ESP or /boot: <missing>.` |
| info | skip | `BLS entry <conf>: its files weren't all checked` | `Not on the ESP: <missing>. It may be on the root filesystem or /boot: <LAMBOOT_OFFLINE_NO_ROOT>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

For each entry, the scan checks every path in its linux, initrd, efi and uki lines. It looks in the entry's own filesystem (the ESP or /boot) and then the other one. A missing file makes the finding a warning that names the file.

## What to do

The fix is manual. The tool names no command for it.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bls.ENTRY.valid`](bls.ENTRY.valid.md)
- [`bls.kernel_coverage`](bls.kernel_coverage.md)
