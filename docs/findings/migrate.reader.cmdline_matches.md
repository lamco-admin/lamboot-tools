# migrate.reader.cmdline_matches

<!-- finding-meta
{"id": "migrate.reader.cmdline_matches", "kind": "finding", "title": "GRUB's menu and /etc/default/grub agree", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.reader.cmdline_matches/", "needs_review": false}
-->

The default GRUB entry's kernel command line equals the one /etc/default/grub builds.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `GRUB's menu and /etc/default/grub agree` | `The kernel command line of the default GRUB entry equals the one /etc/default/grub builds.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

lamboot-reader compare-cmdline exited 0. Info.

## What to do

Nothing to do.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
