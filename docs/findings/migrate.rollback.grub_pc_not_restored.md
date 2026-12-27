# migrate.rollback.grub_pc_not_restored

<!-- finding-meta
{"id": "migrate.rollback.grub_pc_not_restored", "kind": "finding", "title": "grub-pc wasn't installed again", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "rollback", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.rollback.grub_pc_not_restored/", "needs_review": false}
-->

A Debian rollback put the disk back, and grub-pc, which the conversion removed, isn't installed again. GRUB updates don't reach the BIOS boot code until it is.

## Facts

- Tool: `lamboot-migrate`
- Category: `rollback`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `grub-pc wasn't installed again` | `<1>. GRUB updates don't reach the BIOS boot code until grub-pc is installed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

apt-get couldn't plan or carry out the installation, would have changed more than the GRUB packages, or the boot code it wrote didn't load GRUB (the saved first MiB was put back). Warning; the rollback still succeeds.

## What to do

The tool's suggestion: `Install grub-pc with the restored disk as its install device.`

```console
$ sudo apt-get install grub-pc
```

Run the command the warning prints, in the rolled-back system, with a network. It sets grub-pc's install device first and then installs it:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.status.grub_pc_missing`](migrate.status.grub_pc_missing.md)
