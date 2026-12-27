# migrate.remove_grub.failed

<!-- finding-meta
{"id": "migrate.remove_grub.failed", "kind": "finding", "title": "The GRUB removal failed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.failed/", "needs_review": false}
-->

The GRUB-removal engine failed with an error that isn't a refusal: it couldn't write its state, install its one-shot or finish a step.

## Facts

- Tool: `lamboot-migrate`
- Category: `remove-grub`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The GRUB removal failed` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The engine returns exit code 1 with the reason in the message, and the command passes both through. LamBoot is installed.

## What to do

```console
$ sudo lamboot-migrate remove-grub status
```

Read the message, fix the cause and run it again. To see what is recorded:

## What the tool won't do for you

A failure before the first deletion removes nothing.

## Related findings

- [`migrate.remove_grub.refused`](migrate.remove_grub.refused.md)
- [`migrate.remove_grub.partial`](migrate.remove_grub.partial.md)
