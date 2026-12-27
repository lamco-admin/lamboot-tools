#!/bin/bash
# make-ppa-source.sh TARBALL SERIES [OUTPUT_DIR]: build the unsigned Ubuntu PPA
# source package for SERIES (noble, plucky, ...) from the signed release
# tarball. Local only: no signing, no upload, no network.
set -uo pipefail

repo="$(cd "$(dirname "$0")/../.." && pwd)"
tarball="${1:?usage: $0 TARBALL SERIES [OUTPUT_DIR]}"
series="${2:?usage: $0 TARBALL SERIES [OUTPUT_DIR]}"
out="${3:-$repo/build/ppa}"
[[ -f "$tarball" ]] || { echo "not found: $tarball" >&2; exit 1; }
[[ "$series" =~ ^[a-z]+$ ]] || { echo "series must be a release name like noble" >&2; exit 1; }
command -v dpkg-buildpackage >/dev/null 2>&1 || { echo "dpkg-buildpackage is not installed" >&2; exit 1; }

version=$(basename "$tarball" | sed -E 's/^lamboot-tools-(.*)\.tar\.gz$/\1/')
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "the tarball must be lamboot-tools-X.Y.Z.tar.gz" >&2; exit 1; }
ppa_version="${version}+ds-1~ppa1~${series}1"

work=$(mktemp -d) || exit 1
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/src" "$out"
tar -xzf "$tarball" -C "$work/src"
tree="$work/src/lamboot-tools-$version"

# The same exclusions debian/copyright lists for the Debian repack.
while read -r path; do
    [[ -n "$path" ]] && rm -rf "${tree:?}/$path"
done < <(awk '/^Files-Excluded:/ { on = 1; next } on && /^ / { print $1; next } on { exit }' "$repo/packaging/debian-main/debian/copyright")

orig="lamboot-tools_${version}+ds.orig.tar.xz"
# The orig tarball sits beside the tree, as dpkg-source wants it; the release
# tarball already carries packaging/lib-files.txt.
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 -C "$work/src" -cf - "lamboot-tools-$version" | xz -9 > "$work/src/$orig"

cp -r "$repo/packaging/debian-main/debian" "$tree/debian"
cat > "$tree/debian/changelog.new" <<CHANGELOG
lamboot-tools (${ppa_version}) ${series}; urgency=medium

  * Build for the Ubuntu ${series} PPA.

 -- Lamco Development LLC <office@lamco.io>  $(date -R -d "@${SOURCE_DATE_EPOCH:-$(date +%s)}")

CHANGELOG
cat "$tree/debian/changelog" >> "$tree/debian/changelog.new"
mv "$tree/debian/changelog.new" "$tree/debian/changelog"

(cd "$tree" && dpkg-buildpackage -S -us -uc -d -nc) || exit 1
cp "$work"/src/lamboot-tools_"${ppa_version}"* "$work/src/$orig" "$out/" 2>/dev/null
cat <<NEXT

Source package for ${series} in ${out}:
  $(ls "$out" | tr '\n' ' ')

Next, each needing the maintainer's approval when it happens:
  debsign -k KEYID ${out}/lamboot-tools_${ppa_version}_source.changes
  dput ppa:PPA_NAME ${out}/lamboot-tools_${ppa_version}_source.changes
NEXT
