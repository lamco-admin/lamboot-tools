# migrate.remove_grub.refused

<!-- finding-meta
{"id": "migrate.remove_grub.refused", "kind": "finding", "title": "The GRUB removal was refused", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.refused/", "needs_review": false}
-->

The GRUB-removal engine refused to arm or remove, because a check said it isn't safe: the host boots through proxmox-boot-tool, the distribution isn't one it can name, two ESP directories could be GRUB's, a purge would take another package with it, LamBoot or its install manifest or its boot entry is missing, or an earlier removal was interrupted.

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
| error | fail | `The GRUB removal was refused` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The engine returns exit code 4 and the reason in the message. The command passes both through. LamBoot is installed (the install ran first), and GRUB, its packages, its ESP directory and its firmware entries are untouched.

## What to do

```console
$ sudo lamboot-migrate remove-grub status
```

Fix what the message names and arm again. On a proxmox-boot-tool host the refusal is on purpose: it keeps GRUB, and the removal isn't offered there. To see what is recorded:

## What the tool won't do for you

The refusal comes before anything is removed. `--yes`, `--auto` and `--force` don't turn a refusal into an action.

## Related findings

- [`migrate.remove_grub.nothing_to_do`](migrate.remove_grub.nothing_to_do.md)
- [`migrate.remove_grub.prerequisite`](migrate.remove_grub.prerequisite.md)
- [`migrate.remove_grub.armed`](migrate.remove_grub.armed.md)
