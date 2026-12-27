# boot.firmware_fallback

<!-- finding-meta
{"id": "boot.firmware_fallback", "kind": "finding", "title": "Booted via firmware LoadImage, not the native PE loader", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/boot.firmware_fallback/", "needs_review": false}
-->

LamBoot booted through the firmware's LoadImage and not its native PE loader, because the native filesystem backend wasn't available for this layout.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Booted via firmware LoadImage, not the native PE loader` | `The native filesystem backend was unavailable for this layout.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule looks for an image_loaded_firmware event and no native image load in the log. That combination is a warning.

## What to do

The tool's suggestion: `Confirm the native FS backend covers this /boot filesystem; otherwise a UEFI driver was used.`

The fix is manual. The tool names no command for it.

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`inspect.report_recovered`](inspect.report_recovered.md)
