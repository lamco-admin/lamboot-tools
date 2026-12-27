# vm.boot_mode

<!-- finding-meta
{"id": "vm.boot_mode", "kind": "finding", "title": "The VM booted in <mode> mode on a <machine> machine", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "vm", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/vm.boot_mode/", "needs_review": false}
-->

Says whether a virtual machine booted in UEFI or BIOS mode and which machine type it runs on (q35, i440fx or another), since the machine type decides what firmware features the guest sees.

## Facts

- Tool: `lamboot-diagnose`
- Category: `vm`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `The VM booted in <mode> mode on a <machine> machine` | `Product name: <product>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

In a VM the scan checks for /sys/firmware/efi for the mode and reads the DMI product name for the machine type. It is always info. On a real machine, and with --offline, there is no finding.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`vm.ovmf_version`](vm.ovmf_version.md)
- [`boot_mode.uefi`](boot_mode.uefi.md)
- [`vm.type`](vm.type.md)
