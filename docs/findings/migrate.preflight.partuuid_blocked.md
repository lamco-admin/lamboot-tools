# migrate.preflight.partuuid_blocked

<!-- finding-meta
{"id": "migrate.preflight.partuuid_blocked", "kind": "finding", "title": "A PARTUUID name couldn't be rewritten", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.partuuid_blocked/", "needs_review": false}
-->

A place that names a partition by PARTUUID can't be rewritten, so the conversion is refused before the first write.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `A PARTUUID name couldn't be rewritten` | `The partitions of <OPT_DISK> get new PARTUUIDs, and the system would not boot with the old ones: <why>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The file is LILO's configuration, isn't text, can't be written, is a GRUB environment block without `grub-editenv`, or is copied into an initramfs that nothing here can rebuild.

## What to do

The tool's suggestion: `Name the filesystem by UUID= in those files, or make them writable.`

Name the filesystem with `UUID=` in that file, make it writable, or install the program the message names, then run `preflight` again.

## What the tool won't do for you

No flag skips this check.

## Related findings

- [`migrate.preflight.partuuid`](migrate.preflight.partuuid.md)
