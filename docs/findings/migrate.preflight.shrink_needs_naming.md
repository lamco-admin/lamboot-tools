# migrate.preflight.shrink_needs_naming

<!-- finding-meta
{"id": "migrate.preflight.shrink_needs_naming", "kind": "finding", "title": "Only a named partition other than the root is shrunk", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.shrink_needs_naming/", "needs_review": false}
-->

The disk has no room for the ESP, and the partition that could give it holds something other than the system's root. The tool doesn't shrink such a partition unless you name it.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Only a named partition other than the root is shrunk` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Room for the ESP comes from free space, or from the last partition on the disk. When that partition isn't the root, `to-uefi` stops before the first write, with `--yes` too, until `--shrink-partition` names it.

## What to do

The tool's suggestion: `Name the partition if it may be shrunk.`

```console
$ sudo lamboot-migrate preflight --shrink-partition <dev>
```

Also useful:

```console
$ sudo lamboot-migrate preflight --method B --disk /dev/sda --shrink-partition /dev/sda3
```

Make sure you have a backup of that partition. Then name it, and look at the plan before you convert:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.root_identified`](migrate.preflight.root_identified.md)
