# migrate.to_uki.no_hook

<!-- finding-meta
{"id": "migrate.to_uki.no_hook", "kind": "finding", "title": "Kernel updates may not reach the image", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "category": "to_uki", "severities": ["warning"], "statuses": ["warn"], "remediation": "command", "risks": [], "since": "0.10.0", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.to_uki.no_hook/", "needs_review": false}
-->

The image is on the ESP, but kernel updates may not reach it, so it keeps starting the kernel it was built for.

## Facts

- Tool: `lamboot-migrate`
- Category: `to_uki`
- Severities it can have: warning
- Statuses it can have: warn
- Emitted from: `tools/lamboot-migrate`
- Since: 0.10.0

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| warning | warn | `Kernel updates may not reach the image` | `<TO_UKI_HOOK_WHY>. After each kernel update, run: <value>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

No hook is written when lamboot-uki-build install-hook can't set one up for this system, when the signing key is encrypted and no file: source holds its passphrase, when kernel-install is set to build images itself, or when a different file sits where the hook goes. The run exits 2.

## What to do

The tool's suggestion: `Bring the image up to date after each kernel update.`

```console
$ sudo lamboot-migrate to-uki --kernel NEW-VERSION
```

After each kernel update, bring the image up to date with the command the finding names:

## What the tool won't do for you

lamboot-migrate asks before each destructive step. `--yes` answers the confirmation of the operation you named, and the words `restore-running-disk` and `remove-grub` need typing whatever flags you give. `--dry-run` prints the plan and changes nothing.

## Related findings

- [`migrate.to_uki.hook`](migrate.to_uki.hook.md)
