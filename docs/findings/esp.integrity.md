# esp.integrity

<!-- finding-meta
{"id": "esp.integrity", "kind": "finding", "title": "ESP integrity not checked online (ESP is mounted)", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "esp", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "command", "risks": ["moderate"], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/esp.integrity/", "needs_review": false}
-->

Asks whether the ESP's FAT structure is intact. Because fsck on a mounted read-write FAT reports a dirty flag that's normal, the scan doesn't judge a mounted ESP.

## Facts

- Tool: `lamboot-diagnose`
- Category: `esp`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `ESP filesystem has issues` | `fsck.fat -n reported problems; run fsck.fat -a <esp_dev> (unmount first).` |
| info | pass | `ESP integrity not checked online (ESP is mounted)` | `fsck.fat is unreliable on a mounted read-write FAT (the volume-dirty flag is expected). For a definitive check, run 'lamboot-diagnose --offline <disk>' or fsck.fat -a after unmounting the ESP.` |
| info | pass | `ESP filesystem is clean` | `fsck.fat -n reports no issues.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

When the ESP is mounted and the scan is online, the finding is info and says the check wasn't done; use lamboot-diagnose --offline for a definitive check. Otherwise the scan runs fsck.fat -n (read-only) on the device: a clean result is a pass and any reported problem is a warning.

## What to do

The tool's suggestion: `Repair the ESP filesystem; lamboot-repair checks it only while it is unmounted and asks you to type the word first.`

```console
$ sudo lamboot-repair
```

Also useful:

```console
$ lamboot-repair --plan-only
```

lamboot-repair checks the ESP only while it is unmounted. If the ESP is mounted read-only it asks you to type the word unmount before it unmounts it, and it mounts it again with the same options afterwards.

Risk the tool assigns to the fix: moderate.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`esp.filesystem.integrity`](esp.filesystem.integrity.md)
- [`repair.esp.fs_issues`](repair.esp.fs_issues.md)
