# bls.ENTRY.valid

<!-- finding-meta
{"id": "bls.ENTRY.valid", "kind": "family", "title": "BLS entry <value> missing linux, efi or uki field", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bls", "severities": ["warning"], "statuses": ["fail"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/bls.ENTRY.valid/", "needs_review": false, "pattern": "bls.<value>.valid", "placeholder": "ENTRY", "instances": 0}
-->

This page covers a family of ids. In `bls.ENTRY.valid`, `ENTRY` is the file name of the BLS entry without .conf.

One BLS entry has none of the three lines that make it bootable: linux, efi or uki.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bls`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `BLS entry <value> missing linux, efi or uki field` | `<conf> has none of a 'linux', 'efi' or 'uki' line.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan parses each loader/entries/*.conf file. An entry with none of those lines is a warning, and the id carries the entry's file name without .conf.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bls.count`](bls.count.md)
- [`bls.entry_files`](bls.entry_files.md)
