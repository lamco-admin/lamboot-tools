# bootloader.grub.wrong_esp_dir

<!-- finding-meta
{"id": "bootloader.grub.wrong_esp_dir", "kind": "finding", "title": "GRUB is in EFI/ubuntu on a <id> system", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bootloader", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/bootloader.grub.wrong_esp_dir/", "needs_review": false}
-->

A Debian system has its GRUB in EFI/ubuntu, where an earlier BIOS to UEFI conversion put it, and none in its own directory.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bootloader`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `GRUB is in EFI/ubuntu on a <id> system` | `This system is <id>, and its GRUB is in EFI/ubuntu with none in EFI/<right>. shim and the signed GRUB look for the grub.cfg stub in this distribution's own directory, and a later GRUB package update installs into EFI/<right> while the boot...` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The system's os-release ID is debian, raspbian or devuan, or ID_LIKE names debian and not ubuntu; /boot/grub/grub.cfg exists; the ESP has GRUB in EFI/ubuntu and none in the system's own directory. Warning.

## What to do

The tool's suggestion: `Install GRUB into EFI/<right>, then remove the old directory and entry.`

Run sudo grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=debian (the finding names the ESP and the directory).

Check with efibootmgr -v that the new entry comes first, then delete the old entry and remove EFI/ubuntu unless another installation uses it.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.
