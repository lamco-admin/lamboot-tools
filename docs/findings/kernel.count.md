# kernel.count

<!-- finding-meta
{"id": "kernel.count", "kind": "finding", "title": "Kernel check skipped (no root filesystem)", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "kernel", "severities": ["critical", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/kernel.count/", "needs_review": false}
-->

Counts the kernels the system can boot. A system with none can't boot an operating system. On layouts that keep kernels on the ESP (systemd-boot with kernels in the ESP, or UKIs) there are no files in /boot, and the scan looks there too.

## Facts

- Tool: `lamboot-diagnose`
- Category: `kernel`
- Severities it can have: critical, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `No kernels found` | `Looked in /boot/vmlinuz-*, <id>/<version>/linux under /boot and the ESP, the <DIAG_ENTRY_FILES> BLS entries' linux lines and EFI/Linux/*.efi: none holds a kernel.` |
| info | skip | `Kernel check skipped (no root filesystem)` | `<LAMBOOT_OFFLINE_NO_ROOT>, so /boot can't be read; the host's isn't used` |
| info | skip | `Kernel count skipped` | `no kernel in /boot, and the ESP at <DIAG_ESP_MOUNT> (where kernels and UKIs also live) can't be read` |
| info | skip | `Kernel count skipped` | `No kernel was found, but fstab lists /boot as its own filesystem and it isn't mounted, so the kernels can't be seen from here.` |
| info | skip | `Kernel count skipped` | `No kernel was found in /boot and no ESP could be located, so the places where a kernel could be (the ESP's kernel directories and EFI/Linux) weren't looked at.` |
| info | pass | `<total> kernel(s) found (<DIAG_COUNT_LEGACY> legacy + <DIAG_COUNT_UKI> UKI)` | `Kernels: <names>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan collects kernels from /boot/vmlinuz-*, from `<machine-id>/<version>/linux` directories under /boot and the ESP, from the linux lines of BLS entries, and from UKIs in EFI/Linux. A non-zero count is info. Zero is critical only when every place could be read. It's a skip when the ESP can't be read as this user, when /boot is its own filesystem and isn't mounted, or when no ESP could be found.

## What to do

The tool's suggestion: `Reinstall the kernel package.`

Reinstall the kernel package with your package manager. The tool prints the command for the distribution it detects.

If /boot is a separate filesystem, mount it and scan again before you conclude the kernels are gone.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Example output

```text
{"id":"kernel.count","severity":"info","status":"pass","title":"2 kernel(s) found (2 legacy + 0 UKI)","message":"Kernels: 0-rescue, 7.2.11-300.fc45.x86_64"}
{"id":"kernel.count","severity":"info","status":"pass","title":"1 kernel(s) found (0 legacy + 1 UKI)","message":"Kernels: linux (UKI)"}
```

Fedora 45 with systemd-boot and kernels on the ESP, from a fixture built from a lab guest.

Arch with a UKI only, from a fixture built from a lab guest.

## Related findings

- [`kernel.initrd`](kernel.initrd.md)
- [`kernel.uki.count`](kernel.uki.count.md)
- [`bls.kernel_coverage`](bls.kernel_coverage.md)
- [`bootloader.layout`](bootloader.layout.md)
