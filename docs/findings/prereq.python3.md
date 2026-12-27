# prereq.python3

<!-- finding-meta
{"id": "prereq.python3", "kind": "finding", "title": "python3 is installed", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "prereq", "severities": ["warning", "info"], "statuses": ["pass", "skip"], "remediation": "command", "risks": ["moderate"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/prereq.python3/", "needs_review": false}
-->

Says whether python3 is installed. The checks that read signature lists, policy.toml and the trust log, and the one that reads a PE file's signature, run python3 on the file.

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
| warning | skip | `python3 is not installed` | `The signature-list, policy.toml and trust-log checks need it, so they are skipped.` |
| info | pass | `python3 is installed` | `The signature-list, policy.toml and trust-log checks read their files with it.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan looks for python3 on the path. Installed is a pass, and missing is a warning skip that names the package. Without it those checks are skipped with the reason.

## What to do

The tool's suggestion: `Install the python3 package.`

```console
$ sudo apt install python3 || sudo dnf install python3 || sudo pacman -S python
```

Install the python3 package: apt install python3, dnf install python3 or pacman -S python.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.db`](secure_boot.db.md)
- [`lamboot.policy`](lamboot.policy.md)
- [`lamboot.fs_reason`](lamboot.fs_reason.md)
