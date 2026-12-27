# toolkit.mixed_versions

<!-- finding-meta
{"id": "toolkit.mixed_versions", "kind": "finding", "title": "Tool versions are mixed", "tool": "lamboot-toolkit", "tools": ["lamboot-toolkit"], "category": "toolkit", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/toolkit.mixed_versions/", "needs_review": false}
-->

Some installed tools were built for a different toolkit version than the dispatcher. Mixed versions can disagree about flags and JSON.

## Facts

- Tool: `lamboot-toolkit`
- Category: `toolkit`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-toolkit`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Tool versions are mixed` | `These tools were built for another toolkit version than this dispatcher's <LAMBOOT_TOOLKIT_VERSION>: <mixed>.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

lamboot-toolkit asks each tool for its toolkit version and compares it with its own. Any difference is a warning that lists the tools.

## What to do

The tool's suggestion: `Update every tool from one package set.`

```console
$ lamboot-toolkit list
```

Update every tool from one package set.

## What the tool won't do for you

lamboot-toolkit only inspects and dispatches; it changes nothing itself.

## Related findings

- [`toolkit.verify.tool_missing`](toolkit.verify.tool_missing.md)
