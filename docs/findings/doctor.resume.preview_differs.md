# doctor.resume.preview_differs

<!-- finding-meta
{"id": "doctor.resume.preview_differs", "kind": "finding", "title": "The plan differs from the preview", "tool": "lamboot-doctor", "tools": ["lamboot-doctor"], "category": "doctor", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/doctor.resume.preview_differs/", "needs_review": false}
-->

Under root the doctor's fresh scan gave a different plan from the one you were shown before sudo asked for your password. Something changed in between, or the unprivileged scan couldn't see everything root can.

## Facts

- Tool: `lamboot-doctor`
- Category: `doctor`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-doctor`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The plan differs from the preview` | `The fresh scan under root gave a different plan from the one the unprivileged run showed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The doctor lists the steps that are only in the fresh plan (+) and the steps that were only in the saved one (-). With --yes or --auto it applies nothing and exits 5, because those flags would apply a plan you haven't seen. Without them it shows the difference and asks about the plan as usual. Warning.

## What to do

```console
$ sudo lamboot-doctor --no-repair
```

Read the difference the doctor printed, then run the doctor again to see the whole plan.

## What the tool won't do for you

lamboot-doctor never applies a critical fix on its own. A critical step always needs a typed confirmation, even with `--yes` or `--auto`, and a warning-level step is never applied without you choosing it.

## Related findings

- [`doctor.resume.preview_matches`](doctor.resume.preview_matches.md)
- [`doctor.resume.preview_refused`](doctor.resume.preview_refused.md)
- [`doctor.plan.summary`](doctor.plan.summary.md)
