# esp.filesystem.integrity

<!-- finding-meta
{"id": "esp.filesystem.integrity", "kind": "finding", "title": "Filesystem integrity not checked: fsck.fat isn't installed", "tool": "lamboot-esp", "tools": ["lamboot-esp"], "category": "esp_filesystem", "severities": ["warning", "info"], "statuses": ["pass", "skip", "warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.filesystem.integrity/", "needs_review": false}
-->

Asks whether the ESP's FAT structure is intact.

## Facts

- Tool: `lamboot-esp`
- Category: `esp_filesystem`
- Severities it can have: warning, info
- Statuses it can have: pass, skip, warn
- Emitted from: `tools/lamboot-esp`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Filesystem has issues` | `fsck.fat -n found problems on the read-only ESP. lamboot-repair unmounts it (with --auto or --yes, or when you type the word), checks it and mounts it again with the same options.` |
| info | skip | `Filesystem integrity not checked: fsck.fat isn't installed` | `<value>` |
| info | skip | `Filesystem integrity not checked while mounted read-write` | `fsck.fat can't tell a live filesystem's dirty bit from damage. If the kernel finds an error it remounts the ESP read-only, and the next check runs.` |
| info | skip | `Filesystem integrity not checked: reading <ESP_DEV> requires root` | `Run lamboot-esp check as root to check the filesystem.` |
| info | pass | `Filesystem integrity is clean` | `fsck.fat -n reported no issues.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A read-write mounted ESP isn't checked: fsck.fat can't tell the live dirty flag from damage, and the kernel remounts the ESP read-only if it finds a real error. That's an info skip. For a read-only ESP or an offline image the tool runs fsck.fat -n. Clean is info; reported problems are a warning. If the device isn't readable as this user, the finding is an info skip that says it needs root.

## What to do

The tool's suggestion: `Check and repair the filesystem.`

```console
$ sudo lamboot-esp repair
```

Also useful:

```console
$ lamboot-repair --plan-only
```

lamboot-repair unmounts the ESP (when you pass --auto or --yes, or type the confirmation word), checks it and mounts it again:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`esp.integrity`](esp.integrity.md)
- [`repair.esp.fs_issues`](repair.esp.fs_issues.md)
- [`repair.esp.fs_unchecked`](repair.esp.fs_unchecked.md)
