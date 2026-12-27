# esp.free_space

<!-- finding-meta
{"id": "esp.free_space", "kind": "finding", "title": "ESP has <free_pct>% free", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "esp", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.free_space/", "needs_review": false}
-->

The ESP is running low on free space. A kernel or bootloader update that can't write its files can leave the system unbootable.

## Facts

- Tool: `lamboot-diagnose`
- Category: `esp`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error/info/warning | fail/pass/warn | `ESP is <used_pct>% full` | `Only <avail_mb> MB free of <total_mb> MB (<free_pct>% free).` |
| info | pass | `ESP has <free_pct>% free` | `<avail_mb> MB free of <total_mb> MB.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the ESP's size and free space with df. At 10 percent free or more the finding is info; below 10 percent it's a warning; below 5 percent it's an error. lamboot-esp reports the same condition as esp.filesystem.space.

## What to do

The tool's suggestion: `Remove stale kernel images and orphaned files.`

```console
$ sudo lamboot-esp clean --dry-run
```

Also useful:

```console
$ lamboot-esp inventory
$ lamboot-esp clean
```

Review the dry-run list, then add --apply to remove the stale files. Old distribution directories under EFI/ aren't touched by clean; remove those by hand once you're sure which bootloader you boot from.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Example output

```text
{"id":"esp.free_space","severity":"warning","status":"warn","title":"ESP is 91% full"}  (shape only; the numbers depend on your ESP)
```

## Related findings

- [`esp.filesystem.space`](esp.filesystem.space.md)
- [`esp.stale.backup_files`](esp.stale.backup_files.md)
- [`esp.stale.interrupted_tmp`](esp.stale.interrupted_tmp.md)
