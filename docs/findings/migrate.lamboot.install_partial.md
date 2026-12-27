# migrate.lamboot.install_partial

<!-- finding-meta
{"id": "migrate.lamboot.install_partial", "kind": "finding", "title": "LamBoot is installed, with something left to do", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "bootloader", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.lamboot.install_partial/", "needs_review": false}
-->

LamBoot is installed, and lamboot-install left something to do.

## Facts

- Tool: `lamboot-migrate`
- Category: `bootloader`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `LamBoot is installed, with something left to do` | `<MIGRATE_INSTALL_LEFT>. <MIGRATE_INSTALL_WARNINGS>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

lamboot-install ended with exit 2, and the files its install manifest lists are on the ESP. Warning.

## What to do

Follow the installer's warning lines, which the run prints.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
