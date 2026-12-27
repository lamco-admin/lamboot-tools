# repair.nvram.lamboot_entry

<!-- finding-meta
{"id": "repair.nvram.lamboot_entry", "kind": "finding", "title": "NVRAM has no Boot entry for LamBoot; the fallback loader starts it", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_nvram", "severities": ["warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.nvram.lamboot_entry/", "needs_review": false}
-->

Says whether a firmware boot entry starts LamBoot.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_nvram`
- Severities it can have: warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `NVRAM has no Boot entry for LamBoot` | `LamBoot is on the ESP, but no boot entry starts it. An entry for <loader> goes <where>; the other entries stay.` |
| warning | fail | `NVRAM has no Boot entry for LamBoot` | `lambootx64.efi exists on the ESP but no Boot#### entry references it; firmware will fall back to \EFI\BOOT\BOOTX64.EFI or fail to boot.` |
| info | pass | `NVRAM has no Boot entry for LamBoot; the fallback loader starts it` | `EFI/BOOT/BOOTX64.EFI is LamBoot itself and no other loader comes first in BootOrder, so no entry is added.` |
| info | pass | `NVRAM has a Boot entry referencing LamBoot` |  |
| info | skip | `NVRAM has no LamBoot entry, but binary is also missing` | `Reinstall LamBoot to the ESP first, then re-run with --nvram to add the Boot entry.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

On a running system with LamBoot on the ESP, the tool reads efibootmgr -v. When the firmware has entries but none is labeled LamBoot or names a loader in EFI/LamBoot on this partition, it's a warning, and the plan creates the entry with the loader lamboot-install uses (shim where the shim chain is installed). The entry goes first in BootOrder, or last with --no-make-default on record or where Secure Boot would refuse LamBoot (see repair.nvram.lamboot_not_first). Where the fallback loader is LamBoot itself and no other loader comes first, the machine already starts it: That's info, and nothing is added. With --nvram, the tool looks in the variable store file for an entry that names lambootx64.efi: Found is info, missing while the binary is on the ESP is a warning and the plan appends one, and missing with no binary is an info skip.

## What to do

The tool's suggestions, by case:

- `Create a LamBoot NVRAM entry.`
- `Append a LamBoot Boot entry to NVRAM.`
- `Reinstall LamBoot first.`

```console
$ sudo lamboot-repair --auto
$ sudo lamboot-repair --offline DISK --nvram VARS --auto
```

Also useful:

```console
$ lamboot-repair --plan-only
$ lamboot-repair --offline /dev/DISK --nvram VARS.fd --plan-only
```

To edit a VM's variable store file instead of live firmware:

The tool's remediation text says: `sudo lamboot-install --signed (then re-run lamboot-repair --nvram)`

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`boot_entries.lamboot_present`](boot_entries.lamboot_present.md)
- [`repair.nvram.lamboot_not_first`](repair.nvram.lamboot_not_first.md)
- [`esp.deploy.complete`](esp.deploy.complete.md)
