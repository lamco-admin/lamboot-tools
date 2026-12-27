# ukibuild.measure.disagree

<!-- finding-meta
{"id": "ukibuild.measure.disagree", "kind": "finding", "title": "systemd-measure and this tool predict different PCR 11 values", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["warning"], "statuses": ["warn"], "remediation": "manual", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.measure.disagree/", "needs_review": false}
-->

systemd-measure and this tool's own computation predict different PCR 11 values for the same image.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `systemd-measure and this tool predict different PCR 11 values` | `The value from systemd-measure is the one reported. Check the section list of the stub's systemd release.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

Both were run on the sections of the image. The systemd-measure value is the one reported.

## What to do

Check which systemd release the stub in the image comes from; its list of measured sections may differ.

## What the tool won't do for you

lamboot-uki-build writes only the file you name and never changes the running system.

## Related findings

- [`ukibuild.measure.predicted`](ukibuild.measure.predicted.md)
