# bls.entry_initrd

<!-- finding-meta
{"id": "bls.entry_initrd", "kind": "finding", "title": "BLS entry <conf> has no initrd line", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bls", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/bls.entry_initrd/", "needs_review": false}
-->

A BLS entry has no initrd line, and nothing on the system suggests the kernel has an initramfs built in. The kernel usually can't boot a root filesystem without one.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bls`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `BLS entry <conf> has no initrd line` | `The entry has no initrd line and no initramfs is built into the kernel image that this scan can see. Evidence: <why>. A kernel built to boot without one is fine; otherwise it stops with 'VFS: Unable to mount root fs'.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan reads each entry's options and initrd lines. An entry whose root is given by UUID, LABEL or PARTLABEL needs an initramfs, so it's a warning when no initrd line exists and the kernel image holds none that this scan can see. The message gives the evidence it used.

## What to do

Rebuild the initramfs for that kernel, then regenerate the BLS entry so that it lists the file. The distribution's kernel-install does both in one step.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`kernel.initrd`](kernel.initrd.md)
- [`bls.entry_files`](bls.entry_files.md)
