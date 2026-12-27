# migrate.status.bootloaders

<!-- finding-meta
{"id": "migrate.status.bootloaders", "kind": "finding", "title": "Installed bootloaders: <bootloaders>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "status", "severities": ["warning", "info"], "statuses": ["pass", "skip"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.bootloaders/", "needs_review": false}
-->

The bootloaders installed on the ESP.

## Facts

- Tool: `lamboot-migrate`
- Category: `status`
- Severities it can have: warning, info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `Installed bootloaders: <bootloaders>` | `The ESP at <esp_path> isn't readable by this user.` |
| info | pass | `Installed bootloaders: <bootloaders>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

status lists the loaders it finds on the ESP. A list is info. An ESP this user can't read is a warning skip: run status as root.

## What to do

The tool's suggestion: `Run lamboot-migrate status as root.`

```console
$ sudo lamboot-migrate status
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`bootloader.count`](bootloader.count.md)
