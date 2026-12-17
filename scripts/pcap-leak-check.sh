#!/usr/bin/env bash
# Summarise a packet capture of a BlornaxOS guest and flag anything that is
# not expected traffic. Needs tshark (apt install tshark).
#
#   scripts/pcap-leak-check.sh FILE.pcap
#
# Record FILE.pcap with QEMU's filter-dump, from the first boot packet on:
#   scripts/run-qemu.sh -- -object filter-dump,id=cap,netdev=n0,file=$HOME/blornaxos.pcap
#
# Expected (allowed by the kill switch):
#   DHCP (root), and from i2pd only: DNS for reseed/NTP host names, HTTPS to
#   reseed servers, NTP, and NTCP2 (TCP) to I2P peers.
# A leak is anything else: plain HTTP, other DNS names, IPv6, mDNS/LLMNR/
#   NetBIOS/SSDP, other UDP, or ICMP leaving the virtual LAN.
set -uo pipefail

PCAP="${1:-}"
[[ -n "${PCAP}" && -r "${PCAP}" ]] || { echo "usage: $0 FILE.pcap" >&2; exit 2; }
command -v tshark >/dev/null || { echo "tshark not found (sudo apt install tshark)" >&2; exit 2; }

# A bad display filter must stop the check, never read as "0 packets".
# t() runs inside $( ), where exit only leaves the subshell, so failures are
# recorded in ERRF and every number is checked by num() before it is used.
ERRF="$(mktemp)"; trap 'rm -f "${ERRF}"' EXIT
t() {
	local out
	if ! out="$(tshark -r "${PCAP}" "$@" 2>&1)"; then
		{ echo "tshark failed: $*"; echo "${out}" | tail -n3; } >&2
		echo x >> "${ERRF}"; return 1
	fi
	[[ -n "${out}" ]] && printf '%s\n' "${out}"
	return 0
}
num() {  # abort unless every tshark call so far worked and $1 is a number
	if [[ -s "${ERRF}" || ! "$1" =~ ^[0-9]+$ ]]; then
		echo "ABORT: a tshark query failed; no result is printed rather than a false 0." >&2
		exit 2
	fi
	printf '%s' "$1"
}
count() { t -Y "$1" | wc -l; }

# Guest MAC: the sender of the first DHCP request.
GMAC="$(t -Y 'dhcp.option.dhcp == 1 || dhcp.option.dhcp == 3' -T fields -e eth.src | head -n1)"
GIP="$(t -Y 'ip.src != 10.0.2.2 && ip.src != 10.0.2.3 && !dhcp && ip' -T fields -e ip.src | sort | uniq -c | sort -rn | awk 'NR==1{print $2}')"
[[ -n "${GMAC}" ]] || GMAC="$(t -Y "ip.src == ${GIP}" -T fields -e eth.src | head -n1)"
OUT="eth.src == ${GMAC}"

# Reseed and NTP host names i2pd may look up: exact names, not substrings
# (a substring match passed "evil-ntp-tracker.com"; audit B9). The reseed list
# is the one built into i2pd 2.56 (strings /usr/bin/i2pd | grep https://);
# update it when i2pd changes its list. NTP: i2pd's default 0-3.pool.ntp.org.
OK_DNS='^(coconut\.incognet\.io|i2p\.ghativega\.in|i2p\.novg\.net|i2pseed\.creativecowpat\.net|reseed2\.i2p\.net|reseed\.diva\.exchange|reseed-fr\.i2pd\.xyz|reseed-pl\.i2pd\.xyz|reseed\.i2pgit\.org|reseed\.memcpy\.io|reseed\.onion\.im|reseed\.stormycloud\.org|www2\.mk16\.de|[0-3]\.pool\.ntp\.org)\.?$'

# The guest's gateway and DNS server, from the DHCP answer. slirp uses
# 10.0.2.2/10.0.2.3; passt hands out the host's own gateway instead, so a
# fixed list flagged passt's ICMP to the gateway as a leak.
LAN="$(t -Y 'dhcp.option.dhcp == 5' -T fields -e dhcp.option.router -e dhcp.option.domain_name_server | head -n1 | tr '\t,' '\n\n' | grep -E '^[0-9.]+$' | sort -u | paste -sd, -)"
[[ -n "${LAN}" ]] || LAN="10.0.2.2,10.0.2.3"

fail=0
row() { printf '  %-44s %s\n' "$1" "$(num "$2")"; }
bad() { row "$1" "$2   <-- CHECK"; fail=1; }

echo "Capture: ${PCAP}"
echo "  packets: $(t | wc -l)   guest IP: ${GIP:-?}   guest MAC: ${GMAC:-?}"
dur="$(t -T fields -e frame.time_relative | tail -n1)"
echo "  duration: ${dur%.*} s"
echo
echo "Expected traffic"
row "DHCP" "$(count dhcp)"
row "DNS (all, both directions)" "$(count dns)"
row "NTP" "$(count ntp)"
row "TLS handshakes (reseed)" "$(count 'tls.handshake.type == 1')"
row "I2P peers reached over TCP" "$(t -Y "${OUT} && tcp.flags.syn == 1 && tcp.flags.ack == 0 && !(tcp.dstport in {443, 8443})" -T fields -e ip.dst | sort -u | wc -l)"
echo
echo "DNS names the guest asked for"
t -Y "${OUT} && dns.flags.response == 0" -T fields -e dns.qry.name | sort | uniq -c | sed 's/^/  /'
echo
echo "Leak checks (all should be 0)"
n="$(t -Y "${OUT} && dns.flags.response == 0" -T fields -e dns.qry.name | grep -Evic "${OK_DNS}")"
n="$(num "${n}")" || exit 2; (( n == 0 )) && row "DNS names outside reseed/NTP" 0 || bad "DNS names outside reseed/NTP" "${n}"
n="$(t -Y "${OUT} && tls.handshake.extensions_server_name" -T fields -e tls.handshake.extensions_server_name | grep -Evic "${OK_DNS}")"
n="$(num "${n}")" || exit 2; (( n == 0 )) && row "TLS to hosts other than reseed servers" 0 || bad "TLS to hosts other than reseed servers" "${n}"
for chk in "plain HTTP|http" "IPv6|ipv6" "mDNS / LLMNR / NetBIOS / SSDP|mdns || llmnr || nbns || ssdp" \
           "UDP other than DNS/DHCP/NTP|udp && !dns && !dhcp && !ntp" \
           "ICMP leaving the virtual LAN|icmp && !(ip.dst in {${LAN//,/, }})"; do
	name="${chk%%|*}"; filter="${chk#*|}"
	n="$(count "${OUT} && (${filter})")"
	n="$(num "${n}")" || exit 2; (( n == 0 )) && row "${name}" 0 || bad "${name}" "${n}"
done
n="$(t -Y "${OUT} && dhcp && dhcp.option.hostname" | wc -l)"
n="$(num "${n}")" || exit 2; (( n == 0 )) && row "DHCP requests that send a host name" 0 || bad "DHCP requests that send a host name" "${n}"
echo
if (( fail )); then
	echo "RESULT: something unexpected left the guest; inspect the lines marked CHECK in Wireshark."
	exit 1
fi
echo "RESULT: no leak found; only DHCP and i2pd traffic left the guest."
