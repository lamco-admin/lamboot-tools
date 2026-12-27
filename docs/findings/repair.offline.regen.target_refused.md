# repair.offline.regen.target_refused

<!-- finding-meta
{"id": "repair.offline.regen.target_refused", "kind": "finding", "title": "The target refused the entries", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_entries", "severities": ["warning"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.regen.target_refused/", "needs_review": false}
-->

The ESP refused the entries because a path there was a symbolic link.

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
| warning | fail | `The target refused the entries` | `<why>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The copy never follows a link on the target.

## What to do

```console
$ sudo lamboot-repair --offline DISK --plan-only
```

Preview again after the fix; nothing is written:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.offline.no_boot_entries`](repair.offline.no_boot_entries.md)
