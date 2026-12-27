# bootloader.grub.returned

<!-- finding-meta
{"id": "bootloader.grub.returned", "kind": "finding", "title": "GRUB came back after lamboot-migrate took it away", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bootloader", "severities": ["error", "warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/bootloader.grub.returned/", "needs_review": false}
-->

`lamboot-migrate` disabled or removed this system's GRUB, and files or boot entries of it are on the system again.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bootloader`
- Severities it can have: error, warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error/warning | warn | `GRUB came back after lamboot-migrate took it away` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The check compares the ESP and the firmware entries with the record of the last removal, which only root can read, so it says nothing to other users or in an offline scan. It's an error when the distribution's CSV is back without its GRUB and shim's fallback program is at `\EFI\BOOT`: With the firmware's entries lost, the fallback program can then make an entry that doesn't boot. Otherwise it's a warning.

## What to do

The tool's suggestion: `Disable or remove GRUB again.`

```console
$ sudo lamboot-migrate to-lamboot --remove-grub
$ sudo reboot
```

Disable or remove GRUB again; it happens after the next boot through LamBoot:

## What the tool won't do for you

This check only reads.

## Related findings

- [`migrate.status.grub_returned`](migrate.status.grub_returned.md)
- [`migrate.remove_grub.disabled`](migrate.remove_grub.disabled.md)
