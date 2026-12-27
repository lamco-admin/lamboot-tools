# migrate.to_uki.not_default

<!-- finding-meta
{"id": "migrate.to_uki.not_default", "kind": "finding", "title": "Another entry starts by default", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "to_uki", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.to_uki.not_default/", "needs_review": false}
-->

The image is on the ESP and systemd-boot lists it, but starts another entry by default.

## Facts

- Tool: `lamboot-migrate`
- Category: `to_uki`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Another entry starts by default` | `<other_first>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After placing the image, to-uki asks bootctl which entry is the default. A unified image your distribution builds itself (Arch's arch-linux.efi) carries the kernel version, and systemd-boot sorts it ahead. The finding is a warning and the run exits 2. Nothing on the ESP's configuration is changed.

## What to do

To start the newest image of to-uki, after kernel updates too, add the line the finding names to loader/loader.conf on the ESP.

## What the tool won't do for you

It doesn't edit loader.conf.

## Related findings

- [`migrate.to_uki.installed`](migrate.to_uki.installed.md)
- [`migrate.to_uki.not_started`](migrate.to_uki.not_started.md)
