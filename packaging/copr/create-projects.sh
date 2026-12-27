#!/bin/bash
# create-projects.sh: print the commands that would create the Copr projects
# and build the first source RPMs. It only prints. Nothing here runs copr-cli,
# contacts Copr or reads a token: Copr is on standby, and each step it lists
# (creating a project, the first build, a webhook) needs the maintainer's
# approval when it happens.
#
#   packaging/copr/create-projects.sh [--srpm-dir DIR]
#
# The chroots come from the project files beside it. The source RPMs are the
# ones packaging/copr/make-srpms.sh writes (default: build/srpm).
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
srpm_dir="build/srpm"
if [[ "${1:-}" == "--srpm-dir" ]]; then srpm_dir="${2:?--srpm-dir needs a directory}"; shift 2; fi
[[ $# -eq 0 ]] || { echo "usage: $0 [--srpm-dir DIR]" >&2; exit 1; }

echo "# Copr is on standby. These commands are printed, not run."
echo "# Activate the lamco group at https://copr.fedorainfracloud.org/groups/ first."
echo
for yml in "$here"/lamboot-tools.yml "$here"/lamboot-migrate.yml; do
    project=$(awk -F'"' '/^project:/ { print $2 }' "$yml")
    package=$(awk '/^package:/ { print $2 }' "$yml")
    chroots=$(awk '/^chroots:/ { on = 1; next } on && /^  - / { printf " --chroot %s", $2; next } on { on = 0 }' "$yml")
    echo "copr-cli create${chroots} ${project}"
    echo "copr-cli build ${project} ${srpm_dir}/${package}-VERSION-1.src.rpm"
    echo
done
echo "# Enabling the tag-triggered rebuild (.copr/Makefile plus a webhook) is a later, separate step."
