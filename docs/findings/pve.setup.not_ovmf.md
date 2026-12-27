# pve.setup.not_ovmf

<!-- finding-meta
{"id": "pve.setup.not_ovmf", "kind": "finding", "title": "VM <OPT_VMID> is not OVMF (<bios>)", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_setup", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.setup.not_ovmf/", "needs_review": false}
-->

`setup` refused: the VM isn't OVMF, and LamBoot integration requires UEFI.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_setup`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `VM <OPT_VMID> is not OVMF (<bios>)` | `LamBoot integration requires UEFI. Use --bios-override to force, or convert firmware first.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`setup` checks the VM's firmware first. Anything but ovmf is an error unless you pass --bios-override.

## What to do

The tool's suggestion: `Convert firmware to OVMF first.`

```console
$ qm set <OPT_VMID> --bios ovmf --efidisk0 <storage>:1,efitype=4m
```

Also useful:

```console
$ qm set 100 --bios ovmf --efidisk0 local-zfs:1,efitype=4m
```

Convert the firmware first (replace the VM id and storage with yours):

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.vm.not_ovmf`](pve.vm.not_ovmf.md)
