# secure_boot.audit_mode

<!-- finding-meta
{"id": "secure_boot.audit_mode", "kind": "finding", "title": "Platform is in audit mode", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.audit_mode/", "needs_review": false}
-->

Says whether the firmware is in audit mode, where it logs a signature failure and boots the image anyway. Audit mode is for testing a key set before enforcing it, so a machine left in it isn't protected by Secure Boot.

## Facts

- Tool: `lamboot-diagnose`
- Category: `secure_boot`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Platform is in audit mode` | `AuditMode is 1: the firmware logs signature failures and boots the image anyway, so Secure Boot doesn't protect this boot. Audit mode is meant for testing a key set before it is enforced.` |
| info | pass | `Platform is not in audit mode` | `AuditMode is 0, so signature failures stop an image from loading.` |
| info | skip | `Audit mode not readable` | `The AuditMode variable could not be read; many firmwares don't create it.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the AuditMode and DeployedMode EFI variables. AuditMode 1 is a warning, 0 is info, and a variable that can't be read is a skip (many firmwares don't create it). DeployedMode is reported in the context.

## What to do

The tool's suggestion: `Review the Secure Boot state and keys.`

```console
$ sudo lamboot-signing-keys status
```

Leave audit mode from the firmware setup screen once the keys are right. The tool doesn't change firmware variables.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.enabled`](secure_boot.enabled.md)
- [`secure_boot.setup_mode`](secure_boot.setup_mode.md)
