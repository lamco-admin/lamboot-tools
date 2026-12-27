# esp.mount.ambiguous

<!-- finding-meta
{"id": "esp.mount.ambiguous", "kind": "finding", "title": "More than one ESP partition", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_mount", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.mount.ambiguous/", "needs_review": false}
-->

More than one partition has the ESP type GUID and fstab doesn't say which one belongs at the mount point, so the tool didn't pick.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_mount`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-esp`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `More than one ESP partition` | `<cands> partitions have the ESP type GUID (<cands>) and fstab doesn't name one for <mp>. Mount the one you want by hand.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

With a single ESP partition the tool mounts it. With several it looks for the one fstab names (by device or UUID) for the mount point, and refuses when there is none. The exit code is 4.

## What to do

```console
$ sudo mount /dev/sda1 /boot/efi
```

Add an fstab line for the ESP you want at the mount point, or mount it yourself:

## What the tool won't do for you

The tool doesn't choose between ESPs, because the wrong one would hide the real boot files.

## Related findings

- [`esp.mount.not_found`](esp.mount.not_found.md)
- [`esp.mount.done`](esp.mount.done.md)
