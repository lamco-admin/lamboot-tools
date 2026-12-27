# audit.last_boot_verdict

<!-- finding-meta
{"id": "audit.last_boot_verdict", "kind": "finding", "title": "Last boot verdict skipped (offline)", "tool": "lamboot-diagnose", "tools": ["lamboot-diagnose"], "category": "lamboot", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip", "warn"], "remediation": "command", "risks": ["safe"], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/audit.last_boot_verdict/", "needs_review": false}
-->

Reports what lamboot-inspect concluded about the last boot, when LamBoot is the loader that started it: ok, warn or fail, with its summary line. It brings the trust log's verdict into a diagnose run.

## Facts

- Tool: `lamboot-diagnose`
- Category: `lamboot`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip, warn
- Emitted from: `tools/lamboot-diagnose`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Last LamBoot boot: fail` | `<line>` |
| warning | warn | `Last LamBoot boot: warn` | `<line>` |
| info | skip | `Last boot verdict skipped (offline)` | `the loader that started a boot is recorded in the running firmware, not on the disk` |
| info | skip | `Last boot's verdict not reported` | `LamBoot isn't the loader that started this boot (<LAMBOOT_BOOT_WHY>), so its trust log describes an earlier boot.` |
| info | skip | `Last boot's verdict not reported` | `lamboot-inspect isn't installed, and it judges the trust log.` |
| info | skip | `Last boot's verdict not reported` | `There is no LamBoot trust log on this host to judge.` |
| info | skip | `Last boot's verdict skipped` | `lamboot-inspect can't read the ESP` |
| info | skip | `Last boot's verdict not reported` | `lamboot-inspect exited <rc>.` |
| info | pass | `Last LamBoot boot: ok` | `<line>` |
| info | skip | `Last boot's verdict not reported` | `lamboot-inspect gave no verdict.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The scan first reads LoaderInfo, the variable the running loader sets. Unless it names LamBoot the finding is a skip, because the trust log holds no time stamp and would describe an earlier boot. Then it runs lamboot-inspect diagnose --json --severity warn and reads the verdict and summary line. ok is info, warn is a warning and fail is an error. Exit 3 from inspect (no trust log) and exit 7 (requires root) are skips, and so is a missing lamboot-inspect or an offline scan.

## What to do

The tool's suggestion: `Read the findings behind the verdict.`

```console
$ sudo lamboot-inspect summary
```

The summary lists the findings behind the verdict.

Risk the tool assigns to the fix: safe.

## What the tool won't do for you

lamboot-diagnose only reads. It never changes the system, so nothing happens until you run the fix yourself.

## Related findings

- [`lamboot.fs_reason`](lamboot.fs_reason.md)
- [`lamboot.boot_report`](lamboot.boot_report.md)
- [`lamboot.version`](lamboot.version.md)
