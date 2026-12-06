#!/usr/bin/env zsh
# Uninstaller for `zsh-macos-apps`.
# SPDX-License-Identifier: MIT

emulate -L zsh
set -euo pipefail

REPO_DIR="${0:A:h}"

usage() {
  cat <<'EOF'
Usage: ./uninstall.sh [options]

Removes `zsh-macos-apps` symlinks and compiled `.zwc` wordcode files.
Never deletes non-symlink directories, git clones, or user files.

Options:
  --zsh-dir <dir>   Custom site-functions directory to clean
  --purge-cache     Also remove cached map files in ~/.cache/zsh-macos-apps
  --no-zcompdump    Skip clearing stale Zsh completion dump files
  --dry-run         Print actions without modifying the filesystem
  -h, --help        Show this help
EOF
}

zsh_dir_override=""
purge_cache=0
no_zcompdump=0
dry_run=0

while (( $# > 0 )); do
  case "$1" in
    --zsh-dir)
      shift
      (( $# > 0 )) || { print -u2 "Error: --zsh-dir requires a directory argument"; exit 1; }
      [[ -n "$1" ]] || { print -u2 "Error: --zsh-dir requires a directory argument"; exit 1; }
      zsh_dir_override="$1"
      ;;
    --zsh-dir=*)
      zsh_dir_override="${1#--zsh-dir=}"
      [[ -n "$zsh_dir_override" ]] || { print -u2 "Error: --zsh-dir requires a directory argument"; exit 1; }
      ;;
    --purge-cache)
      purge_cache=1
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

is_owned_symlink() {
  local p="$1"
  [[ -L "$p" ]] || return 1
  local target="${p:A}"
  [[ "$target" == "$REPO_DIR" || "$target" == "$REPO_DIR"/* ]]
}

remove_owned_symlink() {
  local p="$1"
  [[ -L "$p" ]] || return 0
  if ! is_owned_symlink "$p"; then
    print -u2 -r -- "==> Skipping symlink outside repo: $p"
    return 0
  fi
  if (( dry_run )); then
    print -r -- "[dry-run] rm -f $p"
  else
    command rm -f -- "$p"
    print -r -- "==> Removed symlink $p"
  fi
}

remove_file() {
  local p="$1"
  [[ -f "$p" || -L "$p" ]] || return 0
  if (( dry_run )); then
    print -r -- "[dry-run] rm -f $p"
  else
    command rm -f -- "$p"
    print -r -- "==> Removed $p"
  fi
}

omz_root="$HOME/.oh-my-zsh"
if [[ -n "${ZSH:-}" && -d "$ZSH" ]]; then
  omz_root="$ZSH"
fi
omz_custom="${ZSH_CUSTOM:-$omz_root/custom}"

plugin_dir="$omz_custom/plugins/zsh-macos-apps"
if [[ -L "$plugin_dir" ]]; then
  remove_owned_symlink "$plugin_dir"
elif [[ -d "$plugin_dir" ]]; then
  local -i removed_any=0
  local entry
  for entry in zsh-macos-apps.plugin.zsh _macos-apps _macos_apps_cmd; do
    if is_owned_symlink "$plugin_dir/$entry"; then
      remove_owned_symlink "$plugin_dir/$entry"
      removed_any=1
    fi
  done

  if (( dry_run )); then
    local -i has_other=0
    local item
    for item in "$plugin_dir"/*(DN); do
      case "${item:t}" in
        zsh-macos-apps.plugin.zsh|_macos-apps|_macos_apps_cmd)
          is_owned_symlink "$item" || has_other=1
          ;;
        *)
          has_other=1
          ;;
      esac
    done
    if (( ! has_other )); then
      print -r -- "[dry-run] rmdir $plugin_dir"
    elif (( removed_any )); then
      print -r -- "[dry-run] preserve non-empty directory $plugin_dir"
    fi
  else
    local -a remaining=("$plugin_dir"/*(DN))
    if (( ${#remaining} == 0 )); then
      command rmdir -- "$plugin_dir" 2>/dev/null && print -r -- "==> Removed empty directory $plugin_dir" || true
    else
      print -u2 -r -- "==> Preserved non-empty directory (not a symlink install): $plugin_dir"
    fi
  fi
fi

remove_owned_symlink "$omz_custom/zsh-macos-apps.zsh"
remove_owned_symlink "$omz_custom/completions/_macos-apps"
remove_owned_symlink "$omz_custom/completions/_macos_apps_cmd"

site_dir="${zsh_dir_override:-${XDG_DATA_HOME:-$HOME/.local/share}/zsh/site-functions}"
for fn in macos-apps _macos-apps _macos_apps_cmd; do
  remove_owned_symlink "$site_dir/$fn"
done

for zwc in "$REPO_DIR"/*.zwc*(N) "$REPO_DIR"/functions/*.zwc*(N) "$REPO_DIR"/completions/*.zwc*(N); do
  remove_file "$zwc"
done

if (( purge_cache )); then
  cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh-macos-apps"
  if [[ -d "$cache_dir" && ! -L "$cache_dir" && "$cache_dir" != "/" && "$cache_dir" != "$HOME" ]]; then
    if (( dry_run )); then
      print -r -- "[dry-run] rm -rf $cache_dir"
    else
      command rm -rf -- "$cache_dir"
      print -r -- "==> Removed cache directory $cache_dir"
    fi
  fi
fi

if (( ! no_zcompdump )); then
  zdot="${ZDOTDIR:-$HOME}"
  typeset -aU dumps=()
  if [[ -n "${ZSH_COMPDUMP:-}" ]]; then
    [[ -e "$ZSH_COMPDUMP" || -L "$ZSH_COMPDUMP" ]] && dumps+=("$ZSH_COMPDUMP")
    [[ -e "${ZSH_COMPDUMP}.zwc" || -L "${ZSH_COMPDUMP}.zwc" ]] && dumps+=("${ZSH_COMPDUMP}.zwc")
  fi
  dumps+=("$zdot"/.zcompdump*(N))

  if (( dry_run )); then
    if (( ${#dumps} > 0 )); then
      for d in "${dumps[@]}"; do
        print -r -- "[dry-run] rm -f $d"
      done
    else
      print -r -- "[dry-run] refresh completion dump (none present in ${ZSH_COMPDUMP:-$zdot/.zcompdump*})"
    fi
  elif (( ${#dumps} > 0 )); then
    command rm -f -- "${dumps[@]}"
    print -r -- "==> Cleared ${#dumps} stale Zsh completion dump file(s)"
  fi
fi
