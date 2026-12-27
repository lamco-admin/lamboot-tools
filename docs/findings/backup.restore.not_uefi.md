# backup.restore.not_uefi

<!-- finding-meta
{"id": "backup.restore.not_uefi", "kind": "retired", "title": "Finding id retired", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "replaced_by": "toolkit.not_applicable", "last_release": "0.9.2", "removed_in": "0.10.0", "url": "https://lamco.ai/products/lamboot-tools/findings/backup.restore.not_uefi/", "needs_review": false}
-->

This finding id is retired: lamboot-tools 0.9.2 printed it, and 0.10.0 doesn't.
The finding to look for now is [`toolkit.not_applicable`](toolkit.not_applicable.md).

## Facts

- Status: Retired
- Tool: `lamboot-backup`
- Last printed by: 0.9.2
- Not printed since: 0.10.0
- Replaced by: [`toolkit.not_applicable`](toolkit.not_applicable.md)

## What changed

In 0.9.2: Critical, fail: "System not in UEFI mode", printed by lamboot-backup restore on a system that wasn't booted in UEFI mode.

In 0.10.0: lamboot-backup restore stops with the shared id toolkit.not_applicable and exit code 6, and says that no NVRAM exists to write and that --vars-file OVMF_VARS.fd restores a VM's variable store.

## What to do

A script that matches on `backup.restore.not_uefi` needs to match `toolkit.not_applicable` for 0.10.0 and later. A script that has to read both versions can match either id. The full list of renamed and retired ids is in [aliases.json](aliases.json).
