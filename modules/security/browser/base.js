// Muda: every private profile of a Firefox-like browser. Written again at each start.
user_pref("privacy.resistFingerprinting", true); // UTC, English, common fonts
user_pref("intl.accept_languages", "en-US, en");
user_pref("javascript.use_us_english_locale", true);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("toolkit.telemetry.enabled", false);
user_pref("datareporting.healthreport.uploadEnabled", false);
user_pref("network.cookie.cookieBehavior", 5); // cookies apart for every site
user_pref("network.trr.mode", 5); // names: the encrypted DNS of the computer or that of the tunnel, no third one
