# migrate.to_uki.not_started

<!-- finding-meta
{"id": "migrate.to_uki.not_started", "kind": "finding", "title": "Nothing on this machine starts the image by itself", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "to_uki", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.to_uki.not_started/", "needs_review": false}
-->

The image is on the ESP, but what the firmware starts first doesn't list images in EFI/Linux, so nothing here boots it.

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
| warning | warn | `Nothing on this machine starts the image by itself` | `<TO_UKI_STARTER_WHY>. Try the image once with: <TO_UKI_TRY>, then restart. To keep it: <TO_UKI_KEEP>. The entry names this kernel's file, so after a kernel update it has to be made again for the new image.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

to-uki reads the first entry of BootOrder. GRUB, Windows Boot Manager or an entry that starts another fixed image give this finding, a warning, and the run exits 2. No boot entry is changed.

## What to do

The tool's suggestion: `Try the image once through a firmware entry.`

Try the image once with the efibootmgr command the finding prints, which makes an entry and sets BootNext, then restart. When it boots, the second command puts the entry first. The entry names one kernel's file, so make it again after a kernel update.

## What the tool won't do for you

It writes no firmware variable.

## Related findings

- [`migrate.to_uki.installed`](migrate.to_uki.installed.md)
