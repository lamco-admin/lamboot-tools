# prereq.mokutil

<!-- finding-meta
{"id": "prereq.mokutil", "kind": "finding", "title": "mokutil is installed", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "prereq", "severities": ["warning", "info"], "statuses": ["pass", "skip"], "remediation": "command", "risks": ["moderate"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/prereq.mokutil/", "needs_review": false}
-->

Says whether mokutil is installed. The secure_boot checks count the keys enrolled through shim with it.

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
| warning | skip | `mokutil is not installed` | `Without it the MOK count is left out of the secure_boot checks.` |
| info | pass | `mokutil is installed` | `The secure_boot checks count the keys enrolled through shim with it.` |
| info | skip | `mokutil is not installed` | `A system started in Legacy mode doesn't need it.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan looks for mokutil on the path. Installed is a pass, and missing is a warning skip that names the package. Without it secure_boot.mok_enrolled isn't reported.

## What to do

The tool's suggestion: `Install the mokutil package.`

```console
$ sudo apt install mokutil || sudo dnf install mokutil || sudo pacman -S mokutil
```

Install the mokutil package: apt install mokutil, dnf install mokutil or pacman -S mokutil.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.mok_enrolled`](secure_boot.mok_enrolled.md)
- [`prereq.efibootmgr`](prereq.efibootmgr.md)
- [`prereq.sbverify`](prereq.sbverify.md)
