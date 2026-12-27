# lamboot.fs_reason

<!-- finding-meta
{"id": "lamboot.fs_reason", "kind": "finding", "title": "The trust log shows no native filesystem trouble", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "lamboot", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/lamboot.fs_reason/", "needs_review": false}
-->

Says why LamBoot couldn't read a volume with its own filesystem code, from the reason codes in its trust log. The commonest case is a root logical volume that is thin or striped, which LamBoot's reader doesn't open.

## Facts

- Tool: `lamboot-diagnose`
- Category: `lamboot`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `LamBoot couldn't read <problems> volume<value> itself` | `<value>. It boots through the firmware's driver or another entry instead, when there is one.` |
| info | pass | `The trust log shows no native filesystem trouble` | `<log> has <n> event(s), and no volume was refused for a reason that matters.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the trust log (loader/boot-trust.log, or EFI/LamBoot/reports/trust.log when firmware couldn't write the first) and picks the volume refusals out of the events: not_linear, the refused_* family, unknown_layout, unknown_fs and unsupported_other. The no_such_lv and other_pv codes are LamBoot trying candidate volume names, so a normal boot has several and they aren't a problem. Any refusal is a warning that names the volume and says in words what the code means. A log with none is a pass, and no log or an empty one gives no finding.

## What to do

The tool's suggestion: `Read the last boot's trust log and boot log.`

```console
$ sudo lamboot-inspect summary
```

Move the kernel's filesystem to a linear volume or a plain partition, or boot through the distribution's own loader for that volume.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`lamboot.version`](lamboot.version.md)
- [`lamboot.boot_report`](lamboot.boot_report.md)
- [`bls.kernel_coverage`](bls.kernel_coverage.md)
