# bls.count

<!-- finding-meta
{"id": "bls.count", "kind": "finding", "title": "BLS entry check skipped", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bls", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/bls.count/", "needs_review": false}
-->

Counts the Boot Loader Specification entries (the *.conf files under loader/entries) that systemd-boot and GRUB's blscfg read, and says whether each names something bootable.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bls`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `<bls_count> BLS entries, <bls_broken> invalid` |  |
| info | skip | `BLS entry check skipped` | `can't read <DIAG_BLS_UNREADABLE>` |
| info | skip | `No BLS entries found` | `System may use GRUB config or UKIs for boot discovery.` |
| info | pass | `<bls_count> BLS entries, all valid` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads loader/entries/*.conf on the ESP and under /boot. An entry is broken when it has none of a linux, efi or uki line. No entries is a skip, because a system that boots from a GRUB configuration or a UKI has none. Any broken entry makes the finding a warning. Otherwise it's info.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bls.ENTRY.valid`](bls.ENTRY.valid.md)
- [`bls.entry_files`](bls.entry_files.md)
- [`bls.entry_initrd`](bls.entry_initrd.md)
- [`bls.kernel_coverage`](bls.kernel_coverage.md)
