# prereq.efibootmgr

<!-- finding-meta
{"id": "prereq.efibootmgr", "kind": "finding", "title": "efibootmgr is installed", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "prereq", "severities": ["warning", "info"], "statuses": ["pass", "skip"], "remediation": "command", "risks": ["moderate"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/prereq.efibootmgr/", "needs_review": false}
-->

Says whether efibootmgr is installed. The boot_entries checks read the firmware's boot entries with it, and without it they can't run.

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
| warning | skip | `efibootmgr is not installed` | `The boot_entries checks need it to read the firmware's boot entries, so they are skipped.` |
| info | pass | `efibootmgr is installed` | `The boot_entries checks read the firmware's entries with it.` |
| info | skip | `efibootmgr is not installed` | `A system started in Legacy mode doesn't need it.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan looks for efibootmgr on the path. Installed is a pass. Missing is a warning skip that names the package. Asking for the boot_entries category by name without it exits 7.

## What to do

The tool's suggestion: `Install the efibootmgr package.`

```console
$ sudo apt install efibootmgr || sudo dnf install efibootmgr || sudo pacman -S efibootmgr
```

Install the efibootmgr package: apt install efibootmgr, dnf install efibootmgr or pacman -S efibootmgr.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`boot_entries.count`](boot_entries.count.md)
- [`boot_entries.target_exists`](boot_entries.target_exists.md)
- [`prereq.mokutil`](prereq.mokutil.md)
