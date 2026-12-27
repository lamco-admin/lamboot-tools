# keys.status.cert_unknown

<!-- finding-meta
{"id": "keys.status.cert_unknown", "kind": "finding", "title": "Whether the certificate is enrolled couldn't be read", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["skip"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.cert_unknown/", "needs_review": false}
-->

Whether the certificate is enrolled couldn't be read.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: skip
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | skip | `Whether the certificate is enrolled couldn't be read` | `mokutil is missing, needs root, or didn't answer.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

mokutil is missing, needs root to read the lists, or printed nothing the tool recognizes. Info.

## What to do

```console
$ sudo lamboot-signing-keys status --cert db.der
```

Run it as root with mokutil installed:

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.
