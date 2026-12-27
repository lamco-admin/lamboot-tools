# vm.lamboot_state

<!-- finding-meta
{"id": "vm.lamboot_state", "kind": "finding", "title": "LamBoot health state is the reserved CrashLoop value", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "vm", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/vm.lamboot_state/", "needs_review": false}
-->

Reads the health state LamBoot stores in NVRAM. A state that isn't Healthy means a boot didn't finish.

## Facts

- Tool: `lamboot-diagnose`
- Category: `vm`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `LamBoot health state is the reserved CrashLoop value` | `NVRAM state: <state_name> (counter=<counter>, threshold <threshold>). LamBoot's core doesn't write this value, so something else did; the counter decides whether it is a crash loop.` |
| warning | warn | `LamBoot stuck in Booting state` | `Previous boot may not have completed (counter=<counter>).` |
| info | pass | `LamBoot health: <state_name>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads LamBoot's state variable. A state of 1 (Booting) is a warning that the previous boot may not have finished. A state of 3 is a reserved CrashLoop value that LamBoot's core doesn't write, so something else did; it's a warning too. Other states are info.

## What to do

The tool's suggestion: `Find out why the boot didn't finish, then clear the counter and the state.`

```console
$ sudo lamboot-repair --reset-counter
```

Also useful:

```console
$ lamboot-repair --offline /dev/DISK --plan-only
```

Replace DISK with the system's disk.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`vm.lamboot_crash_counter`](vm.lamboot_crash_counter.md)
- [`repair.lamboot.stuck_booting`](repair.lamboot.stuck_booting.md)
- [`repair.lamboot.crash_loop`](repair.lamboot.crash_loop.md)
