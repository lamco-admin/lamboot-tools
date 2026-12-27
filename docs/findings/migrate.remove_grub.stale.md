# migrate.remove_grub.stale

<!-- finding-meta
{"id": "migrate.remove_grub.stale", "kind": "finding", "title": "The armed GRUB removal can't run", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.stale/", "needs_review": false}
-->

A GRUB removal is armed and can't run at the next boot: the program its one-shot runs was moved or removed, or the one-shot itself is gone or disabled. Nothing was removed.

## Facts

- Tool: `lamboot-migrate`
- Category: `remove-grub`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The armed GRUB removal can't run` | `<why>. Nothing was removed. Disarm it, then arm it again with to-lamboot --remove-grub.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Every `lamboot-migrate` command run as root, `status` and `remove-grub status` among them, checks the armed state: the program path it recorded must be executable, and the one-shot must be installed and enabled. A package removal or `make uninstall` of that copy cancels the removal, so this shows up after the files were moved or deleted by hand.

## What to do

The tool's suggestion: `Disarm the removal that can't run.`

```console
$ sudo lamboot-migrate remove-grub --disarm
```

Also useful:

```console
$ sudo lamboot-migrate to-lamboot --remove-grub
```

Cancel the removal that can't run. Nothing was removed, so nothing is restored:

To remove GRUB after all, arm it again from the installed tool:

## What the tool won't do for you

A stale removal removes nothing. It isn't canceled for you by a status command.

## Related findings

- [`migrate.remove_grub.armed`](migrate.remove_grub.armed.md)
- [`migrate.remove_grub.status`](migrate.remove_grub.status.md)
