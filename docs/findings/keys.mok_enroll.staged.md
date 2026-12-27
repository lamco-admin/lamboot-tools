# keys.mok_enroll.staged

<!-- finding-meta
{"id": "keys.mok_enroll.staged", "kind": "finding", "title": "MOK enrollment staged for <OPT_INPUT>", "tool": "lamboot-signing-keys", "tools": ["lamboot-signing-keys"], "category": "signing_keys", "severities": ["info"], "statuses": ["pass"], "remediation": "command", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/keys.mok_enroll.staged/", "needs_review": false}
-->

A MOK enrollment is staged. It completes at the next boot in MokManager.

## Facts

- Tool: `lamboot-signing-keys`
- Category: `signing_keys`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-signing-keys`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `MOK enrollment staged for <OPT_INPUT>` | `Reboot to complete via MokManager UI.` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`mok-enroll` ran mokutil --import. Info. You confirm the enrollment on the console during the reboot.

## What to do

The tool's suggestion: `Reboot to complete enrollment.`

```console
$ sudo reboot
```

## What the tool won't do for you

The tool only stages the enrollment. It never enrolls a key into firmware by itself, and you confirm it at the next boot.

## Related findings

- [`keys.status.pending_mok`](keys.status.pending_mok.md)
