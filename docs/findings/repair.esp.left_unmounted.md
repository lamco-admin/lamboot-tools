# repair.esp.left_unmounted

<!-- finding-meta
{"id": "repair.esp.left_unmounted", "kind": "finding", "title": "The ESP is unmounted", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_esp", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.esp.left_unmounted/", "needs_review": false}
-->

The filesystem repair finished but the ESP couldn't be mounted again. The tool stopped and ran nothing else, so nothing was written to the empty mount point.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_esp`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `The ESP is unmounted` | `The filesystem check finished but <mp> couldn't be mounted again. Nothing else was run, so nothing was written to the empty directory. Mount it with: <cmd>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After the fsck step the tool mounts the ESP again with its original options. If that fails the finding is critical.

## What to do

The tool's suggestion: `Mount the ESP again with its original options.`

```console
$ sudo <cmd>
```

Mount the ESP again with its original options, then run the repair again. The finding's remediation names the exact mount command.

## What the tool won't do for you

After this finding, lamboot-repair runs no further step, so it can't write to the unmounted mount point.

## Related findings

- [`repair.esp.fs_issues`](repair.esp.fs_issues.md)
