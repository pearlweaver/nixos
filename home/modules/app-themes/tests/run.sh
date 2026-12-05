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

# 7. antigravity inserts the block into a fresh settings file
printf '{\n    "workbench.colorTheme": "NoctaliaTheme"\n}\n' >"$tmp/ag-fresh.json"
APP_THEMES_ANTIGRAVITY_THEME_JSON="$tmp/theme.json" APP_THEMES_ANTIGRAVITY_SETTINGS="$tmp/ag-fresh.json" \
  python3 "$py" antigravity
[ "$(count 'sekaipop:begin' "$tmp/ag-fresh.json")" = 1 ] && ok 'antigravity block inserted' || bad 'antigravity block inserted'
grep -q '#141219' "$tmp/ag-fresh.json" && ok 'antigravity color applied' || bad 'antigravity color applied'

# 8. antigravity replaces a stale block, then is idempotent
cat >"$tmp/ag-stale.json" <<'JSON'
{
/* sekaipop:begin */ "workbench.colorCustomizations": { "editor.background": "#000000" }, /* sekaipop:end */
    "workbench.colorTheme": "NoctaliaTheme"
}
JSON
for _ in 1 2; do
  APP_THEMES_ANTIGRAVITY_THEME_JSON="$tmp/theme.json" APP_THEMES_ANTIGRAVITY_SETTINGS="$tmp/ag-stale.json" \
    python3 "$py" antigravity
done
[ "$(count 'sekaipop:begin' "$tmp/ag-stale.json")" = 1 ] && ok 'antigravity idempotent' || bad 'antigravity idempotent'
grep -q '#000000' "$tmp/ag-stale.json" && bad 'antigravity stale color replaced' || ok 'antigravity stale color replaced'

# 9. antigravity removes the block for a foreign theme
cat >"$tmp/ag-foreign.json" <<'JSON'
{
/* sekaipop:begin */ "workbench.colorCustomizations": { "editor.background": "#162a34" }, /* sekaipop:end */
    "workbench.colorTheme": "Default Dark+"
}
JSON
APP_THEMES_ANTIGRAVITY_THEME_JSON="$tmp/theme.json" APP_THEMES_ANTIGRAVITY_SETTINGS="$tmp/ag-foreign.json" \
  python3 "$py" antigravity
[ "$(count 'sekaipop:begin' "$tmp/ag-foreign.json")" = 0 ] && ok 'antigravity foreign theme untouched' || bad 'antigravity foreign theme untouched'

# 10. antigravity ignores the vscodium env vars
printf '{\n    "workbench.colorTheme": "NoctaliaTheme"\n}\n' >"$tmp/vs-untouched.json"
cp "$tmp/vs-untouched.json" "$tmp/vs-untouched.before"
APP_THEMES_THEME_JSON="$tmp/theme.json" APP_THEMES_VSCODIUM_SETTINGS="$tmp/vs-untouched.json" \
APP_THEMES_ANTIGRAVITY_THEME_JSON="$tmp/theme.json" APP_THEMES_ANTIGRAVITY_SETTINGS="$tmp/ag-fresh.json" \
  python3 "$py" antigravity
cmp -s "$tmp/vs-untouched.json" "$tmp/vs-untouched.before" && ok 'antigravity ignores vscodium env' || bad 'antigravity ignores vscodium env'

# 11. a missing theme file is a no-op that still exits 0
cp "$tmp/ag-fresh.json" "$tmp/ag-missing.before"
if APP_THEMES_ANTIGRAVITY_THEME_JSON="$tmp/nope.json" APP_THEMES_ANTIGRAVITY_SETTINGS="$tmp/ag-fresh.json" \
  python3 "$py" antigravity; then
  cmp -s "$tmp/ag-fresh.json" "$tmp/ag-missing.before" && ok 'antigravity missing theme no-op' || bad 'antigravity missing theme no-op'
else
  bad 'antigravity missing theme exits 0'
fi

# 12. a missing settings file is a no-op that still exits 0
if APP_THEMES_ANTIGRAVITY_THEME_JSON="$tmp/theme.json" APP_THEMES_ANTIGRAVITY_SETTINGS="$tmp/ag-none.json" \
  python3 "$py" antigravity; then
  [ ! -e "$tmp/ag-none.json" ] && ok 'antigravity missing settings no-op' || bad 'antigravity missing settings no-op'
else
  bad 'antigravity missing settings exits 0'
fi

exit "$fail"
