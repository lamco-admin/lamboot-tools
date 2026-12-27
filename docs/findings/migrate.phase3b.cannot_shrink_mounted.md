# migrate.phase3b.cannot_shrink_mounted

<!-- finding-meta
{"id": "migrate.phase3b.cannot_shrink_mounted", "kind": "finding", "title": "Cannot shrink mounted filesystem <dev> (at <mnt>)", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.phase3b.cannot_shrink_mounted/", "needs_review": false}
-->

Room for the ESP would have to come from a mounted filesystem, and this tool shrinks only an unmounted one.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Cannot shrink mounted filesystem <dev> (at <mnt>)` | `<disk> has <value>. Room for them would have to come from <LAMBOOT_SHRINK_DESC>, which is mounted at <mnt>, and this tool shrinks only an unmounted filesystem. <value>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight checks whether the filesystem to shrink is mounted. If so, it's critical.

## What to do

```console
$ lamboot-migrate to-uefi --dry-run --method B --disk /dev/sdb
$ lamboot-migrate to-uefi --dry-run --method C --esp-disk /dev/sdb
```

Boot live media and run the conversion with Method B:

Or keep this disk as it is and put the ESP on a second, empty disk:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.shrink_required`](migrate.preflight.shrink_required.md)
