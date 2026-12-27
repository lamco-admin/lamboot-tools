# trust.shim_rejected

<!-- finding-meta
{"id": "trust.shim_rejected", "kind": "finding", "title": "Image verification was REJECTED", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/trust.shim_rejected/", "needs_review": false}
-->

The trust chain refused the image.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Image verification was REJECTED` | `verified_via=<via> — the image was refused by the trust chain.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule reads verified_via from the verified image load. shim_sbat_rejected, shim_not_enrolled, shim_absent_after_driver_load, firmware_db_rejected and rejected each give an error that names the value.

## What to do

The tool's suggestion: `Check MOK enrolment and the kernel signature.`

```console
$ sudo lamboot-signing-keys status
```

Also useful:

```console
$ lamboot-inspect trust-log --errors-only
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`trust.sb_off`](trust.sb_off.md)
- [`boot.event_failed`](boot.event_failed.md)
