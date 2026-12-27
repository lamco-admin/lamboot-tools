# esp.mounted

<!-- finding-meta
{"id": "esp.mounted", "kind": "finding", "title": "No EFI System Partition found mounted", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "esp", "severities": ["critical", "warning", "info"], "statuses": ["fail", "pass", "skip", "warn"], "remediation": "command", "risks": ["destructive", "safe"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.mounted/", "needs_review": false}
-->

The scan found (or didn't find) the EFI System Partition mounted. Every later ESP check depends on it.

## Facts

- Tool: `lamboot-diagnose`
- Category: `esp`
- Severities it can have: critical, warning, info
- Statuses it can have: fail, pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `No EFI System Partition found mounted` | `Neither /boot/efi nor /efi is a vfat mountpoint.` |
| critical | fail | `No EFI System Partition found mounted` | `Neither /boot/efi nor /efi is a vfat mountpoint, and /etc/fstab names no ESP.` |
| critical | fail | `No EFI System Partition found mounted` | `/etc/fstab mounts an ESP at <mp>, and it isn't mounted.` |
| warning | warn | `No EFI System Partition found mounted` | `/etc/fstab mounts an ESP at <mp>, and it isn't mounted.` |
| info | skip | `ESP check skipped (BIOS boot)` | `There is no EFI System Partition, and a system started in Legacy mode doesn't need one.` |
| info | pass | `ESP mounted at <esp>` | `EFI System Partition is mounted and accessible.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan uses the path you gave with --esp. Otherwise it checks, in order, whether /boot/efi is a mount point, whether /efi is, and whether /boot is a vfat mount (the layout systemd-boot uses with the ESP at /boot). If none is, the answer depends on how the machine started. Under UEFI it is critical. In Legacy (BIOS) mode no ESP is needed: the check is skipped, or is a warning when /etc/fstab names an ESP that isn't mounted. A disk scanned with --offline records no firmware mode, so it is treated as a BIOS one only when it has no ESP partition and has an MBR table or a BIOS boot partition. The scan reads the mount table, so a normal user gets this finding without root.

## What to do

The tool's suggestions, by case:

- `Create or mount an ESP.`
- `Find the ESP and mount it.`
- `Mount the ESP.`

```console
$ sudo lamboot-migrate to-uefi
$ sudo lamboot-repair --finding esp.mounted
$ sudo mount <mp>
```

When /etc/fstab names the ESP, mount it (`mount /boot/efi` as root, or the mount point fstab names) and run the scan again. When it names none, `sudo lamboot-repair --finding esp.mounted` looks for the ESP partition and mounts it. A machine started in Legacy mode doesn't need an ESP; to move it to UEFI, see the boot mode finding.

Risk the tool assigns to the fix: destructive, safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`esp.not_found`](esp.not_found.md)
- [`repair.esp.not_found`](repair.esp.not_found.md)
- [`esp.filesystem`](esp.filesystem.md)
- [`fstab.esp_entry`](fstab.esp_entry.md)
