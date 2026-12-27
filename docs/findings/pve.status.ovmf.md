# pve.status.ovmf

<!-- finding-meta
{"id": "pve.status.ovmf", "kind": "finding", "title": "OVMF 4M firmware present<ovmf_ver>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_status", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.status.ovmf/", "needs_review": false}
-->

Whether the 4M OVMF code and vars files are both there.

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
| warning | warn | `OVMF 4M firmware files are incomplete` | `Run verify-ovmf for the details.` |
| info | pass | `OVMF 4M firmware present<ovmf_ver>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` uses the same file search as `verify-ovmf` and warns when the 4M pair is incomplete.

## What to do

The tool's suggestion: `Check the OVMF files.`

```console
$ lamboot-pve-setup verify-ovmf
```

See the details:

## What the tool won't do for you

lamboot-pve-setup changes a VM only when you run `setup` or `teardown` for that VM.

## Related findings

- [`pve.ovmf.code`](pve.ovmf.code.md)
- [`pve.ovmf.vars`](pve.ovmf.vars.md)
