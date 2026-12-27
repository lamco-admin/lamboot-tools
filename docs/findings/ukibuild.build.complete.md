# ukibuild.build.complete

<!-- finding-meta
{"id": "ukibuild.build.complete", "kind": "finding", "title": "UKI built: <OPT_OUTPUT> (<size_kb> KiB)", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.build.complete/", "needs_review": false}
-->

The UKI was built, re-read and checked.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `UKI built: <OPT_OUTPUT> (<size_kb> KiB)` | `Backend: <UKI_BACKEND>. The result was re-read and checked.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

After building, the tool read the file back to check its section layout. Info.

## What to do

```console
$ lamboot-uki-build inspect out.efi
```

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.

## Related findings

- [`ukibuild.inspect.layout_invalid`](ukibuild.inspect.layout_invalid.md)
