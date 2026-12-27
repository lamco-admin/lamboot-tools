# lamboot.policy

<!-- finding-meta
{"id": "lamboot.policy", "kind": "finding", "title": "policy.toml doesn't parse", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "lamboot", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/lamboot.policy/", "needs_review": false}
-->

Checks LamBoot's policy.toml, the file of settings LamBoot reads at boot. A file LamBoot can't parse is ignored entirely, and a value of the wrong type or range doesn't take effect as written.

## Facts

- Tool: `lamboot-diagnose`
- Category: `lamboot`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `policy.toml doesn't parse` | `<pol>: line <line>: <line>. LamBoot logs policy_invalid and falls back to its built-in defaults, so none of this file's settings apply.` |
| warning | warn | `policy.toml has <warns> setting<value> LamBoot won't use as written` | `<value>.` |
| info | pass | `policy.toml is valid` | `<pol> has <keys> setting(s), all well formed.<unknown_note>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads EFI/LamBoot/policy.toml with a reader written for LamBoot's format. A line it can't parse is an error and names the line, because LamBoot then logs policy_invalid and uses its defaults. A value of the wrong type or outside its range (crash_threshold from 1 to 10, grace_seconds from 120 to 300), a native_pe or legacy_uefi_drivers value that isn't auto, always or never, and a key in the wrong table (bls_ignore_sort_key must be at the root, not in a [bls] table) are warnings. A key the scan doesn't know is info. No policy.toml, no finding.

## What to do

The tool's suggestions, by case:

- `Correct the line; the sample policy.toml in the LamBoot package shows the format.`
- `Correct the setting in policy.toml.`

```console
$ lamboot-diagnose lamboot
```

Correct the setting. The sample policy.toml in the LamBoot package shows each key with its range.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`vm.lamboot_crash_counter`](vm.lamboot_crash_counter.md)
- [`lamboot.boot_report`](lamboot.boot_report.md)
- [`lamboot.version`](lamboot.version.md)
