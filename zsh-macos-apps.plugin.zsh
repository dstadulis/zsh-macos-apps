# zsh-macos-apps.plugin.zsh — Oh My Zsh / Zsh Plugin Standard entrypoint
# Conforms to the Zsh Plugin Standard (ZERO, PMSPEC, fpath, *_plugin_unload):
# https://wiki.zshell.dev/community/zsh_plugin_standard
# SPDX-License-Identifier: MIT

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

source "$ZSH_MACOS_APPS_DIR/macos-apps.zsh"
