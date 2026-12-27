# esp.not_found

<!-- finding-meta
{"id": "esp.not_found", "kind": "finding", "title": "No ESP detected", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp", "severities": ["critical"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.not_found/", "needs_review": false}
-->

lamboot-esp couldn't find an EFI System Partition to work on, so it checked nothing.

## Facts

- Tool: `lamboot-esp`
- Category: `esp`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `No ESP detected` | `Neither /boot/efi nor /efi is a vfat mountpoint; use --esp PATH to override or --offline DISK to operate on an unmounted disk.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool uses the path you gave with --esp, the ESP of the disk you gave with --offline, or the mount it detects at /boot/efi, /efi or a vfat /boot. If none applies, the finding is critical and the run ends.

## What to do

The tool's suggestion: `Create or mount an ESP.`

```console
$ sudo lamboot-migrate to-uefi
```

Also useful:

```console
$ lamboot-esp check --esp /boot/efi
```

Mount the ESP and run the command again, or name it:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.mounted`](esp.mounted.md)
- [`repair.esp.not_found`](repair.esp.not_found.md)
- [`repair.offline.no_esp`](repair.offline.no_esp.md)
