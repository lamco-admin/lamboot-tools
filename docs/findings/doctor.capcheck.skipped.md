# doctor.capcheck.skipped

<!-- finding-meta
{"id": "doctor.capcheck.skipped", "kind": "finding", "title": "Capability audit skipped (offline)", "tool": "lamboot-doctor", "tools": ["lamboot-doctor"], "category": "doctor", "severities": ["info"], "statuses": ["skip"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/doctor.capcheck.skipped/", "needs_review": false}
-->

The doctor didn't run the firmware capability audit, because you asked for an offline run. lamboot-capcheck would audit the host the doctor runs on, not the disk you named.

## Facts

- Tool: `lamboot-doctor`
- Category: `doctor`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-doctor`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `Capability audit skipped (offline)` | `no offline form: lamboot-capcheck would audit the host the doctor runs on, not the target disk` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With --offline the doctor skips the audit and says why. Info skip.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-doctor never applies a critical fix on its own. A critical step always needs a typed confirmation, even with `--yes` or `--auto`, and a warning-level step is never applied without you choosing it.

## Related findings

- [`capcheck.domain.DOMAIN.CHECK`](capcheck.domain.DOMAIN.CHECK.md)
- [`capcheck.quirk.QUIRK`](capcheck.quirk.QUIRK.md)
