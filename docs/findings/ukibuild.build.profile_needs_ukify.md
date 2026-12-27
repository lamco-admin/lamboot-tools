# ukibuild.build.profile_needs_ukify

<!-- finding-meta
{"id": "ukibuild.build.profile_needs_ukify", "kind": "finding", "title": "--profile needs the ukify backend", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.build.profile_needs_ukify/", "needs_review": false}
-->

`--profile` was given with the objcopy backend, which can't build a multi-profile UKI.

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
| error | fail | `--profile needs the ukify backend` | `The objcopy backend can't build a multi-profile UKI: a profile repeats section names such as .cmdline, and objcopy refuses a second section of the same name.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

A profile repeats section names such as `.cmdline`, and objcopy refuses a second section of the same name. The build stops with exit 4 before anything is written.

## What to do

The tool's suggestion: `Install ukify (systemd-ukify) and build with --backend ukify.`

```console
$ lamboot-uki-build build out.efi --backend ukify --profile a=Alpha
```

Install ukify and build with it:

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.

## Related findings

- [`ukibuild.build.complete`](ukibuild.build.complete.md)
