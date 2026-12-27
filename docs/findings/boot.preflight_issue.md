# boot.preflight_issue

<!-- finding-meta
{"id": "boot.preflight_issue", "kind": "finding", "title": "A boot entry failed preflight (red-✗)", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/boot.preflight_issue/", "needs_review": false}
-->

A boot entry failed LamBoot's preflight.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `A boot entry failed preflight (red-✗)` | `<value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule reads each preflight_issue event in the trust log. Each is an error that carries the entry's path and the event's note.

## What to do

The tool's suggestion: `Map the message to a fix: symlink unreadable -> upgrade the FS backend; driver missing -> deploy the <fs>_x64.efi driver; initrd not found -> regenerate the initramfs.`

```console
$ sudo lamboot-inspect trust-log --errors-only
```

Also useful:

```console
$ lamboot-inspect trust-log --event preflight_issue
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`boot.no_entries`](boot.no_entries.md)
- [`bls.entry_files`](bls.entry_files.md)
