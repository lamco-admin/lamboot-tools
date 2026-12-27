#!/bin/bash
# make-srpms.sh TARBALL [STANDALONE_TARBALL] [OUTPUT_DIR]: build the source RPMs
# for Copr (and OBS) locally from the signed release tarballs.
#
# It runs rpmbuild -bs, which never runs %build or %install and contacts
# nothing. The first tarball is lamboot-tools-X.Y.Z.tar.gz; the second, when
# given, is lamboot-migrate-M.m.p.tar.gz from build-standalone-migrate.sh. The
# SRPMs land in OUTPUT_DIR (default build/srpm).
set -uo pipefail

repo="$(cd "$(dirname "$0")/../.." && pwd)"
tools_tgz="${1:?usage: $0 TARBALL [STANDALONE_TARBALL] [OUTPUT_DIR]}"
migrate_tgz=""
out="${3:-$repo/build/srpm}"
if [[ $# -ge 2 ]]; then migrate_tgz="$2"; fi
[[ -f "$tools_tgz" ]] || { echo "not found: $tools_tgz" >&2; exit 1; }
command -v rpmbuild >/dev/null 2>&1 || { echo "rpmbuild is not installed" >&2; exit 1; }

top=$(mktemp -d) || exit 1
trap 'rm -rf "$top"' EXIT
mkdir -p "$top/SOURCES" "$out"
cp "$tools_tgz" "$top/SOURCES/"
rpmbuild -bs --define "_topdir $top" "$repo/packaging/rpm/lamboot-tools.spec" || exit 1
if [[ -n "$migrate_tgz" ]]; then
    cp "$migrate_tgz" "$top/SOURCES/"
    rpmbuild -bs --define "_topdir $top" "$repo/packaging/rpm/lamboot-migrate-standalone.spec" || exit 1
fi
cp "$top"/SRPMS/*.src.rpm "$out/"
ls "$out"
