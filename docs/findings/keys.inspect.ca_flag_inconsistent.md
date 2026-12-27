# keys.inspect.ca_flag_inconsistent

<!-- finding-meta
{"id": "keys.inspect.ca_flag_inconsistent", "kind": "finding", "title": "CA:TRUE without the Certificate Sign key usage", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.inspect.ca_flag_inconsistent/", "needs_review": false}
-->

The certificate's CA flag and its key usage disagree: CA:TRUE without keyCertSign, or keyCertSign on a CA:FALSE certificate.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `CA:TRUE without the Certificate Sign key usage` | `A CA certificate can't sign certificates without keyCertSign; firmware or shim may reject what it issues.` |
| warning | warn | `Certificate Sign key usage on a CA:FALSE certificate` | `The certificate says it can sign certificates but isn't a CA.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` compares the basic constraints with the key usage. Either mismatch is a warning. A CA without keyCertSign can't sign certificates, and firmware or shim may reject what it issues.

## What to do

The tool's suggestions, by case:

- `Regenerate the certificate with keyCertSign.`
- `Regenerate the certificate without keyCertSign.`

```console
$ lamboot-signing-keys generate --type kek
$ lamboot-signing-keys generate --type db
```

Regenerate the certificate with matching flags:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.inspect.ca_flag`](keys.inspect.ca_flag.md)
