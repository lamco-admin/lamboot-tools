# repair.rollback.nothing

<!-- finding-meta
{"id": "repair.rollback.nothing", "kind": "finding", "title": "Nothing to roll back", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_rollback", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.rollback.nothing/", "needs_review": false}
-->

Everything the repair run changed is already as it was before the run, so rollback has nothing to restore.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_rollback`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `Nothing to roll back` | `Everything the run changed is already as it was before the run.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool compares each saved file, the saved ESP tree and the boot entries the run made with what is there now. When nothing differs the finding is info and the exit code is 3.

## What to do

```console
$ sudo lamboot-repair rollback --dry-run
```

Nothing to do. To see what a run changed, preview the rollback:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.rollback.done`](repair.rollback.done.md)
- [`repair.rollback.no_backup`](repair.rollback.no_backup.md)
