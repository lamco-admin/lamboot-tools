# ukibuild.inspect.layout_invalid

<!-- finding-meta
{"id": "ukibuild.inspect.layout_invalid", "kind": "finding", "title": "The section layout is not sound", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.inspect.layout_invalid/", "needs_review": false}
-->

The section layout of the file isn't sound: sections overlap or fall outside the image.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `The section layout is not sound` | `<problems>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` checks section offsets and sizes against the PE headers. Any problem is a warning that lists them.

## What to do

The tool's suggestion: `Rebuild the UKI; the objcopy backend of this tool places sections from the stub's own layout and checks them.`

```console
$ lamboot-uki-build build <output> --kernel <vmlinuz> --initrd <initrd>
```

Also useful:

```console
$ lamboot-uki-build build out.efi --kernel /boot/vmlinuz --initrd /boot/initrd.img
```

Rebuild the UKI:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`ukibuild.build.complete`](ukibuild.build.complete.md)
