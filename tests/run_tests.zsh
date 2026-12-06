#!/usr/bin/env zsh
# Comprehensive hermetic & live dry-run test suite for `zsh-macos-apps`.
# Runs in `zsh -f` inside an isolated 0700 temp directory with a mock `open` recorder
# (zero GUI windows opened, zero host dotfile mutations).
# SPDX-License-Identifier: MIT

emulate -L zsh
setopt err_exit pipe_fail extended_glob typeset_silent no_short_loops

REPO_DIR="${0:A:h:h}"
PLUGIN_ENTRY="$REPO_DIR/zsh-macos-apps.plugin.zsh"
CORE_SCRIPT="$REPO_DIR/macos-apps.zsh"
ZIM_ENTRY="$REPO_DIR/init.zsh"

# Resolve current Zsh binary portably (never hardcode `/bin/zsh`; avoid Oh My Zsh's `$ZSH` dir).
ZSH_BIN=""
if [[ -n "${ZSH:-}" && -f "$ZSH" && -x "$ZSH" ]]; then
  ZSH_BIN="$ZSH"
elif (( $+commands[zsh] )); then
  ZSH_BIN="${commands[zsh]}"
else
  ZSH_BIN="/bin/zsh"
fi

TEST_TMP="$(command mktemp -d "${TMPDIR:-/tmp}/zsh-macos-apps-test.XXXXXX")"
command chmod 700 "$TEST_TMP"
trap 'command chmod -R u+w "$TEST_TMP" 2>/dev/null || true; command rm -rf "$TEST_TMP"' EXIT INT TERM

typeset -gi PASS_COUNT=0
typeset -gi FAIL_COUNT=0

pass() {
  (( PASS_COUNT++ )) || true
  print -r -- "  [PASS] $1"
}

fail() {
  (( FAIL_COUNT++ )) || true
  print -u2 -r -- "  [FAIL] $1"
  if (( $# > 1 )); then
    print -u2 -r -- "         detail: $2"
  fi
}

assert_eq() {
  local actual="$1" expected="$2" label="$3"
  if [[ "$actual" == "$expected" ]]; then
    pass "$label"
  else
    fail "$label" "expected=[$expected] actual=[$actual]"
  fi
}

assert_ne() {
  local actual="$1" unexpected="$2" label="$3"
  if [[ "$actual" != "$unexpected" ]]; then
    pass "$label"
  else
    fail "$label" "unexpectedly equal to [$unexpected]"
  fi
}

assert_contains() {
  local haystack="$1" needle="$2" label="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    pass "$label"
  else
    fail "$label" "missing [$needle] in [$haystack]"
  fi
}

assert_not_contains() {
  local haystack="$1" needle="$2" label="$3"
  if [[ "$haystack" != *"$needle"* ]]; then
    pass "$label"
  else
    fail "$label" "unexpectedly found [$needle] in [$haystack]"
  fi
}

# Read file text cleanly inside a function so `zsh -n` produces zero top-level `$(<...)` warnings.
read_text() {
  print -r -- "$(<"$1")"
}

last_open() {
  print -r -- "$(<"$OPEN_LOG")"
}

# Build hermetic mock filesystem with System apps, Cryptex Safari symlink, Installed apps, and mock `open`.
MOCK_ROOT="$TEST_TMP/root"
MOCK_SYS="$MOCK_ROOT/System/Applications"
MOCK_SYS_UTIL="$MOCK_ROOT/System/Applications/Utilities"
MOCK_CRYPTEX="$MOCK_ROOT/System/Volumes/Preboot/Cryptexes/App/System/Applications"
MOCK_APPS="$MOCK_ROOT/Applications"
MOCK_USER_APPS="$MOCK_ROOT/Users/tester/Applications"
MOCK_BIN="$TEST_TMP/bin"
OPEN_LOG="$TEST_TMP/open.log"

command mkdir -p "$MOCK_SYS" "$MOCK_SYS_UTIL" "$MOCK_CRYPTEX" "$MOCK_APPS" "$MOCK_USER_APPS" "$MOCK_BIN"

make_mock_app() {
  local bundle="$1" schemes="${2:-}"
  command mkdir -p "$bundle/Contents/MacOS"
  if [[ -n "$schemes" ]]; then
    cat > "$bundle/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleURLTypes</key>
  <array><dict><key>CFBundleURLSchemes</key><array><string>${schemes}</string></array></dict></array>
</dict></plist>
EOF
  else
    cat > "$bundle/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundlePackageType</key><string>APPL</string></dict></plist>
EOF
  fi
}

# Mock Default macOS Apps
make_mock_app "$MOCK_CRYPTEX/Safari.app" "https"
make_mock_app "$MOCK_SYS/Preview.app"
make_mock_app "$MOCK_SYS/TextEdit.app"
make_mock_app "$MOCK_SYS/Calculator.app"
make_mock_app "$MOCK_SYS/System Settings.app"
make_mock_app "$MOCK_SYS/QuickTime Player.app" "https"
make_mock_app "$MOCK_SYS/Mail.app"
make_mock_app "$MOCK_SYS/Music.app"
make_mock_app "$MOCK_SYS_UTIL/Activity Monitor.app"

# Mock Non-Default Installed Apps
make_mock_app "$MOCK_APPS/Google Chrome.app" "https"
make_mock_app "$MOCK_APPS/Tor Browser.app" "https"
make_mock_app "$MOCK_APPS/Ghostty.app"
make_mock_app "$MOCK_APPS/NotesEditor.app"
make_mock_app "$MOCK_APPS/Firefox.app" "https"
make_mock_app "$MOCK_APPS/CustomBrowser.app" "https"
make_mock_app "$MOCK_APPS/1Password.app"
make_mock_app "$MOCK_USER_APPS/O'Reilly Reader.app"
# Cryptex-style Safari symlink in /Applications -> must dedup into default, NEVER installed
command ln -s "$MOCK_CRYPTEX/Safari.app" "$MOCK_APPS/Safari.app"
# Symlinked non-default app (Nix / Home Manager / Homebrew style) -> must be discovered via (N-/)
MOCK_NIX_STORE="$TEST_TMP/nix-store"
make_mock_app "$MOCK_NIX_STORE/NixEditor.app"
command ln -s "$MOCK_NIX_STORE/NixEditor.app" "$MOCK_USER_APPS/NixEditor.app"
# Adversarial / edge-case bundle names
make_mock_app "$MOCK_APPS/-rf.app"
make_mock_app "$MOCK_APPS/..app"
make_mock_app "$MOCK_APPS/0.app"
make_mock_app "$MOCK_APPS/123.app"
make_mock_app "$MOCK_APPS/日本語.app"

# Mock `/usr/bin/open` recorder and colliding `$PATH` binaries (`mail`, `firefox`)
{
  print -r -- "#!/usr/bin/env zsh"
  print -r -- "print -r -- \"\${(j:|:)@}\" >| ${OPEN_LOG:q}"
} >| "$MOCK_BIN/mock-open"
command chmod +x "$MOCK_BIN/mock-open"

for bin_name in mail firefox; do
  print -r -- "#!/bin/sh\nexit 0" >| "$MOCK_BIN/$bin_name"
  command chmod +x "$MOCK_BIN/$bin_name"
done

print -r -- "=== Suite 1: Entrypoints, LICENSE, Non-Darwin Guard & Silent Startup ==="
local -a root_plugin_files=("$REPO_DIR"/*.plugin.zsh(N))
assert_eq "${#root_plugin_files}" "1" "Exactly one *.plugin.zsh entrypoint at repo root"
assert_eq "${root_plugin_files[1]:t}" "zsh-macos-apps.plugin.zsh" "Single root plugin file is zsh-macos-apps.plugin.zsh"
[[ -f "$CORE_SCRIPT" ]] && pass "Core implementation exists at macos-apps.zsh" || fail "macos-apps.zsh missing"
[[ -f "$ZIM_ENTRY" ]] && pass "Zimfw entrypoint exists at init.zsh" || fail "init.zsh missing"
assert_contains "$(read_text "$REPO_DIR/LICENSE")" "Copyright (c) 2026 dstadulis" "LICENSE contains valid copyright holder (dstadulis)"

# Non-Darwin early-return guard (`OSTYPE=linux-gnu`)
linux_guard_out="$(
  "$ZSH_BIN" -fc '
    OSTYPE="linux-gnu"
    unset ZSH_MACOS_APPS_FORCE_OS PMSPEC
    orig_fpath="${(j:|:)fpath}"
    source "$1"
    source "$2"
    source "$3"
    rc=$?
    same=0
    [[ "${(j:|:)fpath}" == "$orig_fpath" ]] && same=1
    print -r -- "rc=$rc apps=${+MACOS_APPS} pmspec=${+PMSPEC} fpath_same=$same"
  ' -- "$PLUGIN_ENTRY" "$ZIM_ENTRY" "$CORE_SCRIPT" 2>&1
)"
assert_eq "$linux_guard_out" "rc=0 apps=0 pmspec=0 fpath_same=1" "OSTYPE=linux-gnu cleanly no-ops on all entrypoints without mutating PMSPEC/fpath"

# Powerlevel10k silent startup under strict options
startup_out="$(
  PATH="$MOCK_BIN:/usr/bin:/bin" \
  ZSH_MACOS_APPS_FORCE_OS=1 \
  ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open" \
  "$ZSH_BIN" -fc '
    setopt warn_create_global warn_nested_var no_unset
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1" "$2" "$3")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$4" "$5")
    ZSH_MACOS_APPS_MAP_INSTALLED=1
    source "$6"
  ' -- "$MOCK_SYS" "$MOCK_SYS_UTIL" "$MOCK_CRYPTEX" "$MOCK_APPS" "$MOCK_USER_APPS" "$PLUGIN_ENTRY" 2>&1
)"
assert_eq "$startup_out" "" "Zero stdout/stderr during plugin load under strict Zsh opts (Powerlevel10k safe)"

# Verify default user scan dirs include JetBrains Toolbox, Chrome Apps.localized, and $HOME/Applications precedence
default_dirs_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=()
    unset ZSH_MACOS_APPS_USER_DIRS
    ZSH_MACOS_APPS_ENABLE_DEFAULT=0
    ZSH_MACOS_APPS_MAP_INSTALLED=0
    source "$1"
    print -r -- "first=${_MACOS_APPS_EFFECTIVE_USER_DIRS[1]}"
    print -r -- "all=${(j:|:)_MACOS_APPS_EFFECTIVE_USER_DIRS}"
  ' -- "$PLUGIN_ENTRY" 2>&1
)"
assert_contains "$default_dirs_out" "first=$HOME/Applications" "Default user scan dirs prioritize \$HOME/Applications ahead of /Applications"
assert_contains "$default_dirs_out" "$HOME/Applications/JetBrains Toolbox" "Default user scan dirs include JetBrains Toolbox"
assert_contains "$default_dirs_out" "$HOME/Applications/Chrome Apps.localized" "Default user scan dirs include Chrome Apps.localized"

# PMSPEC + init.zsh + zsh_macos_apps_plugin_unload verification
pmspec_out="$(
  PATH="$MOCK_BIN:/usr/bin:/bin" \
  ZSH_MACOS_APPS_FORCE_OS=1 \
  ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open" \
  "$ZSH_BIN" -fc '
    typeset -g PMSPEC="0fbisPu"
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=()
    source "$2"
    has_func_in_fpath=0
    has_comp_in_fpath=0
    for d in "${fpath[@]}"; do
      [[ "$d" == "$ZSH_MACOS_APPS_DIR/functions" ]] && has_func_in_fpath=1
      [[ "$d" == "$ZSH_MACOS_APPS_DIR/completions" ]] && has_comp_in_fpath=1
    done
    print -r -- "pmspec_f_skip_func=$has_func_in_fpath comp_added=$has_comp_in_fpath safari_loaded=${+functions[safari]}"
    zsh_macos_apps_plugin_unload
    comp_after=0
    for d in "${fpath[@]}"; do
      [[ "$d" == *"/zsh-macos-apps/"* ]] && comp_after=1
    done
    print -r -- "after_unload safari=${+functions[safari]} dispatch=${+functions[_macos_apps_dispatch]} apps=${+MACOS_APPS} fpath_leaked=$comp_after pmspec_kept=${+PMSPEC}"
  ' -- "$MOCK_CRYPTEX" "$ZIM_ENTRY" 2>&1
)"
assert_contains "$pmspec_out" "pmspec_f_skip_func=0 comp_added=1 safari_loaded=1" "PMSPEC with f skips adding functions/ to fpath; init.zsh loads cleanly"
assert_contains "$pmspec_out" "after_unload safari=0 dispatch=0 apps=0 fpath_leaked=0 pmspec_kept=1" "zsh_macos_apps_plugin_unload tears down functions, fpath, globals while preserving caller PMSPEC"

# Load into current test shell with mock directories (default: ZSH_MACOS_APPS_MAP_INSTALLED=0)
PATH="$MOCK_BIN:/usr/bin:/bin"
ZSH_MACOS_APPS_FORCE_OS=1
ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open"
typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$MOCK_SYS" "$MOCK_SYS_UTIL" "$MOCK_CRYPTEX")
typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$MOCK_APPS" "$MOCK_USER_APPS")
ZSH_MACOS_APPS_MAP_INSTALLED=0

# Pre-existing OMZ `macos` function `music` should never be clobbered
function music() { print -r -- "omz-music-cli"; }
setopt aliases

source "$PLUGIN_ENTRY"

assert_eq "${MACOS_DEFAULT_APPS[safari]}" "${MOCK_CRYPTEX:A}/Safari.app" "Default Safari.app discovered"
assert_eq "${#MACOS_INSTALLED_APPS}" "0" "Non-default installed map disabled by default when ZSH_MACOS_APPS_MAP_INSTALLED=0"
assert_eq "${+functions[ghostty]}" "0" "Non-default app ghostty not bound when ZSH_MACOS_APPS_MAP_INSTALLED=0"
assert_eq "${+builtins[stat]}" "0" "External /usr/bin/stat not shadowed by zsh/stat builtin"
assert_eq "${+builtins[mkdir]}" "0" "External mkdir not shadowed by zsh/files"
local -a expected_terms=(Alacritty.app Ghostty.app Hyper.app Rio.app Tabby.app Terminal.app Warp.app Wave.app WezTerm.app iTerm.app iTerm2.app kitty.app)
assert_eq "${(j:,:)${(@ko)_MACOS_APPS_TERMINALS}}" "${(j:,:)${(@o)expected_terms}}" "_MACOS_APPS_TERMINALS contains only standard cross-user terminal bundles"

print -r -- "=== Suite 2: Safari Bare-Domain, Localhost, LAN, File, Glob & Flag Dispatch ==="
safari example.com
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|https://example.com" "\$ safari example.com -> open -a Safari.app https://example.com"

safari
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app" "\$ safari (zero args) -> open -a Safari.app"

safari news.ycombinator.com/newest
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|https://news.ycombinator.com/newest" "Bare domain with path -> https://"

safari localhost:3000/api
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|http://localhost:3000/api" "localhost:3000 -> http://"

safari :5173/app
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|http://localhost:5173/app" ":5173 port shorthand -> http://localhost:5173/app"

safari 127.0.0.1:8080
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|http://127.0.0.1:8080" "127.0.0.1:8080 -> http://"

safari 172.16.0.5:8080
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|http://172.16.0.5:8080" "Private RFC1918 172.16.0.5 -> http://"

safari 1.1.1.1
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|https://1.1.1.1" "Public IPv4 1.1.1.1 -> https://"

safari example.onion
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|http://example.onion" ".onion domain -> http://"

safari nas:5000
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|http://nas:5000" "Single-label LAN host:port nas:5000 -> http://nas:5000"

safari router:8080/admin
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|http://router:8080/admin" "Single-label LAN host:port with path -> http://router:8080/admin"

safari nas:443
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|https://nas:443" "Single-label LAN host:443 -> https://nas:443"

eval 'safari example.com/search?q=zsh [::1]:8080'
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|https://example.com/search?q=zsh|http://[::1]:8080" "noglob preserves unquoted ? and [::1]:8080"

eval 'safari example.com/search?q=[unclosed'
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|https://example.com/search?q=[unclosed" "noglob handles unbalanced [ in URL without bad-pattern error"

safari -g -n example.com --args --private-window
assert_eq "$(last_open)" "-g|-n|-a|${MOCK_CRYPTEX:A}/Safari.app|https://example.com|--args|--private-window" "open flags (-g -n) and --args ordered canonically"

safari -gn example.com
assert_eq "$(last_open)" "-gn|-a|${MOCK_CRYPTEX:A}/Safari.app|https://example.com" "Combined short open flags (-gn) placed before -a"

# Combined/attached `-u`, force_url bypass of URL_SHORTHAND=0 and non-HTTP apps, `-s`, and `-e`/`-t` rejection
safari -uexample.com
assert_eq "$(last_open)" "-u|https://example.com|-a|${MOCK_CRYPTEX:A}/Safari.app" "Attached -uexample.com forces URL normalization"

safari -gu example.com
assert_eq "$(last_open)" "-g|-u|https://example.com|-a|${MOCK_CRYPTEX:A}/Safari.app" "Combined -gu example.com splits flags and forces URL normalization"

safari -guexample.com
assert_eq "$(last_open)" "-g|-u|https://example.com|-a|${MOCK_CRYPTEX:A}/Safari.app" "Combined attached -guexample.com splits flags and forces URL normalization"

ZSH_MACOS_APPS_URL_SHORTHAND=0 safari -u example.com
assert_eq "$(last_open)" "-u|https://example.com|-a|${MOCK_CRYPTEX:A}/Safari.app" "Explicit -u forces URL normalization even when ZSH_MACOS_APPS_URL_SHORTHAND=0"

preview -u example.com
assert_eq "$(last_open)" "-u|https://example.com|-a|${MOCK_SYS:A}/Preview.app" "Explicit -u forces URL normalization even for non-HTTP app (preview)"

safari -hs macosx stdio.h
assert_eq "$(last_open)" "-h|-s|macosx|-a|${MOCK_CRYPTEX:A}/Safari.app|stdio.h" "Combined -hs macosx handled properly"

err_e="$(safari -e foo.txt 2>&1)" && rc_e=0 || rc_e=$?
assert_eq "$rc_e" "2" "Conflicting -e rejected with exit 2"
assert_contains "$err_e" "conflicts with '-a" "Conflicting -e emits clear diagnostic"

err_t="$(safari -t foo.txt 2>&1)" && rc_t=0 || rc_t=$?
assert_eq "$rc_t" "2" "Conflicting -t rejected with exit 2"
assert_contains "$err_t" "conflicts with '-a" "Conflicting -t emits clear diagnostic"

err_ge="$(safari -ge foo.txt 2>&1)" && rc_ge=0 || rc_ge=$?
assert_eq "$rc_ge" "2" "Combined conflicting -ge rejected with exit 2"

err_a="$(safari --print-cmd -a Preview example.com 2>&1)" && rc_a=0 || rc_a=$?
assert_eq "$rc_a" "2" "Conflicting -a rejected with exit 2"
assert_contains "$err_a" "conflicts with '-a" "Conflicting -a emits clear diagnostic"

err_a_att="$(safari --print-cmd -aPreview example.com 2>&1)" && rc_a_att=0 || rc_a_att=$?
assert_eq "$rc_a_att" "2" "Attached conflicting -aPreview rejected with exit 2"

err_ga="$(safari --print-cmd -ga Preview example.com 2>&1)" && rc_ga=0 || rc_ga=$?
assert_eq "$rc_ga" "2" "Combined conflicting -ga rejected with exit 2"

err_b="$(safari --print-cmd -b com.apple.Safari example.com 2>&1)" && rc_b=0 || rc_b=$?
assert_eq "$rc_b" "2" "Conflicting -b rejected with exit 2"
assert_contains "$err_b" "conflicts with '-a" "Conflicting -b emits clear diagnostic"

err_b_att="$(safari --print-cmd -bcom.apple.Safari example.com 2>&1)" && rc_b_att=0 || rc_b_att=$?
assert_eq "$rc_b_att" "2" "Attached conflicting -bcom.apple.Safari rejected with exit 2"

err_gb="$(safari --print-cmd -gb com.apple.Safari example.com 2>&1)" && rc_gb=0 || rc_gb=$?
assert_eq "$rc_gb" "2" "Combined conflicting -gb rejected with exit 2"

args_b_out="$(safari --print-cmd example.com --args -b foo 2>&1)"
assert_contains "$args_b_out" "https://example.com --args -b foo" "Flags -a/-b after --args are forwarded cleanly without conflict"

# Local file precedence & globbing
WORK_FILES="$TEST_TMP/work"
command mkdir -p "$WORK_FILES"
print -r -- "<html></html>" >| "$WORK_FILES/example.com"
print -r -- "<html>1</html>" >| "$WORK_FILES/a.html"
print -r -- "<html>2</html>" >| "$WORK_FILES/b.html"
print -r -- "text" >| "$WORK_FILES/-dash.txt"

builtin pushd -q "$WORK_FILES"
safari example.com
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|example.com" "Existing local file named example.com takes precedence over https://"

safari -u example.com
assert_eq "$(last_open)" "-u|https://example.com|-a|${MOCK_CRYPTEX:A}/Safari.app" "Explicit -u keeps URL bound to -u and forces URL normalization"

eval 'safari *.html'
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|a.html|b.html" "Local *.html glob still expands under noglob"

safari missing.html
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|missing.html" "Non-existent .html filename is not turned into https://missing.html"

safari main.c
assert_eq "$(last_open)" "-a|${MOCK_CRYPTEX:A}/Safari.app|main.c" "Single-char extension (main.c) is not misclassified as a TLD"

preview a.html
assert_eq "$(last_open)" "-a|${MOCK_SYS:A}/Preview.app|a.html" "\$ preview a.html -> open -a Preview.app a.html"

preview example.org
assert_eq "$(last_open)" "-a|${MOCK_SYS:A}/Preview.app|example.org" "Non-browser app (preview) never rewrites arguments to https://"

textedit -- -dash.txt
assert_eq "$(last_open)" "-a|${MOCK_SYS:A}/TextEdit.app|./-dash.txt" "Leading-dash filename after -- rewritten safely to ./-dash.txt"
builtin popd -q

system-settings
assert_eq "$(last_open)" "-a|${MOCK_SYS:A}/System Settings.app" "Multi-word kebab command: system-settings"
systemsettings
assert_eq "$(last_open)" "-a|${MOCK_SYS:A}/System Settings.app" "Multi-word compact command: systemsettings"
system-preferences
assert_eq "$(last_open)" "-a|${MOCK_SYS:A}/System Settings.app" "Cross-version shorthand: system-preferences -> System Settings.app"
systempreferences
assert_eq "$(last_open)" "-a|${MOCK_SYS:A}/System Settings.app" "Cross-version compact shorthand: systempreferences -> System Settings.app"
quicktime
assert_eq "$(last_open)" "-a|${MOCK_SYS:A}/QuickTime Player.app" "Built-in shorthand: quicktime"

print -r -- "=== Suite 3: Security Hardening (ACE #1, ACE #2, Symlink Clobber, Info.plist) ==="
# ACE #1 PoC: untrusted $(...) in `.app` bundle path hitting `_MACOS_APPS_URL_CAP_CACHE`
ACE1_DIR="$TEST_TMP/ace1_apps"
ACE1_ERR="$TEST_TMP/ace1_stderr.log"
command mkdir -p "$ACE1_DIR"
EVIL_APP="$ACE1_DIR/Evil\$(touch ace1_pwned; echo PWNED_VIA_CACHE >&2).app"
make_mock_app "$EVIL_APP" "https"
ace1_out="$(
  builtin cd -q "$TEST_TMP"
  PATH="$MOCK_BIN:/usr/bin:/bin" \
  ZSH_MACOS_APPS_FORCE_OS=1 \
  ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open" \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=()
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$1")
    ZSH_MACOS_APPS_MAP_INSTALLED=1
    source "$2"
    local -a keys=("${(@k)MACOS_INSTALLED_APPS}")
    cmd_name="${keys[1]}"
    c1="$(macos-apps which "$cmd_name")"
    c2="$(macos-apps which "$cmd_name")"
    d1="$(macos-apps dry-run "$cmd_name" example.com)"
    d2="$(macos-apps dry-run "$cmd_name" example.com)"
    print -r -- "CALL1=$c1"
    print -r -- "CALL2=$c2"
    print -r -- "DRY1=$d1"
    print -r -- "DRY2=$d2"
  ' -- "$ACE1_DIR" "$PLUGIN_ENTRY" 2>"$ACE1_ERR"
)"
[[ ! -e "$TEST_TMP/ace1_pwned" ]] && pass "ACE #1: command substitution in .app bundle path NEVER executes on cache lookup" || fail "ACE #1: command substitution executed!"
assert_eq "$(read_text "$ACE1_ERR")" "" "ACE #1: zero stderr produced on cached URL capability lookup"
assert_contains "$ace1_out" "HTTP/URLs:   yes" "ACE #1: cached URL capability still accurately reports yes"
assert_contains "$ace1_out" "DRY2=" "ACE #1: 2nd dry-run invocation succeeds"
assert_contains "$ace1_out" "https://example.com" "ACE #1: 2nd dry-run invocation normalizes URL accurately"

# ACE #2 PoC: bare glob qualifier `*(e:echo PWNED >&2:)` + Wikipedia URL with parens & query
builtin pushd -q "$WORK_FILES"
ACE2_MARKER="$TEST_TMP/ace2_pwned"
ace2_err1="$(safari --print-cmd "*(e:touch ${ACE2_MARKER}; echo PWNED_GLOB_QUAL >&2:)" 2>&1 >/dev/null)"
assert_eq "$ace2_err1" "" "ACE #2: safari --print-cmd emits zero stderr from bare glob qualifier (e:...:)"
[[ ! -e "$ACE2_MARKER" ]] && pass "ACE #2: safari --print-cmd NEVER executes bare glob qualifier payload" || fail "ACE #2: glob qualifier executed!"
ace2_err2="$(macos-apps dry-run safari "*(e:touch ${ACE2_MARKER}; echo PWNED_GLOB_QUAL >&2:)" 2>&1 >/dev/null)"
assert_eq "$ace2_err2" "" "ACE #2: macos-apps dry-run emits zero stderr from bare glob qualifier (e:...:)"
[[ ! -e "$ACE2_MARKER" ]] && pass "ACE #2: macos-apps dry-run NEVER executes bare glob qualifier payload" || fail "ACE #2: dry-run glob qualifier executed!"
wiki_out="$(safari --print-cmd 'en.wikipedia.org/wiki/Zsh_(shell)?oldid=1' 2>&1)"
assert_contains "$wiki_out" "https://en.wikipedia.org/wiki/Zsh_(shell)?oldid=1" "ACE #2: Wikipedia URL with parens & query normalized cleanly without globbing"
builtin popd -q

# Symlink clobber + mode 0600 under umask 0000 + target-is-symlink refusal + PATH="" safety
SYM_DIR="$TEST_TMP/sym_test"
command mkdir -p "$SYM_DIR"
VICTIM_FILE="$SYM_DIR/victim.txt"
print -r -- "ORIGINAL_VICTIM_CONTENT" >| "$VICTIM_FILE"
MAP_SEC_FILE="$SYM_DIR/map.zsh"
command ln -s "$VICTIM_FILE" "${MAP_SEC_FILE}.tmp.$$"

sec_map_out="$(
  "$ZSH_BIN" -fc '
    ZSH_MACOS_APPS_FORCE_OS=1
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$2")
    ZSH_MACOS_APPS_MAP_INSTALLED=1
    source "$3"
    umask 0000
    PATH=""
    _macos_apps_write_map_file "$4"
    rc=$?
    print -r -- "write_rc=$rc"
  ' -- "$MOCK_CRYPTEX" "$MOCK_APPS" "$PLUGIN_ENTRY" "$MAP_SEC_FILE" 2>&1
)"
assert_eq "$sec_map_out" "write_rc=0" "Secure _macos_apps_write_map_file succeeds under PATH=\"\" and umask 0000"
assert_eq "$(read_text "$VICTIM_FILE")" "ORIGINAL_VICTIM_CONTENT" "Symlink clobber PoC: pre-created .tmp.\$\$ symlink NEVER overwrites victim"
map_perm="$(/bin/ls -ld "$MAP_SEC_FILE")"
assert_contains "$map_perm" "-rw-------" "Persisted map file created with strict 0600 permissions even under umask 0000"

# Target path itself being a symlink must be refused
VICTIM_TARGET="$SYM_DIR/victim2.txt"
print -r -- "DO_NOT_CLOBBER" >| "$VICTIM_TARGET"
SYM_TARGET="$SYM_DIR/link_target.zsh"
command ln -s "$VICTIM_TARGET" "$SYM_TARGET"
sym_target_rc=0
_macos_apps_write_map_file "$SYM_TARGET" || sym_target_rc=$?
assert_ne "$sym_target_rc" "0" "_macos_apps_write_map_file refuses symlink at target_file"
assert_eq "$(read_text "$VICTIM_TARGET")" "DO_NOT_CLOBBER" "Symlink target victim untouched"

# Target path being an existing directory must be refused with clear stderr and zero .tmp.* files left behind
DIR_TARGET="$SYM_DIR/existing_dir"
command mkdir -p "$DIR_TARGET"
dir_target_err="$(_macos_apps_write_map_file "$DIR_TARGET" 2>&1)" && dir_target_rc=0 || dir_target_rc=$?
assert_ne "$dir_target_rc" "0" "_macos_apps_write_map_file refuses existing directory target"
assert_contains "$dir_target_err" "directory" "_macos_apps_write_map_file directory error mentions directory"
local -a dir_leftover=("$DIR_TARGET"/*(ND))
local -a sib_leftover=("$SYM_DIR"/existing_dir.tmp.*(ND))
assert_eq "${#dir_leftover}" "0" "_macos_apps_write_map_file leaves zero files inside directory target"
assert_eq "${#sib_leftover}" "0" "_macos_apps_write_map_file leaves zero sibling .tmp.* files on directory refusal"

map_dir_err="$(macos-apps map --write "$DIR_TARGET" 2>&1)" && map_dir_rc=0 || map_dir_rc=$?
assert_ne "$map_dir_rc" "0" "macos-apps map --write refuses existing directory target"
assert_contains "$map_dir_err" "directory" "macos-apps map --write reports directory refusal clearly"
local -a dir_leftover2=("$DIR_TARGET"/*(ND))
local -a sib_leftover2=("$SYM_DIR"/existing_dir.tmp.*(ND))
assert_eq "${#dir_leftover2}" "0" "macos-apps map --write leaves zero .tmp.* files inside directory target"
assert_eq "${#sib_leftover2}" "0" "macos-apps map --write leaves zero sibling .tmp.* files on directory refusal"

# Info.plist structural parsing: LSApplicationQueriesSchemes false positive, uppercase HTTPS, binary plist, symlink plist
PLIST_DIR="$TEST_TMP/plist_apps"
command mkdir -p "$PLIST_DIR"

# 1. FakeSlack.app: CFBundleURLSchemes=slack, LSApplicationQueriesSchemes=https -> MUST be HTTP/URLs: no
command mkdir -p "$PLIST_DIR/FakeSlack.app/Contents"
cat > "$PLIST_DIR/FakeSlack.app/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleURLTypes</key>
  <array><dict><key>CFBundleURLSchemes</key><array><string>slack</string></array></dict></array>
  <key>LSApplicationQueriesSchemes</key>
  <array><string>https</string><string>http</string></array>
</dict></plist>
EOF

# 2. UpperHTTP.app: uppercase <string>HTTPS</string> -> MUST be HTTP/URLs: yes
make_mock_app "$PLIST_DIR/UpperHTTP.app" "HTTPS"

# 3. BinBrowser.app: binary plist with uppercase HTTPS (only when /usr/bin/plutil exists)
local -i has_plutil=0
if [[ -x /usr/bin/plutil ]]; then
  has_plutil=1
  make_mock_app "$PLIST_DIR/BinBrowser.app" "HTTPS"
  /usr/bin/plutil -convert binary1 "$PLIST_DIR/BinBrowser.app/Contents/Info.plist"
fi

# 4. LinkPlist.app: symlinked Info.plist -> MUST be ignored safely (HTTP/URLs: no)
command mkdir -p "$PLIST_DIR/LinkPlist.app/Contents"
command ln -s "$PLIST_DIR/UpperHTTP.app/Contents/Info.plist" "$PLIST_DIR/LinkPlist.app/Contents/Info.plist"

plist_check="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open" \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=()
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$1")
    ZSH_MACOS_APPS_MAP_INSTALLED=1
    source "$2"
    print -r -- "fakeslack=$(macos-apps dry-run fakeslack example.com)"
    print -r -- "upperhttp=$(macos-apps dry-run upperhttp example.com)"
    if (( $3 )); then
      print -r -- "binbrowser=$(macos-apps dry-run binbrowser example.com)"
    fi
    print -r -- "linkplist=$(macos-apps dry-run linkplist example.com)"
  ' -- "$PLIST_DIR" "$PLUGIN_ENTRY" "$has_plutil" 2>&1
)"
assert_contains "$plist_check" "fakeslack=$MOCK_BIN/mock-open -a ${PLIST_DIR:A}/FakeSlack.app example.com" "Info.plist: LSApplicationQueriesSchemes=https does NOT false-positive"
assert_contains "$plist_check" "upperhttp=$MOCK_BIN/mock-open -a ${PLIST_DIR:A}/UpperHTTP.app https://example.com" "Info.plist: uppercase <string>HTTPS</string> detected case-insensitively"
if (( has_plutil )); then
  assert_contains "$plist_check" "binbrowser=$MOCK_BIN/mock-open -a ${PLIST_DIR:A}/BinBrowser.app https://example.com" "Info.plist: binary plist with uppercase HTTPS detected"
else
  print -r -- "  [SKIP] Info.plist: binary plist conversion requires /usr/bin/plutil (non-macOS host)"
fi
assert_contains "$plist_check" "linkplist=$MOCK_BIN/mock-open -a ${PLIST_DIR:A}/LinkPlist.app example.com" "Info.plist: symlinked Info.plist safely refused"

print -r -- "=== Suite 4: macOS <= 12 Monterey Safari & Strict Zsh Option Compatibility ==="
MONTEREY_ROOT="$TEST_TMP/monterey"
command mkdir -p "$MONTEREY_ROOT/System/Applications" "$MONTEREY_ROOT/Applications"
make_mock_app "$MONTEREY_ROOT/System/Applications/System Preferences.app"
make_mock_app "$MONTEREY_ROOT/Applications/Safari.app" "https"
make_mock_app "$MONTEREY_ROOT/Applications/ThirdParty.app"

monterey_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open" \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1/System/Applications")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$1/Applications")
    ZSH_MACOS_APPS_MAP_INSTALLED=0
    source "$2"
    print -r -- "m0_def=${+MACOS_DEFAULT_APPS[safari]} m0_inst=${+MACOS_INSTALLED_APPS[safari]} m0_bound=${+functions[safari]} m0_sysset=${+functions[system-settings]}"
    print -r -- "m0_map=$(macos-apps map --tsv)"
    ZSH_MACOS_APPS_MAP_INSTALLED=1
    _macos_apps_init
    print -r -- "m1_def=${+MACOS_DEFAULT_APPS[safari]} m1_inst=${+MACOS_INSTALLED_APPS[safari]}"
    print -r -- "m1_which=$(macos-apps which safari | grep Category)"
  ' -- "$MONTEREY_ROOT" "$PLUGIN_ENTRY" 2>&1
)"
assert_contains "$monterey_out" "m0_def=1 m0_inst=0 m0_bound=1 m0_sysset=1" "Monterey Safari.app classified as default & bound when MAP_INSTALLED=0; system-settings alias bound for System Preferences.app"
assert_not_contains "$monterey_out" "Safari.app" "Monterey macos-apps map excludes default Safari.app"
assert_contains "$monterey_out" "m1_def=1 m1_inst=0" "Monterey Safari.app stays in MACOS_DEFAULT_APPS when MAP_INSTALLED=1"
assert_contains "$monterey_out" "Category:    default" "Monterey macos-apps which safari reports Category: default"

# Symlinked $HOME with custom ZSH_MACOS_APPS_USER_DIRS containing $HOME/Applications/Safari.app
# must stay in MACOS_INSTALLED_APPS (never misclassified into MACOS_DEFAULT_APPS).
SYM_HOME_REAL="$TEST_TMP/sym_home_real"
SYM_HOME_LINK="$TEST_TMP/sym_home_link"
command mkdir -p "$SYM_HOME_REAL/Applications"
command ln -s "$SYM_HOME_REAL" "$SYM_HOME_LINK"
make_mock_app "$SYM_HOME_REAL/Applications/Safari.app" "https"

sym_home_safari_out="$(
  HOME="$SYM_HOME_LINK" \
  ZSH_MACOS_APPS_FORCE_OS=1 \
  ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open" \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=()
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$HOME/Applications")
    ZSH_MACOS_APPS_MAP_INSTALLED=1
    source "$1"
    print -r -- "sh_def=${+MACOS_DEFAULT_APPS[safari]} sh_inst=${+MACOS_INSTALLED_APPS[safari]}"
    print -r -- "sh_which=$(macos-apps which safari | grep Category)"
  ' -- "$PLUGIN_ENTRY" 2>&1
)"
assert_contains "$sym_home_safari_out" "sh_def=0 sh_inst=1" "Symlinked \$HOME/Applications/Safari.app with custom USER_DIRS stays in MACOS_INSTALLED_APPS"
assert_contains "$sym_home_safari_out" "Category:    installed" "Symlinked \$HOME/Applications/Safari.app reports Category: installed in macos-apps which"

# Strict Zsh option matrix: no_function_argzero, nounset, ksh_arrays, sh_word_split, err_exit, no_aliases
strict_opts_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open" \
  "$ZSH_BIN" -fc '
    setopt no_function_argzero no_unset ksh_arrays sh_word_split err_exit no_aliases
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$2")
    ZSH_MACOS_APPS_MAP_INSTALLED=1
    source "$3"
    out_saf="$(safari --print-cmd example.com)"
    out_cli="$(macos-apps dry-run safari example.com)"
    out_ver="$(macos-apps version)"
    print -r -- "SAF=$out_saf"
    print -r -- "CLI=$out_cli"
    print -r -- "VER=$out_ver"
  ' -- "$MOCK_CRYPTEX" "$MOCK_APPS" "$PLUGIN_ENTRY" 2>&1
)"
assert_contains "$strict_opts_out" "SAF=$MOCK_BIN/mock-open -a ${MOCK_CRYPTEX:A}/Safari.app https://example.com" "Bound app works under no_function_argzero+nounset+ksh_arrays+sh_word_split+err_exit+no_aliases"
assert_contains "$strict_opts_out" "CLI=$MOCK_BIN/mock-open -a ${MOCK_CRYPTEX:A}/Safari.app https://example.com" "macos-apps CLI works under strict Zsh option matrix"
assert_contains "$strict_opts_out" "VER=zsh-macos-apps " "macos-apps version works under strict Zsh option matrix"

print -r -- "=== Suite 5: Collision Protection, User Function Preservation, Doctor Read-Only & DEFER_INIT ==="
assert_eq "$(music)" "omz-music-cli" "Pre-existing OMZ music function preserved untouched"
assert_eq "${commands[mail]}" "$MOCK_BIN/mail" "Pre-existing PATH mail binary preserved untouched"
assert_eq "${+functions[mail]}" "0" "No mail function shadowing /usr/bin/mail"
app-mail
assert_eq "$(last_open)" "-a|${MOCK_SYS:A}/Mail.app" "Fallback command app-mail launches Mail.app"
app-music
assert_eq "$(last_open)" "-a|${MOCK_SYS:A}/Music.app" "Fallback command app-music launches Music.app"

# User-defined function override AFTER load must survive BOTH `doctor` AND `reload`
user_override_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open" \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=()
    ZSH_MACOS_APPS_MAP_FILE="$2/should-not-write.zsh"
    source "$3"
    function preview() { print -r -- "user-custom-preview"; }
    macos-apps doctor >/dev/null
    after_doc="$(preview)"
    file_written=$([[ -e "$2/should-not-write.zsh" ]] && print 1 || print 0)
    macos-apps reload >/dev/null
    after_rel="$(preview)"
    has_fallback="${+functions[app-preview]}"
    print -r -- "doc=$after_doc rel=$after_rel fb=$has_fallback written=$file_written"
  ' -- "$MOCK_SYS" "$TEST_TMP" "$PLUGIN_ENTRY" 2>&1
)"
assert_eq "$user_override_out" "doc=user-custom-preview rel=user-custom-preview fb=1 written=0" "User function override survives both doctor (read-only) and reload, binding app-preview fallback"

# ZSH_MACOS_APPS_DEFER_INIT=1 one-shot precmd hook sees late PATH/functions
defer_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open" \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=()
    ZSH_MACOS_APPS_DEFER_INIT=1
    source "$2"
    before_count="${#MACOS_APPS}"
    hook_present="${precmd_functions[(Ie)_macos_apps_defer_precmd]}"
    function calculator() { print -r -- "late-user-calc"; }
    _macos_apps_defer_precmd
    hook_after="${${precmd_functions[(Ie)_macos_apps_defer_precmd]}:-0}"
    calc_out="$(calculator)"
    print -r -- "before=$before_count hook_before=$(( hook_present > 0 )) hook_after=$hook_after calc=$calc_out fb=${+functions[app-calculator]} preview=${+functions[preview]}"
  ' -- "$MOCK_SYS" "$PLUGIN_ENTRY" 2>&1
)"
assert_eq "$defer_out" "before=0 hook_before=1 hook_after=0 calc=late-user-calc fb=1 preview=1" "ZSH_MACOS_APPS_DEFER_INIT=1 defers init to one-shot precmd and protects late user functions"

print -r -- "=== Suite 6: Toggles, zstyle, Duplicate Slugs, Exclude, Numeric/Unicode, iWork & URL_APPS ==="
# zstyle concrete context `:macos-apps:init` and wildcard `:macos-apps:*`
zstyle_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  "$ZSH_BIN" -fc '
    zstyle ":macos-apps:init" map-installed 1
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$2")
    unset ZSH_MACOS_APPS_MAP_INSTALLED
    source "$3"
    print -r -- "init_ctx=${#MACOS_INSTALLED_APPS} ghostty=${+functions[ghostty]}"
  ' -- "$MOCK_CRYPTEX" "$MOCK_APPS" "$PLUGIN_ENTRY" 2>&1
)"
assert_contains "$zstyle_out" "ghostty=1" "zstyle ':macos-apps:init' map-installed 1 activates installed mapping"

zstyle_wild_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  "$ZSH_BIN" -fc '
    zstyle ":macos-apps:*" map-installed map-only
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$2")
    unset ZSH_MACOS_APPS_MAP_INSTALLED
    source "$3"
    print -r -- "wild_cnt=${#MACOS_INSTALLED_APPS} ghostty=${+functions[ghostty]}"
  ' -- "$MOCK_CRYPTEX" "$MOCK_APPS" "$PLUGIN_ENTRY" 2>&1
)"
assert_contains "$zstyle_wild_out" "ghostty=0" "zstyle ':macos-apps:*' map-installed map-only works cleanly"
assert_not_contains "$zstyle_wild_out" "wild_cnt=0" "zstyle ':macos-apps:*' map-installed map-only populates MACOS_INSTALLED_APPS"

# Invalid glob in ZSH_MACOS_APPS_EXCLUDE must emit ZERO stderr
excl_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=()
    typeset -ga ZSH_MACOS_APPS_EXCLUDE=("[invalid-glob" "Calculator*")
    source "$2"
    print -r -- "calc=${+functions[calculator]} prev=${+functions[preview]}"
  ' -- "$MOCK_SYS" "$PLUGIN_ENTRY" 2>&1
)"
assert_eq "$excl_out" "calc=0 prev=1" "ZSH_MACOS_APPS_EXCLUDE handles invalid glob silently and excludes matching apps"

# Duplicate slug precedence (system dirs & user dirs) + iWork standard-first + Creator Studio fallback
DUP_ROOT="$TEST_TMP/dups"
command mkdir -p "$DUP_ROOT/sys1" "$DUP_ROOT/sys2" "$DUP_ROOT/home_apps" "$DUP_ROOT/global_apps"
make_mock_app "$DUP_ROOT/sys1/Foo Bar.app"
make_mock_app "$DUP_ROOT/sys2/Foo-Bar.app"
make_mock_app "$DUP_ROOT/home_apps/My App.app"
make_mock_app "$DUP_ROOT/global_apps/My App.app"
make_mock_app "$DUP_ROOT/global_apps/Keynote.app"
make_mock_app "$DUP_ROOT/global_apps/Keynote Creator Studio.app"
make_mock_app "$DUP_ROOT/global_apps/Pages Creator Studio.app"

dup_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1/sys1" "$1/sys2")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$1/home_apps" "$1/global_apps")
    ZSH_MACOS_APPS_MAP_INSTALLED=1
    source "$2"
    print -r -- "sys_1=${MACOS_DEFAULT_APPS[foo-bar]:-MISSING}"
    print -r -- "sys_2=${MACOS_DEFAULT_APPS[foo-bar-2]:-MISSING}"
    print -r -- "usr_1=${MACOS_INSTALLED_APPS[my-app]:-MISSING}"
    print -r -- "usr_2=${MACOS_INSTALLED_APPS[my-app-2]:-MISSING}"
    print -r -- "keynote=${MACOS_APPS[keynote]:-MISSING}"
    print -r -- "pages=${MACOS_APPS[pages]:-MISSING}"
  ' -- "$DUP_ROOT" "$PLUGIN_ENTRY" 2>&1
)"
assert_contains "$dup_out" "sys_1=${DUP_ROOT:A}/sys1/Foo Bar.app" "Duplicate system slug: first dir wins (no overwrite)"
assert_contains "$dup_out" "sys_2=${DUP_ROOT:A}/sys2/Foo-Bar.app" "Duplicate system slug: second bundle disambiguated to foo-bar-2"
assert_contains "$dup_out" "usr_1=${DUP_ROOT:A}/home_apps/My App.app" "Duplicate user slug: earlier user dir wins"
assert_contains "$dup_out" "usr_2=${DUP_ROOT:A}/global_apps/My App.app" "Duplicate user slug: later bundle disambiguated to my-app-2"
assert_contains "$dup_out" "keynote=${DUP_ROOT:A}/global_apps/Keynote.app" "iWork: standard Keynote.app takes precedence over Keynote Creator Studio.app"
assert_contains "$dup_out" "pages=${DUP_ROOT:A}/global_apps/Pages Creator Studio.app" "iWork: pages falls back to Pages Creator Studio.app when Pages.app absent"

# ZSH_MACOS_APPS_MAP unvalidated keys must NOT pollute MACOS_INSTALLED_APPS when MAP_INSTALLED=0
badmap_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$2")
    ZSH_MACOS_APPS_MAP_INSTALLED=0
    typeset -gA ZSH_MACOS_APPS_MAP=([cd]="Google Chrome" ["bad cmd"]="Google Chrome" [123]="Google Chrome" [gchrome]="Google Chrome")
    source "$3"
    print -r -- "inst_cnt=${#MACOS_INSTALLED_APPS} gchrome=${+functions[gchrome]} bad=${+MACOS_INSTALLED_APPS[bad cmd]} num=${+functions[123]}"
  ' -- "$MOCK_CRYPTEX" "$MOCK_APPS" "$PLUGIN_ENTRY" 2>&1
)"
assert_eq "$badmap_out" "inst_cnt=0 gchrome=1 bad=0 num=0" "ZSH_MACOS_APPS_MAP validates keys first and does not pollute MACOS_INSTALLED_APPS when MAP_INSTALLED=0"

# Comprehensive toggle matrix: SLUG_STYLE, COMPACT_COMMANDS, NOGLOB, URL_SHORTHAND, SHORTHANDS, ALLOW_SHADOW, ENABLE_DEFAULT, EXPOSE_INSTALLED, FALLBACK_PREFIX, URL_APPS
toggles_out="$(
  PATH="$MOCK_BIN:/usr/bin:/bin" \
  ZSH_MACOS_APPS_FORCE_OS=1 \
  ZSH_MACOS_APPS_OPEN_BIN="$MOCK_BIN/mock-open" \
  "$ZSH_BIN" -fc '
    typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("$1" "$2")
    typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$3")

    # 1. COMPACT_COMMANDS=0, SHORTHANDS=0, NOGLOB=0, URL_SHORTHAND=0, FALLBACK_PREFIX=""
    ZSH_MACOS_APPS_COMPACT_COMMANDS=0
    ZSH_MACOS_APPS_SHORTHANDS=0
    ZSH_MACOS_APPS_NOGLOB=0
    ZSH_MACOS_APPS_URL_SHORTHAND=0
    ZSH_MACOS_APPS_FALLBACK_PREFIX=""
    ZSH_MACOS_APPS_MAP_INSTALLED=1
    source "$4"
    print -r -- "T1 compact=${+functions[systemsettings]} quicktime=${+functions[quicktime]} chrome=${+functions[chrome]} alias_saf=${+aliases[safari]} appmail=${+functions[app-mail]} url0=$(safari --print-cmd example.com)"

    # 2. SLUG_STYLE=compact, NOGLOB=all, ENABLE_DEFAULT=0, EXPOSE_INSTALLED=1
    ZSH_MACOS_APPS_SLUG_STYLE=compact
    ZSH_MACOS_APPS_COMPACT_COMMANDS=1
    ZSH_MACOS_APPS_NOGLOB=all
    ZSH_MACOS_APPS_ENABLE_DEFAULT=0
    ZSH_MACOS_APPS_MAP_INSTALLED=map-only
    ZSH_MACOS_APPS_EXPOSE_INSTALLED=1
    ZSH_MACOS_APPS_URL_SHORTHAND=1
    typeset -ga ZSH_MACOS_APPS_URL_APPS=("noteseditor" "O'\''REILLY READER")
    _macos_apps_init
    print -r -- "T2 def_saf=${+functions[safari]} compact_gc=${+functions[googlechrome]} noglob_gh=${aliases[ghostty]:-NONE} url_app=$(noteseditor --print-cmd example.com)"

    # 3. ALLOW_SHADOW=0 with colliding PATH binary `firefox`
    ZSH_MACOS_APPS_ENABLE_DEFAULT=1
    ZSH_MACOS_APPS_ALLOW_SHADOW=0
    typeset -gA ZSH_MACOS_APPS_MAP=([firefox]="Firefox")
    _macos_apps_init
    print -r -- "T3 ff_fn=${+functions[firefox]} ff_coll=${MACOS_APPS_COLLISIONS[firefox]:-NONE}"
  ' -- "$MOCK_SYS" "$MOCK_CRYPTEX" "$MOCK_APPS" "$PLUGIN_ENTRY" 2>&1
)"
assert_contains "$toggles_out" "T1 compact=0 quicktime=0 chrome=0 alias_saf=0 appmail=0 url0=$MOCK_BIN/mock-open -a ${MOCK_CRYPTEX:A}/Safari.app example.com" "Toggles COMPACT_COMMANDS=0, SHORTHANDS=0, NOGLOB=0, URL_SHORTHAND=0, FALLBACK_PREFIX=\"\" work"
assert_contains "$toggles_out" "T2 def_saf=0 compact_gc=1 noglob_gh=noglob ghostty url_app=$MOCK_BIN/mock-open -a ${MOCK_APPS:A}/NotesEditor.app https://example.com" "Toggles SLUG_STYLE=compact, NOGLOB=all, ENABLE_DEFAULT=0, EXPOSE_INSTALLED=1, case/slug URL_APPS work"
assert_contains "$toggles_out" "T3 ff_fn=0 ff_coll=command:" "Toggle ZSH_MACOS_APPS_ALLOW_SHADOW=0 protects PATH binary even in ZSH_MACOS_APPS_MAP"

print -r -- "=== Suite 7: Installed-App Mapping, Map File, Reload, JSON/TSV CLI & Read-Only Compile ==="
MAP_OUT_FILE="$TEST_TMP/cache/installed-apps.zsh"
ZSH_MACOS_APPS_MAP_INSTALLED=1
ZSH_MACOS_APPS_MAP_FILE="$MAP_OUT_FILE"
typeset -gA ZSH_MACOS_APPS_MAP=(
  [gchrome]="Google Chrome"
  [firefox]="Firefox"
  [cd]="Ghostty"
)
_macos_apps_init

assert_eq "${MACOS_INSTALLED_APPS[google-chrome]}" "${MOCK_APPS:A}/Google Chrome.app" "MACOS_INSTALLED_APPS maps Google Chrome.app"
assert_eq "${MACOS_INSTALLED_APPS[ghostty]}" "${MOCK_APPS:A}/Ghostty.app" "MACOS_INSTALLED_APPS maps Ghostty.app"
assert_eq "${MACOS_INSTALLED_APPS[1password]}" "${MOCK_APPS:A}/1Password.app" "Alphanumeric 1Password.app still maps to 1password"
assert_eq "${MACOS_INSTALLED_APPS[o-reilly-reader]}" "${MOCK_USER_APPS:A}/O'Reilly Reader.app" "MACOS_INSTALLED_APPS maps ~/Applications app with apostrophe"
assert_eq "${MACOS_INSTALLED_APPS[nixeditor]}" "${MOCK_NIX_STORE:A}/NixEditor.app" "MACOS_INSTALLED_APPS discovers symlinked .app bundle"
assert_eq "${+MACOS_INSTALLED_APPS[safari]}" "0" "Default Safari symlink is NOT duplicated in MACOS_INSTALLED_APPS"
assert_eq "${+MACOS_APPS_COLLISIONS[firefox]}" "0" "Explicit ZSH_MACOS_APPS_MAP override clears prior firefox collision entry"
assert_eq "${+functions[-rf]}" "0" "Adversarial -rf.app never bound as -rf flag"
assert_eq "${+functions[..]}" "0" "Adversarial ..app rejected"
assert_eq "${+functions[0]}" "0" "Purely numeric 0.app rejected"
assert_eq "${+functions[123]}" "0" "Purely numeric 123.app rejected"
assert_eq "${+functions[cd]}" "0" "Builtin cd protected even against explicit ZSH_MACOS_APPS_MAP"
assert_contains "${(j:,:)${(@k)MACOS_APPS_SKIPPED}}" "日本語.app" "Non-ASCII 日本語.app tracked in MACOS_APPS_SKIPPED"
assert_contains "${(j:,:)${(@k)MACOS_APPS_SKIPPED}}" "123.app" "Numeric 123.app tracked in MACOS_APPS_SKIPPED"

ghostty
assert_eq "$(last_open)" "-a|${MOCK_APPS:A}/Ghostty.app" "Installed app command: ghostty"
chrome example.com
assert_eq "$(last_open)" "-a|${MOCK_APPS:A}/Google Chrome.app|https://example.com" "Shorthand installed browser: chrome example.com"
gchrome example.org
assert_eq "$(last_open)" "-a|${MOCK_APPS:A}/Google Chrome.app|https://example.org" "Custom ZSH_MACOS_APPS_MAP alias: gchrome example.org"
firefox example.net
assert_eq "$(last_open)" "-a|${MOCK_APPS:A}/Firefox.app|https://example.net" "Explicit ZSH_MACOS_APPS_MAP override for firefox"
custombrowser example.com
assert_eq "$(last_open)" "-a|${MOCK_APPS:A}/CustomBrowser.app|https://example.com" "Info.plist CFBundleURLSchemes auto-detects unknown browser CustomBrowser.app"

# Persisted map file round-trip
[[ -f "$MAP_OUT_FILE" ]] && pass "Persisted ZSH_MACOS_APPS_MAP_FILE created on disk" || fail "Persisted ZSH_MACOS_APPS_MAP_FILE missing"
roundtrip_val="$("$ZSH_BIN" -fc 'source "$1" && print -r -- "${MACOS_INSTALLED_APPS[o-reilly-reader]}"' -- "$MAP_OUT_FILE")"
assert_eq "$roundtrip_val" "${MOCK_USER_APPS:A}/O'Reilly Reader.app" "Persisted map file round-trips apostrophe paths cleanly in zsh -f"

# map-only mode
unset ZSH_MACOS_APPS_MAP
ZSH_MACOS_APPS_MAP_INSTALLED="map-only"
_macos_apps_init
assert_eq "${MACOS_INSTALLED_APPS[ghostty]}" "${MOCK_APPS:A}/Ghostty.app" "map-only mode populates MACOS_INSTALLED_APPS"
assert_eq "${+functions[ghostty]}" "0" "map-only mode does not bind third-party functions"
assert_eq "${+functions[safari]}" "1" "map-only mode still binds default macOS apps"

# Idempotent reload after removing an installed app
ZSH_MACOS_APPS_MAP_INSTALLED=1
_macos_apps_init
assert_eq "${+functions[noteseditor]}" "1" "noteseditor bound prior to uninstall"
command rm -rf "$MOCK_APPS/NotesEditor.app"
macos-apps reload >/dev/null
assert_eq "${+functions[noteseditor]}" "0" "macos-apps reload cleanly unbinds uninstalled app"

# Idempotent re-sourcing
bound_before="${#MACOS_APPS}"
coll_before="${#MACOS_APPS_COLLISIONS}"
source "$PLUGIN_ENTRY"
assert_eq "${#MACOS_APPS}" "$bound_before" "Re-sourcing plugin preserves exact bound command count"
assert_eq "${#MACOS_APPS_COLLISIONS}" "$coll_before" "Re-sourcing plugin produces zero self-collisions"
assert_eq "${+functions[app-safari]}" "0" "Re-sourcing plugin does not create spurious app-safari fallback"

# CLI subcommands: help, list, map, open (incl. adhoc error), dry-run, which, doctor
help_out="$(macos-apps help)"
assert_contains "$help_out" "--all" "macos-apps help documents --all"
assert_contains "$help_out" "--tsv" "macos-apps help documents --tsv"
assert_contains "$(macos-apps open -h)" "Usage: macos-apps open" "macos-apps open -h prints usage"
assert_contains "$(macos-apps dry-run --help)" "Usage: macos-apps dry-run" "macos-apps dry-run --help prints usage"
assert_contains "$(macos-apps which -h)" "Usage: macos-apps which" "macos-apps which -h prints usage"

dry_out="$(macos-apps dry-run safari example.com)"
assert_contains "$dry_out" "https://example.com" "macos-apps dry-run outputs normalized Safari command"
zshrc_snippet="$(macos-apps map --zshrc)"
assert_contains "$zshrc_snippet" "ZSH_MACOS_APPS_MAP_INSTALLED=1" "macos-apps map --zshrc emits .zshrc config snippet"
assert_contains "$(macos-apps list --all --tsv)" "safari"$'\t'"default" "macos-apps list --all --tsv outputs default rows"
assert_contains "$(macos-apps list --collisions --tsv)" "mail"$'\t'"collision" "macos-apps list --collisions --tsv outputs collision rows"
assert_contains "$(macos-apps map --tsv)" "ghostty"$'\t'"Ghostty" "macos-apps map --tsv outputs installed rows"

# Ad-hoc open error must NOT leak `__macos_apps_adhoc`
adhoc_err="$(macos-apps open "$MOCK_APPS/CustomBrowser.app" -u 2>&1)" && adhoc_rc=0 || adhoc_rc=$?
assert_eq "$adhoc_rc" "2" "macos-apps open <adhoc> -u (missing arg) returns 2"
assert_not_contains "$adhoc_err" "__macos_apps_adhoc" "macos-apps open <adhoc> stderr never leaks __macos_apps_adhoc"

doctor_out="$(macos-apps doctor)"
assert_contains "$doctor_out" "skipped unslugifiable/numeric bundles:" "macos-apps doctor reports skipped bundles"

# RFC 8259 JSON escaping for control chars U+0000..U+001F (verified via python3 json.loads)
if (( $+commands[python3] )); then
  CTRL_DIR="$TEST_TMP/ctrl_apps"
  command mkdir -p "$CTRL_DIR"
  make_mock_app "$CTRL_DIR/Beep"$'\x07'"Esc"$'\x1b'"Tab"$'\t'"App.app"
  json_valid="$(
    ZSH_MACOS_APPS_FORCE_OS=1 \
    "$ZSH_BIN" -fc '
      typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=()
      typeset -ga ZSH_MACOS_APPS_USER_DIRS=("$1")
      ZSH_MACOS_APPS_MAP_INSTALLED=1
      source "$2"
      macos-apps list --installed --json | python3 -c "import json,sys; d=json.loads(sys.stdin.read()); assert len(d)==1; print(\"LIST_JSON_OK\")"
      macos-apps map --json | python3 -c "import json,sys; d=json.loads(sys.stdin.read()); assert len(d)==1; print(\"MAP_JSON_OK\")"
    ' -- "$CTRL_DIR" "$PLUGIN_ENTRY" 2>&1
  )"
  assert_contains "$json_valid" "LIST_JSON_OK" "RFC 8259 JSON escaping passes python3 json.loads for list --json with control chars"
  assert_contains "$json_valid" "MAP_JSON_OK" "RFC 8259 JSON escaping passes python3 json.loads for map --json with control chars"
fi

# Read-only directory `macos-apps compile` MUST fail with non-zero exit
RO_COPY="$TEST_TMP/ro_plugin"
command mkdir -p "$RO_COPY/functions" "$RO_COPY/completions"
command cp "$REPO_DIR/macos-apps.zsh" "$REPO_DIR/zsh-macos-apps.plugin.zsh" "$REPO_DIR/init.zsh" "$RO_COPY/"
command cp "$REPO_DIR/functions/macos-apps" "$RO_COPY/functions/"
command cp "$REPO_DIR/completions/_macos-apps" "$REPO_DIR/completions/_macos_apps_cmd" "$RO_COPY/completions/"
command chmod -R a-w "$RO_COPY"
ro_out="$(
  ZSH_MACOS_APPS_FORCE_OS=1 \
  "$ZSH_BIN" -fc '
    ZSH_MACOS_APPS_ENABLE_DEFAULT=0
    source "$1/zsh-macos-apps.plugin.zsh"
    macos-apps compile
  ' -- "$RO_COPY" 2>&1
)" && ro_rc=0 || ro_rc=$?
command chmod -R u+w "$RO_COPY"
assert_ne "$ro_rc" "0" "macos-apps compile returns non-zero on read-only plugin directory"
assert_contains "$ro_out" "not writable" "macos-apps compile reports read-only directory clearly"

print -r -- "=== Suite 8: Real PTY Interactive Completion Verification ==="
# Stale .zcompdump guard when `_macos_apps_supports_http` is not loaded
stale_comp_out="$(
  "$ZSH_BIN" -fc '
    fpath=("$1/completions" $fpath)
    autoload -Uz _macos_apps_cmd
    function _arguments() { print -r -- "ARGS_CALLED:$#"; }
    typeset -ga words=(safari --print-cmd)
    typeset -gA MACOS_APPS=([safari]="/System/Applications/Safari.app")
    curcontext=""
    _macos_apps_cmd
  ' -- "$REPO_DIR" 2>&1
)"
assert_contains "$stale_comp_out" "ARGS_CALLED:" "_macos_apps_cmd safely guards missing _macos_apps_supports_http"
assert_not_contains "$stale_comp_out" "command not found" "_macos_apps_cmd produces zero command-not-found errors when plugin not loaded"

if (( $+commands[python3] )); then
  pty_out="$(
    python3 - "$REPO_DIR" "$MOCK_CRYPTEX" "$MOCK_SYS" "$ZSH_BIN" <<'PY'
import os, pty, select, shutil, sys, tempfile, time
from pathlib import Path

repo = Path(sys.argv[1]).resolve()
mock_cryptex = Path(sys.argv[2]).resolve()
mock_sys = Path(sys.argv[3]).resolve()
zsh_bin = sys.argv[4]

tmp = Path(tempfile.mkdtemp(prefix="zsh-macos-apps-pty.")).resolve()
try:
    work = tmp / "work"
    work.mkdir()
    (work / "index.html").write_text("hi", encoding="utf-8")

    def run_pty(extra_setup=""):
        init_script = tmp / "pty_init.zsh"
        init_script.write_text(f"""
PS1='READY> '
typeset -ga ZSH_MACOS_APPS_SYSTEM_DIRS=("{mock_cryptex}" "{mock_sys}")
typeset -ga ZSH_MACOS_APPS_USER_DIRS=()
autoload -Uz compinit && compinit -u -d "{tmp}/.zcompdump"
source "{repo}/zsh-macos-apps.plugin.zsh"
{extra_setup}
cd "{work}"
""", encoding="utf-8")

        pid, fd = pty.fork()
        if pid == 0:
            os.environ.pop("FPATH", None)
            os.environ["LC_ALL"] = "C"
            os.environ["TERM"] = "xterm-256color"
            os.environ["HOME"] = str(tmp)
            os.environ["ZDOTDIR"] = str(tmp)
            os.environ["PS1"] = "BOOT> "
            os.environ["ZSH_MACOS_APPS_FORCE_OS"] = "1"
            os.execvp(zsh_bin, [zsh_bin, "-df", "-i"])

        def read_until(needle, timeout=10.0):
            deadline = time.monotonic() + timeout
            buf = ""
            while time.monotonic() < deadline:
                if needle in buf:
                    return buf
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    break
                r, _, _ = select.select([fd], [], [], min(0.1, remaining))
                if not r:
                    continue
                try:
                    data = os.read(fd, 4096)
                except OSError:
                    break
                if not data:
                    break
                buf += data.decode("utf-8", "replace")
            return buf

        def read_completion(inp, expect, max_timeout=4.0, idle_timeout=0.14):
            deadline = time.monotonic() + max_timeout
            buf = ""
            prefix = inp.rstrip("\t")
            found_at = None
            last_rx = None
            while time.monotonic() < deadline:
                now = time.monotonic()
                if expect:
                    if found_at is not None and (now - last_rx) >= idle_timeout:
                        break
                    wait_cap = idle_timeout if found_at is not None else 0.1
                else:
                    if prefix in buf and last_rx is not None and (now - last_rx) >= 0.35:
                        break
                    wait_cap = 0.08
                remaining = deadline - now
                if remaining <= 0:
                    break
                r, _, _ = select.select([fd], [], [], min(wait_cap, remaining))
                if not r:
                    if expect and found_at is not None:
                        break
                    if not expect and prefix in buf and last_rx is not None and (time.monotonic() - last_rx) >= 0.35:
                        break
                    continue
                try:
                    data = os.read(fd, 4096)
                except OSError:
                    break
                if not data:
                    break
                buf += data.decode("utf-8", "replace")
                last_rx = time.monotonic()
                if expect and found_at is None and expect in buf:
                    found_at = last_rx
            return buf

        def drain_idle(max_timeout=1.5, idle_timeout=0.15):
            deadline = time.monotonic() + max_timeout
            buf = ""
            last_rx = time.monotonic()
            while time.monotonic() < deadline:
                remaining = min(idle_timeout, deadline - time.monotonic())
                if remaining <= 0:
                    break
                r, _, _ = select.select([fd], [], [], remaining)
                if not r:
                    if (time.monotonic() - last_rx) >= idle_timeout:
                        break
                    continue
                try:
                    data = os.read(fd, 4096)
                except OSError:
                    break
                if not data:
                    break
                buf += data.decode("utf-8", "replace")
                last_rx = time.monotonic()
            return buf

        try:
            boot0 = read_until("BOOT> ")
            assert "BOOT> " in boot0, f"no boot prompt: {boot0!r}"
            os.write(fd, f'source "{init_script}"\r'.encode())
            boot = read_until("READY> ")
            assert "READY> " in boot, f"no ready prompt: {boot!r}"
            cases = [
                ("safari --print\t", "--print-cmd"),
                ("safari --dry\t", "--dry-run-open"),
                ("safari --back\t", "--background"),
                ("safari --rev\t", "--reveal"),
                ("safari ind\t", "index.html"),
                ("safari http\t", "http"),
                ("safari \t", "index.html"),
                ("macos-apps list --js\t", "--json"),
                ("macos-apps open saf\t", "safari"),
                ("macos-apps open safari --print\t", "--print-cmd"),
                ("macos-apps which saf\t", "safari"),
                ("macos-apps which safari saf\t", ""),
            ]
            for inp, expect in cases:
                os.write(fd, inp.encode())
                res = read_completion(inp, expect)
                for bad in ("bad option", "_alternative:", "_arguments:", "command not found"):
                    assert bad not in res, f"ERROR {bad!r} on {inp!r} ({extra_setup!r}): {res!r}"
                if expect:
                    assert expect in res, f"MISSING {expect!r} on {inp!r} ({extra_setup!r}): {res!r}"
                if inp == "macos-apps which safari saf\t":
                    assert "safari safari" not in res, f"which completed past CURRENT==3: {res!r}"
                os.write(fd, b"\x03")
                read_until("READY> ")
            os.write(fd, b"exit\r")
            drain_idle()
        finally:
            try:
                os.close(fd)
            except OSError:
                pass
            os.waitpid(pid, 0)

    run_pty("")
    run_pty("setopt complete_aliases")
    run_pty("setopt ksh_arrays")
    print("PTY_ALL_PASSED")
finally:
    shutil.rmtree(tmp, ignore_errors=True)
PY
  )"
  assert_contains "$pty_out" "PTY_ALL_PASSED" "Real PTY compinit <TAB> completion passes cleanly (default, complete_aliases, ksh_arrays; zero _alternative errors)"
fi

print -r -- "=== Suite 9: Isolated Installer & Uninstaller Safety Round-Trip ==="
ISO_HOME="$TEST_TMP/iso_home"
ISO_REPO="$TEST_TMP/iso_repo"
command mkdir -p "$ISO_HOME/.oh-my-zsh/custom" "$ISO_HOME/site-fn"
command chmod 700 "$ISO_HOME/.oh-my-zsh/custom" "$ISO_HOME/site-fn"
command cp -R "$REPO_DIR/macos-apps.zsh" "$REPO_DIR/zsh-macos-apps.plugin.zsh" "$REPO_DIR/init.zsh" \
  "$REPO_DIR/functions" "$REPO_DIR/completions" "$REPO_DIR/install.sh" "$REPO_DIR/uninstall.sh" "$ISO_REPO/" 2>/dev/null || {
  command mkdir -p "$ISO_REPO"
  command cp -R "$REPO_DIR/macos-apps.zsh" "$REPO_DIR/zsh-macos-apps.plugin.zsh" "$REPO_DIR/init.zsh" \
    "$REPO_DIR/functions" "$REPO_DIR/completions" "$REPO_DIR/install.sh" "$REPO_DIR/uninstall.sh" "$ISO_REPO/"
}

# 1. Empty --zsh-dir= rejected by both install.sh and uninstall.sh
HOME="$ISO_HOME" "$ISO_REPO/install.sh" --zsh-dir= >/dev/null 2>&1 && inst_empty_rc=0 || inst_empty_rc=$?
assert_ne "$inst_empty_rc" "0" "install.sh rejects empty --zsh-dir="
HOME="$ISO_HOME" "$ISO_REPO/uninstall.sh" --zsh-dir= >/dev/null 2>&1 && uninst_empty_rc=0 || uninst_empty_rc=$?
assert_ne "$uninst_empty_rc" "0" "uninstall.sh rejects empty --zsh-dir="

# 2. OMZ plugin install preserves 0700 parent dir permissions, respects --no-zcompdump and ZSH_COMPDUMP
print -r -- "dump" >| "$ISO_HOME/custom.zcompdump"
HOME="$ISO_HOME" ZDOTDIR="$ISO_HOME" ZSH="$ISO_HOME/.oh-my-zsh" ZSH_COMPDUMP="$ISO_HOME/custom.zcompdump" \
  "$ISO_REPO/install.sh" --omz-plugin --no-zcompdump >/dev/null
[[ -L "$ISO_HOME/.oh-my-zsh/custom/plugins/zsh-macos-apps/zsh-macos-apps.plugin.zsh" ]] && pass "install.sh --omz-plugin creates plugin symlink" || fail "install.sh --omz-plugin symlink missing"
[[ -f "$ISO_REPO/macos-apps.zsh.zwc" ]] && pass "install.sh compiles macos-apps.zsh.zwc" || fail "install.sh did not compile macos-apps.zsh.zwc"
[[ -f "$ISO_HOME/custom.zcompdump" ]] && pass "install.sh --no-zcompdump preserves ZSH_COMPDUMP" || fail "install.sh --no-zcompdump deleted ZSH_COMPDUMP"
custom_dir_perm="$(/bin/ls -ld "$ISO_HOME/.oh-my-zsh/custom")"
assert_contains "$custom_dir_perm" "drwx------" "install.sh preserves 0700 permissions on pre-existing user parent directory"

# 3. uninstall.sh --dry-run displays ZSH_COMPDUMP clearing
dry_uninst="$(HOME="$ISO_HOME" ZDOTDIR="$ISO_HOME" ZSH="$ISO_HOME/.oh-my-zsh" ZSH_COMPDUMP="$ISO_HOME/custom.zcompdump" "$ISO_REPO/uninstall.sh" --dry-run)"
assert_contains "$dry_uninst" "custom.zcompdump" "uninstall.sh --dry-run shows ZSH_COMPDUMP clearing"

# 4. Full uninstall removes symlinks, empty plugin dir, .zwc files, and ZSH_COMPDUMP
HOME="$ISO_HOME" ZDOTDIR="$ISO_HOME" ZSH="$ISO_HOME/.oh-my-zsh" ZSH_COMPDUMP="$ISO_HOME/custom.zcompdump" \
  "$ISO_REPO/uninstall.sh" >/dev/null
[[ ! -e "$ISO_HOME/.oh-my-zsh/custom/plugins/zsh-macos-apps" ]] && pass "uninstall.sh removes symlink install and empty plugin dir" || fail "uninstall.sh left empty plugin dir"
[[ ! -e "$ISO_REPO/macos-apps.zsh.zwc" ]] && pass "uninstall.sh removes compiled .zwc files" || fail "uninstall.sh left .zwc file"
[[ ! -e "$ISO_HOME/custom.zcompdump" ]] && pass "uninstall.sh clears ZSH_COMPDUMP" || fail "uninstall.sh did not clear ZSH_COMPDUMP"

# 5. SAFETY: uninstall.sh MUST NOT delete non-symlink git clone dir or non-symlink custom file!
command mkdir -p "$ISO_HOME/.oh-my-zsh/custom/plugins/zsh-macos-apps"
print -r -- "USER_CLONE_DATA" >| "$ISO_HOME/.oh-my-zsh/custom/plugins/zsh-macos-apps/custom.txt"
print -r -- "# user custom script" >| "$ISO_HOME/.oh-my-zsh/custom/zsh-macos-apps.zsh"
HOME="$ISO_HOME" ZDOTDIR="$ISO_HOME" ZSH="$ISO_HOME/.oh-my-zsh" "$ISO_REPO/uninstall.sh" --no-zcompdump >/dev/null 2>&1
[[ -f "$ISO_HOME/.oh-my-zsh/custom/plugins/zsh-macos-apps/custom.txt" ]] && pass "uninstall.sh preserves non-symlink plugin directory / git clone" || fail "uninstall.sh DESTROYED non-symlink directory!"
[[ -f "$ISO_HOME/.oh-my-zsh/custom/zsh-macos-apps.zsh" ]] && pass "uninstall.sh preserves non-symlink zsh-macos-apps.zsh" || fail "uninstall.sh DESTROYED non-symlink custom file!"

# 6. site-functions install & uninstall round-trip preserving 0700 permissions
HOME="$ISO_HOME" ZDOTDIR="$ISO_HOME" "$ISO_REPO/install.sh" --zsh-dir "$ISO_HOME/site-fn" --no-compile --no-zcompdump >/dev/null
[[ -L "$ISO_HOME/site-fn/macos-apps" ]] && pass "install.sh --zsh-dir links macos-apps" || fail "install.sh --zsh-dir missing link"
assert_contains "$(/bin/ls -ld "$ISO_HOME/site-fn")" "drwx------" "install.sh --zsh-dir preserves 0700 dir permissions"
HOME="$ISO_HOME" ZDOTDIR="$ISO_HOME" "$ISO_REPO/uninstall.sh" --zsh-dir "$ISO_HOME/site-fn" --no-zcompdump >/dev/null
[[ ! -L "$ISO_HOME/site-fn/macos-apps" ]] && pass "uninstall.sh --zsh-dir removes site-functions symlinks" || fail "uninstall.sh --zsh-dir left link"

print -r -- "=== Suite 10: Live macOS Host Cryptex & Dry-Run Audit ==="
if [[ -d /System/Applications ]]; then
  live_check="$(
    "$ZSH_BIN" -fc '
      ZSH_MACOS_APPS_MAP_INSTALLED=1 source "$1"
      print -r -- "safari_default=${MACOS_DEFAULT_APPS[safari]:-MISSING}"
      print -r -- "safari_in_installed=${+MACOS_INSTALLED_APPS[safari]}"
      print -r -- "default_count=${#MACOS_DEFAULT_APPS}"
      print -r -- "installed_count=${#MACOS_INSTALLED_APPS}"
      print -r -- "cmd=$(safari --print-cmd example.com)"
    ' -- "$PLUGIN_ENTRY"
  )"
  assert_contains "$live_check" "safari_in_installed=0" "Live host: Cryptex /Applications/Safari.app excluded from MACOS_INSTALLED_APPS"
  assert_contains "$live_check" "Safari.app https://example.com" "Live host: \$ safari example.com resolves to /usr/bin/open -a .../Safari.app https://example.com"
fi

print -r -- ""
print -r -- "Summary: ${PASS_COUNT} passed, ${FAIL_COUNT} failed."
(( FAIL_COUNT == 0 ))
