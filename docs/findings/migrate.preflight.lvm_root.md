# migrate.preflight.lvm_root

<!-- finding-meta
{"id": "migrate.preflight.lvm_root", "kind": "finding", "title": "Root filesystem is on LVM", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "preflight", "severities": ["critical"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.preflight.lvm_root/", "needs_review": false}
-->

The root filesystem is on LVM. The conversion isn't automated for it.

## Facts

- Tool: `lamboot-migrate`
- Category: `preflight`
- Severities it can have: critical
- Statuses it can have: fail
- Emitted from: `tools/lamboot-migrate`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical | fail | `Root filesystem is on LVM` | `LVM-root BIOS→UEFI migration is not automated in v1.0.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The preflight asks lvdisplay about the root device. If it's a logical volume the finding is critical and nothing is changed.

## What to do

The tool's suggestion: `Manual migration path: see the documentation.`

Migrate by hand, or install the system again under UEFI. The tool doesn't convert a root on LVM.

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.preflight.encrypted_root`](migrate.preflight.encrypted_root.md)
