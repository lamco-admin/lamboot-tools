# migrate.phase10.method_b_offline_ok

<!-- finding-meta
{"id": "migrate.phase10.method_b_offline_ok", "kind": "finding", "title": "Offline checks passed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "phase10", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.8.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.phase10.method_b_offline_ok/", "needs_review": false}
-->

After a conversion that ran under BIOS, the converted system holds a kernel, a grub.cfg menu entry and the ESP fallback loader.

## Facts

- Tool: `lamboot-migrate`
- Category: `phase10`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-migrate`
- Since: 0.8.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Offline checks passed` | `Kernel, grub.cfg menuentry, and ESP fallback loader validated on the converted system; boot-mode checks deferred to first UEFI boot.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The post-conversion checks on the converted system all passed. Boot-mode checks wait for the first UEFI boot. Info.

## What to do

```console
$ lamboot-migrate verify
```

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.phase10.method_b_offline_fail`](migrate.phase10.method_b_offline_fail.md)
