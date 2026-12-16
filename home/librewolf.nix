# LibreWolf browser — DECLARATIVE CONFIG LAYER ONLY.
#
# Replaced Floorp in Dec 2026 (nixpkgs dropped floorp-bin). The live profile
# was carried over from ~/.floorp/default by a one-off migration script
# (history, bookmarks, cookies/site data, open tabs, extensions, Sync login);
# see `git log --diff-filter=D -- scripts/migrate-floorp-to-librewolf.sh`.
#
# Two-layer split (READ THIS BEFORE EDITING):
#
#   * Declarative, here in git, identical on every host: the profile itself,
#     userChrome.css, and a small set of *stable* about:config prefs.
#
#   * Mutable, carried by Firefox Sync — NOT here: bookmarks, history, open
#     tabs, and EXTENSIONS. Do NOT add `profiles.<name>.extensions.*`.
#     Add-ons are installed from AMO at runtime and propagated by Sync's
#     Add-ons engine. The pinned home-manager mkFirefoxModule only writes to
#     ~/.librewolf/<profile>/extensions/ when `extensions.packages` is non-empty
#     (it is `mkIf (packages != [])`), so leaving it unset keeps that directory
#     unmanaged and the Sync-installed add-ons intact. Declaring extensions
#     here would clobber them. This is deliberate — do not "improve" it.
#
# Prefs in `settings` are written to user.js and RE-APPLIED ON EVERY LAUNCH, so
# only genuinely stable prefs belong here; anything you want to toggle at
# runtime must stay OUT (it would silently revert on the next start). user.js
# beats LibreWolf's own librewolf.cfg `defaultPref`s, which is how the
# LibreWolf-specific overrides below take effect (its `lockPref`s can't be
# overridden this way, but none of the ones below are locked).
#
# The profile name is fixed to "default" so every host writes to the same path
# and Sync attaches to the same profile.
#
# Shared by both graphical hosts (home.nix is imported for connor on the desktop
# and the laptop), so this config is identical everywhere by construction.
{ ... }:

{
  programs.librewolf = {
    enable = true;

    profiles.default = {
      id = 0;
      isDefault = true;

      settings = {
        # Required for userChrome.css to be read at all.
        "toolkit.legacyUserProfileCustomizations.stylesheets" = true;

        # Restore previous windows and tabs on startup.
        "browser.startup.page" = 3;

        # Keep the window open when the last tab is closed.
        "browser.tabs.closeWindowWithLastTab" = false;

        # Force the built-in dark theme. Add-ons sync also carries the active
        # theme, but declaring it guarantees dark on a fresh profile before the
        # first Sync completes.
        "extensions.activeThemeID" = "firefox-compact-dark@mozilla.org";
        "browser.theme.content-theme" = 0;
        "browser.theme.toolbar-theme" = 0;

        # Bitwarden (browser extension + desktop app) is the password manager,
        # so the built-in password saving stays off. The Firefox Sync
        # Passwords engine is intentionally left disabled to match.
        "signon.rememberSignons" = false;

        # --- LibreWolf default overrides (restore normal-browser behaviour) ---

        # LibreWolf wipes cookies and site data on every exit. Keep them, so
        # logins survive a restart.
        "privacy.sanitize.sanitizeOnShutdown" = false;
        "privacy.clearOnShutdown_v2.cookiesAndStorage" = false;
        # Save session cookies / form data with the restored session too
        # (LibreWolf sets 2 = never).
        "browser.sessionstore.privacy_level" = 0;

        # Firefox Sync (bookmarks, history, tabs, add-ons) — off in LibreWolf.
        "identity.fxaccounts.enabled" = true;

        # Keep form history (LibreWolf turns it off).
        "browser.formfill.enable" = true;

        # resistFingerprinting forces sites to light mode, UTC timezone and
        # spoofed window sizes; Floorp ran without it.
        "privacy.resistFingerprinting" = false;

        # DRM (Widevine) for Netflix/Spotify etc. and OpenH264 for WebRTC,
        # both disabled in LibreWolf. Let the CDMs install and stay updated.
        "media.eme.enabled" = true;
        "media.gmp-widevinecdm.enabled" = true;
        "media.gmp-gmpopenh264.enabled" = true;
        "media.gmp-manager.updateEnabled" = true;

        # WebGL. LibreWolf gates it behind a per-site "webgl" permission
        # (patches/webgl-permission.patch) whose prompt is hidden by default,
        # so pages just see "WebGL is currently disabled". `webgl.disabled` is
        # already false; turning the permission gate off allows it everywhere.
        "librewolf.webgl.prompt" = false;

        # Downloads. LibreWolf (via Arkenfox) starts every download in
        # /tmp/mozilla_<user>0 and leaves files opened from the panel there,
        # and asks where to save each one. Save straight to ~/Downloads
        # (folderList 1 = the XDG download dir) without prompting.
        "browser.download.start_downloads_in_tmp_dir" = false;
        "browser.download.useDownloadDir" = true;
        "browser.download.folderList" = 1;
      };

      # userChrome is currently empty; the sibling file is a tracked hook for
      # future chrome tweaks. readFile keeps it out-of-line per repo convention.
      userChrome = builtins.readFile ./librewolf-userChrome.css;
    };
  };
}
