# pve.ovmf.code

<!-- finding-meta
{"id": "pve.ovmf.code", "kind": "finding", "title": "OVMF code file present: <value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_ovmf", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.ovmf.code/", "needs_review": false}
-->

The OVMF code file the VMs use: present, only in the 2M format, or missing.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_ovmf`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, warn
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `No OVMF code file found in <PVE_OVMF_DIRS>` | `UEFI VMs can't start without it.` |
| warning | warn | `Only the 2M OVMF format is installed (<value>)` | `LamBoot's efidisks use the 4M format (efitype=4m), so a VM set up here would not start. Install the pve-edk2-firmware package.` |
| info | pass | `OVMF code file present: <value>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`verify-ovmf` looks for `OVMF_CODE_4M.fd` in `/usr/share/pve-edk2-firmware` and `/usr/share/OVMF`, then for the 2M `OVMF_CODE.fd`. The 4M format is the one LamBoot's efidisks use. The file locations are from the package layout and the lab confirms them.

## What to do

The tool's suggestions, by case:

- `Install the 4M OVMF firmware.`
- `Install the OVMF firmware.`

```console
$ apt install pve-edk2-firmware
```

Install the firmware package:

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.ovmf.vars`](pve.ovmf.vars.md)
- [`pve.ovmf.package`](pve.ovmf.package.md)
