# migrate.preflight.loader_packages

<!-- finding-meta
{"id": "migrate.preflight.loader_packages", "kind": "finding", "title": "GRUB for UEFI couldn't be installed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.loader_packages/", "needs_review": false}
-->

The conversion can't install GRUB for UEFI on this system, so it stopped before it changed anything. The message names what is missing.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `GRUB for UEFI couldn't be installed` | `The conversion needs <lacking>. Nothing was changed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Before the first write, `to-uefi` checks that the loader packages of the system's distribution family are installed or can be installed. On a running Fedora, RHEL or openSUSE system it asks the package manager to resolve the installation without doing it. It also refuses a distribution release whose packages the tool doesn't know.

## What to do

The tool's suggestion: `Install or enable what is named, or use --bootloader systemd-boot.`

```console
$ sudo lamboot-migrate preflight
```

Bring the system up to date and enable the repository that has the packages the message names. Then check again:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.root_not_identified`](migrate.preflight.root_not_identified.md)
