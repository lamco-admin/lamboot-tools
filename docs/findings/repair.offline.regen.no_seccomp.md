# repair.offline.regen.no_seccomp

<!-- finding-meta
{"id": "repair.offline.regen.no_seccomp", "kind": "finding", "title": "Can't run the sandbox", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_entries", "severities": ["warning"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.regen.no_seccomp/", "needs_review": false}
-->

There is no system call filter for this machine's architecture, so the sandbox isn't started.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_entries`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `lib/lamboot-offline-sandbox.sh`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `Can't run the sandbox` | `no seccomp table for this architecture` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The sandbox never runs without its filter.

## What to do

```console
$ sudo lamboot-repair --offline DISK --regen writer --plan-only
```

The host writer runs no guest code and can be named instead:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.offline.no_boot_entries`](repair.offline.no_boot_entries.md)
