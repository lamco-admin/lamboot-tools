# migrate.remove_grub.unsupported_init

<!-- finding-meta
{"id": "migrate.remove_grub.unsupported_init", "kind": "finding", "title": "The GRUB removal can't run on this init system", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "remove-grub", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.remove_grub.unsupported_init/", "needs_review": false}
-->

The GRUB removal needs a one-shot that runs at boot, and this system has neither systemd nor an OpenRC `local` service that runs scripts from /etc/local.d.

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
| error | fail | `The GRUB removal can't run on this init system` | `<msg>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The engine returns exit code 6 and says why. LamBoot is installed and GRUB stays.

## What to do

```console
$ sudo lamboot-migrate to-lamboot --remove-grub=now
```

Boot through LamBoot once, then use the immediate form, which needs no one-shot:

## What the tool won't do for you

Nothing is armed and nothing is removed.

## Related findings

- [`migrate.remove_grub.refused`](migrate.remove_grub.refused.md)
- [`migrate.remove_grub.prerequisite`](migrate.remove_grub.prerequisite.md)
