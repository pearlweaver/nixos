#!/usr/bin/env bash
# Exercise the app-themes helper against throwaway fixtures.
# No Nix, no live session: every path is overridden through APP_THEMES_*.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
py="$here/../app-themes.py"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0
ok()   { printf 'ok   %s\n' "$1"; }
bad()  { printf 'FAIL %s\n' "$1"; fail=1; }
count() { grep -c -- "$1" "$2" || true; }

# fixture: theme with two colors
cat >"$tmp/theme.json" <<'JSON'
{"colors": {"editor.background": "#141219", "editor.foreground": "#e6e0eb"}}
JSON

# 1. replaces a stale block and keeps the rest
cat >"$tmp/settings.json" <<'JSON'
{
/* sekaipop:begin */ "workbench.colorCustomizations": { "editor.background": "#162a34" }, /* sekaipop:end */
    "workbench.colorTheme": "NoctaliaTheme",
    "editor.fontSize": 14
}
JSON
APP_THEMES_THEME_JSON="$tmp/theme.json" APP_THEMES_VSCODIUM_SETTINGS="$tmp/settings.json" \
  python3 "$py" vscodium
[ "$(count 'sekaipop:begin' "$tmp/settings.json")" = 1 ] && ok 'single block' || bad 'single block'
grep -q '#141219' "$tmp/settings.json" && ok 'theme color applied' || bad 'theme color applied'
grep -q '"editor.fontSize": 14' "$tmp/settings.json" && ok 'rest preserved' || bad 'rest preserved'

# 2. idempotent
APP_THEMES_THEME_JSON="$tmp/theme.json" APP_THEMES_VSCODIUM_SETTINGS="$tmp/settings.json" \
  python3 "$py" vscodium
[ "$(count 'sekaipop:begin' "$tmp/settings.json")" = 1 ] && ok 'idempotent' || bad 'idempotent'

# 3. removes the block for a foreign theme
cat >"$tmp/foreign.json" <<'JSON'
{
/* sekaipop:begin */ "workbench.colorCustomizations": { "editor.background": "#162a34" }, /* sekaipop:end */
    "workbench.colorTheme": "Default Dark+"
}
JSON
APP_THEMES_THEME_JSON="$tmp/theme.json" APP_THEMES_VSCODIUM_SETTINGS="$tmp/foreign.json" \
  python3 "$py" vscodium
[ "$(count 'sekaipop:begin' "$tmp/foreign.json")" = 0 ] && ok 'foreign theme untouched' || bad 'foreign theme untouched'

# 4. inserts a block when absent
printf '{\n    "workbench.colorTheme": "NoctaliaTheme"\n}\n' >"$tmp/fresh.json"
APP_THEMES_THEME_JSON="$tmp/theme.json" APP_THEMES_VSCODIUM_SETTINGS="$tmp/fresh.json" \
  python3 "$py" vscodium
[ "$(count 'sekaipop:begin' "$tmp/fresh.json")" = 1 ] && ok 'block inserted' || bad 'block inserted'

# 5. vesktop cleanup
cat >"$tmp/vesktop.json" <<'JSON'
{"useQuickCss": true, "themeLinks": ["https://github.com/InioX/matugen-themes/blob/main/templates/midnight-discord.css"], "enabledThemes": []}
JSON
APP_THEMES_VESKTOP_SETTINGS="$tmp/vesktop.json" APP_THEMES_SKIP_RUNNING_CHECK=1 \
  python3 "$py" vesktop
python3 - "$tmp/vesktop.json" <<'PY' && ok 'vesktop cleaned' || bad 'vesktop cleaned'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["themeLinks"] == []
assert d["enabledThemes"] == ["midnight-discord.css"]
assert d["useQuickCss"] is True
PY

# 6. zen prefs are added once
: >"$tmp/user.js"
APP_THEMES_ZEN_USER_JS="$tmp/user.js" python3 "$py" zen
APP_THEMES_ZEN_USER_JS="$tmp/user.js" python3 "$py" zen
[ "$(count 'extensions.activeThemeID' "$tmp/user.js")" = 1 ] && ok 'zen theme pref once' || bad 'zen theme pref once'
[ "$(count 'toolkit.legacyUserProfileCustomizations.stylesheets' "$tmp/user.js")" = 1 ] && ok 'zen css pref once' || bad 'zen css pref once'

exit "$fail"
