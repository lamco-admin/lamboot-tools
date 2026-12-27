# migrate.reader.no_grub_cfg

<!-- finding-meta
{"id": "migrate.reader.no_grub_cfg", "kind": "finding", "title": "GRUB's menu wasn't found, so GRUB drift wasn't checked", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.reader.no_grub_cfg/", "needs_review": false}
-->

The check for drift between GRUB's menu and /etc/default/grub was skipped because the system has no grub.cfg to compare.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `GRUB's menu wasn't found, so GRUB drift wasn't checked` | `There is no grub.cfg under /boot/grub or /boot/grub2, so there is no menu to compare with /etc/default/grub.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The command looks for grub.cfg under /boot/grub (Debian, Ubuntu, Arch) and /boot/grub2 (Fedora, RHEL, openSUSE). With neither, it skips the check and says so, and the reader isn't run.

## What to do

Nothing is needed on a system that doesn't boot through GRUB. On one that does, generate the menu first with the distribution's own tool (update-grub, or grub2-mkconfig on Fedora and openSUSE).

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.reader.unavailable`](migrate.reader.unavailable.md)
- [`migrate.reader.cmdline_matches`](migrate.reader.cmdline_matches.md)
- [`migrate.reader.cmdline_drift`](migrate.reader.cmdline_drift.md)
