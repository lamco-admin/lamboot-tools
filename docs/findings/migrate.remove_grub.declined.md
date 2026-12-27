# migrate.remove_grub.declined

<!-- finding-meta
{"id": "migrate.remove_grub.declined", "kind": "finding", "title": "The GRUB removal wasn't confirmed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["warning"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.declined/", "needs_review": false}
-->

A confirmation of the GRUB removal wasn't given: the immediate form (`--remove-grub=now`) wasn't answered with its word, or `remove-grub rollback` wasn't answered with its word or `--yes`.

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
| warning | fail | `The GRUB removal wasn't confirmed` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The engine returns exit code 5 and the command passes it through, as a warning. Nothing was removed or restored.

## What to do

```console
$ sudo lamboot-migrate to-lamboot --remove-grub=now
$ sudo lamboot-migrate remove-grub rollback --yes
```

Run it again and type the word the prompt shows. The immediate removal needs the word, and no flag answers it:

To put GRUB back unattended, `--yes` answers the rollback:

## What the tool won't do for you

A declined confirmation changes nothing.

## Related findings

- [`migrate.remove_grub.removed`](migrate.remove_grub.removed.md)
- [`migrate.remove_grub.refused`](migrate.remove_grub.refused.md)
