# boot.crashloop

<!-- finding-meta
{"id": "boot.crashloop", "kind": "finding", "title": "Previous boot(s) failed — crash counter is <n>", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/boot.crashloop/", "needs_review": false}
-->

Earlier boots failed, so LamBoot's crash-loop recovery is engaged.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Previous boot(s) failed — crash counter is <n>` | `Crash-loop recovery is engaged; a prior boot did not mark success.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule reads crash_counter= in the note of the log's first boot_start event. A counter above zero is a warning.

## What to do

The tool's suggestion: `Inspect the retained history for the failed boot.`

```console
$ lamboot-inspect history
```

Also useful:

```console
$ lamboot-inspect summary
$ lamboot-repair --plan-only
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`vm.lamboot_crash_counter`](vm.lamboot_crash_counter.md)
- [`repair.lamboot.crash_loop`](repair.lamboot.crash_loop.md)
