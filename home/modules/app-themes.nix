{ pkgs, lib, ... }:
let
  # One helper, three app-specific jobs. The Python lives next to this module
  # so it stays readable and testable; the wrapper only pins the interpreter.
  appThemes = pkgs.writeShellScriptBin "app-themes" ''
    exec ${pkgs.python3}/bin/python3 ${./app-themes/app-themes.py} "$@"
  '';
in {
  home.packages = [ appThemes ];

  # VSCodium does not reload the extension's theme file in production, but it
  # does apply `workbench.colorCustomizations` live. Mirror the rendered
  # NoctaliaTheme into the existing SekaiPop block so a wallpaper change
  # repaints the window without a reload. The script removes the block instead
  # when another theme is selected, so it never hijacks the user's choice.
  home.activation.vscodiumNoctaliaSync = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    theme="$HOME/.vscode-oss/extensions/noctalia.noctaliatheme-0.0.5/themes/NoctaliaTheme-color-theme.json"
    if [ -e "$theme" ]; then
      ${appThemes}/bin/app-themes vscodium || true
    fi
  '';

  # The path unit is the live half: Noctalia rewrites the theme JSON on every
  # wallpaper change, and the oneshot re-syncs the settings block. Both are
  # wanted by graphical-session so a fresh login starts from current colors.
  systemd.user.services.vscodium-noctalia-theme = {
    Unit.Description = "Mirror the Noctalia theme into VSCodium's live colors";
    Service = {
      Type = "oneshot";
      ExecStart = "${appThemes}/bin/app-themes vscodium";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.paths.vscodium-noctalia-theme = {
    Unit.Description = "Re-sync VSCodium when Noctalia rewrites its theme";
    Path = {
      PathChanged = "%h/.vscode-oss/extensions/noctalia.noctaliatheme-0.0.5/themes/NoctaliaTheme-color-theme.json";
      # systemd would derive this from the unit name; be explicit so the link
      # between the watcher and the oneshot is visible.
      Unit = "vscodium-noctalia-theme.service";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # Zen/Firefox reads userChrome.css only at startup, so the theme choice lives
  # in user.js (applied every start, never rewritten by Zen). The Catppuccin
  # theme stays installed but inactive; the generated userChrome then shows
  # the wallpaper palette without a Miku/Catppuccin background underneath.
  home.activation.zenDefaultTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    profile="$HOME/.var/app/app.zen_browser.zen/.zen/pmem02b2.Default (release)"
    if [ -d "$profile" ]; then
      ${appThemes}/bin/app-themes zen "$profile/user.js" || true
    fi
  '';

  # Vencord watches the themes folder, so the generated wallpaper theme is
  # already live; only the dead online-theme link needs removing. The helper
  # skips while Vesktop runs, because Vesktop writes settings.json back on exit.
  home.activation.vesktopThemeCleanup = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ${appThemes}/bin/app-themes vesktop || true
  '';
}
