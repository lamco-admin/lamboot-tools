# ukibuild.install.image_incomplete

<!-- finding-meta
{"id": "ukibuild.install.image_incomplete", "kind": "finding", "title": "Refusing to install an image that is missing what it needs", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.install.image_incomplete/", "needs_review": false}
-->

The image lacks a section it needs (.linux, .osrel or .initrd) or its layout is damaged, so it wasn't installed.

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
| error | fail | `Refusing to install an image that is missing what it needs` | `<value>. The image already on the ESP was not touched.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Before anything reaches the ESP the image is re-read: the required sections must exist and be non-empty, and the section layout must be sound. Exit 4; the file already on the ESP stays.

## What to do

The tool's suggestion: `Rebuild the image with its initramfs; pass --no-initrd only for a kernel that needs none.`

```console
$ lamboot-uki-build build out.efi --kernel 6.8.12-amd64
```

Rebuild the image with its initramfs:

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.

## Related findings

- [`ukibuild.initrd.missing`](ukibuild.initrd.missing.md)
