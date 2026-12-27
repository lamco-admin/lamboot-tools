# migrate.remove_grub.armed

<!-- finding-meta
{"id": "migrate.remove_grub.armed", "kind": "finding", "title": "<title>", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["info"], "statuses": ["pass", "skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.armed/", "needs_review": false}
-->

`lamboot-migrate to-lamboot --remove-grub` installed LamBoot and armed the removal of the running distribution's GRUB. Nothing has been removed yet.

## Facts

- Tool: `lamboot-migrate`
- Category: `remove-grub`
- Severities it can have: info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass/skip | `<title>` | `The state the GRUB-removal engine has on record.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After LamBoot is installed, the GRUB-removal engine checks the system, takes a verified backup of the ESP and the boot entries, writes its armed state and installs a one-shot that runs at boot. The finding is info, and its context is the engine's state: `armed`, the ESP directory it will remove, how many firmware entries and packages, and the backup directory.

## What to do

The tool's suggestion: `Run lamboot-migrate status as root.`

```console
$ sudo reboot
$ sudo lamboot-migrate remove-grub status
$ sudo lamboot-migrate remove-grub --disarm
```

Reboot so LamBoot can prove it boots this system. GRUB is removed after that boot only if every proof holds:

See what is armed:

To cancel before the reboot:

## What the tool won't do for you

Arming removes nothing. GRUB goes only at the first boot where five proofs hold, and a boot where one fails removes nothing and disarms the removal.

## Related findings

- [`migrate.remove_grub.status`](migrate.remove_grub.status.md)
- [`migrate.remove_grub.refused`](migrate.remove_grub.refused.md)
- [`migrate.remove_grub.removed`](migrate.remove_grub.removed.md)
