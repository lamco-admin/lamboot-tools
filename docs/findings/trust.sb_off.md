# trust.sb_off

<!-- finding-meta
{"id": "trust.sb_off", "kind": "finding", "title": "Kernel was not cryptographically verified (Secure Boot off)", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/trust.sb_off/", "needs_review": false}
-->

The kernel wasn't cryptographically verified because Secure Boot was off or overridden.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Kernel was not cryptographically verified (Secure Boot off)` | `image_verified recorded degraded_trust_sb_off — firmware trusted the image, no shim/MOK verification occurred.` |
| warning | warn | `Kernel trust degraded (Secure Boot disabled / overridden)` | `verified_via=<via>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule reads verified_via from the trust log's verified image load. degraded_trust_sb_off, security_override and sb_disabled each give a warning.

## What to do

The tool's suggestion: `Secure Boot is off, so the kernel was not cryptographically verified. Enrol a MOK (Config 3) or use pre-enrolled OVMF VARS (Config 4) for real trust.`

```console
$ lamboot-signing-keys status
```

Turn Secure Boot on in firmware and enroll the keys, or accept the posture on a lab machine:

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`trust.sb_direct`](trust.sb_direct.md)
- [`trust.shim_rejected`](trust.shim_rejected.md)
- [`secure_boot.enabled`](secure_boot.enabled.md)
