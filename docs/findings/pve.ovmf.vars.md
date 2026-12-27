# pve.ovmf.vars

<!-- finding-meta
{"id": "pve.ovmf.vars", "kind": "finding", "title": "OVMF vars template present: <value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_ovmf", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.ovmf.vars/", "needs_review": false}
-->

The OVMF variable-store template Proxmox copies into a new efidisk.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_ovmf`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `OVMF vars template <value> is <size> bytes, expected <want>` | `A template of another size isn't the 4M store Proxmox copies into a new efidisk.` |
| warning | warn | `No OVMF vars template next to the code file` |  |
| info | pass | `OVMF vars template present: <value>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`verify-ovmf` finds `OVMF_VARS_4M.fd` next to the code file and checks its size: 540672 bytes for the 4M format, 131072 for 2M.

## What to do

The tool's suggestion: `Reinstall the OVMF firmware package.`

```console
$ apt install --reinstall pve-edk2-firmware
```

Reinstall the firmware package if it's missing or the wrong size:

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.ovmf.code`](pve.ovmf.code.md)
