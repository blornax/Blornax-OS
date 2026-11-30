// Template copied into each throwaway I2P Browser profile.
//
// All proxy, DNS, HTTPS-upgrade, telemetry and leak settings are LOCKED
// system-wide in /etc/firefox-esr/i2plive.js and policies.json, so they apply
// to every Firefox profile and cannot be overridden here. This file only sets
// unlocked defaults for the throwaway profile.
user_pref("browser.startup.homepage", "http://127.0.0.1:7070/");
user_pref("browser.startup.page", 1);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.download.useDownloadDir", false);
user_pref("browser.tabs.warnOnClose", false);
