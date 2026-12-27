# migrate.status.grub_returned

<!-- finding-meta
{"id": "migrate.status.grub_returned", "kind": "finding", "title": "<title>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "status", "severities": ["error", "warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.status.grub_returned/", "needs_review": false}
-->

GRUB was disabled or removed by `lamboot-migrate`, and files or boot entries of it are on the system again.

## Facts

- Tool: `lamboot-migrate`
- Category: `status`
- Severities it can have: error, warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error/warning | warn | `<title>` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`lamboot-migrate status` compares the ESP and the firmware entries with the record of the last removal. A package update or `grub-install` writes GRUB, its CSV or its entry again. It's an error when the distribution's CSV is back without its GRUB and shim's fallback program is at `\EFI\BOOT`, because a firmware that lost its entries can then make one that doesn't boot. Otherwise it's a warning.

## What to do

```console
$ sudo lamboot-migrate to-lamboot --remove-grub
$ sudo reboot
```

## What the tool won't do for you

This check only reads.

## Related findings

- [`bootloader.grub.returned`](bootloader.grub.returned.md)
- [`migrate.remove_grub.disabled`](migrate.remove_grub.disabled.md)
