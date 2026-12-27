# doctor.resume.preview_matches

<!-- finding-meta
{"id": "doctor.resume.preview_matches", "kind": "finding", "title": "The plan matches the preview", "tool": "lamboot-doctor", "tools": ["lamboot-doctor"], "category": "doctor", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/doctor.resume.preview_matches/", "needs_review": false}
-->

The doctor asked for root, scanned again under root and got the same plan the unprivileged run showed you, so what it is about to do is what you saw.

## Facts

- Tool: `lamboot-doctor`
- Category: `doctor`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-doctor`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `The plan matches the preview` | `The fresh scan under root gave the plan the unprivileged run showed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

On a resumed run (the one sudo starts), the doctor compares each step of the fresh plan (id, severity, policy and command) with the plan saved by the unprivileged run. Equal plans give this info pass.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-doctor never applies a critical fix on its own. A critical step always needs a typed confirmation, even with `--yes` or `--auto`, and a warning-level step is never applied without you choosing it.

## Related findings

- [`doctor.resume.preview_differs`](doctor.resume.preview_differs.md)
- [`doctor.resume.preview_refused`](doctor.resume.preview_refused.md)
- [`doctor.plan.summary`](doctor.plan.summary.md)
