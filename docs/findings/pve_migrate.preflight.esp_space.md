# pve_migrate.preflight.esp_space

<!-- finding-meta
{"id": "pve_migrate.preflight.esp_space", "kind": "finding", "title": "Storage <target> isn't listed on this node, so there is no room to check for the ESP disk", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "preflight", "severities": ["error", "info"], "statuses": ["fail", "pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.preflight.esp_space/", "needs_review": false}
-->

Whether the storage has room for the ESP disk Method C adds.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `preflight`
- Severities it can have: error, info
- Statuses it can have: fail, pass
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Storage <target> isn't listed on this node, so there is no room to check for the ESP disk` |  |
| error | fail | `Storage <target> has <value> MiB free, and the ESP disk needs <value> MiB` |  |
| info | pass | `Storage <target> has room for the <gb> GiB ESP disk` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The disk is the `--esp-size` rounded up to whole gigabytes, 1 GiB by default. `pvesm status` gives the free space.

## What to do

```console
$ lamboot-pve-migrate preflight 100 --storage local-lvm
```

Free space on the storage, or name another with `--storage`:

## What the tool won't do for you

lamboot-pve-migrate acts only on the VM you name.

## Related findings

- [`pve_migrate.preflight.slot`](pve_migrate.preflight.slot.md)
