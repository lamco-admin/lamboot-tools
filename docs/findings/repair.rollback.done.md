# repair.rollback.done

<!-- finding-meta
{"id": "repair.rollback.done", "kind": "finding", "title": "Rolled back repair run <run>", "tool": "lamboot-repair", "tools": ["lamboot-repair"], "category": "repair_rollback", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/repair.rollback.done/", "needs_review": false}
-->

A rollback finished. The message counts the changes it undid and the ones that failed.

## Facts

- Tool: `lamboot-repair`
- Category: `repair_rollback`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-repair`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Rolled back repair run <run>` | `<done_n> change(s) undone, <failed> failed.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After the restore the tool counts each restored file, each file it removed from the run's own list, the files the saved ESP tree put back and the boot entries it deleted. The finding is info; a failure shows in the message and in the exit code, which is 2 when some changes were undone.

## What to do

```console
$ sudo lamboot-backup list
```

If any change failed, read the warnings above this finding. The state before the rollback was saved too, in a backup named lamboot-repair-rollback:

## What the tool won't do for you

Rollback removes only files the run's own list names, and a boot entry only when the run made it and it is still called LamBoot. A file or entry added later stays unless you pass `--prune` for ESP files.

## Related findings

- [`repair.rollback.nothing`](repair.rollback.nothing.md)
- [`repair.rollback.no_backup`](repair.rollback.no_backup.md)
- [`repair.verify.summary`](repair.verify.summary.md)
