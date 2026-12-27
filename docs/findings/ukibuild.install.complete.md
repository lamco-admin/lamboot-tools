# ukibuild.install.complete

<!-- finding-meta
{"id": "ukibuild.install.complete", "kind": "finding", "title": "UKI installed: <dest_dir>/<name>", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.install.complete/", "needs_review": false}
-->

The image was placed on the ESP.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `UKI installed: <dest_dir>/<name>` | `<value>Removed <removed> older image(s) beyond the newest <keep>; the running kernel's image and the newest are never removed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

It was copied to a temporary name on the ESP, compared with the staged file and renamed. The files it replaced or pruned were saved first. Info.

## What to do

```console
$ lamboot-uki-build inspect /boot/efi/EFI/Linux/MACHINE-ID-VERSION.efi
```

Check what is there:

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.

## Related findings

- [`ukibuild.install.signer_trusted`](ukibuild.install.signer_trusted.md)
