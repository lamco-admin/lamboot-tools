# verify.kernel_identity

<!-- finding-meta
{"id": "verify.kernel_identity", "kind": "finding", "title": "Kernel identity not checked: no trust log on the ESP", "tool": "lamboot-esp", "tools": ["lamboot-esp", "lamboot-migrate"], "category": "verify", "severities": ["error", "warning", "info"], "statuses": ["fail", "pass", "skip"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/verify.kernel_identity/", "needs_review": false}
-->

The kernel the last boot loaded is compared with the kernel file on disk: the trust log records the sha256 of the image it loaded, and the check hashes the same file.

## Facts

- Tool: `lamboot-esp`, `lamboot-migrate`
- Category: `verify`
- Severities it can have: error, warning, info
- Statuses it can have: fail, pass, skip
- Emitted from: `tools/lamboot-esp`, `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The kernel on disk differs from the one the last boot loaded` | `<path> is older than the boot log and still has a different sha256: the log recorded <want>, the file is <have>. That is corruption or a substitution.` |
| warning | fail | `The kernel on disk differs from the one the last boot loaded` | `<path> changed after the boot log was written, so this may be a kernel update since that boot. The log recorded <want>, the file is <have>.` |
| info | skip | `Kernel identity not checked: no trust log on the ESP` | `<ESP_MOUNT>/loader/boot-trust.log isn't there, so there is no record of what the last boot loaded.` |
| info | skip | `Kernel identity not checked: the last boot loaded no native image` | `The trust log has no image_loaded_native event.` |
| info | skip | `Kernel identity not checked: the trust log's record is incomplete` | `The last native image event has no usable path or sha256.` |
| info | skip | `Kernel identity not checked: <path> isn't on a filesystem this check can read` | `The last boot loaded <path>. It isn't on the ESP<root>, which is the case when a layout keeps the kernel on another disk.` |
| info | pass | `The kernel on disk is the one the last boot loaded` | `<path> has the sha256 the trust log recorded.` |
| info | skip | `Kernel identity not checked: no trust log on the ESP` | `<log> isn't there, so there is no record of what the last boot loaded.` |
| info | skip | `Kernel identity not checked: <path> isn't on a filesystem this check can read` | `The last boot loaded <path>. It isn't on the ESP, which is the case when a layout keeps the kernel on another disk.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool reads the last image_loaded_native event in loader/boot-trust.log on the ESP and hashes the file at that path on the ESP, or on the offline root. Equal hashes pass. A difference is a warning when the file is newer than the log (a kernel update since that boot) and an error when it is older, which can't be an update. No log, no native image event, or a kernel on a disk the check can't read is a skip.

## What to do

The tool's suggestion: `Read the boot record.`

```console
$ lamboot-inspect trust-log
```

Read what the last boot recorded:

If the file changed after the boot and you expect that, reboot and run the check again.

## What the tool won't do for you

The check reads two files and changes nothing.

## Related findings

- [`audit.kernel_mismatch`](audit.kernel_mismatch.md)
- [`esp.filesystem.integrity`](esp.filesystem.integrity.md)
