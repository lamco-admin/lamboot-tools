# prereq.fsck_fat

<!-- finding-meta
{"id": "prereq.fsck_fat", "kind": "finding", "title": "fsck.fat is installed", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "prereq", "severities": ["warning", "info"], "statuses": ["pass", "skip"], "remediation": "command", "risks": ["moderate"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/prereq.fsck_fat/", "needs_review": false}
-->

Says whether fsck.fat is installed. The esp.integrity check runs it read-only on an ESP that is unmounted, as it is when you scan a disk with --offline.

## Facts

- Tool: `lamboot-diagnose`
- Category: `prereq`
- Severities it can have: warning, info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `fsck.fat is not installed` | `The esp.integrity check needs it, so the check is skipped.` |
| info | pass | `fsck.fat is installed` | `The esp.integrity check runs it read-only on an unmounted ESP.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan looks for fsck.fat on the path. Installed is a pass, and missing is a warning skip that names the package (dosfstools).

## What to do

The tool's suggestion: `Install the dosfstools package.`

```console
$ sudo apt install dosfstools || sudo dnf install dosfstools || sudo pacman -S dosfstools
```

Install the dosfstools package: apt install dosfstools, dnf install dosfstools or pacman -S dosfstools.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`esp.integrity`](esp.integrity.md)
- [`esp.filesystem`](esp.filesystem.md)
- [`prereq.python3`](prereq.python3.md)
