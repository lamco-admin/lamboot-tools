# pve.vm.not_ovmf

<!-- finding-meta
{"id": "pve.vm.not_ovmf", "kind": "finding", "title": "VM <OPT_VMID> is not OVMF", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_vm", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.vm.not_ovmf/", "needs_review": false}
-->

The VM uses SeaBIOS, not OVMF. LamBoot needs UEFI firmware.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_vm`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `VM <OPT_VMID> is not OVMF` | `LamBoot integration requires UEFI (OVMF). Convert via Proxmox UI or qm set.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` reads the bios setting. Anything but ovmf is a warning.

## What to do

The tool's suggestion: `Switch VM firmware to OVMF.`

```console
$ qm set <OPT_VMID> --bios ovmf --efidisk0 <storage>:1,efitype=4m
```

Also useful:

```console
$ qm set 100 --bios ovmf --efidisk0 local-zfs:1,efitype=4m
```

Switch the VM's firmware to OVMF and add an EFI disk (replace the storage name and VM id with yours):

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.setup.not_ovmf`](pve.setup.not_ovmf.md)
- [`boot_mode.uefi`](boot_mode.uefi.md)
