# repair.fallback.cant_restore

<!-- finding-meta
{"id": "repair.fallback.cant_restore", "kind": "finding", "title": "The fallback loader wasn't touched", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_fallback", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.fallback.cant_restore/", "needs_review": false}
-->

The tool decided the fallback is wrong, but it can't fix it safely, so it left the fallback loader alone.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_fallback`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The fallback loader wasn't touched` | `Secure Boot is <sb> or a shim is present, so a bare LamBoot as the fallback would be refused by the firmware, and there is no shim to restore it from (<FB_SHIM_WHY>).` |
| warning | warn | `The fallback loader wasn't touched` | `Whether Secure Boot is on couldn't be read, and no shim is on the ESP, so it isn't clear whether the firmware would start a bare LamBoot.` |
| warning | warn | `The fallback loader wasn't touched` | `The fallback is a bare LamBoot, which Secure Boot (or the shim on the ESP) makes unbootable, and no shim could be chosen (<FB_SHIM_WHY>).` |
| warning | warn | `The fallback loader wasn't touched` | `Secure Boot is on and the fallback is <prev>, but no shim could be chosen to replace it (<FB_SHIM_WHY>).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Four cases, all with the same id: Secure Boot is on or a shim exists and no shim can be chosen; the Secure Boot state can't be read and no shim is on the ESP; the fallback is a bare LamBoot and no shim could be chosen; or Secure Boot is on, the fallback is another loader and no shim could be chosen. The message says which. With several distribution shims on the ESP and none matching this system's ID, the tool refuses to guess.

## What to do

The tool's suggestion: `Reinstall the distribution's bootloader, then run lamboot-install.`

```console
$ sudo lamboot-install --signed
```

Reinstall the distribution's bootloader package so its shim is on the ESP, then run the repair again. Installing LamBoot signed with lamboot-install puts it behind shim.

## What the tool won't do for you

lamboot-repair never picks a shim at random. When it can't choose one, it leaves the fallback loader as it was.

## Related findings

- [`repair.fallback.bare_lamboot`](repair.fallback.bare_lamboot.md)
- [`repair.fallback.foreign`](repair.fallback.foreign.md)
- [`esp.fallback_path`](esp.fallback_path.md)
