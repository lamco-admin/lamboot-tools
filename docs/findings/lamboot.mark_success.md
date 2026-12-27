# lamboot.mark_success

<!-- finding-meta
{"id": "lamboot.mark_success", "kind": "finding", "title": "Service check skipped (offline)", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "lamboot", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/lamboot.mark_success/", "needs_review": false}
-->

LamBoot's crash-loop recovery needs lamboot-mark-success.service to run after each good boot. If it isn't enabled, the counter only goes up.

## Facts

- Tool: `lamboot-diagnose`
- Category: `lamboot`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `lamboot-mark-success.service installed but not enabled` | `Enable to ensure crash-loop recovery works.` |
| info | skip | `Service check skipped (offline)` | `whether a unit is enabled needs the target's running systemd` |
| info | pass | `lamboot-mark-success.service is enabled` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan asks systemctl whether the unit is enabled. Enabled is info. Installed but not enabled is a warning. It's a skip with --offline, because it needs the target's running systemd.

## What to do

The tool's suggestion: `Enable the mark-success service.`

```console
$ sudo systemctl enable lamboot-mark-success.service
```

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`repair.lamboot.mark_success_disabled`](repair.lamboot.mark_success_disabled.md)
- [`vm.lamboot_crash_counter`](vm.lamboot_crash_counter.md)
