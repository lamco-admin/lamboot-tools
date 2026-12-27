# repair.offline.nvram_device

<!-- finding-meta
{"id": "repair.offline.nvram_device", "kind": "finding", "title": "NVRAM is a block device, read from a copy", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_nvram", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.offline.nvram_device/", "needs_review": false}
-->

--nvram named a block device, usually the zvol or LV that holds a VM's UEFI variables. The tool read it from a copy.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_nvram`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `NVRAM is a block device, read from a copy` | `The variable store on <OPT_NVRAM_FILE> was copied out to be read. A change is made on a copy and written back in place after a backup, and read back to compare.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A device is copied out (up to 64 MiB) to a private file the tool reads. If the repair changes anything, the device is backed up first, the change is made on a copy, and the result is written back over the device and read back to compare. The finding is info.

## What to do

```console
$ sudo lamboot-repair --offline DISK --nvram /dev/zvol/rpool/data/vm-100-disk-0 --plan-only
```

Nothing needs fixing. To see what the repair would change, preview it:

## What the tool won't do for you

Rollback writes the saved image back over the device in place and compares it. It never replaces the device node with a file.

## Related findings

- [`repair.offline.nvram_invalid`](repair.offline.nvram_invalid.md)
- [`repair.nvram.lamboot_entry`](repair.nvram.lamboot_entry.md)
