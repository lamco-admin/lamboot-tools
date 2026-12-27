# repair.nvram.lamboot_not_first

<!-- finding-meta
{"id": "repair.nvram.lamboot_not_first", "kind": "finding", "title": "LamBoot isn't made the first boot entry: Secure Boot would refuse it", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_nvram", "severities": ["warning"], "statuses": ["fail", "warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.nvram.lamboot_not_first/", "needs_review": false}
-->

A LamBoot entry exists, but another entry is first in BootOrder, so firmware starts that one.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_nvram`
- Severities it can have: warning
- Statuses it can have: fail, warn
- Emitted from: `tools/lamboot-repair`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `LamBoot isn't made the first boot entry: Secure Boot would refuse it` | `With Secure Boot on LamBoot can't start until its certificate is enrolled, so what boots today stays first. <value>` |
| warning | fail | `LamBoot's boot entry isn't first in BootOrder` | `An earlier run held its first place back while Secure Boot would have refused LamBoot. Boot<num> goes first.` |
| warning | warn | `LamBoot isn't moved first: Secure Boot would refuse it` | `The variable store has Secure Boot on and LamBoot's certificate isn't in db, and Boot<lamboot_idx> starts LamBoot without shim. Enroll the certificate in db, or switch Secure Boot off, and run this again.` |
| warning | fail | `LamBoot Boot entry exists but isn't first in BootOrder` | `BootOrder head is Boot<bootorder_first>; LamBoot is Boot<lamboot_idx>. Firmware auto-boot will pick the head, not LamBoot. Reorder needed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With --nvram, the tool compares the head of BootOrder with the LamBoot entry's number: Different is a warning, and the plan moves LamBoot to the head. On a running system it speaks only where Secure Boot is on and LamBoot's certificate is neither enrolled nor in db (a waiting request doesn't count; a missing or failing mokutil counts as not enrolled). Then LamBoot isn't put first: A new entry goes last, or isn't created where it would be the only one, the BootOrder guard is set aside and --no-make-default recorded, and the finding says how to enroll. A later run, with the certificate trusted, moves LamBoot to the head and puts the guard back, unless another default was chosen since. With --nvram, a store with Secure Boot on and no certificate in db keeps the order as it is.

## What to do

The tool's suggestions, by case:

- `Enroll LamBoot's certificate, then run lamboot-repair again.`
- `Move LamBoot to head of BootOrder.`

```console
$ sudo mokutil --import <ESP_MOUNT>/EFI/LamBoot/db.der
$ sudo lamboot-repair --auto
$ sudo lamboot-repair --offline DISK --nvram VARS --auto
```

Also useful:

```console
$ lamboot-repair --plan-only
```

## What the tool won't do for you

lamboot-repair runs only the steps within `--risk-limit` (moderate by default) and skips a riskier one. A step that carries a confirmation word takes `--yes` or the word typed (`--auto` too for the step that unmounts the ESP), and `--plan-only` changes nothing.

## Related findings

- [`boot_entries.bootorder`](boot_entries.bootorder.md)
- [`repair.nvram.lamboot_entry`](repair.nvram.lamboot_entry.md)
