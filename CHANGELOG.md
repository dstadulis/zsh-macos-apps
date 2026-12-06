# Changelog

All notable changes to `zsh-macos-apps` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.0] - 2026-12-02

### Added

- **Pure-Zsh macOS Application Discovery & Zero-Fork Launchers (`macos-apps.zsh`)**:
  - Automatic discovery of OS-bundled macOS applications across `/System/Applications`, `/System/Applications/Utilities`, Cryptex system application paths, `/System/Library/CoreServices/Applications`, and `Finder.app`, plus macOS 10.15–12 Monterey `/Applications/Safari.app` default classification.
  - Opt-in non-default installed-application mapping (`ZSH_MACOS_APPS_MAP_INSTALLED=1` or `map-only`, with `zstyle ':macos-apps:init' map-installed` support) populating `$MACOS_INSTALLED_APPS` and `$MACOS_INSTALLED_APP_NAMES`, prioritizing `$HOME/Applications` (including `Home Manager Apps`, `JetBrains Toolbox`, and `Chrome Apps.localized`) ahead of `/Applications`, `/Applications/Utilities`, `/Applications/Setapp`, and `/Applications/Nix Apps`, with deterministic `-2` duplicate-slug disambiguation.
  - Single-statement, zero-`eval` multi-name function binding (`0` startup forks, `0` stdout/stderr on load — Powerlevel10k instant-prompt safe), 5-layer collision protection (`$reswords`, `$builtins`, `$aliases`, `$functions`, `$commands`) with configurable `app-*` fallbacks, user-function override preservation across reloads, `ZSH_MACOS_APPS_DEFER_INIT=1` one-shot `precmd` initialization, and `MACOS_APPS_SKIPPED` tracking for unslugifiable or purely numeric bundle names.
  - Cross-version `system-settings` <-> `system-preferences` aliases, `quicktime` shorthand, and standard-first Apple iWork (`keynote`/`numbers`/`pages`) bindings with fallback to `*-creator-studio` editions only when standard bundles are absent.
- **Smart URL Normalization & Canonical `open(1)` Dispatch**:
  - Bare public domains (`example.com`), `localhost:port`, `:port` (`:5173`), single-label LAN `host:port` (`nas:5000`, `nas:443`), IPv4, bracketed IPv6 (`[::1]:8080`), and local/special TLDs (`.local`, `.onion`, …) normalized to `http://` or `https://` for HTTP-capable apps while preserving local-file precedence.
  - `noglob` wrapper aliases for browsers with safe local wildcard expansion (`safari *.html`), canonical ordering of `open(1)` flags before `-a <App.app>` (including combined/attached `-u`/`-gu`/`-hs`, `-u` forced URL normalization, `--print-cmd`/`--dry-run-open`, `--`, and `--args`), and explicit exit-`2` conflict validation for `-a`/`-b`/`-e`/`-t` (including attached and combined short forms).
- **Zsh Plugin Standard, Zimfw & Management CLI**:
  - Single root plugin entrypoint (`zsh-macos-apps.plugin.zsh`) plus Zimfw entrypoint (`init.zsh`) implementing `$ZERO` + `funcfiletrace` resolution, `PMSPEC` handling, leak-free `zsh_macos_apps_plugin_unload`, and clean `OSTYPE != darwin*` no-op on non-macOS hosts.
  - Autoloaded `macos-apps` CLI (`functions/macos-apps`) providing `list` (`--default`, `--installed`, `--commands`, `--collisions`, `--all`, `--json`, `--tsv`), `map` (`--sourceable`, `--zshrc`, `--json`, `--tsv`, `--write`), `open` (with zero-fork `fzf` picker), `dry-run`, `which`, `reload`, `compile` (with read-only directory checks), strictly read-only `doctor`, `version`, and `help`.
  - Strict `compsys` tab completions (`completions/_macos-apps`, `completions/_macos_apps_cmd`) guarded with `emulate -L zsh` and `_comp_options` for `KSH_ARRAYS` and `COMPLETE_ALIASES` safety.
- **Installer, Verification Tooling, CI/CD, Showcase & Governance**:
  - Portable symlink installer (`install.sh`) and ownership-verified safe uninstaller (`uninstall.sh`) with `--omz-plugin`, `--omz-custom`, `--zsh-dir`, `--no-compile`, `--no-zcompdump`, `--purge-cache`, and `--dry-run`.
  - `Makefile` (`lint`, `test`, `zcompile`, `clean`, `bench`, `check`, `install`, `uninstall`), comprehensive hermetic + real PTY `<TAB>` + live Cryptex test suite (`tests/run_tests.zsh`), SHA-pinned GitHub Actions `[ubuntu-latest, macos-latest]` CI matrix, Dependabot config, and FOSS governance files.
  - Zero-dependency interactive showcase & dispatch simulator hosted on the orphan `gh-pages` branch (`https://dstadulis.github.io/zsh-macos-apps/`), keeping `main` 100% pure Zsh.

### Security

- Mitigated arithmetic subscript command execution by replacing dynamic associative-array arithmetic lookups with literal string equality and base-10 length-bounded IPv4 validation.
- Mitigated bare glob qualifier command execution (`(e:...:)`) during `noglob` local wildcard expansion via `no_bare_glob_qual no_brace_ccl no_ksh_glob no_sh_glob` and URL/parenthesis guards.
- Hardened `ZSH_MACOS_APPS_MAP_FILE` persistence against symlink clobbering, existing directory target clobbering (`-L` and `-d` guards before temp-file creation), PID races, permissive `umask 0000`, and empty `PATH=""` via atomic `0600` `O_CREAT|O_EXCL|O_NOFOLLOW` writes (`zsh/system` `sysopen` + `zsh/files` `zf_mkdir`/`zf_mv`/`zf_rm`, with `umask 077` + `/usr/bin/mktemp` + `/bin/*` fallback).
- Hardened third-party `Info.plist` URL-scheme detection using `-f && ! -L` checks, a `10 MiB` `zstat` size bound, and structural `/usr/bin/plutil -extract CFBundleURLTypes json -o -` extraction (eliminating `LSApplicationQueriesSchemes` false positives and supporting binary plists and uppercase `HTTPS`).
- Hardened `uninstall.sh` to verify symlink ownership before unlinking and never `rm -rf` real directories or git clones, and added full RFC 8259 control-character (`U+0000..U+001F`) JSON escaping in `functions/macos-apps`.

[Unreleased]: https://github.com/dstadulis/zsh-macos-apps/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/dstadulis/zsh-macos-apps/releases/tag/v1.0.0
