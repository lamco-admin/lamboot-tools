# repair.rollback.fsck_not_undone

<!-- finding-meta
{"id": "repair.rollback.fsck_not_undone", "kind": "finding", "title": "The filesystem repair is not undone", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_rollback", "severities": ["info"], "statuses": ["skip"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.rollback.fsck_not_undone/", "needs_review": false}
-->

The run being rolled back repaired the ESP's filesystem, and this rollback leaves that repair in place.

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
| info | skip | `The filesystem repair is not undone` | `This run saved an image of the ESP before fsck.fat -a. rollback restores it only with --restore-image, because that discards everything written to the ESP since the run.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The saved partition image is restored only with --restore-image, because that discards everything written to the ESP since the run.

## What to do

The tool's suggestion: `Restore the saved partition image.`

```console
$ sudo lamboot-repair rollback --restore-image --dry-run
$ sudo lamboot-repair rollback --restore-image
```

Preview, then restore the image; it asks for the word overwrite:

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`repair.esp.fs_issues`](repair.esp.fs_issues.md)
