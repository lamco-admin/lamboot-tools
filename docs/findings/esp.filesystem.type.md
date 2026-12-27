# esp.filesystem.type

<!-- finding-meta
{"id": "esp.filesystem.type", "kind": "finding", "title": "Filesystem is vfat", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_filesystem", "severities": ["critical", "info"], "statuses": ["fail", "pass"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.filesystem.type/", "needs_review": false}
-->

The ESP isn't FAT. Firmware can only read FAT on an ESP.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_filesystem`
- Severities it can have: critical, info
- Statuses it can have: fail, pass
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Filesystem is not vfat` | `Found '<fstype>'; UEFI requires FAT32.` |
| info | pass | `Filesystem is vfat` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads the filesystem type of the ESP mount. vfat is info. Anything else is critical.

## What to do

The tool's suggestion: `Reformat ESP as FAT32 (destructive: Data loss).`

```console
$ sudo lamboot-migrate to-uefi
```

Also useful:

```console
$ lamboot-backup save --include-esp
```

No lamboot-esp subcommand reformats an ESP in place. Back up its files, recreate the partition as FAT32 with your partitioning tools, then restore the files and reinstall the bootloader.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.filesystem`](esp.filesystem.md)
