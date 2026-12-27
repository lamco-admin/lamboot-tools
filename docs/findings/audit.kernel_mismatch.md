# audit.kernel_mismatch

<!-- finding-meta
{"id": "audit.kernel_mismatch", "kind": "finding", "title": "Loaded image differs from the verified image", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "boot", "severities": ["error"], "statuses": ["fail"], "remediation": "command", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/audit.kernel_mismatch/", "needs_review": false}
-->

The sha256 recorded when the image was verified doesn't match the hash recorded when it was loaded. That's possible corruption or substitution.

## Facts

- Tool: `lamboot-inspect`
- Category: `boot`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_inspect/diagnose.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Loaded image differs from the verified image` | `The sha256 recorded at image_verified does not match image_loaded_native — possible corruption or substitution.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The rule compares the two hashes in the trust log. A difference is an error.

## What to do

The tool's suggestion: `Re-verify and re-deploy the bootloader/kernel.`

```console
$ sudo lamboot-inspect verify
```

Also useful:

```console
$ lamboot-inspect trust-log --event image_verified
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`audit.chain_break`](audit.chain_break.md)
- [`diff.kernel_changed`](diff.kernel_changed.md)
