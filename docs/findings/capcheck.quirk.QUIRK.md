# capcheck.quirk.QUIRK

<!-- finding-meta
{"id": "capcheck.quirk.QUIRK", "kind": "family", "title": "(the check's own text)", "tool": "lamboot-doctor", "tools": ["lamboot-doctor"], "category": "capcheck/quirk", "severities": ["critical", "error", "warning", "info"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/capcheck.quirk.QUIRK/", "needs_review": false, "pattern": "capcheck.quirk.<quirk-id>", "placeholder": "QUIRK", "instances": 0}
-->

This page covers a family of ids. In `capcheck.quirk.QUIRK`, `QUIRK` is the id of a matched entry in capcheck's quirks database.

The bundled firmware audit matched a known quirk of this hardware or hypervisor in its quirks database. A quirk is a documented behavior that can affect booting, with a severity.

## Facts

- Tool: `lamboot-doctor`
- Category: `capcheck/quirk`
- Severities it can have: critical, error, warning, info
- Statuses it can have: warn
- Emitted from: `lib/lamboot-capcheck-bridge.sh`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| critical/error/warning/info | warn | `(the check's own text)` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The doctor reads the matched quirks from lamboot-capcheck's JSON. The quirk's own severity maps to ours: critical stays critical, major or high is an error, minor is a warning, and anything else is info. The doc_url of a quirk comes from capcheck's database, not from this toolkit. The quirks database belongs to lamboot-capcheck, so which quirk ids exist, and the page each links to, are decided in that project.

## What to do

```console
$ lamboot-capcheck quirks --list
```

## What the tool won't do for you

lamboot-doctor never applies a critical fix on its own. A critical step always needs a typed confirmation, even with `--yes` or `--auto`, and a warning-level step is never applied without you choosing it.

## Related findings

- [`capcheck.domain.DOMAIN.CHECK`](capcheck.domain.DOMAIN.CHECK.md)
- [`migrate.capcheck.critical_quirks`](migrate.capcheck.critical_quirks.md)
