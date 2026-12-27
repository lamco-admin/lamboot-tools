# doctor.verify.summary

<!-- finding-meta
{"id": "doctor.verify.summary", "kind": "finding", "title": "Post-repair verification: <verify_critical> critical, <verify_error> error remaining", "tool": "lamboot-doctor", "tools": ["lamboot-doctor"], "category": "doctor", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/doctor.verify.summary/", "needs_review": false}
-->

After the doctor applied repairs, it re-ran the diagnosis. This says how many critical and error findings remain.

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
| info | pass | `Post-repair verification: <verify_critical> critical, <verify_error> error remaining` | `If non-zero, re-run doctor or inspect with lamboot-diagnose.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The doctor counts critical and error findings in the post-repair scan. Info. A non-zero count means the repair didn't finish the job.

## What to do

```console
$ lamboot-diagnose --fail-on error
```

## What the tool won't do for you

lamboot-doctor never applies a critical fix on its own. A critical step always needs a typed confirmation, even with `--yes` or `--auto`, and a warning-level step is never applied without you choosing it.

## Related findings

- [`doctor.plan.summary`](doctor.plan.summary.md)
