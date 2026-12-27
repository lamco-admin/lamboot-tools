# repair.offline.no_boot_entries

<!-- finding-meta
{"id": "repair.offline.no_boot_entries", "kind": "finding", "title": "Bootloader installed but no boot entries present", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_entries", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.no_boot_entries/", "needs_review": false}
-->

A bootloader is installed, but the ESP holds no BLS entries and no UKIs, so it has nothing to offer.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_entries`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Bootloader installed but no boot entries present` | `<bootloaders> is on the ESP, but /loader/entries/ has zero .conf files and /EFI/Linux/ has zero UKIs. lamboot-repair can regenerate them from the host: the guest's kernel-install runs in a sandbox (needs bubblewrap), or a host-side writer...` |
| critical | fail | `Bootloader installed but no boot entries present` | `<bootloaders> is on the ESP, but /loader/entries/ has zero .conf files and /EFI/Linux/ has zero UKIs. Auto-repair unavailable: <why>. Boot the OS via rescue media and run kernel-install or reinstall the kernels.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool counts the .conf files in loader/entries and the UKIs in EFI/Linux on the offline ESP. Zero of both is critical. When it can see kernels under the offline root's usr/lib/modules, the message says the entries can be regenerated from the host; otherwise it says automatic repair isn't available and gives the reason. The regeneration runs the guest's own kernel-install inside a bubblewrap sandbox, or a host-side writer that runs no guest code, and only entries that pass the validator are copied to the ESP.

## What to do

The tool's suggestions, by case:

- `Boot the guest and regenerate.`
- `Boot rescue media and regenerate.`

```console
$ sudo lamboot-repair --offline DISK --plan-only
$ sudo lamboot-repair --offline DISK --regen auto --auto
$ sudo kernel-install add-all
```

Preview what the repair would write (the guest's files and the ESP stay unchanged):

Then run it. --regen picks the engine (auto, sandbox or writer):

Or boot the guest (or rescue media) and regenerate the entries from inside the installed system:

The tool's remediation text says: `sudo kernel-install add-all (run from inside the OS)`

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`bls.count`](bls.count.md)
- [`bls.kernel_coverage`](bls.kernel_coverage.md)
- [`kernel.count`](kernel.count.md)
