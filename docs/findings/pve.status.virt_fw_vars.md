# pve.status.virt_fw_vars

<!-- finding-meta
{"id": "pve.status.virt_fw_vars", "kind": "finding", "title": "virt-fw-vars is installed at <value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_status", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.status.virt_fw_vars/", "needs_review": false}
-->

Whether virt-fw-vars is installed.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_status`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `virt-fw-vars isn't installed` | `The monitor has a built-in reader, but finalize-uefi, the OVMF builder and the per-VM ovmf-vars verbs need it (the python3-virt-firmware package).` |
| info | pass | `virt-fw-vars is installed at <value>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` looks for it on the PATH. The monitor reads an efidisk without it, but `finalize-uefi`, the OVMF builder and the per-VM `ovmf-vars` verbs need it.

## What to do

The tool's suggestion: `Install it.`

```console
$ apt install python3-virt-firmware
```

Install it:

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.
