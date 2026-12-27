# ukibuild.build.dry_run

<!-- finding-meta
{"id": "ukibuild.build.dry_run", "kind": "finding", "title": "DRY-RUN: UKI build planned", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.build.dry_run/", "needs_review": false}
-->

A build with --dry-run: it printed the planned layout and wrote nothing.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `DRY-RUN: UKI build planned` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool honors --dry-run. Info.

## What to do

```console
$ lamboot-uki-build build out.efi --kernel /boot/vmlinuz --initrd /boot/initrd.img
```

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.

## Related findings

- [`ukibuild.build.complete`](ukibuild.build.complete.md)
