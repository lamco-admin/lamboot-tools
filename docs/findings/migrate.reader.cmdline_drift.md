# migrate.reader.cmdline_drift

<!-- finding-meta
{"id": "migrate.reader.cmdline_drift", "kind": "finding", "title": "GRUB's menu has drifted from /etc/default/grub", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.reader.cmdline_drift/", "needs_review": false}
-->

GRUB's generated menu and /etc/default/grub disagree about the kernel command line, so the first LamBoot entry would carry the stale one.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `GRUB's menu has drifted from /etc/default/grub` | `The default entry's kernel command line differs from the one /etc/default/grub builds, so the first LamBoot entry would carry the stale one. <out>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

lamboot-reader compare-cmdline exited 2. Warning; the run goes on.

## What to do

The tool's suggestion: `Run update-grub (or grub2-mkconfig), or pass --cmdline with the line you want.`

Run update-grub (or grub2-mkconfig), or pass --cmdline with the line you want.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.
