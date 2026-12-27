# migrate.preflight.root_not_identified

<!-- finding-meta
{"id": "migrate.preflight.root_not_identified", "kind": "finding", "title": "The target's root filesystem isn't settled", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.root_not_identified/", "needs_review": false}
-->

With `--method B`, the tool can't tell which filesystem on the disk holds the system to convert, so it stopped before it changed anything.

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
| critical | fail | `The target's root filesystem isn't settled` | `<1>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Exactly one filesystem has to hold an os-release file and an fstab whose line for `/` names it. The tool refuses when none does, when several do, when the root is on LVM, and when `--root-partition` names something that holds no installed system.

## What to do

The tool's suggestion: `Name the root with --root-partition.`

```console
$ sudo lamboot-migrate preflight --method B --disk <OPT_DISK> --root-partition DEVICE
```

Also useful:

```console
$ sudo lamboot-migrate preflight --method B --disk /dev/sda --root-partition /dev/sda2
```

The message lists what was found. If one of the partitions is the right one, name it:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.root_identified`](migrate.preflight.root_identified.md)
