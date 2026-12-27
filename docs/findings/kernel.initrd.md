# kernel.initrd

<!-- finding-meta
{"id": "kernel.initrd", "kind": "finding", "title": "Kernel <ver> is built into a UKI", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "kernel", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": ["moderate"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/kernel.initrd/", "needs_review": false}
-->

Checks that each kernel has an initramfs. A kernel without one usually can't mount its root filesystem.

## Facts

- Tool: `lamboot-diagnose`
- Category: `kernel`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Kernel <ver> missing initrd` | `No initramfs found for kernel <ver> in <dir>, and no boot entry names one.` |
| info | pass | `Kernel <ver> is built into a UKI` | `The initramfs is inside <DIAG_KERNEL_UKI>, so no separate initrd file is expected.` |
| info | pass | `Kernel <ver> has initrd` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

For each kernel found, the scan looks beside it for `initramfs-<version>.img`, `initrd.img-<version>`, `initrd-<version>` or `initrd`. A kernel built into a UKI counts as having its initramfs inside the UKI. A match or a UKI is info; no initramfs file and no boot entry that names one is a warning.

## What to do

The tool's suggestion: `Rebuild initrd.`

```console
$ sudo dracut --force /boot/initramfs-<ver>.img <ver> || sudo update-initramfs -c -k <ver>
```

Rebuild the initramfs with your distribution's tool. The tool suggests dracut or update-initramfs. On Arch, `mkinitcpio -P` does it.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`bls.entry_initrd`](bls.entry_initrd.md)
- [`kernel.count`](kernel.count.md)
