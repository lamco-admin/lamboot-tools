# keys.status.pending_mok

<!-- finding-meta
{"id": "keys.status.pending_mok", "kind": "finding", "title": "MOK imports pending", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.status.pending_mok/", "needs_review": false}
-->

MOK imports are staged and not yet confirmed. They complete at the next boot.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `MOK imports pending` | `Reboot to complete enrollment via MokManager.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`status` lists pending requests with mokutil. Any is a warning.

## What to do

The tool's suggestion: `Reboot to process pending MOK imports.`

```console
$ sudo reboot
```

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`keys.mok_enroll.staged`](keys.mok_enroll.staged.md)
