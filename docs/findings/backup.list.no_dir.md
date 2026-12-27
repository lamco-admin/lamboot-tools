# backup.list.no_dir

<!-- finding-meta
{"id": "backup.list.no_dir", "kind": "renamed", "title": "Finding id renamed", "tool": "lamboot-backup", "tools": ["lamboot-backup"], "replaced_by": "backup.list.empty", "last_release": "0.9.2", "removed_in": "0.10.0", "url": "https://lamco.ai/products/lamboot-tools/findings/backup.list.no_dir/", "needs_review": false}
-->

This finding id is renamed: lamboot-tools 0.9.2 printed it, and 0.10.0 doesn't.
The finding to look for now is [`backup.list.empty`](backup.list.empty.md).

## Facts

- Status: Renamed
- Tool: `lamboot-backup`
- Last printed by: 0.9.2
- Not printed since: 0.10.0
- Replaced by: [`backup.list.empty`](backup.list.empty.md)

## What changed

In 0.9.2: Info, skip: "No /var/backups directory", printed by lamboot-backup list when /var/backups didn't exist.

In 0.10.0: lamboot-backup list reads its own store and reports backup.list.empty ("No backups found") when nothing is stored, whether or not the directory exists.

## What to do

A script that matches on `backup.list.no_dir` needs to match `backup.list.empty` for 0.10.0 and later. A script that has to read both versions can match either id. The full list of renamed and retired ids is in [aliases.json](aliases.json).
