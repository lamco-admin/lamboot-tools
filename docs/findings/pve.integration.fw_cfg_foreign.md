# pve.integration.fw_cfg_foreign

<!-- finding-meta
{"id": "pve.integration.fw_cfg_foreign", "kind": "finding", "title": "fw_cfg of VM <OPT_VMID> names another file: <value>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_integration", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.integration.fw_cfg_foreign/", "needs_review": false}
-->

The VM's `-fw_cfg` segment names another VM's JSON file, which is what a clone does: the guest would read the source VM's identity.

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
| warning | fail | `fw_cfg of VM <OPT_VMID> names another file: <value>` | `A clone or a template copy keeps the args of the VM it came from, so the guest would read that VM's identity. Expected: <want_file>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` compares the file named in `args:` with `<state dir>/<vmid>.json` for this VM. A different VMID in the name is a failure.

## What to do

The tool's suggestion: `Run setup for this VM; it replaces the segment.`

```console
$ sudo lamboot-pve-setup setup <OPT_VMID>
```

Also useful:

```console
$ lamboot-pve-setup setup 100
```

`setup` replaces the segment with one for this VM:

## What the tool won't do for you

Proxmox copies `args:` into a clone unchanged, and the hookscript can't rewrite it, since it makes no `qm` call.

## Related findings

- [`pve.integration.fw_cfg`](pve.integration.fw_cfg.md)
- [`pve.integration.json_file_missing`](pve.integration.json_file_missing.md)
