# doctor.resume.preview_refused

<!-- finding-meta
{"id": "doctor.resume.preview_refused", "kind": "finding", "title": "The saved plan was refused", "tool": "lamboot-doctor", "tools": ["lamboot-doctor"], "category": "doctor", "severities": ["warning"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/doctor.resume.preview_refused/", "needs_review": false}
-->

The plan the unprivileged run saved wasn't used, because the doctor couldn't trust the file. It may belong to another user, be writable by others, be a symlink or be too large, or it isn't a plan this doctor wrote.

## Facts

- Tool: `lamboot-doctor`
- Category: `doctor`
- Severities it can have: warning
- Statuses it can have: skip
- Emitted from: `tools/lamboot-doctor`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `The saved plan was refused` | `The plan saved by the unprivileged run wasn't used: <PREVIEW_REASON>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The saved plan is only a preview, and the doctor scans again either way, but a file it doesn't trust is never read. With --yes or --auto the doctor stops with exit 4 and applies nothing, because it can't tell you whether the plan is the one you saw. Warning skip.

## What to do

```console
$ lamboot-doctor
```

Run the doctor again as yourself. It saves a new plan in your own runtime directory.

## What the tool won't do for you

lamboot-doctor never applies a critical fix on its own. A critical step always needs a typed confirmation, even with `--yes` or `--auto`, and a warning-level step is never applied without you choosing it.

## Related findings

- [`doctor.resume.preview_matches`](doctor.resume.preview_matches.md)
- [`doctor.resume.preview_differs`](doctor.resume.preview_differs.md)
- [`doctor.plan.summary`](doctor.plan.summary.md)
