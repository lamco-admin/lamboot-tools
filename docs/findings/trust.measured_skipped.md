# trust.measured_skipped

<!-- finding-meta
{"id": "trust.measured_skipped", "kind": "finding", "title": "Measured boot unavailable (no TPM)", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["info"], "statuses": ["info"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/trust.measured_skipped/", "needs_review": false}
-->

Measured boot was unavailable because the host has no usable TPM. Kernel and command-line measurements were skipped.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: info
- Statuses it can have: info
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | info | `Measured boot unavailable (no TPM)` | `kernel/cmdline measurement was skipped — this host has no usable TPM.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule looks for a kernel_measurement_skipped event whose note says no_tpm. That is info.

## What to do

The tool's suggestion: `Add a vTPM to enable PCR measurement + attestation.`

The fix is manual. The tool names no command for it.

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.
