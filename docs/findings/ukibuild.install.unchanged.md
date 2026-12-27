# ukibuild.install.unchanged

<!-- finding-meta
{"id": "ukibuild.install.unchanged", "kind": "finding", "title": "<name> is already on the ESP", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.install.unchanged/", "needs_review": false}
-->

The image on the ESP is already byte for byte the one just built.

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
| info | pass | `<name> is already on the ESP` | `The installed file is byte for byte the image just built from the same inputs.<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The built image equals `EFI/Linux/NAME.efi`. Exit 3.

## What to do

Nothing to do.

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.
