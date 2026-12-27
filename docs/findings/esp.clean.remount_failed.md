# esp.clean.remount_failed

<!-- finding-meta
{"id": "esp.clean.remount_failed", "kind": "finding", "title": "Could not remount ESP read-write", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_clean", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.clean.remount_failed/", "needs_review": false}
-->

The cleanup needed the ESP writable and couldn't remount it read-write. Nothing was removed.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_clean`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Could not remount ESP read-write` | `Nothing was removed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool remounts a read-only ESP read-write before it removes anything. If the remount fails the finding is critical and the run stops.

## What to do

```console
$ lamboot-esp check
```

Find what holds the ESP, fix the mount, then run the cleanup again.

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.deploy.remount_failed`](esp.deploy.remount_failed.md)
- [`esp.filesystem.mount_rw`](esp.filesystem.mount_rw.md)
