# secure_boot.setup_mode

<!-- finding-meta
{"id": "secure_boot.setup_mode", "kind": "finding", "title": "Platform is in setup mode", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.setup_mode/", "needs_review": false}
-->

Setup mode means no Platform Key is enrolled. Secure Boot can't enforce anything and any software can enroll its own keys. It's a different state from Secure Boot being off.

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
| warning | warn | `Platform is in setup mode` | `No Platform Key is enrolled (SetupMode is 1), so Secure Boot can't be enforced and any software can enroll keys. This is a different state from Secure Boot being turned off.` |
| info | pass | `Platform is in user mode` | `A Platform Key is enrolled (SetupMode is 0).` |
| info | skip | `Setup mode not readable` | `The SetupMode variable could not be read, so whether a Platform Key is enrolled is unknown.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the SetupMode EFI variable. 1 is a warning, 0 is info (user mode, a Platform Key is enrolled), and an unreadable variable is a skip.

## What to do

The tool's suggestion: `Review the Secure Boot state and keys.`

```console
$ sudo lamboot-signing-keys status
```

Enrolling a Platform Key (or a vendor's default keys from the firmware setup screen) takes the firmware out of setup mode. The tool doesn't enroll keys by itself.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Example output

```text
{"id":"secure_boot.setup_mode","severity":"warning","status":"warn","title":"Platform is in setup mode","message":"No Platform Key is enrolled (SetupMode is 1), so Secure Boot can't be enforced and any software can enroll keys. This is a different state from Secure Boot being turned off."}
```

From the Fedora 45 fixture built from a lab guest.

## Related findings

- [`secure_boot.enabled`](secure_boot.enabled.md)
- [`keys.status.setup_mode`](keys.status.setup_mode.md)
