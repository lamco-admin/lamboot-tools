# bootloader.systemd-boot.pe_format

<!-- finding-meta
{"id": "bootloader.systemd-boot.pe_format", "kind": "instance", "title": "<name> is valid PE32+ UEFI binary", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bootloader", "severities": ["critical", "info"], "statuses": ["fail", "pass"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/bootloader.systemd-boot.pe_format/", "needs_review": false, "family": "bootloader.NAME.pe_format"}
-->

`bootloader.systemd-boot.pe_format` is one id of the family `bootloader.NAME.pe_format`, where `NAME` is the bootloader's short name. Here it's `systemd-boot`.

Checks that a bootloader binary is a PE32+ executable, the format UEFI loads. Other formats don't boot.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bootloader`
- Severities it can have: critical, info
- Statuses it can have: fail, pass
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `<name> binary is not PE32+` | `<path> is <filetype>; UEFI requires PE32+.` |
| info | pass | `<name> is valid PE32+ UEFI binary` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the binary's headers and looks for PE32+. A match is info. Anything else is critical. The check is skipped for Limine's configuration file, which isn't an executable, and for a file the scan can't read.

## What to do

The tool's suggestion: `Reinstall <name> with correct UEFI target.`

```console
$ sudo lamboot-repair
```

Reinstall that bootloader from its package, with the build for the machine's architecture.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bootloader.NAME.pe_format`](bootloader.NAME.pe_format.md)
- [`bootloader.NAME.present`](bootloader.NAME.present.md)
