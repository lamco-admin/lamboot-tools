# Kernel-update hooks for lamboot-uki-build

Each hook calls `lamboot-uki-build install --auto --kernel VERSION` after a kernel is
installed, or `lamboot-uki-build remove --auto --kernel VERSION` after one is removed.
The tool gets `--auto` and a closed standard input, so it never prompts or opens a
terminal. An encrypted key with no `passphrase` source is exit 7, logged, and the hook
still exits 0; the tool's exit 3 (nothing to do) is a success.
Every hook exits 0 whatever happens, so a failure here never breaks a kernel
package operation; the failure goes to `/var/log/lamboot-uki-hook.log` and a
one-line note on stderr.

| Family | Source here | Installed as |
|---|---|---|
| Debian, Ubuntu | `debian/postinst.d/zz-lamboot-uki`, `debian/postrm.d/zz-lamboot-uki` | `/etc/kernel/postinst.d/zz-lamboot-uki`, `/etc/kernel/postrm.d/zz-lamboot-uki` |
| Fedora and others with kernel-install | `kernel-install/91-lamboot-uki.install` | `/etc/kernel/install.d/91-lamboot-uki.install` |
| Arch | `pacman/zz-lamboot-uki.hook`, `pacman/lamboot-uki-pacman` | `/etc/pacman.d/hooks/zz-lamboot-uki.hook` (the script stays in the package's directory) |

The package ships these files under `/usr/share/lamboot-tools/kernel-hooks/`
and installs none of them. `sudo lamboot-uki-build install-hook` writes the
ones for this machine's family when someone asks for it.

The hooks sort after the tool that makes the initramfs (`zz-` after
initramfs-tools, `91-` after `50-dracut.install`, `zz-` after mkinitcpio's
`90-` hook), because `install` refuses a kernel whose initramfs it can't find.
Signing is configured in `/etc/lamboot/uki-build.conf` (`key`, `cert`,
`passphrase`, `keep`, `esp`), which hooks can read without a terminal.

dracut: `dracut --uefi` builds its own UKI and needs none of this. On a
dracut-based system that uses kernel-install, the plugin takes the initramfs
50-dracut.install made. With `KERNEL_INSTALL_LAYOUT=uki` kernel-install builds
the UKI itself and the plugin does nothing.
