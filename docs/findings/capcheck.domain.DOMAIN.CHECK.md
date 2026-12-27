# capcheck.domain.DOMAIN.CHECK

<!-- finding-meta
{"id": "capcheck.domain.DOMAIN.CHECK", "kind": "family", "title": "(the check's own text)", "tool": "lamboot-doctor", "tools": ["lamboot-doctor"], "category": "capcheck/DOMAIN", "severities": ["error", "warning", "info"], "statuses": ["fail", "warn"], "remediation": "manual", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/capcheck.domain.DOMAIN.CHECK/", "needs_review": false, "pattern": "capcheck.domain.<domain>.<check>", "placeholder": "DOMAIN.CHECK", "instances": 37}
-->

This page covers a family of ids. In `capcheck.domain.DOMAIN.CHECK`, `DOMAIN.CHECK` is the capcheck domain, a dot, then the check's name without its domain prefix.

Values the code knows today: `firmware-id.smbios-type-0`, `firmware-id.smbios-type-1`, `firmware-id.smbios-consistency`, `uefi-runtime.system-table`, `uefi-runtime.variable-count`, `uefi-runtime.nvram-round-trip`, `secure-boot.state`, `secure-boot.pk-present`, `secure-boot.kek-present`, `secure-boot.db-present`, `secure-boot.dbx-present`, `secure-boot.cert-chain`, `secure-boot.sbat-in-efi-binaries`, `shim-mok.mok-list-rt`, `shim-mok.mok-list-x-rt`, `shim-mok.mok-list-trusted-rt`, `shim-mok.sbat-level-rt`, `shim-mok.shim-version`, `shim-mok.mok-db-consistency`, `tpm.presence`, `boot-mode.firmware-type`, `boot-mode.boot-current`, `boot-mode.boot-entries`, `boot-mode.bls-entries-parseable`, `boot-mode.kernel-cmdline-drift`, `storage-boot.esp-location`, `storage-boot.disks`, `acpi.table-list`, `acpi.checksums`, `acpi.iommu-groups`, `cpu-platform.identity`, `cpu-platform.security-features`, `cpu-platform.microcode-age`, `network-boot.devices`, `network-boot.capability`, `hypervisor.identity`, `dmi-quirks.match`.

A check in the bundled firmware audit (lamboot-capcheck) failed, warned or errored. The doctor brings these into its plan. In lamboot-capcheck 0.1.8 the domains and checks are: firmware-id (smbios-type-0, smbios-type-1, smbios-consistency); uefi-runtime (system-table, variable-count, nvram-round-trip); secure-boot (state, pk-present, kek-present, db-present, dbx-present, cert-chain, sbat-in-efi-binaries); shim-mok (mok-list-rt, mok-list-x-rt, mok-list-trusted-rt, sbat-level-rt, shim-version, mok-db-consistency); tpm (presence); boot-mode (firmware-type, boot-current, boot-entries, bls-entries-parseable, kernel-cmdline-drift); storage-boot (esp-location, disks); acpi (table-list, checksums, iommu-groups); cpu-platform (identity, security-features, microcode-age); network-boot (devices, capability); hypervisor (identity); dmi-quirks (match).

## Facts

- Tool: `lamboot-doctor`
- Category: `capcheck/DOMAIN`
- Severities it can have: error, warning, info
- Statuses it can have: fail, warn
- Emitted from: `lib/lamboot-capcheck-bridge.sh`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| error/warning/info | fail/warn | `(the check's own text)` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

The doctor runs lamboot-capcheck audit as JSON and reads each check. A check that fails or errors becomes an error finding, a warn becomes a warning, and passes are left out. The id is `capcheck.domain.<domain>.<check>`, where the check name has its domain prefix removed. The command in the remediation is the first run_command action capcheck lists for the check, and nothing hands it to a shell. The bridge builds its ids from capcheck's output, so the list of checks above is what version 0.1.7 reports, read from a run of the bundled binary on a Fedora guest, and a newer capcheck can add checks. There are no pages for single checks; this page stands for all of them.

## What to do

```console
$ lamboot-doctor check --no-repair --no-clean
```

## What the tool won't do for you

lamboot-doctor never applies a critical fix on its own. A critical step always needs a typed confirmation, even with `--yes` or `--auto`, and a warning-level step is never applied without you choosing it.

## Related findings

- [`capcheck.quirk.QUIRK`](capcheck.quirk.QUIRK.md)
- [`doctor.capcheck.skipped`](doctor.capcheck.skipped.md)
