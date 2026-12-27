# claim.fs_backend_trait_exists

<!-- finding-meta
{"id": "claim.fs_backend_trait_exists", "kind": "instance", "title": "<value>", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "claim", "severities": ["error", "info"], "statuses": ["fail", "pass"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/claim.fs_backend_trait_exists/", "needs_review": false, "family": "claim.NAME"}
-->

`claim.fs_backend_trait_exists` is one id of the family `claim.NAME`, where `NAME` is the claim's name. Here it's `fs_backend_trait_exists`.

One of LamBoot's documented claims, checked against its source code by `lamboot-inspect verify`.

## Facts

- Tool: `lamboot-inspect`
- Category: `claim`
- Severities it can have: error, info
- Statuses it can have: fail, pass
- Emitted from: `tools/lamboot_inspect/cli.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info/error | pass/fail | `<value>` |  |
| info/error | pass/fail | `<value>` | `claim not substantiated by code` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`verify` reads a LamBoot source tree and tests whether the code backs each claim. A backed claim is info. One it can't back is an error, with the message that the claim isn't substantiated by code.

## What to do

```console
$ lamboot-inspect verify --repo ~/lamboot
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`claim.NAME`](claim.NAME.md)
- [`inspect.artefact_missing`](inspect.artefact_missing.md)
