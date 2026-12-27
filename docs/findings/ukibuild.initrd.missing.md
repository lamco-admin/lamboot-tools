# ukibuild.initrd.missing

<!-- finding-meta
{"id": "ukibuild.initrd.missing", "kind": "finding", "title": "No <what> found for kernel <UKI_VERSION>", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.initrd.missing/", "needs_review": false}
-->

The kernel's initramfs wasn't found (or is only a few bytes), so no UKI was built. An image for a kernel without its initramfs panics at boot.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `No <what> found for kernel <UKI_VERSION>` | `Looked at: <list>. <hint>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool looks for `initrd.img-VERSION`, `initramfs-VERSION.img`, `initrd-VERSION`, dracut's `usr/lib/modules/VERSION/initrd`, the Arch pkgbase image and the ESP's MACHINE-ID/VERSION/initrd. An empty file or one under 64 KiB is refused as truncated. Exit 4.

## What to do

```console
$ lamboot-uki-build install --kernel 6.8.12-amd64 --no-initrd
```

Generate the initramfs, then run the command again:

The command is update-initramfs -c -k VERSION on Debian and Ubuntu, dracut on Fedora, mkinitcpio on Arch.

Or name it, or say the kernel needs none:

## What the tool won't do for you

Nothing is built or installed without an initramfs unless `--no-initrd` is given.

## Related findings

- [`ukibuild.kernel.missing`](ukibuild.kernel.missing.md)
- [`ukibuild.install.image_incomplete`](ukibuild.install.image_incomplete.md)
