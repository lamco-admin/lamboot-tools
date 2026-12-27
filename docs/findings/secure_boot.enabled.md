# secure_boot.enabled

<!-- finding-meta
{"id": "secure_boot.enabled", "kind": "finding", "title": "Secure Boot check skipped (offline)", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.enabled/", "needs_review": false}
-->

Reports whether the firmware's Secure Boot is on. With it off, the firmware runs any boot binary without checking a signature.

## Facts

- Tool: `lamboot-diagnose`
- Category: `secure_boot`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Secure Boot is disabled` | `The firmware doesn't verify what it boots, so an unsigned or tampered boot binary runs unchecked.` |
| info | skip | `Secure Boot check skipped (offline)` | `the state lives in the firmware's variable store, not on the disk` |
| info | skip | `Secure Boot check skipped (BIOS boot)` |  |
| info | skip | `Secure Boot state not readable` | `efivarfs not accessible (requires root for some systems).` |
| info | skip | `Secure Boot state not readable` | `<sb_var> could not be read.` |
| info | pass | `Secure Boot is enabled` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the SecureBoot EFI variable under the EFI variable directory. 1 is info, 0 is a warning. If the variable can't be read (efivarfs isn't accessible to this user) or the system booted in BIOS mode, or with --offline, the finding is a skip.

## What to do

The tool's suggestion: `Review the Secure Boot state and keys.`

```console
$ sudo lamboot-signing-keys status
```

Turn Secure Boot on in the firmware setup screen. LamBoot needs a signed boot chain (shim plus an enrolled key) to run with it on.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.setup_mode`](secure_boot.setup_mode.md)
- [`secure_boot.mok_enrolled`](secure_boot.mok_enrolled.md)
- [`keys.status.secure_boot`](keys.status.secure_boot.md)
