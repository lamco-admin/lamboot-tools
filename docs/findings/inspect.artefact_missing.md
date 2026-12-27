# inspect.artefact_missing

<!-- finding-meta
{"id": "inspect.artefact_missing", "kind": "finding", "title": "Diagnostic artefact not found", "tool": "lamboot-inspect", "tools": ["lamboot-inspect"], "category": "inspect", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": null, "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/inspect.artefact_missing/", "needs_review": false}
-->

A diagnostic file lamboot-inspect needs isn't there: the trust log, the boot log, a source tree for `verify`, or the event or boot you asked `show` for.

## Facts

- Tool: `lamboot-inspect`
- Category: `inspect`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_inspect/cli.py`

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `Diagnostic artefact not found` | `no event matching '<event_id>' in boot <number> of <value>` |
| error | fail | `Diagnostic artefact not found` | `<what> not found (tried <tried>)` |
| error | fail | `Diagnostic artefact not found` | `verify checks LamBoot's documented claims against its source code, so it needs a source tree and '<repo_root>' isn't one (no lamboot-core directory). Run it with --repo PATH on a checkout of https://github.com/lamco-admin/lamboot. To check...` |
| error | fail | `Diagnostic artefact not found` | `no events in <path>` |
| error | fail | `Diagnostic artefact not found` | `--boot <boot>: the log holds only <value> boot(s)` |
| error | fail | `Diagnostic artefact not found` | `cannot read trust log <path>: <e>` |
| error | fail | `Diagnostic artefact not found` | `cannot read boot log <path>: <e>` |
| error | fail | `Diagnostic artefact not found` | `<out_path> already exists; name a new file with -o` |
| error | fail | `Diagnostic artefact not found` | `dump failed: <e>` |
| error | fail | `Diagnostic artefact not found` | `unknown level '<level>' (valid: DEBUG, INFO, WARN, ERROR)` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The command looked for the artefact and didn't find it. Error, and the message names what it was after and where it looked.

## What to do

```console
$ lamboot-inspect summary
```

## What the tool won't do for you

lamboot-inspect only reads the boot artefacts. It never changes the system.

## Related findings

- [`inspect.no_trust_log`](inspect.no_trust_log.md)
- [`inspect.artefact_unreadable`](inspect.artefact_unreadable.md)
