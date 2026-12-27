# doctor.plan.summary

<!-- finding-meta
{"id": "doctor.plan.summary", "kind": "finding", "title": "Built plan for <plan_count> issue(s)", "tool": "lamboot-doctor", "tools": ["lamboot-doctor"], "category": "doctor", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/doctor.plan.summary/", "needs_review": false}
-->

The doctor built a plan, and this is how many issues it holds.

## Facts

- Tool: `lamboot-doctor`
- Category: `doctor`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-doctor`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Built plan for <plan_count> issue(s)` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The count of findings at warning or above that the doctor turned into plan steps. Info.

## What to do

```console
$ lamboot-doctor check --no-repair --no-clean
```

Read the plan the doctor prints. Add --auto to apply the safe steps; critical steps still ask for a typed confirmation.

## What the tool won't do for you

lamboot-doctor never applies a critical fix on its own. A critical step always needs a typed confirmation, even with `--yes` or `--auto`, and a warning-level step is never applied without you choosing it.

## Related findings

- [`doctor.check.healthy`](doctor.check.healthy.md)
- [`doctor.verify.summary`](doctor.verify.summary.md)
