# Homebrew formula for lamboot-tools on Linux (Linuxbrew), staged for a tap.
#
# The tap repository (lamco-admin/homebrew-tap) does not exist yet. Creating it,
# and publishing this file in it, is a public action that needs the
# maintainer's approval at the time. Nothing here contacts GitHub or Homebrew.
#
# It installs the signed release tarball with the same `make install` every
# other channel runs. The sha256 is the release tarball's checksum, filled in by
# the publish step once the tarball is signed (a zero hash can't match, so a
# formula that skipped that step fails to install instead of installing
# something unchecked).
class LambootTools < Formula
  desc "Linux UEFI boot toolkit: diagnose, repair, migrate"
  homepage "https://lamco.ai/products/lamboot-tools/"
  url "https://github.com/lamco-admin/lamboot-tools/releases/download/v0.10.0/lamboot-tools-0.10.0.tar.gz"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"
  license any_of: ["MIT", "Apache-2.0"]

  depends_on :linux
  depends_on "bash"
  depends_on "python@3"

  def install
    arch = Hardware::CPU.arm? ? "aarch64" : "x86_64"
    # HOMEBREW_PREFIX is the install prefix, so the tools find their library
    # under it with no environment variable. Units are left to the operator:
    # a Homebrew prefix isn't a systemd unit directory.
    system "make", "install", "PREFIX=#{prefix}", "VENDOR_ARCH=#{arch}", "ENABLE_UNITS=0"
  end

  def caveats
    <<~EOS
      The tools that change a system (lamboot-repair, lamboot-migrate, lamboot-esp)
      need root and the system's own efibootmgr, dosfstools and gdisk, which Homebrew
      doesn't provide. Install those with the distribution's package manager.
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/lamboot-toolkit --version")
    assert_match "lamboot-diagnose", shell_output("#{bin}/lamboot-toolkit list")
  end
end
