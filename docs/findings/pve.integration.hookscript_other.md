# pve.integration.hookscript_other

<!-- finding-meta
{"id": "pve.integration.hookscript_other", "kind": "finding", "title": "A different hookscript is set on VM <OPT_VMID>: <value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_integration", "severities": ["warning"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.integration.hookscript_other/", "needs_review": false}
-->

The VM has a hookscript, and it isn't LamBoot's. Proxmox gives a guest one hookscript.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_integration`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `A different hookscript is set on VM <OPT_VMID>: <value>` | `LamBoot's hook isn't attached or chained. setup leaves another hookscript alone unless --replace-hookscript is given.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` reads the `hookscript:` line. A name other than `lamboot-hookscript.pl`, and not the Lamco dispatcher that chains it, is another product's hook.

## What to do

```console
$ lamboot-pve-setup setup 100 --replace-hookscript
```

`setup` won't replace it (it exits 4). To replace it on purpose, the old line is saved in the config backup:

## What the tool won't do for you

The tool never removes a hookscript that isn't LamBoot's.

## Related findings

- [`pve.setup.other_hookscript`](pve.setup.other_hookscript.md)
- [`pve.integration.hookscript_chained`](pve.integration.hookscript_chained.md)
