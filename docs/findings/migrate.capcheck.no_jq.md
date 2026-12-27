# migrate.capcheck.no_jq

<!-- finding-meta
{"id": "migrate.capcheck.no_jq", "kind": "finding", "title": "jq not installed; capcheck readiness audit skipped", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.capcheck.no_jq/", "needs_review": false}
-->

jq isn't installed, so the preflight can't read the capability audit and skipped it.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `jq not installed; capcheck readiness audit skipped` | `Install jq to enable capcheck-driven preflight gating.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight checks for jq. Info.

## What to do

```console
$ sudo apt install jq
```

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.capcheck.unavailable`](migrate.capcheck.unavailable.md)
