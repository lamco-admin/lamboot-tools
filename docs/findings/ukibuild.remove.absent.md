# ukibuild.remove.absent

<!-- finding-meta
{"id": "ukibuild.remove.absent", "kind": "finding", "title": "No UKI for <OPT_KERNEL> on the ESP", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.remove.absent/", "needs_review": false}
-->

There was no image for that kernel on the ESP.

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
| info | pass | `No UKI for <OPT_KERNEL> on the ESP` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The file named MACHINE-ID-VERSION.efi isn't under `EFI/Linux`. Exit 3.

## What to do

Nothing to do.

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.
