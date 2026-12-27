# esp.mount.failed

<!-- finding-meta
{"id": "esp.mount.failed", "kind": "finding", "title": "Couldn't mount the ESP", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_mount", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.mount.failed/", "needs_review": false}
-->

The mount command failed, or the mount point couldn't be created.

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
| error | fail | `Couldn't mount the ESP` | `mounting <dev> at <mp> failed (exit <rc>).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool ran mount and it exited non-zero, or mkdir for the mount point failed. The finding is an error and the exit code is 1.

## What to do

```console
$ sudo mount -t vfat -o umask=0077 /dev/sda1 /boot/efi
```

Read mount's own message above this finding, then mount the partition by hand to see it again:

## What the tool won't do for you

`lamboot-esp clean` removes nothing without `--apply`; it then asks for a confirmation that `--yes` answers, and it never removes a boot loader, UKI or BLS entry that something still uses.

## Related findings

- [`esp.mount.fs_issues`](esp.mount.fs_issues.md)
- [`esp.mount.done`](esp.mount.done.md)
