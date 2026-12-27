# prereq.sbverify

<!-- finding-meta
{"id": "prereq.sbverify", "kind": "finding", "title": "sbverify is installed", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "prereq", "severities": ["warning", "info"], "statuses": ["pass", "skip"], "remediation": "command", "risks": ["moderate"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/prereq.sbverify/", "needs_review": false}
-->

Says whether sbverify is installed. The secure_boot.signature checks verify the loader and the UKIs against db with it.

## Facts

- Tool: `lamboot-diagnose`
- Category: `prereq`
- Severities it can have: warning, info
- Statuses it can have: pass, skip
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | skip | `sbverify is not installed` | `The secure_boot.signature checks need it, so they are skipped.` |
| info | pass | `sbverify is installed` | `The secure_boot.signature checks verify loaders and UKIs against db with it.` |
| info | skip | `sbverify is not installed` | `A system started in Legacy mode doesn't need it.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan looks for sbverify on the path. Installed is a pass, and missing is a warning skip that names the package (sbsigntool on Debian and Ubuntu, sbsigntools on Fedora and Arch).

## What to do

The tool's suggestion: `Install the sbsigntool package (sbsigntools on Fedora and Arch).`

```console
$ sudo apt install sbsigntool || sudo dnf install sbsigntools || sudo pacman -S sbsigntools
```

Install the package: apt install sbsigntool, dnf install sbsigntools or pacman -S sbsigntools.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`secure_boot.signature.bootloader`](secure_boot.signature.bootloader.md)
- [`secure_boot.signature.uki`](secure_boot.signature.uki.md)
- [`prereq.python3`](prereq.python3.md)
