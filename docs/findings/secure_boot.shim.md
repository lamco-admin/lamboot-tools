# secure_boot.shim

<!-- finding-meta
{"id": "secure_boot.shim", "kind": "finding", "title": "Shim's SBAT data wasn't found", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "secure_boot", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/secure_boot.shim/", "needs_review": false}
-->

Reports the version and SBAT generation of the shim on the ESP, for shim 15.x and 16 and later alike. SBAT is the revocation scheme that lets the firmware refuse a shim or bootloader generation with a known hole.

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
| warning | warn | `Shim <ver> is below the firmware's SBAT level` | `The shim at <DIAG_SHIM_PATH> has SBAT generation <gen> and the firmware's revocation level asks for <level>, so this shim has been revoked and may refuse to start.` |
| info | skip | `Shim's SBAT data wasn't found` | `The image at <DIAG_SHIM_PATH> carries no readable SBAT section, so its generation and version can't be reported.` |
| info | pass | `Shim <ver>, SBAT generation <gen>` | `Shim <major>at <DIAG_SHIM_PATH> has SBAT generation <gen><level>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the shim image's .sbat text for its generation and vendor version, and the SbatLevelRT variable for the firmware's revocation level. A generation below the firmware's level is a warning, since that shim has been revoked and may refuse to start. Otherwise the finding is info. A shim with no readable SBAT text is a skip. With no shim on the ESP there is no finding.

## What to do

The tool's suggestion: `Update the shim package.`

```console
$ sudo lamboot-signing-keys status
```

Update the shim package through your distribution.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.ms_2023`](secure_boot.ms_2023.md)
- [`secure_boot.signature.bootloader`](secure_boot.signature.bootloader.md)
- [`esp.fallback_path`](esp.fallback_path.md)
