#!/usr/bin/env bash
# Parametric ISO builder: one ISO per desktop environment.
#
#   ./build.sh --desktop xfce|gnome [--config-only] [--clean]
#   DESKTOP=gnome ./build.sh
#
# Each desktop is built in its own tree (build/<desktop>/) so chroots and
# package caches never mix and desktops can be rebuilt independently.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUPPORTED=(xfce gnome)

DESKTOP="${DESKTOP:-xfce}"
CONFIG_ONLY=0
CLEAN=0

usage() {
	cat <<EOF
Usage: $0 [--desktop xfce|gnome] [--config-only] [--clean]

  -d, --desktop DE   Desktop environment to build (default: \$DESKTOP or xfce)
      --config-only  Stage the build tree and run 'lb config' only (no root needed)
      --clean        Run 'lb clean' in the desktop's build tree first (keeps cache/)
  -h, --help         Show this help

Output: out/i2p-live-<desktop>-<YYYYMMDD>.iso (+ .sha256)
EOF
}

die() { echo "error: $*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
	case "$1" in
		-d|--desktop) [[ $# -ge 2 ]] || die "$1 needs an argument"; DESKTOP="$2"; shift 2 ;;
		--desktop=*)  DESKTOP="${1#*=}"; shift ;;
		--config-only) CONFIG_ONLY=1; shift ;;
		--clean)      CLEAN=1; shift ;;
		-h|--help)    usage; exit 0 ;;
		*)            usage >&2; die "unknown argument: $1" ;;
	esac
done

[[ " ${SUPPORTED[*]} " == *" ${DESKTOP} "* ]] \
	|| die "unsupported desktop '${DESKTOP}' (choose: ${SUPPORTED[*]})"
[[ -f "${ROOT}/desktops/${DESKTOP}.list.chroot" ]] \
	|| die "missing desktops/${DESKTOP}.list.chroot"
command -v lb >/dev/null || die "live-build not installed (apt install live-build)"
if [[ ${CONFIG_ONLY} -eq 0 && ${EUID} -ne 0 ]]; then
	die "lb build must run as root (try: sudo DESKTOP=${DESKTOP} $0)"
fi

BUILD_DIR="${ROOT}/build/${DESKTOP}"
mkdir -p "${BUILD_DIR}" "${ROOT}/out"

# Refresh the source config in the build tree; leave chroot/ and cache/ alone.
for d in auto config desktops; do
	rm -rf "${BUILD_DIR:?}/${d}"
	cp -a "${ROOT}/${d}" "${BUILD_DIR}/${d}"
done
# Boot menu background. live-build only picks a custom splash up from
# config/bootloaders/splash.svg; it is kept in branding/ with its generator.
mkdir -p "${BUILD_DIR}/config/bootloaders"
cp "${ROOT}/branding/splash.svg" "${BUILD_DIR}/config/bootloaders/splash.svg"
# Debconf answers (firmware licences). config/preseed/ in the repo may be a
# root-owned leftover of an old `lb config`, so they live in preseed/.
mkdir -p "${BUILD_DIR}/config/preseed"
cp "${ROOT}"/preseed/*.cfg.chroot "${BUILD_DIR}/config/preseed/"

cd "${BUILD_DIR}"
export DESKTOP

# live-build marks each finished stage in .build/ and skips it next time
# ("Skipping chroot_includes_after_packages, already done"). Copying a new
# config/ above does not reset those marks, so an existing chroot would keep
# its OLD includes and hooks (e.g. no /var/lib/i2pd/hosts.txt). Fingerprint
# the source tree and force a clean chroot whenever it changed. `lb clean`
# keeps cache/, so packages are not downloaded again.
FP_FILE="${BUILD_DIR}/.i2plive-source.sha256"
FP="$(cd "${ROOT}" && tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
	-cf - auto config desktops branding preseed build.sh | sha256sum | cut -d' ' -f1)"
if [[ ${CLEAN} -eq 0 && ${CONFIG_ONLY} -eq 0 && -d .build && "$(cat "${FP_FILE}" 2>/dev/null)" != "${FP}" ]]; then
	echo "build.sh: source config changed since the last build of ${DESKTOP}; cleaning the stale chroot."
	CLEAN=1
fi
if [[ ${CLEAN} -eq 1 ]]; then
	lb clean
	rm -f "${FP_FILE}"
fi
lb config

if [[ ${CONFIG_ONLY} -eq 1 ]]; then
	echo "Configured ${DESKTOP} build tree at ${BUILD_DIR} (lb build not run)."
	exit 0
fi

lb build

# lb build can exit 0 although a stage failed (e.g. a hook exited non-zero:
# "E: config/hooks/... failed"). Report that error instead of tripping over
# the checks below with a misleading message.
if [[ ! -f .build/chroot_hooks ]] || grep -q '^E: ' build.log 2>/dev/null; then
	echo "error: lb build failed. Last messages from ${BUILD_DIR}/build.log:" >&2
	grep -B3 -m1 '^E: ' build.log >&2 2>/dev/null || tail -n 15 build.log >&2
	exit 1
fi

# Belt and braces: the image must carry the address book seed and must not
# carry the package's subscriptions.txt (it overrides i2pd.conf).
[[ -f chroot/var/lib/i2pd/hosts.txt ]] || die "chroot lacks /var/lib/i2pd/hosts.txt (stale chroot? rerun with --clean)"
[[ ! -e chroot/var/lib/i2pd/subscriptions.txt && ! -L chroot/var/lib/i2pd/subscriptions.txt ]] \
	|| die "chroot still has /var/lib/i2pd/subscriptions.txt (hook 0200 did not run? rerun with --clean)"
echo "${FP}" > "${FP_FILE}"

ISO_SRC="$(ls -1 live-image-*.hybrid.iso 2>/dev/null | head -n1)"
[[ -n "${ISO_SRC}" ]] || die "build finished but no ISO found in ${BUILD_DIR}"
ISO_DST="${ROOT}/out/i2p-live-${DESKTOP}-$(date +%Y%m%d).iso"
mv -f "${ISO_SRC}" "${ISO_DST}"
(cd "${ROOT}/out" && sha256sum "$(basename "${ISO_DST}")" > "$(basename "${ISO_DST}").sha256")
echo "Built ${ISO_DST}"
