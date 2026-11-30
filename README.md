# BlornaxOS

An amnesic, Tails-like Debian (trixie) live system that routes all traffic
through [I2P](https://geti2p.net) (`i2pd`) instead of Tor. Built with
`live-build`; one ISO per desktop environment (XFCE, GNOME).

- Website: <https://blornax.github.io/Blornax-OS/>
- Download: [latest release](https://github.com/blornax/Blornax-OS/releases/latest)

> **Early project.** BlornaxOS is young and has not been independently
> audited. Do not rely on it alone if your safety depends on staying anonymous.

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
  etc/systemd/system/*.d/        i2pd & NetworkManager require nftables
  etc/NetworkManager/conf.d/     MAC randomisation, no hostname/connectivity leaks
  etc/i2p-browser/user.js        browser profile template (unlocked UX defaults)
  etc/firefox-esr/i2plive.js     LOCKED prefs for every profile: no DNS, no
                                 HTTPS upgrades, no telemetry/remote settings
  usr/lib/firefox-esr/distribution/policies.json  locked proxy + policies
  etc/systemd/system/nftables.service.d/  conntrack UDP timeouts for SSU2, i2pd port restore
  usr/local/bin/i2p-browser      throwaway-profile launcher
  usr/local/bin/i2p-ready-notify desktop notification when tunnels are up/lost
  usr/local/lib/i2plive/         RAM wipe, boot-medium watch, DNS setup,
                                 reseed-watch (restart i2pd if its reseed stalled)
  usr/lib/systemd/system-shutdown/i2plive-memwipe  final sdmem pass
```

## Branding (BlornaxOS)

The system calls itself **BlornaxOS** (`/etc/os-release`, `/etc/issue`, boot
menu). The logo is a 3D "ANSI Shadow" ghost, black and white.

```
branding/ghost.bits      the ghost as a # bitmap (edit this)
branding/render.py       ghost.bits -> fastfetch logo, wallpaper.svg, splash.svg
branding/render-png.sh   runs render.py, rasterises the wallpaper to PNG
branding/splash.svg      boot menu background (build.sh copies it into
                         config/bootloaders/ of the build tree)
config/includes.chroot/usr/share/blornaxos/   fastfetch logo + wallpaper.png
config/includes.chroot/etc/xdg/fastfetch/     system-wide fastfetch config
config/hooks/live/0400-branding.hook.chroot   os-release, issue, wallpaper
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
- **Amnesia:** RAM-only live system, no persistence, `noswap`,
  `init_on_free=1`, core dumps disabled, browser profile deleted on exit.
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
  telemetry, Remote Settings, captive-portal and region/geo lookups are
  disabled so Firefox sends nothing that would hit i2pd as "Outproxy failure".
- **Readiness:** a notification says when the HTTP proxy has established
  inbound + outbound tunnels (confirmed on two polls), and "connection lost"
  only after 2 minutes with no usable tunnel (expiring and once-failed-test
  tunnels still count as usable).
- **Leak reduction:** IPv6 disabled, random MACs, no DHCP hostname, no
  connectivity checks, mDNS/LLMNR/Avahi/CUPS/Bluetooth masked.

Router console: <http://127.0.0.1:7070>. I2P needs a few minutes to bootstrap.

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
