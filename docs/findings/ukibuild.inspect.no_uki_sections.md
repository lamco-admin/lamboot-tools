# ukibuild.inspect.no_uki_sections

<!-- finding-meta
{"id": "ukibuild.inspect.no_uki_sections", "kind": "finding", "title": "No UKI-specific sections found", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.inspect.no_uki_sections/", "needs_review": false}
-->

The file is a valid PE binary with no UKI sections (.osrel, .cmdline and the like), so it isn't a UKI.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `No UKI-specific sections found` | `File is a valid PE binary but contains no .osrel, .cmdline, or other UKI sections.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` found none of the sections a UKI carries. Warning.

## What to do

The tool's suggestion: `Rebuild as a UKI.`

```console
$ lamboot-uki-build build <output> --kernel <vmlinuz> --initrd <initrd>
```

Also useful:

```console
$ lamboot-uki-build build out.efi --kernel /boot/vmlinuz --initrd /boot/initrd.img
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`ukibuild.inspect.layout_invalid`](ukibuild.inspect.layout_invalid.md)
