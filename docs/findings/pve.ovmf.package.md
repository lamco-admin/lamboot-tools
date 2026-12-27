# pve.ovmf.package

<!-- finding-meta
{"id": "pve.ovmf.package", "kind": "finding", "title": "pve-edk2-firmware <version> is installed", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_ovmf", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.ovmf.package/", "needs_review": false}
-->

The installed pve-edk2-firmware package version, or that it isn't known.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_ovmf`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `pve-edk2-firmware <version> is installed` |  |
| info | pass | `The firmware package version isn't known` | `dpkg-query doesn't list pve-edk2-firmware-ovmf or pve-edk2-firmware.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`dpkg-query` is asked for `pve-edk2-firmware-ovmf`, then `pve-edk2-firmware`. A host without `dpkg-query`, or without either package, gives an info finding with an empty version.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.ovmf.code`](pve.ovmf.code.md)
