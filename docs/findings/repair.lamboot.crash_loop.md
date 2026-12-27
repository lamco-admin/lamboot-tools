# repair.lamboot.crash_loop

<!-- finding-meta
{"id": "repair.lamboot.crash_loop", "kind": "finding", "title": "LamBoot in a crash loop", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_lamboot", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.lamboot.crash_loop/", "needs_review": false}
-->

LamBoot's crash counter reached its threshold, or its state is the reserved CrashLoop value. LamBoot then refuses to try the last entry.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_lamboot`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `LamBoot in a crash loop` | `Crash counter <count> (threshold <threshold>); LamBoot is refusing to try the last entry.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads LamBoot's health state and crash counter from NVRAM. A counter at or above the threshold, or a state of 3, is critical. The plan resets the counter and state.

## What to do

The tool's suggestion: `Reset crash counter + state.`

```console
$ sudo lamboot-repair --auto
```

Also useful:

```console
$ lamboot-inspect summary
$ lamboot-repair --plan-only
```

Find out why boots failed before you reset:

## What the tool won't do for you

The reset is a safe-risk step, so `--auto` applies it without a prompt. Run with `--plan-only` first to see it, and read the trust log before you clear the counter, because the reset hides the evidence of why boots failed.

## Related findings

- [`vm.lamboot_crash_counter`](vm.lamboot_crash_counter.md)
- [`vm.lamboot_state`](vm.lamboot_state.md)
- [`repair.lamboot.stuck_booting`](repair.lamboot.stuck_booting.md)
