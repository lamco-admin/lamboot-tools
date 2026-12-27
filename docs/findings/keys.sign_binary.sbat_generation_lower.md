# keys.sign_binary.sbat_generation_lower

<!-- finding-meta
{"id": "keys.sign_binary.sbat_generation_lower", "kind": "finding", "title": "The binary's SBAT generation is lower than the one asked for", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.sign_binary.sbat_generation_lower/", "needs_review": false}
-->

The binary's built-in SBAT generation is lower than the SBAT data asks for, so it wasn't signed.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `The binary's SBAT generation is lower than the one asked for` | `<SBAT_PROBLEM>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The `.sbat` section of the binary was read and compared by component with the `--sbat-file` or `--sbat` data. A section already in a binary can't be raised after the fact. Exit 4.

## What to do

The tool's suggestion: `Rebuild the binary with the new SBAT generation, then sign it.`

```console
$ lamboot-signing-keys sign-binary new.efi --key db.key --cert db.crt --sbat-file sbat.csv
```

Rebuild the binary with the new generation, then sign it:

## What the tool won't do for you

lamboot-signing-keys never enrolls a key into firmware by itself; enrollment is a step you confirm at the next boot.

## Related findings

- [`keys.sbat_bump.complete`](keys.sbat_bump.complete.md)
