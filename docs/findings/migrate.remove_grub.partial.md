# migrate.remove_grub.partial

<!-- finding-meta
{"id": "migrate.remove_grub.partial", "kind": "finding", "title": "The GRUB removal finished with problems", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.partial/", "needs_review": false}
-->

The GRUB removal finished with problems: some of what it meant to remove, or to restore, wasn't.

## Facts

- Tool: `lamboot-migrate`
- Category: `remove-grub`
- Severities it can have: warning
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | fail | `The GRUB removal finished with problems` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The engine returns exit code 2. For a removal the record lists each step and whether it worked; for a rollback it says what was put back and what wasn't.

## What to do

```console
$ sudo lamboot-migrate remove-grub status
$ sudo lamboot-migrate remove-grub rollback
```

Read the record the message names, then finish by hand, or put GRUB back:

## What the tool won't do for you

Everything the removal touched was archived first, so a rollback can restore it.

## Related findings

- [`migrate.remove_grub.failed`](migrate.remove_grub.failed.md)
- [`migrate.remove_grub.removed`](migrate.remove_grub.removed.md)
