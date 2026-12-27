# ukibuild.build.unchanged

<!-- finding-meta
{"id": "ukibuild.build.unchanged", "kind": "finding", "title": "Nothing changed since the last build", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.build.unchanged/", "needs_review": false}
-->

Nothing changed since the last build, so the image wasn't rebuilt.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `Nothing changed since the last build` | `Every input hashes to the value in <sidecar>, so <OPT_OUTPUT> was not rebuilt (--force rebuilds).` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The hash of every input (kernel, initramfs, command line, os-release, stub and options) equals the one in `OUTPUT.inputs.sha256` and the output exists. Exit 3.

## What to do

```console
$ lamboot-uki-build build out.efi --kernel 6.8.12-amd64 --force
```

Rebuild anyway:

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.

## Related findings

- [`ukibuild.build.complete`](ukibuild.build.complete.md)
