// BlornaxOS: system-wide, LOCKED Firefox ESR preferences.
//
// Debian's firefox-esr reads every *.js file in /etc/firefox-esr as a default
// preferences file (browser/defaults/syspref -> /etc/firefox-esr), for every
// profile: the throwaway I2P Browser profile and a plain "firefox-esr" alike.
// `locked` means neither the user, about:config nor a profile's user.js can
// change the value.
//
// policies.json (usr/lib/firefox-esr/distribution) carries the proxy itself
// and the settings that have a policy; it can only set prefs from a short
// allowlist, so everything else (telemetry, remote settings, captive portal,
// privacy.*) lives here.
//
// Network model: no DNS, no outproxy. Only http://*.i2p (and b32) through
// i2pd's HTTP proxy at 127.0.0.1:4444 can work; anything else ends at the
// proxy as "Outproxy failure", which is harmless but noisy, so it is turned off.

// ---------------------------------------------------------------------------
// Proxy: everything through i2pd, never direct
// (Mode/HTTP/SSL/Passthrough are also set and locked by the Proxy policy)
pref("network.proxy.type", 1, locked);
pref("network.proxy.http", "127.0.0.1", locked);
pref("network.proxy.http_port", 4444, locked);
pref("network.proxy.ssl", "127.0.0.1", locked);
pref("network.proxy.ssl_port", 4444, locked);
pref("network.proxy.share_proxy_settings", true, locked);
pref("network.proxy.no_proxies_on", "", locked);
// No SOCKS proxy: 4444 is an HTTP proxy and must not be used as SOCKS.
pref("network.proxy.socks", "", locked);
pref("network.proxy.socks_port", 0, locked);
pref("network.proxy.socks_remote_dns", true, locked);
pref("network.proxy.socks5_remote_dns", true, locked);
// If the proxy is down, fail; never fall back to a direct connection.
pref("network.proxy.failover_direct", false, locked);
// Extensions may not bypass the proxy.
pref("network.proxy.allow_bypass", false, locked);
// 127.0.0.1:7070 (router console) is reached directly, not via the proxy.
pref("network.proxy.allow_hijacking_localhost", false, locked);

// ---------------------------------------------------------------------------
// DNS: Firefox never resolves anything; i2pd resolves .i2p names itself.
pref("network.dns.disabled", true, locked);
pref("network.trr.mode", 5, locked);
pref("network.trr.uri", "", locked);
pref("network.trr.confirmationNS", "skip", locked);
pref("network.dns.disablePrefetch", true, locked);
pref("network.dns.disablePrefetchFromHTTPS", true, locked);
pref("network.dns.disableIPv6", true, locked);
pref("network.dns.native_https_query", false, locked);
pref("network.dns.echconfig.enabled", false, locked);
pref("network.dns.http3_echconfig.enabled", false, locked);
pref("network.dns.use_https_rr_as_altsvc", false, locked);
pref("network.prefetch-next", false, locked);
pref("network.predictor.enabled", false, locked);
pref("network.predictor.enable-prefetch", false, locked);
pref("network.http.speculative-parallel-limit", 0, locked);
pref("browser.places.speculativeConnect.enabled", false, locked);
pref("browser.urlbar.speculativeConnect.enabled", false, locked);
// QUIC/HTTP3 and Alt-Svc cannot go through an HTTP proxy.
pref("network.http.http3.enable", false, locked);
pref("network.http.altsvc.enabled", false, locked);

// ---------------------------------------------------------------------------
// No HTTPS upgrades. An https:// load of a .i2p host becomes
// "CONNECT host.i2p:443" to i2pd, which almost no eepsite serves, so i2pd
// answers 500 and Firefox shows its own network error page instead of i2pd's
// page. I2P is already end-to-end encrypted.
pref("dom.security.https_only_mode", false, locked);
pref("dom.security.https_only_mode_pbm", false, locked);
pref("dom.security.https_only_mode_ever_enabled", false, locked);
pref("dom.security.https_only_mode_ever_enabled_pbm", false, locked);
pref("dom.security.https_only_mode_send_http_background_request", false, locked);
pref("dom.security.https_first", false, locked);
pref("dom.security.https_first_pbm", false, locked);
pref("dom.security.https_first_schemeless", false, locked);
pref("dom.security.https_first_for_unknown_suffixes", false, locked);
pref("browser.fixup.fallback-to-https", false, locked);
// No mixed-content upgrades of http://*.i2p sub-resources to https.
pref("security.mixed_content.upgrade_display_content", false, locked);

// ---------------------------------------------------------------------------
// Address bar: "idk.i2p" is a site, never a web search (there is no clearnet).
pref("browser.fixup.domainsuffixwhitelist.i2p", true, locked);
pref("browser.fixup.dns_first_for_single_words", false, locked);
pref("browser.urlbar.dnsResolveSingleWordsAfterSearch", 0, locked);
pref("keyword.enabled", false, locked);
pref("browser.search.suggest.enabled", false, locked);
pref("browser.search.update", false, locked);
pref("browser.urlbar.suggest.searches", false, locked);
pref("browser.urlbar.trimHttps", false, locked);
pref("browser.urlbar.trimURLs", false, locked);
pref("browser.urlbar.quicksuggest.enabled", false, locked);
pref("browser.urlbar.suggest.quicksuggest.sponsored", false, locked);
pref("browser.urlbar.suggest.quicksuggest.nonsponsored", false, locked);
pref("browser.urlbar.trending.featureGate", false, locked);
pref("browser.urlbar.addons.featureGate", false, locked);
pref("browser.urlbar.weather.featureGate", false, locked);
pref("browser.urlbar.yelp.featureGate", false, locked);
pref("browser.urlbar.mdn.featureGate", false, locked);

// ---------------------------------------------------------------------------
// Silence: no telemetry, studies, remote settings or other Mozilla endpoints.
// (Without an outproxy they only fail at i2pd as "Outproxy failure".)
pref("toolkit.telemetry.enabled", false, locked);
pref("toolkit.telemetry.unified", false, locked);
pref("toolkit.telemetry.archive.enabled", false, locked);
pref("toolkit.telemetry.server", "data:,", locked);
pref("toolkit.telemetry.newProfilePing.enabled", false, locked);
pref("toolkit.telemetry.shutdownPingSender.enabled", false, locked);
pref("toolkit.telemetry.updatePing.enabled", false, locked);
pref("toolkit.telemetry.bhrPing.enabled", false, locked);
pref("toolkit.telemetry.firstShutdownPing.enabled", false, locked);
pref("toolkit.telemetry.coverage.opt-out", true, locked);
pref("toolkit.coverage.opt-out", true, locked);
pref("toolkit.coverage.endpoint.base", "", locked);
pref("datareporting.healthreport.uploadEnabled", false, locked);
pref("datareporting.policy.dataSubmissionEnabled", false, locked);
pref("datareporting.usage.uploadEnabled", false, locked);
pref("app.shield.optoutstudies.enabled", false, locked);
pref("app.normandy.enabled", false, locked);
pref("app.normandy.api_url", "", locked);
pref("messaging-system.rsexperimentloader.enabled", false, locked);
pref("nimbus.rollouts.enabled", false, locked);
pref("browser.ping-centre.telemetry", false, locked);
pref("browser.newtabpage.activity-stream.feeds.telemetry", false, locked);
pref("browser.newtabpage.activity-stream.telemetry", false, locked);
pref("breakpad.reportURL", "", locked);
pref("browser.tabs.crashReporting.sendReport", false, locked);
pref("browser.crashReports.unsubmittedCheck.autoSubmit2", false, locked);

// Remote Settings (firefox.settings.services.mozilla.com): blocklists,
// CRLite, intermediates, search config, ...
// Release builds IGNORE this pref (services-settings/Utils.sys.mjs) unless
// MOZ_REMOTE_SETTINGS_DEVTOOLS=1 is in the environment; without it Firefox
// still sent "CONNECT firefox.settings.services.mozilla.com:443" to i2pd on
// every start (audit B6). /usr/local/bin/i2p-browser and
// /etc/environment.d/90-blornaxos.conf set that variable.
pref("services.settings.server", "data:,#remote-settings-disabled/v1", locked);
pref("extensions.blocklist.enabled", false, locked);
pref("security.remote_settings.crlite_filters.enabled", false, locked);
pref("security.remote_settings.intermediates.enabled", false, locked);
// OCSP would ask clearnet CAs through the proxy: always fails here.
pref("security.OCSP.enabled", 0, locked);
pref("security.OCSP.require", false, locked);

// Captive portal and connectivity checks
pref("network.captive-portal-service.enabled", false, locked);
pref("captivedetect.canonicalURL", "", locked);
pref("network.connectivity-service.enabled", false, locked);
pref("network.connectivity-service.IPv4.url", "", locked);
pref("network.connectivity-service.IPv6.url", "", locked);
pref("network.notify.checkForProxies", false, locked);

// Geolocation / region lookups (location.services.mozilla.com)
pref("geo.enabled", false, locked);
pref("geo.provider.network.url", "", locked);
pref("geo.provider.use_geoclue", false, locked);
pref("browser.region.network.url", "", locked);
pref("browser.region.update.enabled", false, locked);

// Safe Browsing (Google)
pref("browser.safebrowsing.malware.enabled", false, locked);
pref("browser.safebrowsing.phishing.enabled", false, locked);
pref("browser.safebrowsing.downloads.enabled", false, locked);
pref("browser.safebrowsing.downloads.remote.enabled", false, locked);
pref("browser.safebrowsing.blockedURIs.enabled", false, locked);
pref("browser.safebrowsing.provider.google.updateURL", "", locked);
pref("browser.safebrowsing.provider.google4.updateURL", "", locked);
pref("browser.safebrowsing.provider.mozilla.updateURL", "", locked);

// Updates, add-ons, plugins, push, misc services
pref("app.update.auto", false, locked);
pref("app.update.enabled", false, locked);
// Overrides Debian's firefox-esr.js (true), which this file sorts after.
pref("extensions.update.enabled", false, locked);
pref("extensions.update.autoUpdateDefault", false, locked);
pref("extensions.getAddons.cache.enabled", false, locked);
pref("extensions.systemAddon.update.enabled", false, locked);
pref("extensions.systemAddon.update.url", "", locked);
pref("extensions.htmlaboutaddons.recommendations.enabled", false, locked);
pref("extensions.recommendations.themeRecommendationUrl", "", locked);
pref("browser.discovery.enabled", false, locked);
pref("media.gmp-provider.enabled", false, locked);
pref("media.gmp-manager.url", "", locked);
pref("media.gmp-gmpopenh264.enabled", false, locked);
pref("media.gmp-widevinecdm.enabled", false, locked);
pref("media.eme.enabled", false, locked);
// Widevine is also fetched through Chromium's component updater at
// update.googleapis.com (browser/app/profile/firefox.js), which the prefs above
// do not cover (audit B6). Measured: with these two, no request.
pref("media.gmp-manager.chromium-update-url", "", locked);
pref("media.gmp-widevinecdm.allow-chromium-update", false, locked);
pref("media.gmp-manager.updateEnabled", false, locked);
pref("dom.push.enabled", false, locked);
pref("dom.push.serverURL", "", locked);
pref("dom.push.connection.enabled", false, locked);
pref("identity.fxaccounts.enabled", false, locked);
pref("browser.translations.enable", false, locked);
pref("browser.ml.enable", false, locked);
pref("browser.ml.chat.enabled", false, locked);
pref("browser.contentblocking.report.lockwise.enabled", false, locked);
pref("browser.vpn_promo.enabled", false, locked);
pref("browser.topsites.contile.enabled", false, locked);
pref("browser.newtabpage.enabled", false, locked);
pref("browser.newtabpage.activity-stream.feeds.topsites", false, locked);
pref("browser.newtabpage.activity-stream.feeds.section.topstories", false, locked);
pref("browser.newtabpage.activity-stream.feeds.snippets", false, locked);
pref("browser.newtabpage.activity-stream.showSponsored", false, locked);
pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false, locked);
pref("browser.newtabpage.activity-stream.default.sites", "", locked);
pref("browser.aboutwelcome.enabled", false, locked);
pref("browser.startup.homepage_override.mstone", "ignore", locked);
pref("startup.homepage_welcome_url", "", locked);
pref("startup.homepage_welcome_url.additional", "", locked);
pref("browser.shell.checkDefaultBrowser", false, locked);
pref("network.manage-offline-status", false, locked);
pref("extensions.webservice.discoverURL", "", locked);

// ---------------------------------------------------------------------------
// Leak / fingerprint surface
pref("media.peerconnection.enabled", false, locked);
pref("media.peerconnection.ice.no_host", true, locked);
pref("media.navigator.enabled", false, locked);
pref("privacy.resistFingerprinting", true, locked);
pref("privacy.firstparty.isolate", true, locked);
pref("webgl.disabled", true, locked);
pref("browser.send_pings", false, locked);
pref("beacon.enabled", false, locked);
pref("dom.battery.enabled", false, locked);
pref("network.http.referer.XOriginPolicy", 2, locked);
pref("network.IDN_show_punycode", true, locked);
pref("network.gio.supported-protocols", "", locked);
pref("network.file.disable_unc_paths", true, locked);

// ---------------------------------------------------------------------------
// Fingerprint uniformity: every BlornaxOS user should look the same.
// resistFingerprinting (above) already reports a UTC+0 time zone
// (Atlantic/Reykjavik), a fixed user agent, 4 cores, and so on (measured on
// Firefox ESR 153). What it leaves open is closed here.
// Letterboxing: the page sees the window rounded down to a 200x100 step,
// with grey margins, not the exact size of this screen and window.
pref("privacy.resistFingerprinting.letterboxing", true, locked);
// Language: always en-US (Accept-Language, navigator.languages, number and
// date formats), whatever the system locale is. 2 = spoof, never ask.
pref("privacy.spoof_english", 2, locked);
pref("intl.accept_languages", "en-US, en", locked);
pref("javascript.use_us_english_locale", true, locked);
pref("intl.regional_prefs.use_os_locales", false, locked);
// Fonts: pages see only a fixed base set, not every installed font.
pref("layout.css.font-visibility.resistFingerprinting", 1, locked);
// That base set still differed: GNOME showed 7 fonts (Cantarell, Nimbus,
// URW...), XFCE 3 (audit B4). Only the DejaVu fonts, which both images ship
// (fonts-dejavu in base.list.chroot), are visible now: 3 on both.
pref("font.system.whitelist", "DejaVu Sans, DejaVu Serif, DejaVu Sans Mono", locked);
pref("browser.display.use_system_colors", false, locked);
// APIs that expose hardware or add surface and are useless on eepsites.
pref("device.sensors.enabled", false, locked);
pref("dom.gamepad.enabled", false, locked);
pref("dom.vr.enabled", false, locked);
pref("dom.webgpu.enabled", false, locked);
pref("media.webspeech.synth.enabled", false, locked);
pref("privacy.resistFingerprinting.block_mozAddonManager", true, locked);
// Links open in tabs, not in new windows of another size.
pref("browser.link.open_newwindow", 3, locked);
pref("browser.link.open_newwindow.restriction", 0, locked);
// Security levels (standard / safer / safest) are chosen when the browser
// starts; see /usr/local/bin/i2p-browser. Their prefs are not locked here.

// ---------------------------------------------------------------------------
// No disk traces (the profile itself is in RAM and deleted on exit)
pref("browser.cache.disk.enable", false, locked);
pref("browser.sessionstore.resume_from_crash", false, locked);
pref("places.history.enabled", false, locked);
pref("signon.rememberSignons", false, locked);
pref("browser.formfill.enable", false, locked);
