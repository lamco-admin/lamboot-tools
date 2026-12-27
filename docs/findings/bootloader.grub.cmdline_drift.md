# bootloader.grub.cmdline_drift

<!-- finding-meta
{"id": "bootloader.grub.cmdline_drift", "kind": "finding", "title": "GRUB's command line drift not checked", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bootloader", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/bootloader.grub.cmdline_drift/", "needs_review": false}
-->

Says whether the kernel command line in grub.cfg still matches what /etc/default/grub asks for. A change to /etc/default/grub does nothing until grub.cfg is regenerated, so a command line you edited can quietly fail to apply.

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
| warning | warn | `GRUB's kernel command line has drifted from /etc/default/grub` | `The default entry in grub.cfg doesn't carry what /etc/default/grub asks for<missing><extra>.` |
| info | skip | `GRUB's command line drift not checked` | `There is no grub.cfg at /boot/grub/grub.cfg or /boot/grub2/grub.cfg to compare with /etc/default/grub.` |
| info | skip | `GRUB's command line drift not checked` | `lamboot-reader isn't installed, and it is what compares grub.cfg with /etc/default/grub.` |
| info | pass | `GRUB's command line matches /etc/default/grub` | `The default entry carries what /etc/default/grub asks for.` |
| info | skip | `GRUB's command line drift not checked` | `Not readable on this system: GRUB takes its entries from /boot/loader/entries (blscfg).` |
| info | skip | `GRUB's command line drift not checked` | `lamboot-reader couldn't compare them: <value>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan runs lamboot-reader compare-cmdline on the files of the system or the offline target. A match is a pass. Drift (the reader exits 2) is a warning that names the parameters missing from the entry and the ones it carries that the file doesn't ask for. The finding is a skip when the reader isn't installed or can't read a file, and, with context.reason blscfg-unread, where grub.cfg loads its entries with blscfg and the reader can't know the answer. The fix is a command for you to run, since the doctor never regenerates GRUB's configuration.

## What to do

The tool's suggestion: `Regenerate grub.cfg so it carries /etc/default/grub's command line, with update-grub (Debian, Ubuntu) or grub2-mkconfig -o /boot/grub2/grub.cfg (Fedora, openSUSE).`

Compare the two yourself with lamboot-reader compare-cmdline, which the scan runs.

Regenerate grub.cfg: update-grub on Debian and Ubuntu, grub2-mkconfig -o /boot/grub2/grub.cfg on Fedora and openSUSE.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bootloader.grub.default_entry`](bootloader.grub.default_entry.md)
- [`bootloader.layout`](bootloader.layout.md)
- [`kernel.count`](kernel.count.md)
