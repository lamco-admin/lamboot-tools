# pve_migrate.preflight.snapshot_storage

<!-- finding-meta
{"id": "pve_migrate.preflight.snapshot_storage", "kind": "finding", "title": "VM <1> can't be snapshotted: <2>", "tool": "lamboot-pve-migrate", "tools": ["lamboot-pve-migrate"], "category": "preflight", "severities": ["error", "info"], "statuses": ["fail", "pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/pve_migrate.preflight.snapshot_storage/", "needs_review": false}
-->

Whether Proxmox can snapshot the VM's disks. The safety snapshot is the rollback, so a disk that can't be snapshotted is a blocker.

## Facts

- Tool: `lamboot-pve-migrate`
- Category: `preflight`
- Severities it can have: error, info
- Statuses it can have: fail, pass
- Emitted from: `pve/tools/lamboot-pve-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `VM <1> can't be snapshotted: <2>` | `The safety snapshot is the rollback. Use a qcow2 file, or move the disk to storage that can snapshot.` |
| error | fail | `VM <vmid> has no disk` |  |
| error | fail | `Can't tell whether storage <storage> can snapshot (it isn't listed on this node)` |  |
| info | pass | `Storage <storage> can snapshot the root disk (<key>)` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Proxmox is asked whether it can snapshot the VM, over all of its disks, and the storage types name the disk that can't be: LVM-thin, ZFS, RBD and btrfs storage can, and a directory, NFS or CIFS storage only when the disk is a qcow2 file. A storage the node doesn't list can't be judged.

## What to do

```console
$ qm disk move 100 scsi0 local-lvm
```

Move the disk to storage that can snapshot, or convert it to qcow2, then run `preflight` again:

## What the tool won't do for you

`preflight` changes nothing.

## Related findings

- [`pve_migrate.preflight.esp_space`](pve_migrate.preflight.esp_space.md)
