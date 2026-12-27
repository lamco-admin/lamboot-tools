# vm.lamboot_crash_counter

<!-- finding-meta
{"id": "vm.lamboot_crash_counter", "kind": "finding", "title": "LamBoot crash counter has reached the threshold", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "vm", "severities": ["error", "warning"], "statuses": ["fail", "warn"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/vm.lamboot_crash_counter/", "needs_review": false}
-->

LamBoot counts consecutive failed boots. At the policy's threshold it stops booting the default entry and falls back to recovery.

## Facts

- Tool: `lamboot-diagnose`
- Category: `vm`
- Severities it can have: error, warning
- Statuses it can have: fail, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `LamBoot crash counter has reached the threshold` | `Counter value <counter> is at the crash-loop threshold <threshold> (crash_threshold in policy.toml, default 3), the point where LamBoot sets an entry aside after repeated boot failures.` |
| warning | warn | `LamBoot crash counter is one below the threshold` | `Counter value <counter>, threshold <threshold>: one more failed boot reaches it.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the crash counter from NVRAM and the threshold (crash_threshold in policy.toml, default 3). A counter at or above the threshold is an error. A counter one below it is a warning.

## What to do

The tool's suggestion: `Find out why boots fail, then run lamboot-repair: its plan resets the crash counter.`

```console
$ sudo lamboot-repair
```

Also useful:

```console
$ lamboot-inspect summary
$ lamboot-repair --plan-only
```

Find out why the boots failed first: lamboot-inspect shows the last boot's trust log and boot log.

The repair plan resets the crash counter and the health state once the cause is fixed, so there is no separate reset command.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`repair.lamboot.crash_loop`](repair.lamboot.crash_loop.md)
- [`vm.lamboot_state`](vm.lamboot_state.md)
