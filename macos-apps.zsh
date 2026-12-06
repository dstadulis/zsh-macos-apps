# macos-apps.zsh — Zero-Fork macOS Application CLI & Installed-App Mapper for Zsh
# SPDX-License-Identifier: MIT
#
# Conforms to the Zsh Plugin Standard (ZERO, PMSPEC, fpath, *_plugin_unload):
# https://wiki.zshell.dev/community/zsh_plugin_standard

# Guard non-macOS hosts cleanly unless overridden for hermetic testing.
if [[ "${OSTYPE:-}" != darwin* && "${ZSH_MACOS_APPS_FORCE_OS:-0}" != 1 ]]; then
  return 0
fi

0="${${ZERO:-${0:#${ZSH_ARGZERO:-}}}:-${(%):-%N}}"
0="${${(M)0:#/*}:-$PWD/$0}"

() {
  emulate -L zsh
  local _src="$1"
  if [[ ! -e "$_src" ]]; then
    zmodload -F zsh/parameter p:funcfiletrace 2>/dev/null || true
    if (( $+funcfiletrace )); then
      local _ft="${funcfiletrace[1]%:*}"
      [[ -n "$_ft" ]] && _src="${${(M)_ft:#/*}:-$PWD/$_ft}"
    fi
  fi
  typeset -g ZSH_MACOS_APPS_DIR="${_src:A:h}"
} "$0"

zmodload zsh/parameter 2>/dev/null || true

typeset -g ZSH_MACOS_APPS_VERSION="1.0.0"

# Public inspectable maps:
#   MACOS_DEFAULT_APPS        : canonical_slug -> /System/.../App.app (OS-bundled default macOS apps)
#   MACOS_DEFAULT_APP_NAMES   : canonical_slug -> "App Display Name"
#   MACOS_INSTALLED_APPS      : canonical_slug -> /Applications/.../App.app (non-default installed apps)
#   MACOS_INSTALLED_APP_NAMES : canonical_slug -> "App Display Name"
#   MACOS_APPS                : bound_cmd_name -> /path/to/App.app (active runnable shell commands)
#   MACOS_APPS_SOURCE         : bound_cmd_name -> "default" | "installed" | "custom" | "shorthand" | "fallback"
#   MACOS_APPS_COLLISIONS     : skipped_slug   -> reason ("command:/usr/bin/mail", "function:...", "builtin:...", ...)
#   MACOS_APPS_SKIPPED        : bundle_path    -> reason ("unslugifiable:...", "numeric-only:...", ...)
typeset -gA MACOS_DEFAULT_APPS=()
typeset -gA MACOS_DEFAULT_APP_NAMES=()
typeset -gA MACOS_INSTALLED_APPS=()
typeset -gA MACOS_INSTALLED_APP_NAMES=()
typeset -gA MACOS_APPS=()
typeset -gA MACOS_APPS_SOURCE=()
typeset -gA MACOS_APPS_COLLISIONS=()
typeset -gA MACOS_APPS_SKIPPED=()

# Internal state for idempotent `source ~/.zshrc` / `macos-apps reload` and lazy URL-scheme cache.
# Preserve owned tracking across re-sourcing so `_macos_apps_unregister_owned` cleans prior bindings.
(( ${+_MACOS_APPS_OWNED_FUNCS} )) || typeset -ga _MACOS_APPS_OWNED_FUNCS=()
(( ${+_MACOS_APPS_OWNED_ALIASES} )) || typeset -ga _MACOS_APPS_OWNED_ALIASES=()
(( ${+_MACOS_APPS_WRAPPER_BODY} )) || typeset -g _MACOS_APPS_WRAPPER_BODY=""
typeset -ga _MACOS_APPS_EFFECTIVE_SYS_DIRS=()
typeset -ga _MACOS_APPS_EFFECTIVE_USER_DIRS=()
typeset -g _MACOS_APPS_INSTALLED_MODE="0"
(( ${+_MACOS_APPS_URL_CAP_CACHE} )) || typeset -gA _MACOS_APPS_URL_CAP_CACHE=()

# Precomputed O(1) lookup tables (zero startup loop overhead).
typeset -gA _MACOS_APPS_KNOWN_BROWSERS=(
  [Safari.app]=1 ["Safari Technology Preview.app"]=1 [WebKit.app]=1
  ["Google Chrome.app"]=1 ["Google Chrome Beta.app"]=1 ["Google Chrome Canary.app"]=1 ["Google Chrome Dev.app"]=1
  [Chromium.app]=1 [ungoogled-chromium.app]=1
  [Firefox.app]=1 ["Firefox Developer Edition.app"]=1 ["Firefox Nightly.app"]=1
  ["Tor Browser.app"]=1 ["Mullvad Browser.app"]=1 [LibreWolf.app]=1 [Waterfox.app]=1 [Zen.app]=1 ["Zen Browser.app"]=1
  ["Brave Browser.app"]=1 ["Brave Browser Beta.app"]=1 ["Brave Browser Nightly.app"]=1
  [Arc.app]=1 [Orion.app]=1 [Vivaldi.app]=1 [Opera.app]=1 ["Opera GX.app"]=1 ["Opera Air.app"]=1
  ["Microsoft Edge.app"]=1 ["Microsoft Edge Beta.app"]=1 ["Microsoft Edge Dev.app"]=1
  [DuckDuckGo.app]=1 [Ladybird.app]=1 [Min.app]=1 [SigmaOS.app]=1 [Helium.app]=1
  [VLC.app]=1 [IINA.app]=1 ["QuickTime Player.app"]=1 [mpv.app]=1
)
typeset -gA _MACOS_APPS_TERMINALS=(
  [Terminal.app]=1 [iTerm.app]=1 [iTerm2.app]=1 [WezTerm.app]=1 [Ghostty.app]=1 [Alacritty.app]=1
  [kitty.app]=1 [Hyper.app]=1 [Tabby.app]=1 [Warp.app]=1 [Rio.app]=1 [Wave.app]=1
)
typeset -gA _MACOS_APPS_RESWORDS=()
() {
  emulate -L zsh
  local rw
  for rw in "${reswords[@]}"; do
    _MACOS_APPS_RESWORDS[$rw]=1
  done
}

# Normalize a display name (e.g. "System Settings" or "Google Chrome") into a safe CLI slug.
# Style: "kebab" -> "system-settings", "compact" -> "systemsettings".
# Requires at least one ASCII letter `[a-z]` so purely numeric names (`0.app`, `123.app`) are rejected.
function _macos_apps_slugify() {
  emulate -L zsh
  setopt extended_glob
  local raw="$1"
  local style="${2:-kebab}"
  local s="${(L)raw}"

  if [[ "$style" == "compact" ]]; then
    s="${s//[^a-z0-9]/}"
  else
    s="${s//[^a-z0-9]/-}"
    s="${s//--#/-}"
    s="${${s#-}%-}"
  fi

  # Enforce strict lexical safety: starts with [a-z0-9], contains >=1 [a-z], only [a-z0-9_-].
  if [[ -z "$s" || "$s" != [a-z0-9]* || "$s" != *[a-z]* || "$s" == *[^a-z0-9_-]* ]]; then
    REPLY=""
    return 1
  fi
  REPLY="$s"
  return 0
}

# Classify why a bundle display name failed slugification (for `MACOS_APPS_SKIPPED`).
function _macos_apps_slug_skip_reason() {
  emulate -L zsh
  setopt extended_glob
  local raw="$1"
  local s="${(L)raw}"
  s="${s//[^a-z0-9]/-}"
  s="${s//--#/-}"
  s="${${s#-}%-}"
  if [[ -z "$s" ]]; then
    REPLY="unslugifiable:${raw}"
  elif [[ "$s" != *[a-z]* ]]; then
    REPLY="numeric-only:${raw}"
  else
    REPLY="invalid-slug:${raw}"
  fi
}

# Check if a candidate command name already exists in any Zsh command layer.
# Sets REPLY to empty if free, or "<layer>[:detail]" if occupied.
function _macos_apps_check_collision() {
  emulate -L zsh
  local cand="$1"
  REPLY=""

  if [[ -n ${_MACOS_APPS_RESWORDS[$cand]+x} ]]; then
    REPLY="resword:$cand"
    return 0
  fi
  if [[ -n ${builtins[$cand]+x} ]]; then
    REPLY="builtin:$cand"
    return 0
  fi
  if [[ -n ${aliases[$cand]+x} ]]; then
    REPLY="alias:${aliases[$cand]}"
    return 0
  fi
  if [[ -n ${functions[$cand]+x} ]]; then
    REPLY="function:${functions_source[$cand]:-in-memory}"
    return 0
  fi
  if [[ -n ${commands[$cand]+x} ]]; then
    REPLY="command:${commands[$cand]}"
    return 0
  fi
  return 1
}

# Match an `.app` path against user-configured `ZSH_MACOS_APPS_URL_APPS` case-insensitively and by slug.
function _macos_apps_matches_url_apps() {
  emulate -L zsh
  (( ${+ZSH_MACOS_APPS_URL_APPS} )) || return 1
  local base="${1:t}"
  local base_lc="${(L)base}"
  local stem_lc="${base_lc%.app}"
  local REPLY=""
  local slug_kebab="" slug_compact=""
  _macos_apps_slugify "${base%.app}" "kebab" && slug_kebab="$REPLY"
  _macos_apps_slugify "${base%.app}" "compact" && slug_compact="$REPLY"

  local entry entry_lc entry_stem
  for entry in "${ZSH_MACOS_APPS_URL_APPS[@]}"; do
    [[ -z "$entry" ]] && continue
    entry_lc="${(L)entry}"
    entry_stem="${entry_lc%.app}"
    if [[ "$entry_lc" == "$base_lc" || "$entry_stem" == "$stem_lc" ]] || \
       [[ -n "$slug_kebab" && "$entry_stem" == "$slug_kebab" ]] || \
       [[ -n "$slug_compact" && "$entry_stem" == "$slug_compact" ]]; then
      return 0
    fi
  done
  return 1
}

# Fast check (zero forks) for known web browsers / network stream apps vs terminal emulators.
function _macos_apps_is_known_browser_bundle() {
  emulate -L zsh
  local base="${1:t}"
  if [[ -n ${_MACOS_APPS_KNOWN_BROWSERS[$base]+x} ]]; then
    return 0
  fi
  _macos_apps_matches_url_apps "$1"
}

function _macos_apps_is_terminal_bundle() {
  emulate -L zsh
  [[ -n ${_MACOS_APPS_TERMINALS[${1:t}]+x} ]]
}

# Identify OS-bundled Safari.app on macOS <= 12 (Monterey & earlier) where `/Applications/Safari.app`
# is a real directory rather than a Cryptex symlink into `/System/*`.
function _macos_apps_is_default_safari() {
  emulate -L zsh
  local app="$1"
  local real="$2"
  local scan_dir="${3:-}"
  local -i custom_user_dirs="${4:-0}"

  [[ "${app:t}" == "Safari.app" || "${real:t}" == "Safari.app" ]] || return 1
  if [[ "$app" == "/Applications/Safari.app" || "$real" == "/Applications/Safari.app" ]]; then
    return 0
  fi
  if (( custom_user_dirs )); then
    local home_apps="${HOME:+${HOME}/Applications}"
    local home_apps_real="${HOME:+${HOME:A}/Applications}"
    local scan_dir_real=""
    [[ -n "$scan_dir" ]] && scan_dir_real="${scan_dir:A}"
    if [[ "$scan_dir" == */Applications ]] && \
       [[ "$scan_dir" != "$home_apps" && "$scan_dir" != "$home_apps_real" ]] && \
       [[ "$scan_dir_real" != "$home_apps" && "$scan_dir_real" != "$home_apps_real" ]]; then
      return 0
    fi
    if [[ "$real" == */Applications/Safari.app ]] && \
       [[ "$real" != "${home_apps}/Safari.app" && "$real" != "${home_apps_real}/Safari.app" ]]; then
      return 0
    fi
    local plist="$real/Contents/Info.plist"
    if [[ -f "$plist" && ! -L "$plist" && -r "$plist" ]]; then
      if [[ -x /usr/bin/plutil ]]; then
        local bid=""
        bid="$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$plist" 2>/dev/null)" || bid=""
        [[ "$bid" == "com.apple.Safari" ]] && return 0
      else
        local content=""
        content="$(<"$plist")"
        [[ "$content" == *"<string>com.apple.Safari</string>"* ]] && return 0
      fi
    fi
  fi
  return 1
}

# Lazy, memoized check for whether an `.app` bundle accepts HTTP/HTTPS URLs.
# Structurally extracts `CFBundleURLTypes` -> `CFBundleURLSchemes` via `/usr/bin/plutil` (XML & binary)
# with a structural XML fallback for non-macOS CI environments.
function _macos_apps_supports_http() {
  emulate -L zsh
  local app_path="$1"

  if [[ -n ${_MACOS_APPS_URL_CAP_CACHE[$app_path]+x} ]]; then
    [[ "${_MACOS_APPS_URL_CAP_CACHE[$app_path]}" == "1" ]]
    return $?
  fi

  if _macos_apps_is_terminal_bundle "$app_path"; then
    _MACOS_APPS_URL_CAP_CACHE[$app_path]=0
    return 1
  fi

  if _macos_apps_is_known_browser_bundle "$app_path"; then
    _MACOS_APPS_URL_CAP_CACHE[$app_path]=1
    return 0
  fi

  local plist="$app_path/Contents/Info.plist"
  if [[ -f "$plist" && ! -L "$plist" && -r "$plist" ]]; then
    local -i size_ok=1
    if zmodload -F zsh/stat b:zstat 2>/dev/null; then
      local -A st=()
      if zstat -H st -- "$plist" 2>/dev/null; then
        (( st[size] <= 10485760 )) || size_ok=0
      fi
    fi

    if (( size_ok )); then
      if [[ -x /usr/bin/plutil ]]; then
        local json_out=""
        json_out="$(/usr/bin/plutil -extract CFBundleURLTypes json -o - "$plist" 2>/dev/null)" || json_out=""
        if [[ -n "$json_out" ]]; then
          local rest="${(L)json_out}"
          local after_key="" schemes_chunk=""
          while [[ "$rest" == *'"cfbundleurlschemes"'* ]]; do
            after_key="${rest#*\"cfbundleurlschemes\"}"
            after_key="${after_key#*:}"
            [[ "$after_key" == *\[* ]] || break
            after_key="${after_key#*\[}"
            schemes_chunk="${after_key%%\]*}"
            if [[ "$schemes_chunk" == *'"https"'* || "$schemes_chunk" == *'"http"'* ]]; then
              _MACOS_APPS_URL_CAP_CACHE[$app_path]=1
              return 0
            fi
            rest="${after_key#*\]}"
          done
        fi
      else
        local head_bytes=""
        () {
          setopt local_options no_multibyte
          read -r -u 0 -k 8 head_bytes < "$plist" 2>/dev/null || true
        }
        if [[ "$head_bytes" == "<?xml"* ]]; then
          local content="$(<"$plist")"
          local rest="${(L)content}"
          local after_arr="" arr_body=""
          while [[ "$rest" == *"<key>cfbundleurlschemes</key>"* ]]; do
            rest="${rest#*<key>cfbundleurlschemes</key>}"
            after_arr="${rest#*<array>}"
            [[ "$after_arr" == "$rest" ]] && break
            arr_body="${after_arr%%</array>*}"
            if [[ "$arr_body" == *"<string>https</string>"* || "$arr_body" == *"<string>http</string>"* ]]; then
              _MACOS_APPS_URL_CAP_CACHE[$app_path]=1
              return 0
            fi
            rest="${after_arr#*</array>}"
          done
        fi
      fi
    fi
  fi

  _MACOS_APPS_URL_CAP_CACHE[$app_path]=0
  return 1
}

# Normalize a single positional target argument for `<app> <arg>`.
# Converts bare domains / host:port / :port -> http(s)://... ONLY when:
#   - `force_url == 1` (explicit `-u`/`--url`), OR:
#     1. ZSH_MACOS_APPS_URL_SHORTHAND is enabled (default 1),
#     2. `$arg` does not exist on the local filesystem and is not an explicit file path,
#     3. Target `.app` supports HTTP/HTTPS URLs, and
#     4. `$arg` syntactically matches a valid domain, localhost, LAN host:port, IPv4/IPv6, or `:port`.
function _macos_apps_normalize_target() {
  emulate -L zsh
  setopt extended_glob
  local app_path="$1"
  local arg="$2"
  local -i force_url=0
  [[ "${3:-0}" == "1" ]] && force_url=1

  # Already a full URI with scheme (https://, http://, file://, mailto:, dict://, about:, etc.)
  if [[ "$arg" == [A-Za-z][A-Za-z0-9+.-]#:* ]]; then
    # Distinguish `localhost:3000`, `nas:5000`, or `example.com:8080` (`:<digits>`) from URI schemes!
    local after_colon="${arg#*:}"
    if [[ "$after_colon" != [0-9]##(|/*|\?*|\#*) ]]; then
      REPLY="$arg"
      return 0
    fi
  fi

  # Unless `-u`/`--url` forced URL mode, enforce local-path precedence, toggle, and HTTP capability.
  if (( ! force_url )); then
    if [[ -e "$arg" || -L "$arg" || "$arg" == (/*|./*|../*|~*) ]]; then
      REPLY="$arg"
      return 0
    fi

    case "${(L)${ZSH_MACOS_APPS_URL_SHORTHAND:-1}}" in
      0|false|no|off)
        REPLY="$arg"
        return 0
        ;;
    esac

    if ! _macos_apps_supports_http "$app_path"; then
      REPLY="$arg"
      return 0
    fi
  fi

  # Port-only dev shorthand: `:3000` or `:8080/api` -> `http://localhost:3000...`
  if [[ "$arg" == :[0-9]##(|/*|\?*|\#*) ]]; then
    REPLY="http://localhost${arg}"
    return 0
  fi

  # Split authority (`host[:port]`) from `/path`, `?query`, `#fragment`.
  local authority="${arg%%[/?#]*}"
  local rest="${arg#${authority}}"

  # Bracketed IPv6 literal: `[::1]` or `[::1]:8080/path`
  if [[ "$authority" == \[[0-9A-Fa-f:.]##\](|:[0-9]##) ]]; then
    if [[ "$authority" == \[::1\]* ]]; then
      REPLY="http://${arg}"
    else
      REPLY="https://${arg}"
    fi
    return 0
  fi

  local host="$authority"
  local port=""
  if [[ "$authority" == *:[0-9]## ]]; then
    host="${authority%:*}"
    port="${authority##*:}"
  elif [[ "$authority" == *:* ]]; then
    # Unbracketed colon that isn't host:port -> leave untouched.
    REPLY="$arg"
    return 0
  fi

  local host_lc="${(L)host}"

  # `localhost` or `*.localhost`
  if [[ "$host_lc" == "localhost" || "$host_lc" == *.localhost ]]; then
    REPLY="http://${arg}"
    return 0
  fi

  # IPv4 literal: `d.d.d.d`
  if [[ "$host" == [0-9]##.[0-9]##.[0-9]##.[0-9]## ]]; then
    local -a octs=("${(@s:.:)host}")
    local oct
    local -i valid_ip=1
    for oct in "${octs[@]}"; do
      if (( ${#oct} > 3 )) || (( 10#$oct < 0 || 10#$oct > 255 )); then
        valid_ip=0
        break
      fi
    done
    if (( valid_ip )); then
      if [[ "$host" == (127.*|10.*|192.168.*|0.0.0.0|169.254.*) ]] || \
         { [[ "$host" == 172.* ]] && (( 10#${octs[2]} >= 16 && 10#${octs[2]} <= 31 )); } || \
         [[ "$port" == "80" ]]; then
        REPLY="http://${arg}"
      else
        REPLY="https://${arg}"
      fi
      return 0
    fi
  fi

  # Standard DNS domain (`example.com`, `sub.domain.org`, `service.onion`, `mac.local`).
  if [[ "$host_lc" == ([a-z0-9]([a-z0-9-]#[a-z0-9]|).)##([a-z][a-z]##|xn--[a-z0-9-]##) ]]; then
    local tld="${host_lc##*.}"
    # Guard bare filenames with common local document/media extensions (unless `-u` forced URL mode).
    if (( ! force_url )) && [[ -z "$rest" && -z "$port" ]]; then
      case "$tld" in
        html|htm|xhtml|pdf|png|jpg|jpeg|gif|svg|webp|heic|tiff|bmp|ico|\
        txt|rtf|doc|docx|xls|xlsx|ppt|pptx|csv|tsv|json|jsonl|yaml|yml|toml|ini|cfg|conf|log|\
        mp3|mp4|mkv|avi|flac|wav|m4a|ogg|webm|dmg|pkg|iso|gz|tgz|bz2|xz|7z|tar)
          REPLY="$arg"
          return 0
          ;;
      esac
    fi

    if [[ "$tld" == (local|lan|internal|home|arpa|test|onion) || "$port" == "80" ]]; then
      REPLY="http://${arg}"
    else
      REPLY="https://${arg}"
    fi
    return 0
  fi

  # Single-label LAN / local hostname with explicit port (`nas:5000`, `router:8080/admin`).
  if [[ -n "$port" && "$host_lc" == [a-z0-9]([a-z0-9-]#[a-z0-9]|) && "$host_lc" != [0-9]## ]]; then
    if [[ "$port" == "443" ]]; then
      REPLY="https://${arg}"
    else
      REPLY="http://${arg}"
    fi
    return 0
  fi

  REPLY="$arg"
  return 0
}

# Core runtime dispatcher invoked by every bound application function or `macos-apps open`.
function _macos_apps_dispatch() {
  emulate -L zsh
  setopt extended_glob

  local REPLY=""
  local cmd_name=""
  local app_path=""

  if [[ "${1:-}" == "--from-wrapper" ]]; then
    shift
    local arg0="${1:-}"
    (( $# > 0 )) && shift
    # Use `funcstack[2]` so bound commands work reliably even under `setopt no_function_argzero`.
    if (( ${+funcstack} && ${#funcstack} >= 2 )) && [[ -n "${funcstack[2]}" ]]; then
      cmd_name="${funcstack[2]}"
    else
      cmd_name="$arg0"
    fi
    app_path="${MACOS_APPS[$cmd_name]:-}"
  elif [[ "${1:-}" == "--app" ]]; then
    shift
    cmd_name="${1:-macos-apps open}"
    app_path="${2:-}"
    (( $# >= 2 )) && shift 2 || shift $#
  else
    cmd_name="${1:-}"
    (( $# > 0 )) && shift
    app_path="${MACOS_APPS[$cmd_name]:-}"
    if [[ -z "$app_path" ]] && (( ${+funcstack} && ${#funcstack} >= 2 )) && [[ -n "${MACOS_APPS[${funcstack[2]}]:-}" ]]; then
      cmd_name="${funcstack[2]}"
      app_path="${MACOS_APPS[$cmd_name]}"
    fi
  fi

  if [[ -z "$app_path" ]]; then
    print -u2 -r -- "${cmd_name:-macos-apps}: application mapping not found (run 'macos-apps reload')"
    return 127
  fi

  local open_bin="${ZSH_MACOS_APPS_OPEN_BIN:-/usr/bin/open}"
  local -i dry_run=0
  case "${(L)${ZSH_MACOS_APPS_DRY_RUN:-0}}" in
    1|true|yes|on) dry_run=1 ;;
  esac

  local -a open_flags=()
  local -a raw_targets=()
  local -a app_args=()
  local -i seen_ddash=0
  local -i force_url=0
  local opt_prefix opt_char opt_val

  while (( $# > 0 )); do
    if (( seen_ddash )); then
      raw_targets+=("$1")
      shift
      continue
    fi
    case "$1" in
      --print-cmd|--dry-run-open)
        dry_run=1
        shift
        ;;
      --)
        seen_ddash=1
        shift
        ;;
      --args)
        app_args=("--args" "${@:2}")
        break
        ;;
      -[fFWRngjh]##|--fresh|--reveal|--new|--background|--hide|--wait-apps|--header)
        open_flags+=("$1")
        shift
        ;;
      -a|-a?*|-[fFWRngjhet]##a|-[fFWRngjhet]##a?*)
        print -u2 -r -- "${cmd_name}: option '-a' (application) conflicts with '-a ${app_path}' (use 'open -a' directly)"
        return 2
        ;;
      -b|-b?*|-[fFWRngjhet]##b|-[fFWRngjhet]##b?*)
        print -u2 -r -- "${cmd_name}: option '-b' (bundle identifier) conflicts with '-a ${app_path}' (use 'open -b' directly)"
        return 2
        ;;
      -e|-t|-[fFWRngjhet]##)
        if [[ "$1" == *e* ]]; then
          print -u2 -r -- "${cmd_name}: option '-e' (TextEdit) conflicts with '-a ${app_path}' (use 'open -e' or 'textedit' directly)"
        else
          print -u2 -r -- "${cmd_name}: option '-t' (default text editor) conflicts with '-a ${app_path}' (use 'open -t' directly)"
        fi
        return 2
        ;;
      -u|--url)
        if (( $# < 2 )); then
          print -u2 -r -- "${cmd_name}: option '$1' requires an argument"
          return 2
        fi
        REPLY=""
        _macos_apps_normalize_target "$app_path" "$2" 1
        open_flags+=("$1" "$REPLY")
        shift 2
        ;;
      --url=*)
        REPLY=""
        _macos_apps_normalize_target "$app_path" "${1#--url=}" 1
        open_flags+=("--url=$REPLY")
        shift
        ;;
      -u?*)
        REPLY=""
        _macos_apps_normalize_target "$app_path" "${1#-u}" 1
        open_flags+=("-u" "$REPLY")
        shift
        ;;
      -[fFWRngjh]##u)
        if (( $# < 2 )); then
          print -u2 -r -- "${cmd_name}: option '-u' requires an argument"
          return 2
        fi
        opt_prefix="${1%u}"
        REPLY=""
        _macos_apps_normalize_target "$app_path" "$2" 1
        open_flags+=("$opt_prefix" "-u" "$REPLY")
        shift 2
        ;;
      -[fFWRngjh]##u?*)
        opt_prefix="${1%%u*}"
        opt_val="${1#*u}"
        REPLY=""
        _macos_apps_normalize_target "$app_path" "$opt_val" 1
        open_flags+=("$opt_prefix" "-u" "$REPLY")
        shift
        ;;
      -s|-i|-o|--env|--stdin|--stdout|--stderr|--arch)
        if (( $# < 2 )); then
          print -u2 -r -- "${cmd_name}: option '$1' requires an argument"
          return 2
        fi
        open_flags+=("$1" "$2")
        shift 2
        ;;
      -[sio]?*)
        open_flags+=("${1[1,2]}" "${1[3,-1]}")
        shift
        ;;
      -[fFWRngjh]##[sio])
        if (( $# < 2 )); then
          print -u2 -r -- "${cmd_name}: option '-${1[-1]}' requires an argument"
          return 2
        fi
        open_flags+=("${1[1,-2]}" "-${1[-1]}" "$2")
        shift 2
        ;;
      -[fFWRngjh]##[sio]?*)
        opt_prefix="${1%%[sio]*}"
        opt_val="${1#${opt_prefix}}"
        opt_char="${opt_val[1]}"
        opt_val="${opt_val[2,-1]}"
        open_flags+=("$opt_prefix" "-${opt_char}" "$opt_val")
        shift
        ;;
      --env=*|--stdin=*|--stdout=*|--stderr=*|--arch=*)
        open_flags+=("$1")
        shift
        ;;
      *)
        raw_targets+=("$1")
        shift
        ;;
    esac
  done

  local -a final_targets=()
  local raw norm
  for raw in "${raw_targets[@]}"; do
    # Pre-compute URL normalization so bare URLs with `?query`, `(...)`, or `[::1]` skip local globbing.
    REPLY=""
    _macos_apps_normalize_target "$app_path" "$raw" "$force_url"
    norm="$REPLY"

    # If `noglob` preserved an unquoted filesystem wildcard (e.g. `preview *.pdf` or `safari *.html`),
    # expand local filesystem matches safely (never allowing glob qualifiers or URL query tokens).
    if (( ! force_url )) && \
       [[ "$norm" == "$raw" && ! -e "$raw" && ! -L "$raw" ]] && \
       [[ "$raw" != [A-Za-z][A-Za-z0-9+.-]#:* && "$raw" != *[\(\)]* && "$raw" != *\?*=* ]] && \
       [[ "$raw" == *[\*\?\[]* ]]; then
      local -a glob_hits=()
      () {
        setopt local_options no_extended_glob no_bare_glob_qual no_brace_ccl no_ksh_glob no_sh_glob no_bad_pattern null_glob
        glob_hits=( $~raw )
      }
      if (( ${#glob_hits} > 0 )) && [[ -e "${glob_hits[1]}" || -L "${glob_hits[1]}" ]]; then
        local hit
        for hit in "${glob_hits[@]}"; do
          [[ "$hit" == -* ]] && hit="./$hit"
          final_targets+=("$hit")
        done
        continue
      fi
    fi

    # Prevent relative filenames starting with `-` (after `--`) from being parsed as `open` flags.
    if [[ "$norm" == -* ]] && { [[ -e "$norm" || -L "$norm" ]] || (( seen_ddash )); }; then
      norm="./$norm"
    fi
    final_targets+=("$norm")
  done

  local -a argv_exec=("$open_bin" "${open_flags[@]}" -a "$app_path" "${final_targets[@]}" "${app_args[@]}")
  if (( dry_run )); then
    print -r -- "${(j: :)${(@q-)argv_exec}}"
    return 0
  fi

  command "${argv_exec[@]}"
}

# Resolve a user-specified app target (full `.app` path, display name, or slug) to its canonical `.app` path.
function _macos_apps_resolve_spec() {
  emulate -L zsh
  setopt extended_glob
  local spec="$1"
  REPLY=""

  if [[ -z "$spec" ]]; then
    return 1
  fi

  # 1. Explicit path to `.app` bundle
  if [[ "$spec" == */* ]]; then
    local expanded="${spec/#\~/$HOME}"
    [[ "$expanded" != *.app && -d "${expanded}.app" ]] && expanded="${expanded}.app"
    if [[ -d "$expanded" ]]; then
      REPLY="${expanded:A}"
      return 0
    fi
  fi

  # 2. Exact lookup in already-discovered installed or default maps by slug
  local cand_slug=""
  if _macos_apps_slugify "${spec%.app}" "kebab"; then
    cand_slug="$REPLY"
    if [[ -n ${MACOS_INSTALLED_APPS[$cand_slug]+x} ]]; then
      REPLY="${MACOS_INSTALLED_APPS[$cand_slug]}"
      return 0
    fi
    if [[ -n ${MACOS_DEFAULT_APPS[$cand_slug]+x} ]]; then
      REPLY="${MACOS_DEFAULT_APPS[$cand_slug]}"
      return 0
    fi
  fi

  # 3. Direct `.app` lookup across search directories by exact basename (case-insensitive fallback)
  local base="${spec%.app}.app"
  local -a all_dirs=(
    "${_MACOS_APPS_EFFECTIVE_USER_DIRS[@]}"
    "${_MACOS_APPS_EFFECTIVE_SYS_DIRS[@]}"
  )
  local d p
  for d in "${all_dirs[@]}"; do
    if [[ -d "$d/$base" ]]; then
      REPLY="${${:-$d/$base}:A}"
      return 0
    fi
  done
  for d in "${all_dirs[@]}"; do
    for p in "$d"/*.app(N-/); do
      if [[ "${(L)${p:t}}" == "${(L)base}" ]]; then
        REPLY="${p:A}"
        return 0
      fi
    done
  done

  return 1
}

# Remove only functions & aliases previously registered by `zsh-macos-apps` so reload is 100% idempotent
# and user-defined functions overriding a bound command name are NEVER destroyed.
function _macos_apps_unregister_owned() {
  emulate -L zsh
  local al fn
  local -a to_unalias=() to_unfunc=()

  for al in "${_MACOS_APPS_OWNED_ALIASES[@]}"; do
    [[ "${aliases[$al]:-}" == "noglob $al" ]] && to_unalias+=("$al")
  done
  (( ${#to_unalias} > 0 )) && unalias -- "${to_unalias[@]}" 2>/dev/null || true
  _MACOS_APPS_OWNED_ALIASES=()

  local -i has_comps=${+parameters[_comps]}
  for fn in "${_MACOS_APPS_OWNED_FUNCS[@]}"; do
    if [[ -n ${functions[$fn]+x} && -n "$_MACOS_APPS_WRAPPER_BODY" && "${functions[$fn]}" == "$_MACOS_APPS_WRAPPER_BODY" ]]; then
      to_unfunc+=("$fn")
      if (( has_comps )) && [[ "${_comps[$fn]:-}" == "_macos_apps_cmd" ]]; then
        unset "_comps[$fn]"
      fi
    fi
  done
  (( ${#to_unfunc} > 0 )) && unfunction -- "${to_unfunc[@]}" 2>/dev/null || true
  _MACOS_APPS_OWNED_FUNCS=()
}

# Check whether an app basename or slug matches any user-configured exclusion pattern.
function _macos_apps_is_excluded() {
  emulate -L zsh
  setopt extended_glob no_bad_pattern
  local base="$1"
  local slug="$2"
  (( ${+ZSH_MACOS_APPS_EXCLUDE} )) || return 1
  local pat
  local -i matched=0
  for pat in "${ZSH_MACOS_APPS_EXCLUDE[@]}"; do
    [[ -z "$pat" ]] && continue
    matched=0
    {
      {
        if [[ "$base" == $~pat || "${base%.app}" == $~pat || "$slug" == $~pat ]]; then
          matched=1
        fi
      } always {
        (( TRY_BLOCK_ERROR = 0 ))
      }
    } 2>/dev/null
    (( matched )) && return 0
  done
  return 1
}

# Attempt to register a CLI command name -> app_path into `MACOS_APPS` safely.
function _macos_apps_try_bind() {
  emulate -L zsh
  local cmd="$1"
  local app_path="$2"
  local source_kind="$3"
  local allow_shadow="${4:-0}"

  [[ -n "$cmd" && "$cmd" == [a-z0-9]* && "$cmd" == *[a-z]* && "$cmd" != *[^a-z0-9_-]* ]] || return 1

  # Never shadow our own management command.
  [[ "$cmd" == "macos-apps" ]] && return 1

  # If already queued in this scan pass, first writer wins unless custom user map overrides it.
  if [[ -n ${MACOS_APPS[$cmd]+x} ]]; then
    if [[ "$source_kind" == "custom" ]]; then
      MACOS_APPS[$cmd]="$app_path"
      MACOS_APPS_SOURCE[$cmd]="custom"
      unset "MACOS_APPS_COLLISIONS[$cmd]"
      return 0
    fi
    return 1
  fi

  local reason=""
  if [[ -n ${_MACOS_APPS_RESWORDS[$cmd]+x} ]]; then
    reason="resword:$cmd"
  elif [[ -n ${builtins[$cmd]+x} ]]; then
    reason="builtin:$cmd"
  elif [[ -n ${aliases[$cmd]+x} ]]; then
    reason="alias:${aliases[$cmd]}"
  elif [[ -n ${functions[$cmd]+x} ]]; then
    reason="function:${functions_source[$cmd]:-in-memory}"
  elif [[ -n ${commands[$cmd]+x} ]]; then
    reason="command:${commands[$cmd]}"
  fi

  if [[ -n "$reason" ]]; then
    # Never allow shadowing Zsh reserved words or shell builtins (`cd`, `eval`, `exit`, `time`, etc.).
    if [[ "$reason" == (resword:*|builtin:*) || "$allow_shadow" == "0" ]]; then
      MACOS_APPS_COLLISIONS[$cmd]="$reason"
      return 1
    fi
  fi

  MACOS_APPS[$cmd]="$app_path"
  MACOS_APPS_SOURCE[$cmd]="$source_kind"
  unset "MACOS_APPS_COLLISIONS[$cmd]"
  return 0
}

# Atomically write `MACOS_INSTALLED_APPS` as a valid Zsh associative-array file (mode 0600, zero-fork
# via `zsh/system` + `zsh/files`, works even under `PATH=""` and immune to symlink clobbering).
function _macos_apps_write_map_file() {
  emulate -L zsh
  local target_file="$1"
  [[ -n "$target_file" ]] || return 1
  # Refuse to follow or overwrite a symlink at the target path.
  [[ -L "$target_file" ]] && return 1
  # Refuse to overwrite an existing directory (or trailing-slash directory path)
  # before touching temp files so `mv` can never move a `.tmp.*` file inside it.
  if [[ -d "$target_file" || "$target_file" == */ ]]; then
    print -u2 -r -- "macos-apps: target path is a directory: $target_file"
    return 1
  fi

  local -a sorted_keys=("${(@ko)MACOS_INSTALLED_APPS}")
  local -a lines=(
    "# Auto-generated by zsh-macos-apps — map of installed non-default macOS applications"
    "# Sourceable Zsh associative array (slug -> canonical .app bundle path)"
    "typeset -gA MACOS_INSTALLED_APPS=("
  )
  local k
  for k in "${sorted_keys[@]}"; do
    lines+=("  [${(qq)k}]=${(qq)MACOS_INSTALLED_APPS[$k]}")
  done
  lines+=(")")

  # Skip disk write if target is a regular, non-symlink, readable file matching verbatim.
  if [[ -f "$target_file" && ! -L "$target_file" && -r "$target_file" ]]; then
    local -i size_ok=1
    if zmodload -F zsh/stat b:zstat 2>/dev/null; then
      local -A st=()
      if zstat -H st -- "$target_file" 2>/dev/null; then
        (( st[size] <= 4194304 )) || size_ok=0
      fi
    fi
    if (( size_ok )) && [[ "$(<"$target_file")" == "${(F)lines}" ]]; then
      return 0
    fi
  fi

  local -i has_zf=0 has_sysopen=0
  zmodload -F zsh/files b:zf_mkdir b:zf_mv b:zf_rm 2>/dev/null && has_zf=1
  zmodload -F zsh/system b:sysopen p:sysparams 2>/dev/null && has_sysopen=1

  local parent_dir="${target_file:h}"
  if [[ ! -d "$parent_dir" ]]; then
    if (( has_zf )); then
      zf_mkdir -p -m 0700 -- "$parent_dir" 2>/dev/null || return 1
    else
      /bin/mkdir -p -m 0700 -- "$parent_dir" 2>/dev/null || return 1
    fi
  fi

  local tmp_file=""
  if (( has_sysopen )); then
    local fd=""
    local -i attempt=0
    local pid="${sysparams[pid]:-$$}"
    local cand=""
    while (( attempt < 32 )); do
      (( attempt++ ))
      cand="${target_file}.tmp.${pid}.${RANDOM}.${RANDOM}"
      if sysopen -w -o creat,excl,nofollow -m 0600 -u fd -- "$cand" 2>/dev/null; then
        tmp_file="$cand"
        break
      fi
    done
    [[ -n "$tmp_file" ]] || return 1

    local -i write_ok=0
    {
      if print -rl -- "${lines[@]}" >&$fd 2>/dev/null; then
        write_ok=1
      fi
    } always {
      exec {fd}>&- 2>/dev/null || true
    }

    if (( write_ok )); then
      if (( has_zf )); then
        zf_mv -f -- "$tmp_file" "$target_file" 2>/dev/null && return 0
      else
        /bin/mv -f -- "$tmp_file" "$target_file" 2>/dev/null && return 0
      fi
    fi

    if (( has_zf )); then
      zf_rm -f -- "$tmp_file" 2>/dev/null || true
    else
      /bin/rm -f -- "$tmp_file" 2>/dev/null || true
    fi
    return 1
  else
    local mktemp_bin=""
    if [[ -x /usr/bin/mktemp ]]; then
      mktemp_bin="/usr/bin/mktemp"
    elif [[ -x /bin/mktemp ]]; then
      mktemp_bin="/bin/mktemp"
    else
      return 1
    fi
    local old_umask
    old_umask="$(umask)"
    umask 077
    tmp_file="$("$mktemp_bin" "${target_file}.tmp.XXXXXX" 2>/dev/null)" || { umask "$old_umask"; return 1; }
    umask "$old_umask"
    {
      print -rl -- "${lines[@]}" >| "$tmp_file" &&
      /bin/mv -f -- "$tmp_file" "$target_file"
    } 2>/dev/null || {
      /bin/rm -f -- "$tmp_file" 2>/dev/null || true
      return 1
    }
    return 0
  fi
}

# Remove any pending one-shot deferred init hook cleanly.
function _macos_apps_cancel_defer_hook() {
  emulate -L zsh
  if (( $+functions[add-zsh-hook] )); then
    add-zsh-hook -d precmd _macos_apps_defer_precmd 2>/dev/null || true
  fi
  if (( ${+precmd_functions} )); then
    precmd_functions=("${(@)precmd_functions:#_macos_apps_defer_precmd}")
  fi
}

# One-shot `precmd` hook used when `ZSH_MACOS_APPS_DEFER_INIT=1`.
function _macos_apps_defer_precmd() {
  emulate -L zsh
  _macos_apps_cancel_defer_hook
  _macos_apps_init
}

# Discover default & non-default installed macOS applications and bind safe CLI launchers.
# Pure Zsh (`0` forks on startup, low single-digit ms latency).
function _macos_apps_init() {
  emulate -L zsh
  setopt extended_glob typeset_silent no_short_loops

  local REPLY=""
  _macos_apps_cancel_defer_hook
  _macos_apps_unregister_owned

  MACOS_DEFAULT_APPS=()
  MACOS_DEFAULT_APP_NAMES=()
  MACOS_INSTALLED_APPS=()
  MACOS_INSTALLED_APP_NAMES=()
  MACOS_APPS=()
  MACOS_APPS_SOURCE=()
  MACOS_APPS_COLLISIONS=()
  MACOS_APPS_SKIPPED=()

  _MACOS_APPS_EFFECTIVE_SYS_DIRS=()
  _MACOS_APPS_EFFECTIVE_USER_DIRS=()

  if (( ${+ZSH_MACOS_APPS_SYSTEM_DIRS} )); then
    _MACOS_APPS_EFFECTIVE_SYS_DIRS=("${ZSH_MACOS_APPS_SYSTEM_DIRS[@]}")
  else
    _MACOS_APPS_EFFECTIVE_SYS_DIRS=(
      /System/Applications
      /System/Applications/Utilities
      /System/Volumes/Preboot/Cryptexes/App/System/Applications
      /System/Cryptexes/App/System/Applications
      /System/Library/CoreServices/Applications
    )
  fi

  if (( ${+ZSH_MACOS_APPS_USER_DIRS} )); then
    _MACOS_APPS_EFFECTIVE_USER_DIRS=("${ZSH_MACOS_APPS_USER_DIRS[@]}")
  else
    # Per-user directories precede machine-wide `/Applications` so user overrides win deterministically.
    _MACOS_APPS_EFFECTIVE_USER_DIRS=(
      "$HOME/Applications"
      "$HOME/Applications/Home Manager Apps"
      "$HOME/Applications/JetBrains Toolbox"
      "$HOME/Applications/Chrome Apps.localized"
      /Applications
      /Applications/Utilities
      /Applications/Setapp
      "/Applications/Nix Apps"
    )
  fi

  local slug_style="${(L)${ZSH_MACOS_APPS_SLUG_STYLE:-kebab}}"
  local primary_style="kebab"
  [[ "$slug_style" == "compact" ]] && primary_style="compact"

  local -i bind_compact=1
  case "${(L)${ZSH_MACOS_APPS_COMPACT_COMMANDS:-1}}" in
    0|false|no|off) bind_compact=0 ;;
  esac
  [[ "$slug_style" == "both" ]] && bind_compact=1

  local -i enable_shorthands=1
  case "${(L)${ZSH_MACOS_APPS_SHORTHANDS:-1}}" in
    0|false|no|off) enable_shorthands=0 ;;
  esac

  local fallback_prefix="${ZSH_MACOS_APPS_FALLBACK_PREFIX-app-}"

  # Read `.zshrc` / `zstyle` config for enabling default vs non-default installed apps.
  local -i enable_default=1
  case "${(L)${ZSH_MACOS_APPS_ENABLE_DEFAULT:-1}}" in
    0|false|no|off) enable_default=0 ;;
  esac

  local installed_cfg="${(L)${ZSH_MACOS_APPS_MAP_INSTALLED:-}}"
  if [[ -z "$installed_cfg" ]] && (( $+builtins[zstyle] )); then
    # Query concrete context `:macos-apps:init` so both `:macos-apps:*` and `:macos-apps:init` match.
    zstyle -s ':macos-apps:init' map-installed installed_cfg 2>/dev/null || installed_cfg="0"
    installed_cfg="${(L)installed_cfg}"
  fi
  local -i map_installed=0
  local -i expose_installed=0
  _MACOS_APPS_INSTALLED_MODE="0"
  case "$installed_cfg" in
    1|true|yes|on|commands|all)
      map_installed=1
      expose_installed=1
      _MACOS_APPS_INSTALLED_MODE="1"
      ;;
    map-only|map|dict|index)
      map_installed=1
      expose_installed=0
      _MACOS_APPS_INSTALLED_MODE="map-only"
      ;;
  esac

  # Allow explicit override of command exposure via ZSH_MACOS_APPS_EXPOSE_INSTALLED.
  if [[ -n "${ZSH_MACOS_APPS_EXPOSE_INSTALLED:-}" ]]; then
    case "${(L)ZSH_MACOS_APPS_EXPOSE_INSTALLED}" in
      1|true|yes|on) expose_installed=1 ;;
      0|false|no|off) expose_installed=0 ;;
    esac
  fi

  local -i has_exclude=${+ZSH_MACOS_APPS_EXCLUDE}
  local -i custom_user_dirs=${+ZSH_MACOS_APPS_USER_DIRS}
  local -A seen_real=()
  local dir app real disp slug disambig
  local -i dup_idx

  # 1. Scan OS-bundled default macOS applications (`Finder.app` + system app directories).
  local -a sys_candidates=()
  if (( ! ${+ZSH_MACOS_APPS_SYSTEM_DIRS} )) && [[ -d /System/Library/CoreServices/Finder.app ]]; then
    sys_candidates+=(/System/Library/CoreServices/Finder.app)
  fi
  for dir in "${_MACOS_APPS_EFFECTIVE_SYS_DIRS[@]}"; do
    [[ -d "$dir" ]] || continue
    sys_candidates+=("$dir"/*.app(N-/))
  done

  for app in "${sys_candidates[@]}"; do
    real="${app:A}"
    [[ -n ${seen_real[$real]+x} ]] && continue
    disp="${app:t:r}"
    slug="${(L)disp}"
    if [[ "$primary_style" == "compact" ]]; then
      slug="${slug//[^a-z0-9]/}"
    else
      slug="${slug//[^a-z0-9]/-}"
      slug="${slug//--#/-}"
      slug="${${slug#-}%-}"
    fi
    if [[ -z "$slug" || "$slug" != [a-z0-9]* || "$slug" != *[a-z]* || "$slug" == *[^a-z0-9_-]* ]]; then
      _macos_apps_slug_skip_reason "$disp"
      MACOS_APPS_SKIPPED[$real]="$REPLY"
      continue
    fi
    (( has_exclude )) && _macos_apps_is_excluded "${app:t}" "$slug" && continue
    seen_real[$real]=1
    if [[ -z ${MACOS_DEFAULT_APPS[$slug]+x} ]]; then
      MACOS_DEFAULT_APPS[$slug]="$real"
      MACOS_DEFAULT_APP_NAMES[$slug]="$disp"
    else
      dup_idx=2
      while true; do
        if [[ "$primary_style" == "compact" ]]; then
          disambig="${slug}${dup_idx}"
        else
          disambig="${slug}-${dup_idx}"
        fi
        [[ -z ${MACOS_DEFAULT_APPS[$disambig]+x} ]] && break
        (( dup_idx++ ))
      done
      MACOS_DEFAULT_APPS[$disambig]="$real"
      MACOS_DEFAULT_APP_NAMES[$disambig]="$disp"
      MACOS_APPS_COLLISIONS["duplicate:${slug}#${dup_idx}"]="duplicate-slug:${real} -> ${disambig}"
    fi
  done

  # 2. Scan user/third-party application directories.
  #    - Cryptex `/Applications/Safari.app` resolves via `:A` to `/System/*` (macOS 13+).
  #    - On macOS <= 12 (Monterey), `/Applications/Safari.app` is a real directory; classify as default OS app.
  for dir in "${_MACOS_APPS_EFFECTIVE_USER_DIRS[@]}"; do
    [[ -d "$dir" ]] || continue
    for app in "$dir"/*.app(N-/); do
      real="${app:A}"
      [[ -n ${seen_real[$real]+x} ]] && continue
      disp="${app:t:r}"
      slug="${(L)disp}"
      if [[ "$primary_style" == "compact" ]]; then
        slug="${slug//[^a-z0-9]/}"
      else
        slug="${slug//[^a-z0-9]/-}"
        slug="${slug//--#/-}"
        slug="${${slug#-}%-}"
      fi
      if [[ -z "$slug" || "$slug" != [a-z0-9]* || "$slug" != *[a-z]* || "$slug" == *[^a-z0-9_-]* ]]; then
        _macos_apps_slug_skip_reason "$disp"
        MACOS_APPS_SKIPPED[$real]="$REPLY"
        continue
      fi
      (( has_exclude )) && _macos_apps_is_excluded "${app:t}" "$slug" && continue

      if { [[ "$real" == /System/* ]] && (( ! custom_user_dirs )); } || \
         { [[ -z ${MACOS_DEFAULT_APPS[safari]+x} ]] && _macos_apps_is_default_safari "$app" "$real" "$dir" "$custom_user_dirs"; }; then
        seen_real[$real]=1
        if [[ -z ${MACOS_DEFAULT_APPS[$slug]+x} ]]; then
          MACOS_DEFAULT_APPS[$slug]="$real"
          MACOS_DEFAULT_APP_NAMES[$slug]="$disp"
        fi
        continue
      fi

      if (( map_installed )); then
        seen_real[$real]=1
        if [[ -z ${MACOS_INSTALLED_APPS[$slug]+x} ]]; then
          MACOS_INSTALLED_APPS[$slug]="$real"
          MACOS_INSTALLED_APP_NAMES[$slug]="$disp"
        else
          dup_idx=2
          while true; do
            if [[ "$primary_style" == "compact" ]]; then
              disambig="${slug}${dup_idx}"
            else
              disambig="${slug}-${dup_idx}"
            fi
            [[ -z ${MACOS_INSTALLED_APPS[$disambig]+x} ]] && break
            (( dup_idx++ ))
          done
          MACOS_INSTALLED_APPS[$disambig]="$real"
          MACOS_INSTALLED_APP_NAMES[$disambig]="$disp"
          MACOS_APPS_COLLISIONS["duplicate:${slug}#${dup_idx}"]="duplicate-slug:${real} -> ${disambig}"
        fi
      fi
    done
  done

  # 3. Bind default macOS application commands (when enabled).
  local compact_slug
  if (( enable_default )); then
    for slug in "${(@ko)MACOS_DEFAULT_APPS}"; do
      real="${MACOS_DEFAULT_APPS[$slug]}"
      if _macos_apps_try_bind "$slug" "$real" "default" 0; then
        if (( bind_compact )); then
          compact_slug="${slug//-/}"
          [[ "$compact_slug" != "$slug" ]] && _macos_apps_try_bind "$compact_slug" "$real" "default" 0
        fi
      else
        if (( bind_compact )); then
          compact_slug="${slug//-/}"
          [[ "$compact_slug" != "$slug" ]] && _macos_apps_try_bind "$compact_slug" "$real" "default" 0
        fi
        if [[ -n "$fallback_prefix" ]]; then
          _macos_apps_try_bind "${fallback_prefix}${slug}" "$real" "fallback" 0
        fi
      fi
    done

    # Ergonomic default-app shorthands (when shorthands are enabled).
    if (( enable_shorthands )); then
      if [[ -n ${MACOS_DEFAULT_APPS[quicktime-player]+x} ]]; then
        _macos_apps_try_bind "quicktime" "${MACOS_DEFAULT_APPS[quicktime-player]}" "shorthand" 0
      elif [[ -n ${MACOS_DEFAULT_APPS[quicktimeplayer]+x} ]]; then
        _macos_apps_try_bind "quicktime" "${MACOS_DEFAULT_APPS[quicktimeplayer]}" "shorthand" 0
      fi

      # Cross-version alias: `system-settings` (macOS 13+) <-> `system-preferences` (macOS <= 12).
      local sys_settings_path="${MACOS_DEFAULT_APPS[system-settings]:-${MACOS_DEFAULT_APPS[systemsettings]:-}}"
      local sys_prefs_path="${MACOS_DEFAULT_APPS[system-preferences]:-${MACOS_DEFAULT_APPS[systempreferences]:-}}"
      if [[ -n "$sys_settings_path" && -z "$sys_prefs_path" ]]; then
        _macos_apps_try_bind "system-preferences" "$sys_settings_path" "shorthand" 0
        (( bind_compact )) && _macos_apps_try_bind "systempreferences" "$sys_settings_path" "shorthand" 0
      elif [[ -n "$sys_prefs_path" && -z "$sys_settings_path" ]]; then
        _macos_apps_try_bind "system-settings" "$sys_prefs_path" "shorthand" 0
        (( bind_compact )) && _macos_apps_try_bind "systemsettings" "$sys_prefs_path" "shorthand" 0
      fi
    fi
  fi

  # 4. Bind non-default installed application commands (when `ZSH_MACOS_APPS_MAP_INSTALLED` exposes commands).
  if (( map_installed && expose_installed )); then
    for slug in "${(@ko)MACOS_INSTALLED_APPS}"; do
      real="${MACOS_INSTALLED_APPS[$slug]}"
      if _macos_apps_try_bind "$slug" "$real" "installed" 0; then
        if (( bind_compact )); then
          compact_slug="${slug//-/}"
          [[ "$compact_slug" != "$slug" ]] && _macos_apps_try_bind "$compact_slug" "$real" "installed" 0
        fi
      else
        if (( bind_compact )); then
          compact_slug="${slug//-/}"
          [[ "$compact_slug" != "$slug" ]] && _macos_apps_try_bind "$compact_slug" "$real" "installed" 0
        fi
        if [[ -n "$fallback_prefix" ]]; then
          _macos_apps_try_bind "${fallback_prefix}${slug}" "$real" "fallback" 0
        fi
      fi
    done

    # Built-in ergonomic shorthands for popular installed apps (unless disabled via ZSH_MACOS_APPS_SHORTHANDS=0).
    if (( enable_shorthands )); then
      local -a builtin_shorthands=(
        chrome        "google-chrome"
        chrome-beta   "google-chrome-beta"
        chrome-canary "google-chrome-canary"
        chrome-dev    "google-chrome-dev"
        tor           "tor-browser"
        iterm2        "iterm"
        brave         "brave-browser"
        edge          "microsoft-edge"
      )
      local sh_cmd sh_target sh_compact
      for sh_cmd sh_target in "${builtin_shorthands[@]}"; do
        sh_compact="${sh_target//-/}"
        if [[ -n ${MACOS_INSTALLED_APPS[$sh_target]+x} ]]; then
          _macos_apps_try_bind "$sh_cmd" "${MACOS_INSTALLED_APPS[$sh_target]}" "shorthand" 0
        elif [[ -n ${MACOS_INSTALLED_APPS[$sh_compact]+x} ]]; then
          _macos_apps_try_bind "$sh_cmd" "${MACOS_INSTALLED_APPS[$sh_compact]}" "shorthand" 0
        fi
      done

      # Standard iWork (`Keynote.app`, `Numbers.app`, `Pages.app`) are already bound above if present;
      # only fall back to Creator Studio editions when standard iWork bundles are absent.
      local iwork_cmd iwork_cs iwork_cs_compact
      for iwork_cmd in keynote numbers pages; do
        [[ -n ${MACOS_INSTALLED_APPS[$iwork_cmd]+x} ]] && continue
        iwork_cs="${iwork_cmd}-creator-studio"
        iwork_cs_compact="${iwork_cmd}creatorstudio"
        if [[ -n ${MACOS_INSTALLED_APPS[$iwork_cs]+x} ]]; then
          _macos_apps_try_bind "$iwork_cmd" "${MACOS_INSTALLED_APPS[$iwork_cs]}" "shorthand" 0
        elif [[ -n ${MACOS_INSTALLED_APPS[$iwork_cs_compact]+x} ]]; then
          _macos_apps_try_bind "$iwork_cmd" "${MACOS_INSTALLED_APPS[$iwork_cs_compact]}" "shorthand" 0
        fi
      done
    fi
  fi

  # 5. Apply explicit user `.zshrc` associative-array overrides (`typeset -gA ZSH_MACOS_APPS_MAP=( ... )`).
  #    Validate via `_macos_apps_try_bind` FIRST so invalid/protected keys never pollute `MACOS_INSTALLED_APPS`.
  if (( ${+ZSH_MACOS_APPS_MAP} )); then
    local -i allow_custom_shadow=1
    case "${(L)${ZSH_MACOS_APPS_ALLOW_SHADOW:-1}}" in
      0|false|no|off) allow_custom_shadow=0 ;;
    esac
    local user_cmd user_spec resolved_app
    for user_cmd in "${(@ko)ZSH_MACOS_APPS_MAP}"; do
      user_spec="${ZSH_MACOS_APPS_MAP[$user_cmd]}"
      if _macos_apps_resolve_spec "$user_spec"; then
        resolved_app="$REPLY"
        if _macos_apps_try_bind "$user_cmd" "$resolved_app" "custom" "$allow_custom_shadow"; then
          if (( allow_custom_shadow )) && [[ -n ${aliases[$user_cmd]+x} ]]; then
            unalias -- "$user_cmd" 2>/dev/null || true
          fi
          if (( map_installed )) && [[ "$resolved_app" != /System/* && "$resolved_app" != /Applications/Safari.app && -z ${seen_real[$resolved_app]+x} ]]; then
            seen_real[$resolved_app]=1
            MACOS_INSTALLED_APPS[$user_cmd]="$resolved_app"
            MACOS_INSTALLED_APP_NAMES[$user_cmd]="${resolved_app:t:r}"
          fi
        fi
      fi
    done
  fi

  # 6. Persist on-disk Zsh associative-array map file if `ZSH_MACOS_APPS_MAP_FILE` is configured.
  if (( map_installed )) && [[ -n "${ZSH_MACOS_APPS_MAP_FILE:-}" ]]; then
    _macos_apps_write_map_file "$ZSH_MACOS_APPS_MAP_FILE" 2>/dev/null || true
  fi

  # 7. Register all bound commands in a single zero-eval C-level `function` statement!
  local -a bound_cmds=("${(@ko)MACOS_APPS}")
  if (( ${#bound_cmds} > 0 )); then
    function "${bound_cmds[@]}" {
      _macos_apps_dispatch --from-wrapper "$0" "$@"
    }
    _MACOS_APPS_OWNED_FUNCS=("${bound_cmds[@]}")
    _MACOS_APPS_WRAPPER_BODY="${functions[${bound_cmds[1]}]}"

    local c ap ap_base
    # Register Zsh tab completions in-memory without forcing `compinit`.
    if (( $+parameters[_comps] )); then
      for c in "${bound_cmds[@]}"; do
        _comps[$c]=_macos_apps_cmd
      done
    elif (( $+functions[compdef] )); then
      compdef _macos_apps_cmd "${bound_cmds[@]}"
    fi

    # Apply `noglob` wrapper aliases (`browsers` default | `all` | `0`) so unquoted `?`, `[`, `]` in URLs work.
    local noglob_mode="${(L)${ZSH_MACOS_APPS_NOGLOB:-browsers}}"
    if [[ "$noglob_mode" != (0|false|no|off|none) ]]; then
      local -i noglob_all=0
      [[ "$noglob_mode" == (1|true|yes|on|all) ]] && noglob_all=1
      for c in "${bound_cmds[@]}"; do
        [[ -n ${aliases[$c]+x} ]] && continue
        ap="${MACOS_APPS[$c]}"
        ap_base="${ap:t}"
        if (( noglob_all )) || [[ -n ${_MACOS_APPS_KNOWN_BROWSERS[$ap_base]+x} ]] || _macos_apps_matches_url_apps "$ap"; then
          alias -- "${c}=noglob ${c}"
          _MACOS_APPS_OWNED_ALIASES+=("$c")
        fi
      done
    fi
  fi
}

# Zsh Plugin Standard teardown hook (`*_plugin_unload`).
function zsh_macos_apps_plugin_unload() {
  emulate -L zsh
  _macos_apps_cancel_defer_hook
  _macos_apps_unregister_owned

  local _dir="${ZSH_MACOS_APPS_DIR:-}"
  if [[ -n "$_dir" ]]; then
    fpath=("${(@)fpath:#${_dir}/completions}")
    fpath=("${(@)fpath:#${_dir}/functions}")
  fi

  if (( $+parameters[_comps] )) && [[ "${_comps[macos-apps]:-}" == "_macos-apps" ]]; then
    unset '_comps[macos-apps]'
  fi

  if (( ${_MACOS_APPS_OWNED_PMSPEC:-0} )); then
    unset PMSPEC
  fi

  unfunction -- macos-apps _macos-apps _macos_apps_cmd 2>/dev/null || true
  unfunction -m '_macos_apps_*' 'zsh_macos_apps_plugin_unload' 'macos_apps_plugin_unload' 2>/dev/null || true

  unset \
    ZSH_MACOS_APPS_VERSION ZSH_MACOS_APPS_DIR \
    MACOS_DEFAULT_APPS MACOS_DEFAULT_APP_NAMES \
    MACOS_INSTALLED_APPS MACOS_INSTALLED_APP_NAMES \
    MACOS_APPS MACOS_APPS_SOURCE MACOS_APPS_COLLISIONS MACOS_APPS_SKIPPED \
    2>/dev/null || true
  unset -m '_MACOS_APPS_*' 2>/dev/null || true
  return 0
}

function macos_apps_plugin_unload() {
  zsh_macos_apps_plugin_unload "$@"
}

# Setup `PMSPEC` & `$fpath` for `macos-apps` management CLI and completion functions (`_macos-apps`, `_macos_apps_cmd`).
() {
  emulate -L zsh
  local _caller_pmspec="${PMSPEC:-}"
  if (( ! $+PMSPEC )); then
    typeset -gi _MACOS_APPS_OWNED_PMSPEC=1
    typeset -g PMSPEC="0fbisPu"
  fi

  local func_dir="$ZSH_MACOS_APPS_DIR/functions"
  local comp_dir="$ZSH_MACOS_APPS_DIR/completions"
  local _p
  local -i has_comp=0 has_func=0

  for _p in "${fpath[@]}"; do
    [[ "$_p" == "$comp_dir" ]] && has_comp=1
    [[ "$_p" == "$func_dir" ]] && has_func=1
  done

  (( has_comp )) || fpath=("$comp_dir" $fpath)
  if [[ "$_caller_pmspec" != *f* ]] && (( ! has_func )); then
    fpath=("$func_dir" $fpath)
  fi

  autoload -Uz macos-apps _macos-apps _macos_apps_cmd

  if (( $+parameters[_comps] )); then
    _comps[macos-apps]=_macos-apps
  elif (( $+functions[compdef] )); then
    compdef _macos-apps macos-apps
  fi
}

case "${(L)${ZSH_MACOS_APPS_DEFER_INIT:-0}}" in
  1|true|yes|on)
    autoload -Uz add-zsh-hook 2>/dev/null || true
    if (( $+functions[add-zsh-hook] )); then
      add-zsh-hook precmd _macos_apps_defer_precmd
    else
      typeset -ga precmd_functions
      precmd_functions+=(_macos_apps_defer_precmd)
    fi
    ;;
  *)
    _macos_apps_init
    ;;
esac
