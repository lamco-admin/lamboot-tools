# vm.ovmf_version

<!-- finding-meta
{"id": "vm.ovmf_version", "kind": "finding", "title": "VM firmware not readable", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "vm", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/vm.ovmf_version/", "needs_review": false}
-->

Names the firmware of a virtual machine and its version, from the DMI strings the guest can read without root. LamBoot is tested on OVMF, which is the EDK II firmware.

## Facts

- Tool: `lamboot-diagnose`
- Category: `vm`
- Severities it can have: info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `VM firmware not readable` | `The DMI strings that name the firmware couldn't be read.` |
| info | pass | `OVMF (EDK II) <version>` | `The VM's firmware is OVMF, built from EDK II <version>.` |
| info | skip | `The VM's firmware is <vendor>, not OVMF` | `OVMF is the firmware LamBoot is tested on in a VM.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

In a VM the scan reads bios_vendor and bios_version under /sys/class/dmi/id. A vendor of EDK II is a pass with the version, another vendor is a skip that names it, and unreadable strings are a skip. On a real machine, and with --offline, there is no finding.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`vm.boot_mode`](vm.boot_mode.md)
- [`vm.type`](vm.type.md)
- [`boot_mode.uefi`](boot_mode.uefi.md)
