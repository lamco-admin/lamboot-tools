# esp.mount.fs_issues

<!-- finding-meta
{"id": "esp.mount.fs_issues", "kind": "finding", "title": "The ESP's filesystem has problems", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_mount", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.mount.fs_issues/", "needs_review": false}
-->

fsck.fat -n reported problems on the ESP's partition, so `lamboot-esp mount` left it unmounted.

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
| error | fail | `The ESP's filesystem has problems` | `fsck.fat -n reported problems on <dev>, so it wasn't mounted. Run lamboot-esp repair to check it, or pass --force to mount it anyway.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Before mounting, the tool runs fsck.fat -n on the partition. A non-zero result refuses the mount with exit code 4 unless you pass --force.

## What to do

The tool's suggestion: `Check and repair the filesystem.`

```console
$ sudo lamboot-esp repair
```

Also useful:

```console
$ sudo lamboot-esp mount --force
```

Check and repair it with the repair tool, which unmounts and remounts with the original options:

Or mount it anyway, knowing it has problems:

## What the tool won't do for you

The tool never repairs the filesystem itself.

## Related findings

- [`esp.filesystem.integrity`](esp.filesystem.integrity.md)
- [`repair.esp.fs_issues`](repair.esp.fs_issues.md)
