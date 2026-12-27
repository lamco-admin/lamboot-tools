# ukibuild.kernel.missing

<!-- finding-meta
{"id": "ukibuild.kernel.missing", "kind": "finding", "title": "No <what> found for kernel <UKI_VERSION>", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.kernel.missing/", "needs_review": false}
-->

No kernel image was found for the version, so no UKI was built.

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

`build` and `install` look for `vmlinuz-VERSION` under /boot, `/usr/lib/modules/VERSION/vmlinuz` and the ESP's MACHINE-ID/VERSION directory. When none exists the run is refused with exit 4 and the paths it looked at are listed.

## What to do

```console
$ lamboot-uki-build build --kernel /boot/vmlinuz-6.8.12-amd64 --initrd /boot/initrd.img-6.8.12-amd64
```

Install the kernel package for that version, or name the image:

## What the tool won't do for you

A name with no slash is a version, never a file in the current directory.

## Related findings

- [`ukibuild.initrd.missing`](ukibuild.initrd.missing.md)
