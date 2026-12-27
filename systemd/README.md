# systemd units (host-side)

Userspace systemd units shipped with the toolkit. Host-side only: they belong
in lamboot-tools (the toolkit), not lamboot-core (per the federation split).

| Unit | Purpose |
|---|---|
| `lamboot-inspect.service` | Post-boot oneshot that runs `lamboot-inspect diagnose --quiet --severity warn` and writes the boot verdict to the journal. Read-only; never blocks boot. |

## lamboot-inspect.service

**What it does.** After the filesystems are up and `lamboot-mark-success.service`
has run, it reads LamBoot's trust log from the ESP and logs, under the
identifier `lamboot-inspect`, one fixed line and then the findings at warning
and above, one per row:

```
lamboot-inspect: verdict=warn events=25 verified_via=degraded_trust_sb_off kernel_sha256=63bd303c089e boot=3f2c9a1077aa
warning: trust.sb_off: Kernel was not cryptographically verified (Secure Boot off)
```

`verdict` is `ok`, `warn` or `fail`; `events` counts the last boot's trust
events; `verified_via` and `kernel_sha256` (12 hex digits) come from that boot's
image verification, `-` when there is none; `boot` is the first 12 hex digits of
the Linux boot id. Read it with `journalctl -u lamboot-inspect -b`. The line's
shape is part of the tool (`lamboot-inspect diagnose --quiet`), not of this
file, so a log shipper can match on `^lamboot-inspect: verdict=`.

**Read-only, and a no-op where it doesn't apply.** The unit runs as root with
only `CAP_DAC_READ_SEARCH`, `ProtectSystem=strict`, no network, no new
privileges and a system-call filter: `systemd-analyze security --offline=true`
scores it 0.9 SAFE. It writes nothing. It is skipped by `ConditionPathExists`
when `/usr/bin/lamboot-inspect` isn't installed (Debian main ships the toolkit
without the tool) and when none of the six trust-log paths exists (the log is
`/loader/boot-trust.log`, or `/EFI/LamBoot/reports/trust.log` on firmware where
LamBoot moves it, under `/boot/efi`, `/efi` or `/boot`), so a host that booted
GRUB and never ran LamBoot sees nothing. If the condition passes and the tool
still finds no log it exits 3, which the unit counts as success. Exit 2 (problems
found) is also a successful run: the unit's job is to log the verdict, not to fail.

**Enabled by the package.** The lamboot-tools packages install the unit and
enable it, because it costs a no-op on every host without LamBoot. To turn it
off:

```
sudo systemctl disable --now lamboot-inspect.service      # stop it running at boot
sudo systemctl mask lamboot-inspect.service               # keep a package upgrade from enabling it again
```

To enable it on a copy installed by hand (`make install` or a tarball), copy the
file to `/usr/lib/systemd/system/` and run `sudo systemctl enable
lamboot-inspect.service`.

**What a unit file can't prove.** Whether Python still runs under
`SystemCallFilter` and `MemoryDenyWriteExecute` is measured on a real boot, not
by `systemd-analyze`, which reads the unit and runs nothing.

## Sample units for a central report

`contrib/systemd/lamboot-diagnose-report.service` and `.timer` show how to send
the toolkit's diagnosis to a central place after every boot. They are samples,
not installed or enabled by any package: the toolkit sends nothing by itself.
The service appends one JSON document per line to
`/var/log/lamboot/diagnose.jsonl` and carries the upload as a commented
`curl` line the operator adds.
