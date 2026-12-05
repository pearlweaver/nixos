#!/usr/bin/env python3
"""Push the Noctalia wallpaper palette into apps that do not watch it.

Four jobs, one per app:

  vscodium   Mirror the rendered NoctaliaTheme ``colors`` into VSCodium's
             ``workbench.colorCustomizations``. VS Code applies that setting
             live, so a wallpaper change repaints the window without a reload.
             The block keeps SekaiPop's markers, so its helper and this script
             own the same region. A different ``workbench.colorTheme`` means the
             block is removed instead: this must never hijack a theme the user
             picked.

  antigravity
             The same block, in the same format, for Antigravity IDE: it is a VS
             Code fork, so it honours ``workbench.colorCustomizations`` exactly
             like VSCodium does. Only the paths differ; both share ``editor()``.

  zen <path> Zen/Firefox reads ``userChrome.css`` only at startup, so the
             theme choice lives in ``user.js`` (applied every start and never
             rewritten by Zen). Sets the default theme and the legacy
             stylesheets pref idempotently.

  vesktop    Vencord already watches the themes folder, so the generated theme
             is live. Only the dead online-theme link needs removing. Skipped
             while Vesktop runs: it writes settings.json back on exit.

Every path can be overridden with APP_THEMES_* for the tests in tests/run.sh.
"""

import json
import os
import re
import sys
import tempfile

BEGIN = "/* sekaipop:begin */"
END = "/* sekaipop:end */"
THEME_NAME = "NoctaliaTheme"
VESKTOP_THEME = "midnight-discord.css"

HOME = os.path.expanduser("~")
DEFAULT_THEME = os.path.join(
    HOME,
    ".vscode-oss/extensions/noctalia.noctaliatheme-0.0.5/themes/NoctaliaTheme-color-theme.json",
)
DEFAULT_SETTINGS = os.path.join(HOME, ".config/VSCodium/User/settings.json")
# Noctalia's community template installs the IDE extension into this directory
# itself, so the theme JSON only appears after the user has picked it once.
DEFAULT_ANTIGRAVITY_THEME = os.path.join(
    HOME,
    ".antigravity-ide/extensions/noctalia.noctaliatheme-0.0.5-universal/themes/NoctaliaTheme-color-theme.json",
)
DEFAULT_ANTIGRAVITY_SETTINGS = os.path.join(HOME, ".config/Antigravity IDE/User/settings.json")
DEFAULT_VESKTOP = os.path.join(HOME, ".config/vesktop/settings/settings.json")

ZEN_PREFS = (
    ("extensions.activeThemeID", '"default-theme@mozilla.org"'),
    ("toolkit.legacyUserProfileCustomizations.stylesheets", "true"),
)


def _path(env, default):
    return os.environ.get(env) or default


def _read(path):
    try:
        with open(path, "r", encoding="utf-8") as handle:
            return handle.read()
    except FileNotFoundError:
        return None


def _write_atomic(path, text):
    directory = os.path.dirname(path) or "."
    fd, tmp = tempfile.mkstemp(prefix=".app-themes-", dir=directory, text=True)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def _backup_once(path, text):
    backup = path + ".before-noctalia"
    if not os.path.exists(backup):
        _write_atomic(backup, text)


def editor(theme_path, settings_path):
    """Sync the Noctalia palette into a VS Code-family ``settings.json``.

    VSCodium and Antigravity IDE are the same fork underneath, so the marker
    block, the foreign-theme removal and the backup all live here once. Callers
    only choose the two paths.
    """
    theme_text = _read(theme_path)
    if theme_text is None:
        return 0
    try:
        colors = json.loads(theme_text).get("colors") or {}
    except json.JSONDecodeError:
        return 0
    if not colors:
        return 0

    text = _read(settings_path)
    if text is None:
        return 0

    match = re.search(r'"workbench\.colorTheme"\s*:\s*"([^"]*)"', text)
    active = match.group(1) if match else None

    pattern = re.escape(BEGIN) + r".*?" + re.escape(END)

    if active != THEME_NAME:
        new = re.sub(pattern, "", text, flags=re.S)
        new = re.sub(r"\n{3,}", "\n\n", new)
        if new != text:
            _backup_once(settings_path, text)
            _write_atomic(settings_path, new)
        return 0

    block = BEGIN + ' "workbench.colorCustomizations": ' + json.dumps(colors, indent=4) + ", " + END
    if re.search(pattern, text, flags=re.S):
        new = re.sub(pattern, lambda _: block, text, count=1, flags=re.S)
    else:
        brace = text.find("{")
        if brace < 0:
            return 1
        new = text[: brace + 1] + "\n" + block + text[brace + 1 :]

    if new != text:
        _backup_once(settings_path, text)
        _write_atomic(settings_path, new)
    return 0


def vscodium():
    return editor(
        _path("APP_THEMES_THEME_JSON", DEFAULT_THEME),
        _path("APP_THEMES_VSCODIUM_SETTINGS", DEFAULT_SETTINGS),
    )


def antigravity():
    # Deliberately its own env vars: the two editors have different roots, and
    # one service must never write the other's settings because of a shared
    # override.
    return editor(
        _path("APP_THEMES_ANTIGRAVITY_THEME_JSON", DEFAULT_ANTIGRAVITY_THEME),
        _path("APP_THEMES_ANTIGRAVITY_SETTINGS", DEFAULT_ANTIGRAVITY_SETTINGS),
    )


def zen(path):
    if not path:
        path = _path("APP_THEMES_ZEN_USER_JS", "")
    if not path:
        return 1
    text = _read(path)
    if text is None:
        if not os.path.isdir(os.path.dirname(path)):
            return 0
        text = ""

    lines = text.splitlines()
    changed = False
    for key, value in ZEN_PREFS:
        line = 'user_pref("%s", %s);' % (key, value)
        line_pattern = re.compile(r'^\s*user_pref\("%s"\s*,.*\);\s*$' % re.escape(key))
        for index, existing in enumerate(lines):
            if line_pattern.match(existing):
                if existing != line:
                    lines[index] = line
                    changed = True
                break
        else:
            lines.append(line)
            changed = True

    if changed:
        _write_atomic(path, "\n".join(lines) + "\n")
    return 0


def _vesktop_running():
    if os.environ.get("APP_THEMES_SKIP_RUNNING_CHECK") == "1":
        return False
    try:
        pids = os.listdir("/proc")
    except OSError:
        return False
    for pid in pids:
        if not pid.isdigit():
            continue
        try:
            with open("/proc/%s/comm" % pid, "r", encoding="utf-8") as handle:
                comm = handle.read().strip().lower()
        except OSError:
            continue
        if comm in ("vesktop", "vesktop-bin"):
            return True
    return False


def vesktop():
    path = _path("APP_THEMES_VESKTOP_SETTINGS", DEFAULT_VESKTOP)
    if _vesktop_running():
        print("app-themes: Vesktop is running; leaving its settings alone", file=sys.stderr)
        return 0

    text = _read(path)
    if text is None:
        return 0
    try:
        data = json.loads(text)
    except json.JSONDecodeError:
        return 1

    data["themeLinks"] = [
        link
        for link in data.get("themeLinks", [])
        if not ("github.com" in link and "/blob/" in link)
    ]
    enabled = list(data.get("enabledThemes", []))
    if VESKTOP_THEME not in enabled:
        enabled.append(VESKTOP_THEME)
    data["enabledThemes"] = enabled
    data["useQuickCss"] = True

    new = json.dumps(data, indent=4) + "\n"
    if new != text:
        _backup_once(path, text)
        _write_atomic(path, new)
    return 0


def main(argv):
    if len(argv) < 2:
        print("usage: app-themes {vscodium|antigravity|zen [path]|vesktop}", file=sys.stderr)
        return 2
    command = argv[1]
    if command == "vscodium":
        return vscodium()
    if command == "antigravity":
        return antigravity()
    if command == "zen":
        return zen(argv[2] if len(argv) > 2 else "")
    if command == "vesktop":
        return vesktop()
    print("app-themes: unknown command %r" % command, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
