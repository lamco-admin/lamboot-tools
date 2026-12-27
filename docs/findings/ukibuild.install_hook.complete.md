# ukibuild.install_hook.complete

<!-- finding-meta
{"id": "ukibuild.install_hook.complete", "kind": "finding", "title": "Kernel-update hook installed for <family>", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.install_hook.complete/", "needs_review": false}
-->

The kernel-update hook of a distro family was written.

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
| info | pass | `Kernel-update hook installed for <family>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`install-hook` copied the hook files from the package's directory. A different existing hook is replaced only with `--force`, after a backup. Info.

## What to do

Check that the next kernel update leaves a UKI:

List the ESP directory EFI/Linux.

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.
