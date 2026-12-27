# boot_entries.target_exists

<!-- finding-meta
{"id": "boot_entries.target_exists", "kind": "finding", "title": "NVRAM entry targets not checked", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "boot_entries", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/boot_entries.target_exists/", "needs_review": false}
-->

Checks that each firmware boot entry that points into this ESP names a file that is really there. An entry whose file is gone is skipped by the firmware, which falls through to the next entry in BootOrder.

## Facts

- Tool: `lamboot-diagnose`
- Category: `boot_entries`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error/warning | fail/warn | `<missing> NVRAM entr<value> point at a file that isn't on the ESP` | `<value><value>` |
| info | skip | `NVRAM entry targets not checked` | `The entries of a variable store image give their device paths in virt-fw-vars' notation, which isn't compared with the ESP's files yet.` |
| info | skip | `NVRAM entry targets not checked` | `No ESP is mounted, so there is nothing to look the entries' files up in.` |
| info | skip | `NVRAM entry targets skipped` | `can't read the ESP at <esp>` |
| info | skip | `NVRAM entry targets not checked` | `The partition GUID of the ESP at <esp> isn't known, so the entries can't be matched to it.` |
| info | pass | `Every NVRAM entry on this ESP finds its file` | `<checked> entr<value> point into this ESP and the file is there; <other> entr<value> point at another partition and weren't judged.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads efibootmgr -v and the partition GUID of the mounted ESP. Every entry whose device path names that partition has its file looked up on the ESP. If all are found the finding is a pass. A missing file is a warning, and an error when the missing entry is the first in BootOrder. Entries on another partition or another disk aren't judged and are counted in the context. Without root on an ESP the user can't list, the finding is a skip that says requires root. If the ESP's partition GUID is unknown it is a skip too. With --offline and --vars-file the entries come from the VM's OVMF_VARS image, whose device paths are in virt-fw-vars' notation, so the finding is a skip.

## What to do

The tool's suggestion: `Preview what lamboot-nvram would clean up, or rebuild the entry with lamboot-repair.`

```console
$ sudo lamboot-nvram clean
```

That is a preview of what lamboot-nvram would remove. To recreate a missing entry, run lamboot-repair, whose plan includes it.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`boot_entries.count`](boot_entries.count.md)
- [`boot_entries.bootorder`](boot_entries.bootorder.md)
- [`esp.fallback_path`](esp.fallback_path.md)
