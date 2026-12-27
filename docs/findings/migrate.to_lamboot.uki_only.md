# migrate.to_lamboot.uki_only

<!-- finding-meta
{"id": "migrate.to_lamboot.uki_only", "kind": "finding", "title": "This system starts only from unified kernel images", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.to_lamboot.uki_only/", "needs_review": false}
-->

Every kernel this system starts is in a unified kernel image, and there's no separate initrd. LamBoot's installer would write boot entries without an initrd, and the kernel would stop because it can't find the root filesystem.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `This system starts only from unified kernel images` | `There is no initrd in /boot or on the ESP. LamBoot's installer would write boot entries without one and put LamBoot first, and the system wouldn't boot.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

to-lamboot looks for .efi files in EFI/Linux on the ESP and for a file named initrd* or initramfs* in /boot and on the ESP. With the first and without the second it exits 4 and changes nothing.

## What to do

```console
$ sudo mkinitcpio -P
```

Have your distribution write a separate initrd too. On Arch, give the preset under /etc/mkinitcpio.d a line default_image="/boot/initramfs-linux.img", named for your kernel, and run:

Or keep the boot manager that starts these images now.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.to_lamboot.not_uefi`](migrate.to_lamboot.not_uefi.md)
