#!/usr/bin/env bash
# Measure what the guest's RAM still holds after a BlornaxOS shutdown.
#
# The guest's RAM is backed by a file on the host (memory-backend-file,
# share=on), so when the guest powers off and QEMU exits, the file holds the
# last state of its memory. The tester types a unique marker into the guest
# during the session; after shutdown this script counts how often the marker
# is still in that file.
#
#   scripts/ram-wipe-test.sh --group A|B|C [--iso FILE] [--mem MiB] [--csv FILE]
#
# Groups (kernel command line added to the normal one):
#   A  control: no wipe at all       i2plive.memwipe=off init_on_free=0 init_on_alloc=0
#   B  kernel zeroing only           i2plive.memwipe=off
#   C  full wipe (the normal system) (nothing added)
#   D  like C, but the USB stick is pulled instead of a normal shutdown
#      (the ISO is attached as a removable USB disk; press Enter in this
#      terminal to pull it)
#
# One run per call; each run appends one line to the CSV file.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GROUP=""
ISO=""
MEM=3072
CSV="${ROOT}/docs/ram-wipe-results.csv"
WORK="${HOME}/.cache/blornaxos-ramtest"

die() { echo "ram-wipe-test: error: $*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
	case "$1" in
		-g|--group) GROUP="${2:-}"; shift 2 ;;
		-i|--iso)   ISO="${2:-}"; shift 2 ;;
		-m|--mem)   MEM="${2:-}"; shift 2 ;;
		--csv)      CSV="${2:-}"; shift 2 ;;
		-h|--help)  sed -n '2,18p' "$0"; exit 0 ;;
		*) die "unknown argument: $1" ;;
	esac
done

case "${GROUP}" in
	A) EXTRA_CMDLINE="i2plive.memwipe=off init_on_free=0 init_on_alloc=0" ;;
	B) EXTRA_CMDLINE="i2plive.memwipe=off" ;;
	C|D) EXTRA_CMDLINE="" ;;
	*) die "--group must be A, B, C or D" ;;
esac
[[ "${MEM}" =~ ^[0-9]+$ ]] || die "--mem must be a number of MiB"
if [[ -z "${ISO}" ]]; then
	ISO="$(ls -1 "${ROOT}"/out/i2p-live-gnome-*.iso 2>/dev/null | sort | tail -n1 || true)"
fi
[[ -r "${ISO}" ]] || die "ISO not found or not readable: ${ISO:-none}"
command -v osirrox >/dev/null || die "osirrox not found (apt install xorriso)"

# --- kernel, initrd and command line from the ISO ----------------------------
mkdir -p "${WORK}"
KDIR="${WORK}/$(basename "${ISO}" .iso)"
if [[ ! -s "${KDIR}/vmlinuz" ]]; then
	mkdir -p "${KDIR}"
	osirrox -indev "${ISO}" -extract /live/vmlinuz "${KDIR}/vmlinuz" \
		-extract /live/initrd.img "${KDIR}/initrd.img" \
		-extract /isolinux/live.cfg "${KDIR}/live.cfg" >/dev/null 2>&1
	chmod u+rw "${KDIR}"/*
fi
# First "append" line of the ISO's own boot menu: the normal live entry.
BASE_CMDLINE="$(awk '$1 == "append" { $1 = ""; sub(/^ /, ""); print; exit }' "${KDIR}/live.cfg")"
[[ "${BASE_CMDLINE}" == *boot=live* ]] || die "could not read the boot command line from the ISO"
CMDLINE="${BASE_CMDLINE}${EXTRA_CMDLINE:+ ${EXTRA_CMDLINE}}"

# --- marker ------------------------------------------------------------------
# Random each run, so a marker can only be found where this session put it.
MARK="IZ$(od -An -N5 -tx1 /dev/urandom | tr -d ' \n')"
RAMFILE="${WORK}/guest-ram.img"
rm -f "${RAMFILE}"

cat <<EOF

=== Group ${GROUP} ===  ISO: $(basename "${ISO}")
Kernel command line additions: ${EXTRA_CMDLINE:-none}

Your marker for this run:   ${MARK}

In the guest, once the desktop is up:
  1. Open Text Editor (GNOME) or Mousepad (XFCE), type the marker, save the file in the home folder,
     and leave the window open.
  2. Open the I2P Browser and type the marker into the address bar
     (press Enter; the page does not need to load).
  3. Open a terminal and type:  echo ${MARK}
EOF
if [[ "${GROUP}" == D ]]; then
	cat <<EOF
  4. Do NOT shut down. In the dialog on your desktop, type the marker and
     click OK: that pulls the USB stick (no dialog: press Enter here).

QEMU closes by itself when the guest has powered off (normally within ~40 s).
EOF
else
	cat <<EOF
  4. Shut down from the system menu (normal shutdown).

QEMU closes by itself when the guest has powered off.
EOF
fi
read -rp "Press Enter to start the guest... " _

QEMU_RC=0
PULL_S=""
QARGS=(--iso "${ISO}" --mem "${MEM}")
QEXTRA=(-kernel "${KDIR}/vmlinuz" -initrd "${KDIR}/initrd.img" -append "${CMDLINE}"
	-object "memory-backend-file,id=ram0,size=${MEM}M,mem-path=${RAMFILE},share=on"
	-machine memory-backend=ram0)
if [[ "${GROUP}" == D ]]; then
	MON="${WORK}/monitor.sock"
	rm -f "${MON}"
	"${ROOT}/scripts/run-qemu.sh" "${QARGS[@]}" --usb -- "${QEXTRA[@]}" \
		-monitor "unix:${MON},server=on,wait=off" &
	QPID=$!
	echo
	# A dialog on the host desktop: easier to find than this terminal while the
	# guest window has the focus. Without zenity, fall back to the terminal.
	if command -v zenity >/dev/null && [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
		# The tester must type the marker: a stray Enter (e.g. at the guest's
		# boot prompt) can never pull the stick by accident.
		echo "A dialog \"Pull the USB stick\" is open on your desktop."
		while :; do
			ans="$(zenity --entry --title "BlornaxOS RAM test (group D)" \
				--text "First type the marker in the guest (editor, browser, console).\n\nThen type the marker here and click OK to pull the USB stick:" \
				2>/dev/null || true)"
			[[ "${ans// /}" == "${MARK}" ]] && break
			sleep 1
		done
	else
		read -rp "When the marker is typed in all three places, press Enter to PULL THE USB STICK... " _ < /dev/tty
	fi
	python3 -I -c 'import socket,sys,time
s=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(0.3)
s.sendall(b"device_del stick\n"); time.sleep(0.5); s.close()' "${MON}" \
		|| echo "ram-wipe-test: warning: could not reach the QEMU monitor" >&2
	T0=${SECONDS}
	echo "USB stick pulled; waiting for the guest to power off..."
	wait "${QPID}" || QEMU_RC=$?
	PULL_S=$(( SECONDS - T0 ))
	echo "Guest powered off ${PULL_S} s after the pull."
	rm -f "${MON}"
else
	"${ROOT}/scripts/run-qemu.sh" "${QARGS[@]}" -- "${QEXTRA[@]}" || QEMU_RC=$?
fi
(( QEMU_RC == 0 )) || echo "ram-wipe-test: warning: QEMU exited with status ${QEMU_RC}; was the window closed instead of a normal shutdown?" >&2

[[ -s "${RAMFILE}" ]] || die "no RAM file was written"

# --- count ---------------------------------------------------------------------
# Firefox keeps many strings as UTF-16, so count both encodings.
# grep exits 1 when it finds nothing; with pipefail that must not end the script.
N8="$( { grep -a -o -F "${MARK}" "${RAMFILE}" || true; } | wc -l)"
N16="$( { LC_ALL=C grep -a -o -P "$(printf '%s' "${MARK}" | sed 's/./&\\x00/g')" "${RAMFILE}" || true; } | wc -l)"
rm -f "${RAMFILE}"

[[ -f "${CSV}" ]] || echo "date,group,iso,marker,utf8_count,utf16_count,qemu_status,pull_to_off_s" > "${CSV}"
echo "$(date -Iseconds),${GROUP},$(basename "${ISO}"),${MARK},${N8},${N16},${QEMU_RC},${PULL_S}" >> "${CSV}"

echo
echo "Marker ${MARK}: found ${N8} times (UTF-8) and ${N16} times (UTF-16)."
echo "Saved to ${CSV}"
