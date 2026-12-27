# pve.integration.fw_cfg_missing

<!-- finding-meta
{"id": "pve.integration.fw_cfg_missing", "kind": "finding", "title": "fw_cfg integration not present on VM <OPT_VMID>", "tool": "lamboot-pve-setup", "tools": ["lamboot-pve-setup"], "category": "pve_integration", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/pve.integration.fw_cfg_missing/", "needs_review": false}
-->

The VM's arguments have no LamBoot fw_cfg entry.

## Facts

- Tool: `lamboot-pve-setup`
- Category: `pve_integration`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `pve/tools/lamboot-pve-setup`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `fw_cfg integration not present on VM <OPT_VMID>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`check` looks for the fw_cfg name in the VM's args. Absent is a warning.

## What to do

The tool's suggestion: `Run setup for this VM.`

```console
$ sudo lamboot-pve-setup setup <OPT_VMID>
```

Also useful:

```console
$ lamboot-pve-setup setup 100
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`pve.integration.fw_cfg`](pve.integration.fw_cfg.md)
- [`pve.integration.hookscript_missing`](pve.integration.hookscript_missing.md)
