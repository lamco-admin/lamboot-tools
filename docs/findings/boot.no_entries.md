# boot.no_entries

<!-- finding-meta
{"id": "boot.no_entries", "kind": "finding", "title": "No boot entries were discovered", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/boot.no_entries/", "needs_review": false}
-->

LamBoot found no BLS entries to boot.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `No boot entries were discovered` | `LamBoot found zero BLS entries to boot.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule reads the entries_discovered event's total. Without that event it adds up the count= of every bls_entries_found event (one is written per volume). A total of zero is an error.

## What to do

The tool's suggestion: `Check BLS placement: /loader/entries on the ESP, with the /boot/ prefix for a no-separate-/boot layout.`

```console
$ lamboot-esp inventory
```

Also useful:

```console
$ lamboot-diagnose bls
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`bls.count`](bls.count.md)
- [`repair.offline.no_boot_entries`](repair.offline.no_boot_entries.md)
