# BlornaxOS

An amnesic, Tails-like Debian (trixie) live system that routes all traffic
through [I2P](https://geti2p.net) (`i2pd`) instead of Tor. Built with
`live-build`; one ISO per desktop environment (XFCE, GNOME).

- Website: <https://blornax.github.io/Blornax-OS/>
- Download: [latest release](https://github.com/blornax/Blornax-OS/releases/latest)
- Download last vers gnome: https://sourceforge.net/projects/blornax-os/

> **Early project.** BlornaxOS is young and has not been independently
> audited. Do not rely on it alone if your safety depends on staying anonymous.

## Verify the download

Releases from v1.1.0 on are signed. `SHA256SUMS` lists the ISO checksums and
`SHA256SUMS.asc` is its signature, made with the BlornaxOS release key
(`blornaxos-signing-key.asc` in this repository):

```
BlornaxOS Release Signing
FABB CD72 71A4 A261 49F8  26B9 878D 971D 7CE9 789A
```

```sh
gpg --import blornaxos-signing-key.asc
gpg --verify SHA256SUMS.asc SHA256SUMS      # must say "Good signature" from the key above
sha256sum --check --ignore-missing SHA256SUMS
```

Check that the fingerprint gpg prints matches the one above, here and on the
website. A "Good signature" from any other key means nothing.

## Build

Requires a Debian host with `live-build` installed. `lb build` needs root.

```sh
sudo ./build.sh --desktop xfce      # or gnome
sudo DESKTOP=gnome ./build.sh       # env var works too
./build.sh --desktop gnome --config-only   # stage + lb config only, no root
sudo ./build.sh --desktop xfce --clean     # lb clean first (keeps apt cache)
```

| Flag | Meaning |
|------|---------|
| `-d, --desktop xfce\|gnome` | Desktop to build (default `$DESKTOP`, else `xfce`) |
| `--config-only` | Run `lb config` only |
| `--clean` | Run `lb clean` before building |

Each desktop builds in its own tree under `build/<desktop>/`; finished ISOs
land in `out/i2p-live-<desktop>-<date>.iso` with a `.sha256`.

## Layout

```
auto/config                      lb config options; stages desktops/$DESKTOP list
config/package-lists/base.list.chroot   packages shared by all flavours
desktops/{xfce,gnome}.list.chroot   per-desktop packages (one is staged)
config/archives/no-kde.pref.chroot   apt pin: KDE/Plasma/UKUI never installed
config/hooks/live/0110-no-kde.hook.chroot  fails the build if any slipped in
config/hooks/live/*.hook.chroot  enable/mask services, hardening, ruleset check
config/includes.chroot/          files copied into the image:
  etc/nftables.conf              fail-closed kill switch + DNS tripwire
  etc/resolv.conf                127.0.0.1 blackhole (no app DNS)
  etc/NetworkManager/dispatcher.d/  DHCP DNS -> i2pd-only resolv.conf
  etc/memlockd.d/                keep emergency-wipe path resident in RAM
  etc/xdg/autostart/             i2p-ready-notify in every desktop session
  etc/i2pd/                      i2pd router + tunnels config
  etc/systemd/system/*.d/        i2pd & NetworkManager require nftables;
                                 i2pd systemd sandbox (40-sandbox.conf)
  etc/systemd/system/blornaxos-admin-password.service  boot question for
                                 the optional administration password
  etc/polkit-1/rules.d/          admin dialogs ask for root; Wi-Fi needs none
  etc/NetworkManager/conf.d/     MAC randomisation, no hostname/connectivity leaks
  etc/i2p-browser/user.js        browser profile template (unlocked UX defaults)
  etc/firefox-esr/i2plive.js     LOCKED prefs for every profile: no DNS, no
                                 HTTPS upgrades, no telemetry/remote settings
  usr/lib/firefox-esr/distribution/policies.json  locked proxy + policies
  etc/systemd/system/nftables.service.d/  conntrack UDP timeouts for SSU2, i2pd port restore
  usr/local/bin/i2p-browser      throwaway-profile launcher, security levels
  usr/share/blornaxos/fingerprint.html  local fingerprint self-test page
  usr/local/bin/i2p-ready-notify desktop notification when tunnels are up/lost
  usr/local/lib/i2plive/         admin-password, RAM wipe, boot-medium watch, DNS setup,
                                 reseed-watch (restart i2pd if its reseed stalled)
  usr/lib/systemd/system-shutdown/i2plive-memwipe  final sdmem pass
```

## Branding (BlornaxOS)

The system calls itself **BlornaxOS** (`/etc/os-release`, `/etc/issue`, boot
menu). The logo is a 3D "ANSI Shadow" ghost, black and white.

```
branding/ghost.bits      the ghost as a # bitmap (edit this)
branding/render.py       ghost.bits -> fastfetch logo, wallpaper, splash, avatar, GDM logo
branding/render-png.sh   runs render.py, rasterises wallpaper/avatar/GDM logo to PNG
branding/splash.svg      boot menu background (build.sh copies it into
                         config/bootloaders/ of the build tree)
config/includes.chroot/usr/share/blornaxos/   fastfetch logo + wallpaper.png
config/includes.chroot/etc/xdg/fastfetch/     system-wide fastfetch config
config/hooks/live/0400-branding.hook.chroot   os-release, issue, wallpaper,
                         account picture, GDM logo; GNOME screen lock off
config/hooks/live/0900-branding.hook.binary   GRUB/isolinux labels and colours
```

After editing `ghost.bits`, run `./branding/render-png.sh` and commit the
regenerated files.

## Privacy model

- **Client router:** i2pd carries no transit traffic and has no outproxy.
  It uses outbound NTCP2 (TCP) only and publishes nothing. Behind an ISP
  carrier-grade NAT (symmetric, short UDP timeouts) SSU2 sessions died
  silently and `.i2p` sites answered "Host is down"; in a side-by-side test
  NTCP2-only opened 16/45 site loads vs 4/45 with SSU2 published. The kill
  switch's per-boot UDP port rule is kept for re-enabling SSU2 on networks
  with a public IP.
- **Kill switch:** nftables drops everything by default. Only the `i2pd` user
  may reach the network; all apps must use `127.0.0.1:4444` (HTTP) or
  `127.0.0.1:4447` (SOCKS). There is no outproxy, so clearnet is unreachable.
  i2pd and NetworkManager `Require` nftables, so a broken ruleset means no network.
  i2pd itself runs under Debian's AppArmor profile (`usr.bin.i2pd`): it may
  read its config and write only its own data, so a bug in the one process
  allowed on the network cannot reach the user's files. On top of that,
  `i2pd.service.d/40-sandbox.conf` gives it a systemd sandbox (read-only
  system, no capabilities, syscall filter).
- **Administration:** the image boots with live-config's `noroot`, so the
  live user has no passwordless `sudo` (otherwise any program running as
  the user could flush the kill switch). Before the login screen the boot
  console asks for an optional **administration (root) password** for this
  session (US keyboard layout). Press Enter to skip: root stays locked and
  `sudo` refuses. With a password, `sudo`, `su` and the desktop's password
  dialogs ask for it. It lives in RAM and is gone at shutdown. Joining Wi-Fi
  never needs it.
- **Amnesia:** RAM-only live system, no persistence, no swap (live-boot
  only uses swap when booted with `swap`), `init_on_free=1`, core dumps
  disabled, browser profile deleted on exit.
- **RAM wipe:** at shutdown `i2plive-memwipe.service` deletes RAM-resident
  session data (home, logs, i2pd state, Wi-Fi profiles) after sessions and
  i2pd stop, so `init_on_free=1` zeroes it; then the systemd-shutdown hook
  runs `sdmem` from a copy staged in `/run`. Pulling the boot USB (or
  ejecting the disc) triggers an udev rule pinned to that device: user
  processes are killed, data wiped and the machine forced off. memlockd keeps
  that path in RAM. Not done when booted with `toram` (nothing to unplug).
- **No clearnet DNS:** `/etc/resolv.conf` points at `127.0.0.1` where nothing
  listens, so lookups fail locally; NetworkManager runs with `dns=none`.
  Only i2pd (reseed hostnames, NTP pool) sees the DHCP servers through a
  private bind mount. nftables drops 53/853/5353/5355 from every other uid
  and counts hits (`nft list counter inet killswitch dns_leak`). Firefox has
  `network.dns.disabled` locked; `.i2p` names resolve inside i2pd. HTTPS-Only/
  HTTPS-First are locked off (an `https://x.i2p` load becomes a CONNECT that
  i2pd answers with 500, which Firefox shows as its own error page), and
  telemetry, Remote Settings, Widevine/plugin updates, captive-portal and
  region/geo lookups are disabled. Release builds of Firefox ignore the
  Remote Settings server pref unless `MOZ_REMOTE_SETTINGS_DEVTOOLS=1` is set,
  so the launcher and the session environment set it. Measured with the
  image's Firefox ESR 153 (30 s headless runs, GNOME and XFCE): it sent
  nothing to the proxy except the page that was opened. (Before
  this fix it asked i2pd for `firefox.settings.services.mozilla.com` and
  `update.googleapis.com`, which i2pd refused as "Outproxy failure".)
- **Browser fingerprint:** the aim is that every BlornaxOS browser looks the
  same. `privacy.resistFingerprinting` is locked on (UTC+0 time zone, fixed user
  agent and core count), with letterboxing (window size rounded to 200x100 steps),
  en-US language and formats whatever the system locale, the same three
  DejaVu fonts on GNOME and XFCE (`font.system.whitelist`),
  and WebRTC, WebGL, WebGPU, sensors, gamepad and speech APIs off. Links
  open in tabs. Three security levels; a dialog asks for one at every start
  (or right-click the launcher, or `i2p-browser --level ...`): **standard**; **safer** (no JIT,
  WebAssembly or MathML, no autoplay); **safest** (JavaScript off). A site
  can tell the levels apart, so most people should stay on one.
  `file:///usr/share/blornaxos/fingerprint.html` is a local self-test: the
  same "stable hash" on two machines means those properties do not tell
  them apart. Known issue: letterboxing can start late. On GNOME at 1280x800
  the self-test read the exact window size on first load and in a new tab,
  and the rounded size after a reload; not yet measured for network sites.
- **Readiness:** a notification says when the HTTP proxy has established
  inbound + outbound tunnels (confirmed on two polls), and "connection lost"
  only after 2 minutes with no usable tunnel (expiring and once-failed-test
  tunnels still count as usable).
- **Leak reduction:** IPv6 disabled, random MACs, no DHCP hostname, no
  connectivity checks, mDNS/LLMNR/Avahi/CUPS/Bluetooth masked.

Router console: <http://127.0.0.1:7070>. I2P needs a few minutes to bootstrap.

## Network capture test

On 2026-12-06 the GNOME image (build 20261130) was booted in QEMU (user-mode
NAT) and every packet on its network card was recorded from the first boot
packet on, with QEMU's `filter-dump`: 16 minutes, 6,840 packets. Inside the
session, direct connections were attempted on purpose.

| Attempt inside the guest | Result in the guest | Packets on the wire |
|---|---|---|
| `ping 1.1.1.1`, `ping -6` | 100% loss / address family not supported | none |
| TCP to 1.1.1.1:80, 93.184.215.14:443, host 10.0.2.2:22 | blocked | none |
| UDP to 8.8.8.8:53, 224.0.0.251:5353 (mDNS), 1.1.1.1:123 | Operation not permitted | none; `dns_leak` counter 0 → 2 |
| `getent hosts example.com` | not resolved | no DNS query |
| Browser: `http://example.com` | "Outproxy failure" | none |
| Browser: `http://stats.i2p` | page loads | encrypted I2P traffic only |

Everything that left the guest was DHCP or i2pd: DNS only for reseed and NTP
pool host names, HTTPS only to reseed servers, NTP, and NTCP2 to 213 I2P
peers. There was no plain HTTP, no IPv6, no mDNS/LLMNR/NetBIOS/SSDP and no
other UDP; the MAC address was randomised and DHCP sent no host name.

On 2026-12-13 the test was repeated twice on a home line behind CGNAT
(QEMU with `passt`), checked with `scripts/pcap-leak-check.sh`:

| Image | Length | Packets | Leak checks | Guest MAC |
|---|---|---|---|---|
| GNOME, before the browser/AppArmor changes | 41 min | 32,287 | all 0 | `4e:be:f1:22:fc:75` |
| GNOME, with fingerprinting defences and AppArmor | 21 min | 18,285 | all 0 | `de:95:7a:a4:34:f8` |

In both sessions `http://example.com` gave "Outproxy failure" with no DNS
query or HTTP for it on the wire; .i2p sites opened, and only sites that were
offline answered "Host is down". In the second session
`journalctl -b | grep DENIED` printed nothing (AppArmor did not block i2pd).
The MAC address was different on each boot.

Repeat it:

```sh
scripts/run-qemu.sh --desktop gnome -- -object filter-dump,id=cap,netdev=n0,file=$HOME/blornaxos.pcap
scripts/pcap-leak-check.sh ~/blornaxos.pcap     # needs tshark
```

Not covered by this test: the RAM wipe at shutdown, wipe on USB removal, and
networks other than QEMU's NAT.

## RAM wipe test

`scripts/ram-wipe-test.sh` backs the guest's RAM with a file, asks you to type
a random marker into the guest (text file, browser address bar, terminal),
and after a normal shutdown counts how often the marker is still in that
file. Four groups, one run per call, results appended to a CSV:

| Group | Kernel command line added | What is wiped |
|-------|---------------------------|---------------|
| A | `i2plive.memwipe=off init_on_free=0 init_on_alloc=0` | nothing (control) |
| B | `i2plive.memwipe=off` | only the kernel's zeroing of freed pages |
| C | none | everything (the normal system) |
| D | none | as C, but the virtual USB stick is pulled instead of a shutdown |

```sh
scripts/ram-wipe-test.sh --group A      # repeat for B, C and D, several runs each
```

Copies of the marker found (UTF-8), three runs each, GNOME, December 2026:

| Group | Before the fix | v1.2.0 |
|---|---|---|
| A | 158, 158, 165 | not repeated |
| B | 0, 17, 17 | not repeated |
| C | 0, 0, 0 | 0, 0, 0 |
| D | 0, 1, 0 | 0, 0, 0 |

Before the fix the final `sdmem` pass never ran (`/run` was mounted `noexec`).

`i2plive.memwipe=off` exists only for this test: it turns off `wipe-ram-data`
and the final `sdmem` pass. It measures the wipe inside a VM, not cold-boot
remanence in physical DRAM.

## Support

BlornaxOS is free and stays free. Donations help keep it going:

- **Monero (XMR, private):**
  `42ZTFYsEASdV4ekKHwr4j5JCRneGpwQS6FA1mThm7v32DPmhi3xaTwAfaX3xxdBHCG9rgcJaFFtyhjj5jP7FPFk75fsJcQE`
- **Bitcoin (BTC):** `bc1q3jce90lcnz97jwen6tmtmp9memfp88qsqsqwpa`

Bitcoin transactions are public and traceable; use Monero if you want your
donation to stay private. QR codes are on the project site
(`scripts/donation-qr.py` generates them).

## License

BlornaxOS is free software under the GNU General Public License v3.0; see
[LICENSE](LICENSE). The ISO images also contain Debian packages, each under
its own license; their sources are in the Debian archive.
