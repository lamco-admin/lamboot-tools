# pve.setup.other_hookscript

<!-- finding-meta
{"id": "pve.setup.other_hookscript", "kind": "finding", "title": "VM <OPT_VMID> has another hookscript", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_setup", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.setup.other_hookscript/", "needs_review": false}
-->

`setup` refused: the VM already has a different hookscript, and Proxmox gives a guest one.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_setup`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `VM <OPT_VMID> has another hookscript` | `<why>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`setup` reads the `hookscript:` line first. Another product's hook, or a dispatcher that doesn't chain LamBoot's, ends the run with exit 4 before anything changes, `--dry-run` included.

## What to do

```console
$ lamboot-pve-setup setup 100 --replace-hookscript
```

Replace it on purpose (the old line stays in the config backup), or leave the VM out of the fleet:

## What the tool won't do for you

The tool doesn't merge two hooks.

## Related findings

- [`pve.integration.hookscript_other`](pve.integration.hookscript_other.md)
