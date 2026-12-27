# fstab.root_uuid_form

<!-- finding-meta
{"id": "fstab.root_uuid_form", "kind": "finding", "title": "Root filesystem uses UUID/LABEL/PARTUUID", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "fstab", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/fstab.root_uuid_form/", "needs_review": false}
-->

Checks that the root filesystem is named in fstab by a stable name.

## Facts

- Tool: `lamboot-diagnose`
- Category: `fstab`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Root uses a raw device path` | `Raw kernel device names (e.g. /dev/sda2) can shift when disks/partitions are reordered; prefer UUID=.` |
| info | pass | `Root filesystem uses UUID/LABEL/PARTUUID` |  |
| info | pass | `Root uses a stable device-mapper path (LVM/dm)` | `Device-mapper names are deterministic and stable across disk/partition reordering — equivalent to UUID for boot stability.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the line for / in fstab. UUID=, PARTUUID= or LABEL= is info, and so is a device-mapper path (/dev/mapper or /dev/dm-), which is stable. A raw /dev/ path such as /dev/sda2 is a warning.

## What to do

The tool's suggestion: `Convert root entry to UUID.`

```console
$ sudo lamboot-repair --fix-fstab
```

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`fstab.dev_paths`](fstab.dev_paths.md)
