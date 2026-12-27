# migrate.preflight.ready

<!-- finding-meta
{"id": "migrate.preflight.ready", "kind": "finding", "title": "Ready for to-uefi", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.ready/", "needs_review": false}
-->

Every check of the first phase passed, so to-uefi wouldn't refuse.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Ready for to-uefi` | `Every check passed; to-uefi would not refuse. Nothing was changed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

preflight finished with no refusal, no missing tool and no already-UEFI system. Info.

## What to do

The tool's suggestion: `Run the conversion.`

```console
$ sudo lamboot-migrate to-uefi
```

Run the conversion: sudo lamboot-migrate to-uefi

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
