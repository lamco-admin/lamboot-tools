# repair.offline.regen.engines_differ

<!-- finding-meta
{"id": "repair.offline.regen.engines_differ", "kind": "finding", "title": "The two engines disagree", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_entries", "severities": ["info"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.regen.engines_differ/", "needs_review": false}
-->

The sandboxed engine and the host writer produced different entries.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_entries`
- Severities it can have: info
- Statuses it can have: fail
- Emitted from: `lib/lamboot-offline-sandbox.sh`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | fail | `The two engines disagree` | `<diffs>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With both available, their output is compared; the difference is listed in the message.

## What to do

```console
$ sudo lamboot-repair --offline DISK --plan-only
```

Preview again after the fix; nothing is written:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.offline.no_boot_entries`](repair.offline.no_boot_entries.md)
