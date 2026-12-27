# repair.esp.fs_issues

<!-- finding-meta
{"id": "repair.esp.fs_issues", "kind": "finding", "title": "ESP filesystem has issues", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_esp", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.esp.fs_issues/", "needs_review": false}
-->

fsck.fat reported problems on the ESP's filesystem.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_esp`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `ESP filesystem has issues` | `fsck.fat -n reported problems on the unmounted filesystem.` |
| warning | fail | `ESP filesystem has issues` | `fsck.fat -n reported problems on the read-only ESP.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

On an unmounted or read-only ESP the tool runs fsck.fat -n and treats a non-zero result as a problem. The repair step unmounts the ESP when you pass `--auto` or `--yes` (or type the confirmation word), checks it and mounts it again with the options it had.

## What to do

The tool's suggestion: `Run the filesystem repair.`

```console
$ sudo lamboot-repair --auto --yes
```

Also useful:

```console
$ lamboot-repair --plan-only
```

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`esp.filesystem.integrity`](esp.filesystem.integrity.md)
- [`repair.esp.left_unmounted`](repair.esp.left_unmounted.md)
- [`repair.esp.fs_unchecked`](repair.esp.fs_unchecked.md)
