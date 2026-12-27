# trust.sb_direct

<!-- finding-meta
{"id": "trust.sb_direct", "kind": "finding", "title": "Image trusted directly via firmware db (not shim/MOK)", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/trust.sb_direct/", "needs_review": false}
-->

The image was trusted directly through the firmware's db, not through shim and MOK.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Image trusted directly via firmware db (not shim/MOK)` | `verified_via=firmware_db_fallback — confirm the signing chain is intended.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule reads verified_via from the verified image load. firmware_db_fallback is a warning that asks you to confirm the signing chain is what you intended.

## What to do

```console
$ lamboot-signing-keys status
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`trust.sb_off`](trust.sb_off.md)
