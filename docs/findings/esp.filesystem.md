# esp.filesystem

<!-- finding-meta
{"id": "esp.filesystem", "kind": "finding", "title": "ESP filesystem is vfat", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "esp", "severities": ["critical", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": ["safe"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.filesystem/", "needs_review": false}
-->

Checks that the ESP is formatted FAT. The UEFI specification requires FAT (FAT32 for a partition this size), and firmware can't read anything else.

## Facts

- Tool: `lamboot-diagnose`
- Category: `esp`
- Severities it can have: critical, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `ESP filesystem is not vfat` | `Found <fstype>; UEFI requires FAT32.` |
| info | pass | `ESP filesystem is vfat` | `Correct filesystem for UEFI.` |
| info | skip | `ESP filesystem type could not be read` | `<esp> isn't a mount point, so there is no filesystem type to check.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the filesystem type of the ESP mount with findmnt. vfat is a pass. Any other type is critical. If the scan can't read a type because the path isn't a mount point, it reports a skip.

## What to do

The tool's suggestion: `Back up what the ESP holds, then reformat it as FAT32 by hand with mkfs.fat -F 32; the toolkit has no command that reformats an ESP yet, and this one lists its files.`

```console
$ sudo lamboot-esp inventory
```

Also useful:

```console
$ lamboot-backup save --include-esp
```

The toolkit has no command that reformats an ESP in place, so the suggestion above only lists what is on it. Back up the ESP's files first, recreate the partition as FAT32 with your partitioning tools (mkfs.fat -F 32), then restore the files and reinstall the bootloader.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.filesystem.type`](esp.filesystem.type.md)
- [`esp.mounted`](esp.mounted.md)
