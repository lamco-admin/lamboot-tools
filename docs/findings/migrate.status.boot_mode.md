# migrate.status.boot_mode

<!-- finding-meta
{"id": "migrate.status.boot_mode", "kind": "finding", "title": "Boot mode: <boot_mode>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "status", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.boot_mode/", "needs_review": false}
-->

The boot mode the status command found.

## Facts

- Tool: `lamboot-migrate`
- Category: `status`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Boot mode: <boot_mode>` | `System is in <boot_mode> mode.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

status checks for /sys/firmware/efi and reports uefi or bios. Always info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`boot_mode.uefi`](boot_mode.uefi.md)
