# nvram.unavailable

<!-- finding-meta
{"id": "nvram.unavailable", "kind": "finding", "title": "NVRAM source unavailable", "tool": "lamboot-nvram", "tools": ["lamboot-nvram"], "category": "nvram", "severities": ["error"], "statuses": ["fail"], "remediation": "manual", "risks": [], "since": "0.9.1", "since_is_floor": false, "url": "https://lamco.ai/products/lamboot-tools/findings/nvram.unavailable/", "needs_review": false}
-->

lamboot-nvram can't read the NVRAM source, so it can't say anything about the boot entries. The message says why: efibootmgr isn't installed, efibootmgr failed because the system isn't EFI-booted, or an offline vars image can't be read.

## Facts

- Tool: `lamboot-nvram`
- Category: `nvram`
- Severities it can have: error
- Statuses it can have: fail
- Emitted from: `tools/lamboot_nvram/cli.py`
- Since: 0.9.1

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error | fail | `NVRAM source unavailable` | `<err>` |
| error | fail | `NVRAM source unavailable` | `<what> requires root; rerun with sudo` |
| error | fail | `NVRAM source unavailable` | `<value>` |
| error | fail | `NVRAM source unavailable` | `can't evaluate <value>: <value>` |
| error | fail | `NVRAM source unavailable` | `offline --efidisk clean --apply is not yet supported; inventory offline, then apply on the live system` |
| error | fail | `NVRAM source unavailable` | `<why>` |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The tool runs efibootmgr -v (or virt-fw-vars for an offline image) and reports any failure as this finding, with the reason and, for a missing program, the package that provides it for your distribution. The command stops with the prerequisite exit code, 7. The sbin directories are searched, so a normal user finds a program in /usr/sbin.

## What to do

The tool's suggestions, by case:

- `can't evaluate <value>: <value>.`
- `offline --efidisk clean --apply is not yet supported; inventory offline, then apply on the live system.`

```console
$ lamboot-nvram inventory --efidisk /path/to/OVMF_VARS.fd
```

Install the program the message names, or run it on an EFI-booted system, or point it at an image:

## What the tool won't do for you

lamboot-nvram clean removes nothing without `--apply`, and it takes a backup before it does.

## Related findings

- [`nvram.busy`](nvram.busy.md)
