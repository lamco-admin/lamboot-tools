# lamboot.version

<!-- finding-meta
{"id": "lamboot.version", "kind": "finding", "title": "LamBoot version not found", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "lamboot", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/lamboot.version/", "needs_review": false}
-->

Compares the installed LamBoot's version with the range this toolkit was tested against.

## Facts

- Tool: `lamboot-diagnose`
- Category: `lamboot`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `LamBoot <judged> is newer than this toolkit's tested range` | `This toolkit was tested against LamBoot <LAMBOOT_TESTED_MIN> to <LAMBOOT_TESTED_MAX>, so a check may not know about changes in <judged>.<note>` |
| warning | warn | `LamBoot <judged> is older than this toolkit's tested range` | `This toolkit was tested against LamBoot <LAMBOOT_TESTED_MIN> to <LAMBOOT_TESTED_MAX>, and <judged> lacks files and fields some checks read.<note>` |
| info | skip | `LamBoot version not found` | `The LamBoot binary has no version marker and the LamBootVersion variable isn't set, so the version can't be compared with the tested range.` |
| info | pass | `LamBoot <judged>` | `Inside the tested range <LAMBOOT_TESTED_MIN> to <LAMBOOT_TESTED_MAX>.<note>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads the version from the LamBoot binary's marker or from the LamBootVersion EFI variable. A version inside the tested range is info. Newer or older than the range is a warning. When no version can be found it's a skip.

## What to do

The tool's suggestions, by case:

- `Update lamboot-tools to a release that supports this LamBoot.`
- `Update LamBoot with lamboot-install --update.`

Newer than tested: update lamboot-tools to a release that lists the version. Older than tested: update LamBoot with lamboot-install --update.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`lamboot.install_manifest`](lamboot.install_manifest.md)
