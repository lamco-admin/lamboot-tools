# esp.deploy.remount_failed

<!-- finding-meta
{"id": "esp.deploy.remount_failed", "kind": "finding", "title": "Could not remount ESP read-write", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_deploy", "severities": ["critical"], "statuses": ["fail"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.deploy.remount_failed/", "needs_review": false}
-->

The deploy needed the ESP writable and couldn't remount it read-write.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_deploy`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Could not remount ESP read-write` | `Underlying mount failed remount; ensure the ESP is not held by another process.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool remounts a read-only ESP read-write before it copies files. If that fails the finding is critical and nothing is written.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.clean.remount_failed`](esp.clean.remount_failed.md)
- [`esp.filesystem.mount_rw`](esp.filesystem.mount_rw.md)
