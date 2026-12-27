# kernel.VER.initrd

<!-- finding-meta
{"id": "kernel.VER.initrd", "kind": "renamed", "title": "Finding id renamed", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "replaced_by": "kernel.initrd", "last_release": "0.9.2", "removed_in": "0.10.0", "url": "https://lamco.ai/products/lamboot-tools/findings/kernel.VER.initrd/", "needs_review": false}
-->

This finding id is renamed: lamboot-tools 0.9.2 printed it, and 0.10.0 doesn't.
The finding to look for now is [`kernel.initrd`](kernel.initrd.md).

## Facts

- Status: Renamed
- Tool: `lamboot-diagnose`
- Last printed by: 0.9.2
- Not printed since: 0.10.0
- Replaced by: [`kernel.initrd`](kernel.initrd.md)

## What changed

In 0.9.2: One id per installed kernel, with the version in the id (kernel.<version>.initrd): "Kernel <version> has initrd" or "Kernel <version> missing initrd". VER stands for the kernel version.

In 0.10.0: lamboot-diagnose reports kernel.initrd for every kernel, and the version is in the title and in the finding's context, so the id no longer changes with each kernel.

## What to do

A script that matches on `kernel.VER.initrd` needs to match `kernel.initrd` for 0.10.0 and later. A script that has to read both versions can match either id. The full list of renamed and retired ids is in [aliases.json](aliases.json).
