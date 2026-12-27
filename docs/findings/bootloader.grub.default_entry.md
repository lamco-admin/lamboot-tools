# bootloader.grub.default_entry

<!-- finding-meta
{"id": "bootloader.grub.default_entry", "kind": "finding", "title": "GRUB's default selector doesn't name an entry", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bootloader", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/bootloader.grub.default_entry/", "needs_review": false}
-->

Says which menu entry GRUB would boot, worked out by lamboot-reader from /etc/default/grub, grubenv and grub.cfg without running any of them. A selector that matches nothing makes GRUB boot the first entry, which is rarely what was meant.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bootloader`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `GRUB's default selector doesn't name an entry` | `GRUB would boot '<title>' (<kernel>) as a fallback: <unmatched>.<warnings>` |
| warning | warn | `grub.cfg and /etc/default/grub name different default entries` | `/etc/default/grub selects '<title>' (<kernel>), and GRUB follows grub.cfg until it is regenerated.<warnings>` |
| info | pass | `GRUB would boot <title>` | `Its kernel is <kernel>.<warnings>` |
| info | skip | `GRUB's default entry not read` | `There is no grub.cfg at /boot/grub/grub.cfg or /boot/grub2/grub.cfg to read.` |
| info | skip | `GRUB's default entry not read` | `lamboot-reader isn't installed, and it is what reads grub.cfg without running it.` |
| info | skip | `GRUB's default entry not read` | `Not readable on this system: GRUB takes its entries from /boot/loader/entries (blscfg).` |
| info | skip | `GRUB's default entry not read` | `lamboot-reader couldn't answer: <value>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

When GRUB is one of the loaders on the ESP and grub.cfg is readable (under /boot/grub or /boot/grub2 of the system or of the offline target), the scan runs lamboot-reader default with those paths. The entry it names is a pass with the kernel. If the reader says the selector matched nothing and boots the first item, the finding is a warning with the reader's own words. A grub.cfg whose own default differs from /etc/default/grub is a warning too, because GRUB follows grub.cfg until it is regenerated. The reader's other warnings are kept in the message and in context.reader_warnings without raising the severity. Where grub.cfg loads its entries with blscfg (Fedora, RHEL) and the reader can't know the answer, the finding is a skip with context.reason blscfg-unread; on Fedora, grubby --info=DEFAULT shows the default entry. When lamboot-reader isn't installed, or can't read one of the files, the finding is a skip that says why. A system without GRUB has no finding.

## What to do

The tool's suggestions, by case:

- `Set GRUB_DEFAULT in /etc/default/grub to an entry that exists, then regenerate grub.cfg with update-grub (Debian, Ubuntu) or grub2-mkconfig -o /boot/grub2/grub.cfg (Fedora, openSUSE).`
- `Regenerate grub.cfg with update-grub (Debian, Ubuntu) or grub2-mkconfig -o /boot/grub2/grub.cfg (Fedora, openSUSE).`

Read the answer yourself with lamboot-reader default, which the scan runs.

Set GRUB_DEFAULT in /etc/default/grub to an entry that exists, then regenerate grub.cfg with update-grub or grub2-mkconfig.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bootloader.grub.cmdline_drift`](bootloader.grub.cmdline_drift.md)
- [`bootloader.layout`](bootloader.layout.md)
- [`bootloader.count`](bootloader.count.md)
