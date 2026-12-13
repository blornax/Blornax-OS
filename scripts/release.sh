#!/usr/bin/env bash
# Stage, sign and (optionally) publish a BlornaxOS release from the newest
# GNOME and XFCE ISOs in out/.
#
#   scripts/release.sh v1.1.0            stage + sign, print what would be published
#   scripts/release.sh v1.1.0 --publish  ...and create the GitHub release
#
# Staging dir: ~/BlornaxOS-release/<version>/ with
#   blornaxos-gnome-amd64.iso(.sha256)  blornaxos-xfce-amd64.iso(.sha256)
#   SHA256SUMS  SHA256SUMS.asc
# Signing asks for the release key's passphrase (gpg's own prompt).
# Release notes: ~/BlornaxOS-release/<version>/RELEASE-NOTES.md if it exists.
set -euo pipefail

KEY="${RELEASE_KEY:-FABBCD7271A4A26149F826B9878D971D7CE9789A}"
REPO=blornax/Blornax-OS
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GH="${GH:-$(command -v gh || echo "${HOME}/.local/opt/gh-deb/root/usr/bin/gh")}"

VER="${1:-}"; PUBLISH=0
[[ "${2:-}" == --publish ]] && PUBLISH=1
[[ "${VER}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "usage: $0 vX.Y.Z [--publish]" >&2; exit 2; }

DEST="${HOME}/BlornaxOS-release/${VER}"
mkdir -p "${DEST}"
valid_sig() { gpg --status-fd 1 --verify "${DEST}/SHA256SUMS.asc" "${DEST}/SHA256SUMS" 2>/dev/null | grep -q "VALIDSIG ${KEY}"; }

# --publish on an already staged and signed release: do not copy or sign again.
if (( PUBLISH )) && [[ -f "${DEST}/SHA256SUMS.asc" ]] && valid_sig \
	&& (cd "${DEST}" && sha256sum --check --quiet SHA256SUMS); then
	echo "using the release already staged and signed in ${DEST}"
else

for de in gnome xfce; do
	iso="$(ls -t "${ROOT}"/out/i2p-live-"${de}"-*.iso 2>/dev/null | head -n1 || true)"
	[[ -n "${iso}" ]] || { echo "no ${de} ISO in out/; build it first" >&2; exit 1; }
	# The build writes a .sha256 next to each ISO: check it before copying.
	if [[ -f "${iso}.sha256" ]]; then
		(cd "$(dirname "${iso}")" && sha256sum --check --quiet "$(basename "${iso}").sha256") \
			|| { echo "${iso} does not match its .sha256" >&2; exit 1; }
	fi
	echo "${de}: $(basename "${iso}")  ($(date -r "${iso}" '+%Y-%m-%d %H:%M'))"
	cp --reflink=auto "${iso}" "${DEST}/blornaxos-${de}-amd64.iso"
done

cd "${DEST}"
sha256sum blornaxos-gnome-amd64.iso blornaxos-xfce-amd64.iso > SHA256SUMS
for f in blornaxos-gnome-amd64.iso blornaxos-xfce-amd64.iso; do grep " ${f}\$" SHA256SUMS > "${f}.sha256"; done
rm -f SHA256SUMS.asc
gpg --local-user "${KEY}" --armor --detach-sign SHA256SUMS
valid_sig || { echo "signature check failed" >&2; exit 1; }
echo "signed: SHA256SUMS.asc (key ${KEY})"
cat SHA256SUMS
fi
cd "${DEST}"

FILES=(blornaxos-gnome-amd64.iso blornaxos-gnome-amd64.iso.sha256
       blornaxos-xfce-amd64.iso blornaxos-xfce-amd64.iso.sha256 SHA256SUMS SHA256SUMS.asc)
NOTES=()
[[ -f RELEASE-NOTES.md ]] && NOTES=(--notes-file RELEASE-NOTES.md) || NOTES=(--notes "BlornaxOS ${VER}")

if (( PUBLISH )); then
	"${GH}" release create "${VER}" -R "${REPO}" --title "BlornaxOS ${VER}" "${NOTES[@]}" "${FILES[@]}"
else
	echo
	echo "Staged in ${DEST}. To publish:"
	echo "  $0 ${VER} --publish"
fi
