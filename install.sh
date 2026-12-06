#!/usr/bin/env zsh
# Symlink installer for `zsh-macos-apps` (macOS app CLI launchers & installed-apps mapper).
# SPDX-License-Identifier: MIT

emulate -L zsh
set -euo pipefail

REPO_DIR="${0:A:h}"

usage() {
  cat <<'EOF'
Usage: ./install.sh [options]

Installs `zsh-macos-apps` (`safari`, `preview`, `textedit`, `macos-apps`, completions,
and non-default installed-app mapping) into your local Zsh configuration.

Options:
  --omz-plugin      Link as an Oh My Zsh plugin under $ZSH_CUSTOM/plugins/zsh-macos-apps (default when Oh My Zsh is present)
  --omz-custom      Link zsh-macos-apps.zsh + completions directly into $ZSH_CUSTOM
  --zsh-dir <dir>   Link autoload & completion functions into <dir> (fallback: ~/.local/share/zsh/site-functions)
  --no-compile      Skip compiling .zwc Zsh wordcode files
  --no-zcompdump    Skip clearing stale Zsh completion dump files
  --dry-run         Print actions without modifying the filesystem
  -h, --help        Show this help
EOF
}

mode=""
zsh_dir_override=""
no_compile=0
no_zcompdump=0
dry_run=0

while (( $# > 0 )); do
  case "$1" in
    --omz-plugin)
      mode="omz-plugin"
      ;;
    --omz-custom)
      mode="omz-custom"
      ;;
    --zsh-dir)
      shift
      (( $# > 0 )) || { print -u2 "Error: --zsh-dir requires a directory argument"; exit 1; }
      [[ -n "$1" ]] || { print -u2 "Error: --zsh-dir requires a directory argument"; exit 1; }
      zsh_dir_override="$1"
      mode="site-functions"
      ;;
    --zsh-dir=*)
      zsh_dir_override="${1#--zsh-dir=}"
      [[ -n "$zsh_dir_override" ]] || { print -u2 "Error: --zsh-dir requires a directory argument"; exit 1; }
      mode="site-functions"
      ;;
    --no-compile)
      no_compile=1
      ;;
    --no-zcompdump)
      no_zcompdump=1
      ;;
    --dry-run)
      dry_run=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      print -u2 -r -- "Error: unknown option: $1"
      usage >&2
      exit 1
      ;;
  esac
  shift
done

# Note: `$ZSH` is used by Oh My Zsh for its root directory AND by Makefiles for the zsh binary.
omz_root="$HOME/.oh-my-zsh"
if [[ -n "${ZSH:-}" && -d "$ZSH" ]]; then
  omz_root="$ZSH"
fi
omz_custom="${ZSH_CUSTOM:-$omz_root/custom}"

zsh_bin=""
if [[ -n "${ZSH:-}" && -f "$ZSH" && -x "$ZSH" ]]; then
  zsh_bin="$ZSH"
elif (( $+commands[zsh] )); then
  zsh_bin="${commands[zsh]}"
else
  zsh_bin="/bin/zsh"
fi

if [[ -z "$mode" ]]; then
  if [[ -d "$omz_custom" || -d "$omz_root" ]]; then
    mode="omz-plugin"
  else
    mode="site-functions"
  fi
fi

run_link() {
  local src="$1" dst="$2"
  if (( dry_run )); then
    print -r -- "[dry-run] ln -sfn $src $dst"
    return 0
  fi
  if [[ ! -d "${dst:h}" ]]; then
    command mkdir -p "${dst:h}"
  fi
  command ln -sfn "$src" "$dst"
  print -r -- "==> Linked $dst -> $src"
}

refresh_zcompdump() {
  (( no_zcompdump )) && return 0
  local zdot="${ZDOTDIR:-$HOME}"
  local -aU dumps=()
  if [[ -n "${ZSH_COMPDUMP:-}" ]]; then
    [[ -e "$ZSH_COMPDUMP" || -L "$ZSH_COMPDUMP" ]] && dumps+=("$ZSH_COMPDUMP")
    [[ -e "${ZSH_COMPDUMP}.zwc" || -L "${ZSH_COMPDUMP}.zwc" ]] && dumps+=("${ZSH_COMPDUMP}.zwc")
  fi
  dumps+=("$zdot"/.zcompdump*(N))

  if (( dry_run )); then
    if (( ${#dumps} > 0 )); then
      local d
      for d in "${dumps[@]}"; do
        print -r -- "[dry-run] rm -f $d"
      done
    else
      print -r -- "[dry-run] refresh completion dump (none present in ${ZSH_COMPDUMP:-$zdot/.zcompdump*})"
    fi
    return 0
  fi

  if (( ${#dumps} > 0 )); then
    command rm -f -- "${dumps[@]}"
    print -r -- "==> Cleared ${#dumps} stale Zsh completion dump file(s)"
  fi
}

case "$mode" in
  omz-plugin)
    run_link "$REPO_DIR/zsh-macos-apps.plugin.zsh" "$omz_custom/plugins/zsh-macos-apps/zsh-macos-apps.plugin.zsh"
    run_link "$REPO_DIR/completions/_macos-apps" "$omz_custom/plugins/zsh-macos-apps/_macos-apps"
    run_link "$REPO_DIR/completions/_macos_apps_cmd" "$omz_custom/plugins/zsh-macos-apps/_macos_apps_cmd"
    ;;
  omz-custom)
    run_link "$REPO_DIR/zsh-macos-apps.plugin.zsh" "$omz_custom/zsh-macos-apps.zsh"
    run_link "$REPO_DIR/completions/_macos-apps" "$omz_custom/completions/_macos-apps"
    run_link "$REPO_DIR/completions/_macos_apps_cmd" "$omz_custom/completions/_macos_apps_cmd"
    ;;
  site-functions)
    target_dir="${zsh_dir_override:-${XDG_DATA_HOME:-$HOME/.local/share}/zsh/site-functions}"
    for fn_src in "$REPO_DIR"/functions/*(.N) "$REPO_DIR"/completions/*(.N); do
      [[ "$fn_src" == *.zwc || "$fn_src" == *.zwc.old ]] && continue
      run_link "$fn_src" "$target_dir/${fn_src:t}"
    done
    ;;
esac

if (( ! no_compile )); then
  if (( dry_run )); then
    print -r -- "[dry-run] compile .zwc wordcode in $REPO_DIR"
  else
    ZSH_MACOS_APPS_FORCE_OS=1 ZSH_MACOS_APPS_ENABLE_DEFAULT=0 ZSH_MACOS_APPS_MAP_INSTALLED=0 \
      "$zsh_bin" -fc 'source "$1/macos-apps.zsh" && macos-apps compile' -- "$REPO_DIR"
  fi
fi

refresh_zcompdump

case "$mode" in
  omz-plugin)
    print -r -- "==> Ensure 'zsh-macos-apps' is listed in plugins=(...) in ~/.zshrc"
    ;;
  omz-custom)
    print -r -- "==> Installed into $omz_custom/zsh-macos-apps.zsh (auto-sourced by Oh My Zsh)"
    print -r -- "==> Note: Oh My Zsh does not add \$ZSH_CUSTOM/completions to \$fpath automatically;"
    print -r -- "    completions are auto-registered from $REPO_DIR/completions at source time (or use --omz-plugin)."
    ;;
  site-functions)
    print -r -- "==> Add 'source $REPO_DIR/zsh-macos-apps.plugin.zsh' to ~/.zshrc"
    ;;
esac
