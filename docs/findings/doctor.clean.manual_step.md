# doctor.clean.manual_step

<!-- finding-meta
{"id": "doctor.clean.manual_step", "kind": "finding", "title": "A cleanup step needs your own confirmation", "tool": "lamboot-doctor", "tools": ["lamboot-doctor"], "category": "doctor", "severities": ["warning"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/doctor.clean.manual_step/", "needs_review": false}
-->

A cleanup step stopped at a prompt that only you can answer. lamboot-nvram and lamboot-esp ask you to type a word before they remove boot entries or files, and the doctor never types it for you, so the step is yours to run.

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
| warning | skip | `A cleanup step needs your own confirmation` | `<name> stopped at its prompt. Run: sudo <shown>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

During clean --apply or restore, the doctor started the worker with no input of its own. The worker stopped with exit 5 because its confirmation word wasn't typed. The doctor lists the exact command so you can run it from a terminal. Warning skip.

## What to do

```console
$ sudo lamboot-esp clean --apply
$ sudo lamboot-nvram clean
```

Run the command the finding prints, from a terminal, and type the word the worker asks for.

## What the tool won't do for you

lamboot-doctor never types a confirmation word for lamboot-nvram or lamboot-esp, with or without --yes and --auto. Run from a terminal, the worker asks you itself.

## Related findings

- [`doctor.plan.summary`](doctor.plan.summary.md)
- [`doctor.verify.summary`](doctor.verify.summary.md)
