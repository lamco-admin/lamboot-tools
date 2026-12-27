# migrate.preflight.fstab_device_paths

<!-- finding-meta
{"id": "migrate.preflight.fstab_device_paths", "kind": "finding", "title": "fstab contains device-path entries", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.fstab_device_paths/", "needs_review": false}
-->

fstab has /dev/ paths that can break after the MBR to GPT conversion.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `fstab contains device-path entries` | `<dev_entries> fstab entries use /dev/ paths. These may break when the partitions change. Phase 6 will rewrite them to UUID= form.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight counts fstab lines whose first field starts with /dev/. Any is a warning. A later phase rewrites them to UUID form by itself.

## What to do

The tool's suggestion: `Phase 6 rewrites automatically; nothing to do.`

The fix is manual. The tool names no command for it.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`fstab.dev_paths`](fstab.dev_paths.md)
- [`migrate.verify.fstab_uuid`](migrate.verify.fstab_uuid.md)
