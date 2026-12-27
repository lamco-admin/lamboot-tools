# ukibuild.install.no_space

<!-- finding-meta
{"id": "ukibuild.install.no_space", "kind": "finding", "title": "The ESP has no room for <name>", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.install.no_space/", "needs_review": false}
-->

The ESP has too little free space for the new image, so nothing was written.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The ESP has no room for <name>` | `It needs <size> bytes plus 1 MiB and <avail> are free; nothing was written. Free space with 'lamboot-esp clean' or install with a smaller --keep.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The image plus 1 MiB must fit while the old one is still there. Exit 4 with both numbers in the context.

## What to do

The tool's suggestion: `Free space on the ESP, then run the install again.`

```console
$ lamboot-esp clean
```

Free space, then run the command again:

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.
