# ukibuild.remove.running_kernel

<!-- finding-meta
{"id": "ukibuild.remove.running_kernel", "kind": "finding", "title": "Refusing to remove the running kernel's UKI", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.remove.running_kernel/", "needs_review": false}
-->

The image of the running kernel wasn't removed.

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
| error | fail | `Refusing to remove the running kernel's UKI` | `<name> belongs to the kernel running now; removing it could leave the next boot with nothing to start.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`remove` compares the version with `uname -r`. A match is refused with exit 4, so the next boot always has an image.

## What to do

Boot another kernel first, then remove this one.

## What the tool won't do for you

The tool never removes the running kernel's image, with or without a flag.
