# bls.kernel_coverage

<!-- finding-meta
{"id": "bls.kernel_coverage", "kind": "finding", "title": "Every installed kernel has a boot entry", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "bls", "severities": ["warning", "info"], "statuses": ["pass", "warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/bls.kernel_coverage/", "needs_review": false}
-->

Compares the installed kernels with the BLS entries. A kernel with no entry isn't offered by a boot manager that reads entries.

## Facts

- Tool: `lamboot-diagnose`
- Category: `bls`
- Severities it can have: warning, info
- Statuses it can have: pass, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `<n_unc> installed kernel(s) have no boot entry` | `No entry names <uncovered>, so a boot manager that reads these entries won't offer it. <DIAG_ENTRY_FILES> entries cover the other <value> of <total>.` |
| info | pass | `Every installed kernel has a boot entry` | `<total> kernel(s) checked against <DIAG_ENTRY_FILES> entries.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan matches every kernel it found against the linux lines of the entries. All covered is info. One or more uncovered kernels is a warning that names them.

## What to do

```console
$ sudo kernel-install add-all
```

Regenerate the entries from inside the installed system with kernel-install, which writes one per installed kernel:

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Example output

```text
{"id":"bls.kernel_coverage","severity":"info","status":"pass","title":"Every installed kernel has a boot entry","message":"2 kernel(s) checked against 2 entries."}
```

Fedora 45 fixture from a lab guest.

## Related findings

- [`kernel.count`](kernel.count.md)
- [`bls.count`](bls.count.md)
