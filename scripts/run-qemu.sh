#!/usr/bin/env bash
# Boot a built I2P Live ISO in QEMU with a chosen network backend, so I2P
# reachability (NAT type, tunnel build success rate) can be compared
# between backends on the same image.
#
#   scripts/run-qemu.sh [--net user|passt|tap] [--iso FILE | --desktop xfce|gnome] ...
#
# Network backends (what the guest's i2pd will see):
#   user   QEMU slirp. Symmetric NAT: every UDP flow gets its own host port, and
#          idle UDP mappings expire after ~4 minutes. Expect "Firewalled -
#          Symmetric NAT" and low tunnel success. Needs nothing on the host.
#   passt  passt(1) user-mode stack: unprivileged like slirp, but it keeps the
#          guest's source ports where it can, so the NAT behaves much less like
#          a symmetric one. Needs the passt package.
#   tap    An existing tap device (bridged or routed by the host, e.g. onto a
#          libvirt bridge). The guest sits behind the host's own NAT/router like
#          a physical machine. The device must already exist and belong to you
#          (see the error message for setup commands); this script never runs
#          anything as root.
# Inside the guest the nftables kill switch is unchanged in every mode.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

NET=user
ISO=""
DESKTOP="${DESKTOP:-xfce}"
MEM=4096
CPUS=2
TAP_IF=tap0
UEFI=0
DISPLAY_BE=gtk
VGA=std
PASST_TIMEOUT=10
RES=1280x800
VERIFY=0
USB=0
DRY_RUN=0
EXTRA=()

usage() {
	cat <<EOF
Usage: $0 [options] [-- extra qemu args]

  -n, --net user|passt|tap  Network backend (default: user)
  -i, --iso FILE            ISO to boot (default: newest out/i2p-live-<desktop>-*.iso)
  -d, --desktop DE          Pick the newest ISO of this desktop (default: \$DESKTOP or xfce)
  -m, --mem MiB             Guest RAM (default: ${MEM}; the live system and i2pd live in RAM)
  -c, --cpus N              vCPUs (default: ${CPUS})
      --tap-if NAME         tap device for --net tap (default: ${TAP_IF})
      --uefi                Boot with OVMF (UEFI) instead of SeaBIOS
      --display gtk|sdl|none  QEMU window backend (default: ${DISPLAY_BE})
      --vga std|virtio      Emulated graphics card (default: ${VGA})
      --res WxH             Guest's preferred screen size (default: ${RES})
      --passt-timeout SEC   How long to wait for passt's socket (default: ${PASST_TIMEOUT})
      --usb                 Attach the ISO as a removable USB stick (QOM id "stick")
                            instead of a CD; remove it with the monitor command
                            "device_del stick" to test the emergency shutdown
      --verify              Check the ISO against its .sha256 before booting
      --dry-run             Print the QEMU command and exit
  -h, --help                Show this help

Examples:
  $0                          # newest xfce ISO, slirp
  $0 --net passt              # same ISO, passt
  $0 --net tap --tap-if tap0 --iso out/i2p-live-gnome-20261126.iso
EOF
}

die()  { echo "run-qemu: error: $*" >&2; exit 1; }
warn() { echo "run-qemu: warning: $*" >&2; }
info() { echo "run-qemu: $*" >&2; }

while [[ $# -gt 0 ]]; do
	case "$1" in
		-n|--net)     [[ $# -ge 2 ]] || die "$1 needs an argument"; NET="$2"; shift 2 ;;
		--net=*)      NET="${1#*=}"; shift ;;
		-i|--iso)     [[ $# -ge 2 ]] || die "$1 needs an argument"; ISO="$2"; shift 2 ;;
		--iso=*)      ISO="${1#*=}"; shift ;;
		-d|--desktop) [[ $# -ge 2 ]] || die "$1 needs an argument"; DESKTOP="$2"; shift 2 ;;
		--desktop=*)  DESKTOP="${1#*=}"; shift ;;
		-m|--mem)     [[ $# -ge 2 ]] || die "$1 needs an argument"; MEM="$2"; shift 2 ;;
		-c|--cpus)    [[ $# -ge 2 ]] || die "$1 needs an argument"; CPUS="$2"; shift 2 ;;
		--tap-if)     [[ $# -ge 2 ]] || die "$1 needs an argument"; TAP_IF="$2"; shift 2 ;;
		--uefi)       UEFI=1; shift ;;
		--display)    [[ $# -ge 2 ]] || die "$1 needs an argument"; DISPLAY_BE="$2"; shift 2 ;;
		--display=*)  DISPLAY_BE="${1#*=}"; shift ;;
		--vga)        [[ $# -ge 2 ]] || die "$1 needs an argument"; VGA="$2"; shift 2 ;;
		--vga=*)      VGA="${1#*=}"; shift ;;
		--passt-timeout) [[ $# -ge 2 ]] || die "$1 needs an argument"; PASST_TIMEOUT="$2"; shift 2 ;;
		--res)        [[ $# -ge 2 ]] || die "$1 needs an argument"; RES="$2"; shift 2 ;;
		--res=*)      RES="${1#*=}"; shift ;;
		--usb)        USB=1; shift ;;
		--verify)     VERIFY=1; shift ;;
		--dry-run)    DRY_RUN=1; shift ;;
		-h|--help)    usage; exit 0 ;;
		--)           shift; EXTRA=("$@"); break ;;
		*)            usage >&2; die "unknown argument: $1" ;;
	esac
done

case "${NET}" in user|passt|tap) ;; *) die "unsupported --net '${NET}' (choose: user passt tap)" ;; esac
[[ "${MEM}" =~ ^[0-9]+$ ]]  || die "--mem must be a number of MiB"
[[ "${CPUS}" =~ ^[0-9]+$ ]] || die "--cpus must be a number"
[[ "${PASST_TIMEOUT}" =~ ^[1-9][0-9]*$ ]] || die "--passt-timeout must be a whole number of seconds"
[[ "${RES}" =~ ^([0-9]{3,4})x([0-9]{3,4})$ ]] || die "--res must look like 1280x800"
XRES="${BASH_REMATCH[1]}" YRES="${BASH_REMATCH[2]}"
(( MEM >= 2048 )) || warn "${MEM} MiB is tight for a live desktop plus i2pd; 4096 is recommended"

QEMU="$(command -v qemu-system-x86_64)" || die "qemu-system-x86_64 not found (apt install qemu-system-x86)"

# --- ISO ---------------------------------------------------------------------
if [[ -z "${ISO}" ]]; then
	# Names carry the build date (YYYYMMDD), so a lexical sort is chronological.
	ISO="$(ls -1 "${ROOT}/out/i2p-live-${DESKTOP}-"*.iso 2>/dev/null | sort | tail -n1 || true)"
	[[ -n "${ISO}" ]] || die "no ISO found at out/i2p-live-${DESKTOP}-*.iso (build one: sudo ./build.sh --desktop ${DESKTOP})"
fi
[[ -f "${ISO}" ]] || die "ISO not found: ${ISO}"
[[ -r "${ISO}" ]] || die "ISO not readable: ${ISO} (build.sh runs as root; try: sudo chmod a+r '${ISO}')"

if (( VERIFY )); then
	sum="${ISO}.sha256"
	[[ -f "${sum}" ]] || die "--verify: ${sum} not found"
	info "verifying $(basename "${ISO}") ..."
	(cd "$(dirname "${ISO}")" && sha256sum --quiet -c "$(basename "${sum}")") || die "checksum mismatch for ${ISO}"
fi

# --- acceleration ------------------------------------------------------------
ACCEL=(-machine q35,accel=tcg -cpu max)
if [[ -r /dev/kvm && -w /dev/kvm ]]; then
	ACCEL=(-machine q35,accel=kvm -cpu host)
else
	warn "/dev/kvm not usable: falling back to TCG emulation (slow; i2pd's crypto and clock may lag)."
	warn "  fix: sudo usermod -aG kvm ${USER:-\$USER}  (then log in again)"
fi

# --- display -----------------------------------------------------------------
# Default: standard VGA (-vga std). The guest drives it with bochs-drm, which
# works with SeaBIOS, OVMF, syslinux/GRUB and every Linux desktop without a
# virtio-gpu mode switch, so the GTK window never sits on "Display output is
# not active". --res is passed to the card as its EDID preferred mode.
#   --vga virtio  virtio-vga instead (2D, no virgl). Use it only if std VGA
#                 misbehaves; some GTK/QEMU combinations lose the output when
#                 the guest switches from VGA mode to virtio-gpu.
# The display backend gets no sub-options: QEMU's GTK defaults are the
# combination that is tested most (gl is off unless asked for).
case "${DISPLAY_BE}" in
	gtk)  DISPLAY_OPTS=(-display gtk) ;;
	sdl)  DISPLAY_OPTS=(-display sdl) ;;
	none) DISPLAY_OPTS=(-display none) ;;
	*)    die "unsupported --display '${DISPLAY_BE}' (choose: gtk sdl none)" ;;
esac
case "${VGA}" in
	# 64 MB video memory: with the default 16 MB two 1920x1080 frames do not
	# fit, so the desktop could draw the first one and then not update.
	std)    VIDEO=(-vga std -global "VGA.vgamem_mb=64" -global "VGA.xres=${XRES}" -global "VGA.yres=${YRES}") ;;
	virtio) VIDEO=(-vga virtio -global "virtio-vga.xres=${XRES}" -global "virtio-vga.yres=${YRES}") ;;
	*)      die "unsupported --vga '${VGA}' (choose: std virtio)" ;;
esac

# --- firmware ----------------------------------------------------------------
FW=()
TMPDIR_RUN="$(mktemp -d "${TMPDIR:-/tmp}/i2plive-qemu.XXXXXX")"
PASST_PID=""
cleanup() {
	if [[ -n "${PASST_PID}" ]] && kill -0 "${PASST_PID}" 2>/dev/null; then
		kill "${PASST_PID}" 2>/dev/null || true
		# Never hang on exit: give passt 2 s, then SIGKILL.
		for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "${PASST_PID}" 2>/dev/null || break; sleep 0.2; done
		kill -9 "${PASST_PID}" 2>/dev/null || true
	fi
	rm -rf "${TMPDIR_RUN}"
}
trap cleanup EXIT INT TERM HUP

if (( UEFI )); then
	code=/usr/share/OVMF/OVMF_CODE_4M.fd
	vars=/usr/share/OVMF/OVMF_VARS_4M.fd
	[[ -r "${code}" && -r "${vars}" ]] || die "--uefi: ${code} / ${vars} not found (apt install ovmf)"
	cp "${vars}" "${TMPDIR_RUN}/OVMF_VARS.fd"   # per-run, writable, discarded on exit
	FW=(-drive "if=pflash,format=raw,unit=0,readonly=on,file=${code}"
	    -drive "if=pflash,format=raw,unit=1,file=${TMPDIR_RUN}/OVMF_VARS.fd")
fi

# --- network -----------------------------------------------------------------
# Fresh locally administered MAC each run (the guest's NetworkManager also
# randomises it; this just avoids QEMU's fixed 52:54:00:12:34:56 default).
MAC="$(printf '52:54:%02x:%02x:%02x:%02x' $((RANDOM % 256)) $((RANDOM % 256)) $((RANDOM % 256)) $((RANDOM % 256)))"
NETDEV=()
# i2pd's transport port. passt and slirp only deliver unsolicited UDP (SSU2
# peer tests, relay hole punches, packets from new peers) to ports forwarded
# on the host, so pick a free one, forward it, and tell the guest through
# fw_cfg; the guest's i2pd-port uses it and the kill switch admits it.
# tap needs no forward (the guest has its own address); the port is passed
# anyway so every backend behaves alike.
I2PD_PORT=""
pick_udp_port() {
	local p i
	for i in $(seq 1 50); do
		p=$(( 9111 + RANDOM % (30777 - 9111 + 1) ))
		# Busy if any local UDP socket is bound to it.
		ss -Hlun "sport = :${p}" 2>/dev/null | grep -q . || { echo "${p}"; return 0; }
	done
	return 1
}
I2PD_PORT="$(pick_udp_port)" || die "could not find a free UDP port for i2pd in 9111-30777"
FWCFG=(-fw_cfg "name=opt/org.i2plive/i2pd-port,string=${I2PD_PORT}")
case "${NET}" in
	user)
		NETDEV=(-netdev "user,id=n0,ipv6=off,hostfwd=udp::${I2PD_PORT}-:${I2PD_PORT}")
		;;
	passt)
		PASST="$(command -v passt)" || die "--net passt: passt not installed on the host (apt install passt), or use --net user / --net tap"
		sock="${TMPDIR_RUN}/passt.sock"
		if (( DRY_RUN )); then
			info "would start: ${PASST} --foreground --one-off --ipv4-only --udp-ports ${I2PD_PORT} --socket ${sock}"
		else
			# IPv4 only (the guest boots with ipv6.disable=1). One inbound
			# forward: UDP to i2pd's port (see I2PD_PORT above). Without it
			# passt drops every packet that is not a reply on a flow the guest
			# opened, whatever the guest's kill switch admits.
			# No --quiet: warnings and errors must reach the log we show on
			# failure. stdin from /dev/null so passt can never wait on the tty.
			passt_log="${TMPDIR_RUN}/passt.log"
			info "starting passt (socket wait up to ${PASST_TIMEOUT}s) ..."
			"${PASST}" --foreground --one-off --ipv4-only --udp-ports "${I2PD_PORT}" --socket "${sock}" \
				< /dev/null > "${passt_log}" 2>&1 &
			PASST_PID=$!
			passt_fail() {
				echo "run-qemu: ---- passt output ----" >&2
				if [[ -s "${passt_log}" ]]; then sed 's/^/  /' "${passt_log}" >&2; else echo "  (none)" >&2; fi
				echo "run-qemu: ----------------------" >&2
				echo "run-qemu: hints: AppArmor denials: journalctl -k -g passt | tail;" \
					"no IPv4 default route on the host; or try --net user" >&2
				die "$*"
			}
			deadline=$(( SECONDS + PASST_TIMEOUT ))
			until [[ -S "${sock}" ]]; do
				if ! kill -0 "${PASST_PID}" 2>/dev/null; then
					rc=0; wait "${PASST_PID}" || rc=$?
					PASST_PID=""
					passt_fail "passt exited (status ${rc}) before creating its socket"
				fi
				(( SECONDS < deadline )) || passt_fail "passt did not create ${sock} within ${PASST_TIMEOUT}s (still running as pid ${PASST_PID}; killed)"
				sleep 0.1
			done
			info "passt ready (pid ${PASST_PID})"
		fi
		# QEMU 10.0 has no built-in "passt" netdev yet; stream + socket is the
		# documented way (QEMU >= 7.2).
		NETDEV=(-netdev "stream,id=n0,server=off,addr.type=unix,addr.path=${sock}")
		;;
	tap)
		tap_help="create it once (as root), e.g. attached to libvirt's NAT bridge:
    sudo ip tuntap add dev ${TAP_IF} mode tap user ${USER:-\$USER}
    sudo ip link set ${TAP_IF} master virbr0 up      # or your own bridge, e.g. br0
  or use --net passt (no root needed)."
		[[ -d "/sys/class/net/${TAP_IF}" ]] || die "--net tap: interface '${TAP_IF}' does not exist; ${tap_help}"
		[[ -e "/sys/class/net/${TAP_IF}/tun_flags" ]] || die "--net tap: '${TAP_IF}' is not a tun/tap device"
		owner="$(cat "/sys/class/net/${TAP_IF}/owner" 2>/dev/null || echo -1)"
		if [[ "${owner}" != "-1" && "${owner}" != "$(id -u)" && ${EUID} -ne 0 ]]; then
			die "--net tap: '${TAP_IF}' belongs to uid ${owner}, not you; recreate it with 'user ${USER:-\$USER}'"
		fi
		[[ -w /dev/net/tun ]] || die "--net tap: /dev/net/tun is not writable"
		master="$(basename "$(readlink -f "/sys/class/net/${TAP_IF}/master" 2>/dev/null)" 2>/dev/null || true)"
		[[ -n "${master}" && "${master}" != master ]] || warn "'${TAP_IF}' is not attached to a bridge; the guest gets no DHCP unless you route it yourself"
		[[ "$(cat "/sys/class/net/${TAP_IF}/operstate" 2>/dev/null)" != down ]] \
			|| warn "'${TAP_IF}' is down; run: sudo ip link set ${TAP_IF} up"
		NETDEV=(-netdev "tap,id=n0,ifname=${TAP_IF},script=no,downscript=no")
		;;
esac

# With -kernel (direct kernel boot, used by ram-wipe-test.sh) QEMU's own boot
# ROM takes bootindex 0, so the CD must not claim it too.
CD_BOOTINDEX=",bootindex=0"
for a in "${EXTRA[@]}"; do [[ "${a}" == -kernel ]] && CD_BOOTINDEX=""; done

if (( USB )); then
	MEDIUM=(-drive "file=${ISO},format=raw,readonly=on,if=none,id=usbdisk"
	        -device "usb-storage,drive=usbdisk,id=stick,removable=on${CD_BOOTINDEX}")
else
	MEDIUM=(-drive "file=${ISO},media=cdrom,readonly=on,if=none,id=cd0"
	        -device "ide-cd,drive=cd0${CD_BOOTINDEX}")
fi

CMD=(
	"${QEMU}"
	-name "i2p-live (${NET})"
	"${ACCEL[@]}"
	-smp "${CPUS}" -m "${MEM}"
	"${FW[@]}"
	-rtc base=utc
	# Guest entropy at boot (i2pd generates fresh router keys every boot).
	-device virtio-rng-pci
	"${VIDEO[@]}"
	"${DISPLAY_OPTS[@]}"
	-device qemu-xhci -device usb-tablet
	"${NETDEV[@]}"
	-device "virtio-net-pci,netdev=n0,mac=${MAC}"
	"${FWCFG[@]}"
	"${MEDIUM[@]}"
	"${EXTRA[@]}"
)

info "ISO:     ${ISO}"
info "network: ${NET}$([[ ${NET} == tap ]] && echo " (${TAP_IF})")  firmware: $( (( UEFI )) && echo UEFI || echo BIOS)  display: ${DISPLAY_BE} ${XRES}x${YRES}  accel: ${ACCEL[1]#*accel=}"
info "i2pd:    UDP port ${I2PD_PORT} (forwarded on this host for user/passt; for full reachability also forward it on your router)"
info "Note the backend next to the console's Network status and tunnel success rate."
if (( DRY_RUN )); then
	printf '%q ' "${CMD[@]}"; echo
	exit 0
fi
info "starting QEMU ..."
rc=0
"${CMD[@]}" || rc=$?
if [[ "${NET}" == passt && -s "${TMPDIR_RUN}/passt.log" ]] && (( rc != 0 )); then
	echo "run-qemu: ---- passt output ----" >&2
	sed 's/^/  /' "${TMPDIR_RUN}/passt.log" >&2
fi
(( rc == 0 )) || die "QEMU exited with status ${rc}"
