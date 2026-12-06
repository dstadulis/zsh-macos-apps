# `zsh-macos-apps` — Zero-Fork macOS Application CLI & Installed-App Mapper for Zsh

[![CI](https://github.com/dstadulis/zsh-macos-apps/actions/workflows/ci.yml/badge.svg)](https://github.com/dstadulis/zsh-macos-apps/actions/workflows/ci.yml)
[![Release](https://img.shields.io/badge/release-v1.0.0-blue)](CHANGELOG.md)
[![Zsh 5.8+](https://img.shields.io/badge/zsh-5.8%2B-orange)](https://www.zsh.org/)
[![macOS 10.15+](https://img.shields.io/badge/macOS-10.15%2B-lightgrey)](#requirements--compatibility)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

> **Interactive Showcase & Dispatch Simulator**: **[dstadulis.github.io/zsh-macos-apps](https://dstadulis.github.io/zsh-macos-apps/)** — try the live Zsh dispatch simulator, side-by-side alias failure traces, and interactive `~/.zshrc` configurator (zero-dependency static site hosted from the orphan `gh-pages` branch).

`zsh-macos-apps` lets you launch default macOS applications directly from Zsh — `$ safari example.com`, `$ preview doc.pdf`, `$ textedit notes.txt`, `$ finder -R file`, `$ system-settings` — instead of typing `open -a Application argument`, while also providing an opt-in `~/.zshrc` setting (`ZSH_MACOS_APPS_MAP_INSTALLED=1`) to build an inspectable associative-array map (`$MACOS_INSTALLED_APPS`) and safe CLI launchers for non-default installed applications.

Startup app discovery and atomic map-file persistence run **100% in-process in pure Zsh (`0` `fork(2)` calls, `0` `eval` calls, `0` stdout/stderr on load)** via built-in `zsh/system` (`sysopen`) and `zsh/files` (`zf_mkdir`/`zf_mv`/`zf_rm`) — falling back gracefully to `/usr/bin/mktemp` + `/bin/*` only on stripped Zsh builds lacking those modules. Unknown third-party `.app` bundles are probed lazily for HTTP/HTTPS URL schemes via `/usr/bin/plutil` on first invocation only and memoized in memory. Powerlevel10k instant-prompt safe, `compaudit`-clean, and cleanly ignored on non-macOS hosts.

---

## Requirements & Compatibility

| Platform / Runtime | Support | Notes |
| :--- | :--- | :--- |
| **Zsh 5.8+** | Full | Tested with Apple Zsh (`/bin/zsh`) and Homebrew Zsh; strict-option safe (`nounset`, `warn_create_global`, `ksh_arrays`, `sh_word_split`, `err_exit`, `no_aliases`, `no_function_argzero`, `PATH=""`). |
| **macOS 13 Ventura – current** | Full | Canonicalizes Cryptex `/Applications/Safari.app` symlinks via `:A` into `/System/...` under `$MACOS_DEFAULT_APPS`; binds cross-version `system-preferences` alias to `System Settings.app`. |
| **macOS 10.15 Catalina – 12 Monterey** | Full | Detects real `/Applications/Safari.app` bundles as default OS apps under `$MACOS_DEFAULT_APPS` (never misclassified as third-party); binds cross-version `system-settings` alias to `System Preferences.app`. |
| **Linux / BSD / non-Darwin** | Safe no-op | Returns `0` immediately when `OSTYPE != darwin*` with zero `$fpath`, `PMSPEC`, or namespace mutations (override via `ZSH_MACOS_APPS_FORCE_OS=1` for cross-platform hermetic testing). |

---

## Why Naive `alias safari="open -a Safari"` Fails

Hand-written `open -a` aliases break on four macOS and Zsh edge cases:

1. **Bare domains treated as missing files**: Running `open -a Safari example.com` fails with `The file .../example.com does not exist.` because `/usr/bin/open` only recognizes URLs with an explicit scheme (`https://...`), and unquoted `?` or `[::1]` in URLs triggers Zsh's `no matches found` glob error. `zsh-macos-apps` automatically normalizes bare domains, `localhost:port`, `:port`, single-label LAN `host:port` (`nas:5000`), IPv4, and bracketed IPv6 literals to `http://` or `https://` for HTTP-capable apps, wraps browser commands in `noglob` while still safely expanding matching local wildcards (`safari *.html`, with `no_bare_glob_qual`), preserves local-file precedence, and orders `open(1)` flags canonically before `-a <App.app>`.
2. **Cryptex & Monterey `Safari.app` classification**: On macOS 13+, `/Applications/Safari.app` is a symlink into `/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app`; on macOS 10.15–12 Monterey, `/Applications/Safari.app` is a real bundle directory. Naive `/Applications/*.app` scans duplicate or misclassify Safari (or miss symlinked Nix/Homebrew bundles). `zsh-macos-apps` discovers real and symlinked `.app` bundles (`(N-/)`), canonicalizes every path via `:A`, deduplicates targets, and classifies `/System/*` and `/Applications/Safari.app` strictly under `$MACOS_DEFAULT_APPS` — never `$MACOS_INSTALLED_APPS`.
3. **POSIX, Oh My Zsh, Homebrew, and late-`PATH` collisions**: Unchecked aliases silently shadow `/usr/bin/mail`, `/usr/bin/calendar`, `/usr/bin/shortcuts`, Oh My Zsh's `macos` plugin `music` function, Homebrew CLIs (`firefox`, `vlc`, `zed`, `wezterm`), or personal functions. `zsh-macos-apps` inspects all five Zsh command layers via `zsh/parameter` (`$reswords`, `$builtins`, `$aliases`, `$functions`, `$commands`), leaves existing commands intact, records collisions in `$MACOS_APPS_COLLISIONS`, exposes non-colliding fallbacks (`app-mail`, `app-music`, `app-firefox`), preserves user-defined function overrides across reloads, and supports `ZSH_MACOS_APPS_DEFER_INIT=1` so binaries added later in `~/.zshrc` (e.g., `brew shellenv`, `nvm`, `pyenv`) are never shadowed. Zsh reserved words and shell builtins (`cd`, `eval`, `time`, …) can never be shadowed.
4. **Fork overhead and noisy startups**: Spawning `find`, `mdfind`, `ls`, or `plutil` during `.zshrc` load adds startup latency and can break Powerlevel10k instant prompt. `zsh-macos-apps` discovers bundles with pure-Zsh globbing, writes persisted maps zero-fork via `zsh/system` + `zsh/files`, binds all launchers in a single C-level multi-name `function "${bound_cmds[@]}"` statement (zero `eval`), emits zero output on load, and cleans up only its own unchanged wrappers on `source ~/.zshrc` or `macos-apps reload`.

| Capability | Manual `alias safari="open -a Safari"` | `open -a <App> <arg>` | **`zsh-macos-apps`** |
| :--- | :--- | :--- | :--- |
| **Bare domain (`safari example.com`)** | Fails (`file does not exist`) | Fails (`file does not exist`) | **Rewrites to `https://example.com`** |
| **Local dev & LAN (`localhost:3000`, `:5173`, `nas:5000`)** | Fails | Fails | **Rewrites to `http://...` (`:443` → `https://`)** |
| **Unquoted URL `?` / `[::1]` + local `*.html` globs** | Zsh glob error | Zsh glob error | **`noglob` on browsers + `no_bare_glob_qual` local globbing** |
| **macOS 10.15–12 & 13+ Cryptex `Safari.app`** | Manual | N/A | **Canonical `:A` + Monterey guard → `$MACOS_DEFAULT_APPS`** |
| **Collision protection & late-`PATH` safety** | Shadows silently | Manual | **5-layer check + `app-*` fallback + `ZSH_MACOS_APPS_DEFER_INIT=1`** |
| **Non-default installed app map (`$MACOS_INSTALLED_APPS`)** | Manual per app | None | **Opt-in `.zshrc` map, atomic `0600` file & CLI** |
| **Startup forks / `eval` / stdout** | `0` / `0` / `0` | N/A | **`0` forks* / `0` `eval` / `0` output** |

*\*`0` forks on standard Zsh builds with `zsh/system` + `zsh/files` (graceful `/usr/bin/mktemp` + `/bin/*` fallback on stripped builds; lazy memoized `/usr/bin/plutil` probing only on first invocation of an unknown third-party bundle).*

---

## Quickstart

```zsh
# Default macOS applications (available immediately on load)
safari example.com                      # -> /usr/bin/open -a .../Safari.app https://example.com
safari localhost:3000                   # -> /usr/bin/open -a .../Safari.app http://localhost:3000
safari :5173                            # -> /usr/bin/open -a .../Safari.app http://localhost:5173
safari nas:5000                         # -> /usr/bin/open -a .../Safari.app http://nas:5000
safari -g example.com                   # open in background (-g placed before -a Safari.app)
safari example.com/search?q=zsh [::1]:8080  # unquoted ? and IPv6 work cleanly via noglob
preview doc.pdf                         # -> /usr/bin/open -a .../Preview.app doc.pdf
textedit notes.txt                      # -> /usr/bin/open -a .../TextEdit.app notes.txt
finder -R file                          # reveal `file` in Finder
system-settings                         # open System Settings (cross-version `system-preferences` also bound)

# Non-default installed applications (with `ZSH_MACOS_APPS_MAP_INSTALLED=1` in ~/.zshrc)
chrome example.com                      # shorthand for `google-chrome` -> Google Chrome.app
print -rl -- ${(kv)MACOS_INSTALLED_APPS}  # inspect slug -> canonical .app bundle path map

# Safe dry-run inspection (prints exact /usr/bin/open invocation without opening a window)
safari --print-cmd example.com
safari --print-cmd -g -n example.com --args --private-window

# Colliding system/OMZ/Homebrew names stay untouched; launch via fallback prefix (`app-`)
app-mail                                # Mail.app (preserves /usr/bin/mail)
app-music                               # Music.app (preserves Oh My Zsh `macos` plugin `music`)
```

### URL Normalization & Dispatch Rules

- **Scheme inference (HTTP-capable apps only, or any app when `-u`/`--url` is passed)**:
  - Bare public domains (`example.com`, `news.ycombinator.com/newest`) and public IPv4 (`1.1.1.1`) → `https://...`
  - `localhost`, `*.localhost`, `:port` (`:5173` → `http://localhost:5173`), single-label LAN `host:port` (`nas:5000` → `http://nas:5000`, `nas:443` → `https://nas:443`), private/loopback IPv4 (`127.*`, `10.*`, `172.16-31.*`, `192.168.*`, `169.254.*`, `0.0.0.0`), `[::1]`, port `:80`, and local/special TLDs (`.local`, `.lan`, `.internal`, `.home`, `.arpa`, `.test`, `.onion`) → `http://...`
  - Explicit URI schemes (`https://`, `http://`, `file://`, `mailto:`, `dict:`, `about:`, …) pass through untouched.
- **Local-file precedence**: Existing files/symlinks (`-e` / `-L`), explicit paths (`/`, `./`, `../`, `~`), single-letter extensions (such as `main.c` — domains require a ≥2-letter TLD or `xn--` punycode), and non-existent bare filenames with common document/media/archive extensions (`html`, `pdf`, `png`, `txt`, `json`, `mp4`, `dmg`, …) are **not** rewritten to `https://`. Pass `-u <url>` / `--url <url>` (including attached `-uexample.com` or combined `-gu example.com`) to force URL normalization and pass `-u <normalized-url>` to `open(1)` even when a local file has the same name, `ZSH_MACOS_APPS_URL_SHORTHAND=0`, or the target is a non-HTTP app.
- **Non-browser apps & terminals**: Non-HTTP apps (`preview`, `textedit`, `calculator`, `finder`, …) and terminal bundles (`Terminal.app`, `iTerm`, `WezTerm`, `Ghostty`, `Alacritty`, `kitty`, …) never rewrite arguments to URLs unless `-u`/`--url` is explicitly passed. Unknown third-party `.app` bundles are checked lazily and memoized via `/usr/bin/plutil -extract CFBundleURLTypes json -o -` on `Contents/Info.plist` (XML and binary plists, case-insensitive `CFBundleURLSchemes` only).
- **Per-command flags**: Standard `open(1)` flags — including combined short flags such as `-gn`, `-gu`, `-hs` (`-g`/`--background`, `-j`/`--hide`, `-n`/`--new`, `-F`/`--fresh`, `-W`/`--wait-apps`, `-R`/`--reveal`, `-f`, `-h`, `--header`, plus value flags `-u`/`--url`, `-s`, `-i`, `-o`, `--env`, `--arch`, `--stdin`, `--stdout`, `--stderr`) — are placed before `-a <App.app>`. Conflicting `-a`/`-b`/`-e`/`-t` flags exit `2` with a clear diagnostic. `--print-cmd` / `--dry-run-open` prints the resolved command without executing, `--` terminates option parsing (rewriting leading-dash filenames such as `-dash.txt` to `./-dash.txt`), and `--args ...` forwards trailing arguments directly to the app's `main()`.

---

## Configuration (`~/.zshrc`)

Place configuration variables (or `zstyle`) **before** `source $ZSH/oh-my-zsh.sh` (or before sourcing `zsh-macos-apps.plugin.zsh`):

```zsh
# Map non-default installed macOS applications into $MACOS_INSTALLED_APPS:
#   1        -> populate $MACOS_INSTALLED_APPS AND bind safe CLI commands (e.g. `chrome`, `ghostty`)
#   map-only -> populate $MACOS_INSTALLED_APPS only (no third-party global commands; use `macos-apps open`)
#   0        -> default OS apps only (default)
ZSH_MACOS_APPS_MAP_INSTALLED=1

# Optional: defer initial app binding until the first prompt (one-shot `precmd` hook)
# so late `~/.zshrc` PATH entries (brew shellenv, nvm, pyenv) & functions are never shadowed.
# ZSH_MACOS_APPS_DEFER_INIT=1

# Optional: persist $MACOS_INSTALLED_APPS as a mode-0600 sourceable Zsh associative-array file
# ZSH_MACOS_APPS_MAP_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/zsh-macos-apps/installed-apps.zsh"

# Optional: explicit command -> app overrides (display name, slug, or full .app path)
# typeset -gA ZSH_MACOS_APPS_MAP=(
#   [gchrome]="Google Chrome"
#   [firefox]="Firefox"
# )
```

`zstyle` is also supported as a fallback when `ZSH_MACOS_APPS_MAP_INSTALLED` is unset (the plugin queries the concrete context `':macos-apps:init'`, so both `':macos-apps:init'` and wildcard `':macos-apps:*'` match):

```zsh
zstyle ':macos-apps:init' map-installed 1       # accepts 1 | map-only | 0
```

### Public Inspectable Maps

| Associative Array | Key → Value | Description |
| :--- | :--- | :--- |
| `MACOS_DEFAULT_APPS` | `slug` → `/System/.../App.app` | OS-bundled default macOS apps (includes `Finder.app`, Cryptex `Safari.app`, and macOS 10.15–12 `/Applications/Safari.app`) |
| `MACOS_DEFAULT_APP_NAMES` | `slug` → `"Display Name"` | Display names for default apps (e.g. `system-settings` → `System Settings`) |
| `MACOS_INSTALLED_APPS` | `slug` → `/Applications/.../App.app` | Non-default installed apps (populated when `ZSH_MACOS_APPS_MAP_INSTALLED` is `1` or `map-only`, plus validated custom non-system `ZSH_MACOS_APPS_MAP` targets when mapping is active) |
| `MACOS_INSTALLED_APP_NAMES` | `slug` → `"Display Name"` | Display names for non-default installed apps |
| `MACOS_APPS` | `cmd` → `/path/to/App.app` | All active CLI commands currently bound by the plugin |
| `MACOS_APPS_SOURCE` | `cmd` → `kind` | Provenance of each bound command: `default`, `installed`, `custom`, `shorthand`, or `fallback` |
| `MACOS_APPS_COLLISIONS` | `slug` → `layer:detail` | Skipped names colliding with `resword:`, `builtin:`, `alias:`, `function:`, `command:`, plus `duplicate-slug:` disambiguations (`-2`) |
| `MACOS_APPS_SKIPPED` | `/path/to/App.app` → `reason` | Bundles skipped because their display name cannot form a safe ASCII slug (e.g. `unslugifiable:` non-ASCII or `numeric-only:` such as `0.app`/`123.app`) |

### Configuration Reference

| Parameter | Default | Description |
| :--- | :--- | :--- |
| `ZSH_MACOS_APPS_MAP_INSTALLED` | `0` *(or `zstyle`)* | `1` (`true`/`yes`/`on`/`commands`/`all`): map non-default apps into `$MACOS_INSTALLED_APPS` and bind CLI commands. `map-only` (`map`/`dict`/`index`): populate `$MACOS_INSTALLED_APPS` without binding third-party commands. `0` (`false`/`no`/`off`): default OS apps only. |
| `ZSH_MACOS_APPS_DEFER_INIT` | `0` | When `1`/`true`/`yes`/`on`, defers initial scan and command binding to a one-shot `precmd` hook so late `~/.zshrc` `PATH` additions (`brew shellenv`, `nvm`, `pyenv`, `cargo`) and custom user functions take precedence without shadowing. |
| `ZSH_MACOS_APPS_EXPOSE_INSTALLED` | *(follows `MAP_INSTALLED`)* | Explicit `1`/`0` override controlling whether mapped non-default apps are bound as shell commands. |
| `ZSH_MACOS_APPS_ENABLE_DEFAULT` | `1` | Bind commands for OS-bundled default macOS apps (`0`/`false`/`no`/`off` skips binding while still populating `$MACOS_DEFAULT_APPS`). |
| `ZSH_MACOS_APPS_MAP` | *(unset)* | Associative array (`typeset -gA`) of explicit `cmd -> app` mappings (display name, slug, or `.app` path). Keys are validated before binding; non-system targets are also recorded in `$MACOS_INSTALLED_APPS` only when installed-app mapping is active. |
| `ZSH_MACOS_APPS_MAP_FILE` | *(unset)* | File path where `$MACOS_INSTALLED_APPS` is atomically persisted with mode `0600` (`O_CREAT\|O_EXCL\|O_NOFOLLOW`, zero-fork via `zsh/system` + `zsh/files`, refusing symlink and directory targets) whenever `ZSH_MACOS_APPS_MAP_INSTALLED` is active (`1` or `map-only`); skips disk writes when unchanged. |
| `ZSH_MACOS_APPS_NOGLOB` | `browsers` | Wrap commands in `alias cmd="noglob cmd"` so unquoted `?`, `[`, `]` in URLs do not fail globbing. Accepts `browsers`, `all` (`1`/`true`/`yes`/`on`), or `0` (`false`/`no`/`off`/`none`). |
| `ZSH_MACOS_APPS_URL_SHORTHAND` | `1` | Enable (`1`) or disable (`0`/`false`/`no`/`off`) bare-domain / `localhost:port` / `:port` / LAN `host:port` / IP → `http(s)://` rewriting for HTTP-capable apps. |
| `ZSH_MACOS_APPS_URL_APPS` | *(unset)* | Array of additional bundle names, display names, or slugs (matched case-insensitively, e.g. `(MyBrowser.app mybrowser)`) treated as known HTTP browsers with zero `Info.plist` probing and `noglob` enabled under `ZSH_MACOS_APPS_NOGLOB=browsers`. |
| `ZSH_MACOS_APPS_FALLBACK_PREFIX` | `app-` | Prefix for fallback commands when a primary slug collides (e.g. `app-mail`, `app-music`, `app-firefox`). Set to `""` to disable prefixed fallbacks. |
| `ZSH_MACOS_APPS_SLUG_STYLE` | `kebab` | Primary slug format: `kebab` (`system-settings`), `compact` (`systemsettings`), or `both` (kebab primary plus compact secondary). |
| `ZSH_MACOS_APPS_COMPACT_COMMANDS` | `1` | Also bind compact variants alongside multi-word kebab commands (`system-settings` + `systemsettings`, `activity-monitor` + `activitymonitor`) when distinct and free (`0` disables unless `SLUG_STYLE=both`). |
| `ZSH_MACOS_APPS_SHORTHANDS` | `1` | Bind built-in shorthands when present and non-colliding: default `quicktime` and cross-version `system-settings` ↔ `system-preferences`, plus installed `chrome`, `chrome-beta`, `chrome-canary`, `chrome-dev`, `tor`, `iterm2`, `brave`, `edge`, and Apple iWork `keynote`/`numbers`/`pages` (standard `Keynote.app`, `Numbers.app`, `Pages.app` bind first; falls back to `*-creator-studio` editions only when standard bundles are absent). Set `0` to disable shorthands. |
| `ZSH_MACOS_APPS_EXCLUDE` | *(unset)* | Array of glob patterns matched against bundle basename (`Chess.app`), display name (`Chess`), or slug (`chess`) to skip during discovery (invalid glob patterns are ignored silently). |
| `ZSH_MACOS_APPS_ALLOW_SHADOW` | `1` | Allow explicit `ZSH_MACOS_APPS_MAP` entries to shadow `$PATH` binaries, functions, or aliases (auto-unaliasing shadowed aliases). Reserved words and builtins are always protected. Set `0` to prevent custom entries from shadowing. |
| `ZSH_MACOS_APPS_SYSTEM_DIRS` | *(macOS `/System/...` dirs)* | Array overriding default OS scan paths (`/System/Applications`, `/System/Applications/Utilities`, Cryptex system dirs, `/System/Library/CoreServices/Applications`, plus `Finder.app` when unset). |
| `ZSH_MACOS_APPS_USER_DIRS` | *(macOS user app dirs)* | Array overriding non-default scan paths. Defaults prioritize per-user directories (`$HOME/Applications`, `$HOME/Applications/Home Manager Apps`, `$HOME/Applications/JetBrains Toolbox`, `$HOME/Applications/Chrome Apps.localized`) ahead of `/Applications`, `/Applications/Utilities`, `/Applications/Setapp`, and `/Applications/Nix Apps`. Duplicate slugs across directories are disambiguated deterministically (`-2`, `-3`, …) rather than overwritten or dropped. |
| `ZSH_MACOS_APPS_DRY_RUN` | `0` | When `1`/`true`/`yes`/`on`, every bound app command prints the resolved `/usr/bin/open` command instead of launching. |
| `ZSH_MACOS_APPS_OPEN_BIN` | `/usr/bin/open` | Override the `open` executable path (primarily for custom wrappers or hermetic testing). |
| `ZSH_MACOS_APPS_FORCE_OS` | `0` | Set to `1` to bypass the `OSTYPE != darwin*` guard (for cross-platform hermetic tests). |

### Zsh Plugin Standard & Unload

`zsh-macos-apps` conforms to the [Zsh Plugin Standard](https://wiki.zshell.dev/community/zsh_plugin_standard):
- Ships a single root plugin entrypoint ([`zsh-macos-apps.plugin.zsh`](zsh-macos-apps.plugin.zsh)) plus a dedicated Zimfw entrypoint ([`init.zsh`](init.zsh)), preventing double initialization in managers that glob `*.plugin.zsh`.
- Resolves its install directory via `$ZERO` with a `funcfiletrace` fallback and honors caller-supplied `PMSPEC` (skipping `$fpath` mutation for `functions/` when `PMSPEC` contains `f`, and preserving caller `PMSPEC` on unload).
- Exposes `zsh_macos_apps_plugin_unload` (and alias `macos_apps_plugin_unload`) to tear down all plugin-owned functions, aliases, completions, `$fpath` entries, hooks, and globals cleanly without disturbing user-overridden functions.

---

## `macos-apps` CLI Reference

The autoloaded `macos-apps` utility ([functions/macos-apps](functions/macos-apps)) provides inspection, map export, ad-hoc launching, and diagnostics with full Zsh tab completion ([completions/_macos-apps](completions/_macos-apps), [completions/_macos_apps_cmd](completions/_macos_apps_cmd)):

| Command | Aliases | Description |
| :--- | :--- | :--- |
| `macos-apps list [scope] [--json\|--tsv]` | `ls` | List active CLI commands (`-c`/`--commands`, default), default OS apps (`-d`/`--default`), non-default installed apps (`-i`/`--installed`), protected collisions & duplicate-slug entries (`-x`/`--collisions`), or both default and installed apps (`-a`/`--all`). JSON output is RFC 8259 compliant. |
| `macos-apps map [--sourceable\|--zshrc\|--json\|--tsv\|--write <file>]` | — | Export the non-default installed applications map as a sourceable Zsh array *(default)*, a `~/.zshrc` `ZSH_MACOS_APPS_MAP` snippet, JSON, TSV, or atomically write it (`0600`) to `<file>`. Performs an ephemeral scan if `ZSH_MACOS_APPS_MAP_INSTALLED=0`. |
| `macos-apps open [app] [args...]` | `run`, `launch` | Launch any default or installed app by command name, slug, display name, or `.app` path (works even in `map-only` mode or for colliding apps). If `app` is omitted and `fzf` is installed, opens an interactive zero-fork `fzf` picker. Supports `-h`/`--help`. |
| `macos-apps dry-run <cmd\|app> [args...]` | — | Print the exact resolved `/usr/bin/open` command for `<cmd\|app>` without launching any application. Supports `-h`/`--help`. |
| `macos-apps which <cmd\|app>` | `info` | Display application name, canonical `.app` bundle path, category (`default` / `installed`), HTTP/URL capability (`yes` / `no`), and all bound commands. Supports `-h`/`--help`. |
| `macos-apps reload` | `refresh` | Idempotently unregister only plugin-owned unchanged wrappers, re-scan application directories, refresh commands/completions, and report counts and elapsed milliseconds. |
| `macos-apps compile` | — | Bytecode-compile plugin scripts, `functions/*`, and `completions/*` into `.zwc` wordcode via `zcompile -UR` (exits non-zero cleanly on read-only directories such as Nix stores). |
| `macos-apps doctor` | — | Strictly read-only diagnostic verifying `/usr/bin/open`, plugin directory, pending deferred init, default/installed/bound/collision/`MACOS_APPS_SKIPPED` counts, `ZSH_MACOS_APPS_MAP_FILE` status, and isolated subshell reload latency without mutating live bindings or disk. |
| `macos-apps version` / `macos-apps help` | `-V`/`--version`, `-h`/`--help` | Print version (`zsh-macos-apps 1.0.0`) or usage summary. |

```zsh
macos-apps list --default                  # OS-bundled macOS apps
macos-apps list --installed --json         # non-default installed apps as JSON
macos-apps list --collisions               # commands preserved from shadowing & duplicate slugs
macos-apps map --zshrc                     # generate ~/.zshrc ZSH_MACOS_APPS_MAP snippet
macos-apps map --write ~/.cache/zsh-macos-apps/installed-apps.zsh
macos-apps which safari                    # bundle path, category, HTTP support, bound commands
macos-apps dry-run chrome localhost:3000   # preview resolved /usr/bin/open command
macos-apps open                            # interactive fzf app picker
macos-apps doctor                          # read-only health & isolated reload latency check
```

---

## Installation

> **Note on repository URLs**: The examples below reference the upstream repository (`https://github.com/dstadulis/zsh-macos-apps.git` / `dstadulis/zsh-macos-apps`). You can substitute any fork or mirror URL (e.g., Codeberg, Forgejo, GitLab, or an internal mirror) in any installation method.

### Oh My Zsh via `./install.sh` (Recommended)

```sh
git clone https://github.com/dstadulis/zsh-macos-apps.git
cd zsh-macos-apps
./install.sh          # Links into $ZSH_CUSTOM/plugins/zsh-macos-apps, compiles .zwc, refreshes stale .zcompdump
```

Then configure `~/.zshrc`:
1. Set `ZSH_MACOS_APPS_MAP_INSTALLED=1` (or `map-only`) — and optionally `ZSH_MACOS_APPS_DEFER_INIT=1` — **above** `source $ZSH/oh-my-zsh.sh`.
2. Add `zsh-macos-apps` to `plugins=(...)` **after** `macos` (preserving Oh My Zsh's `music` function while keeping `app-music`) and **before** `zsh-autosuggestions` if installed.
3. Reload your shell (`exec zsh`).

Installer flags (`./install.sh --help`):
- `--omz-plugin`: Link `zsh-macos-apps.plugin.zsh`, `_macos-apps`, and `_macos_apps_cmd` into `$ZSH_CUSTOM/plugins/zsh-macos-apps` *(default when Oh My Zsh is present)*.
- `--omz-custom`: Link `zsh-macos-apps.zsh` and completions directly into `$ZSH_CUSTOM` (auto-sourced by Oh My Zsh; completions are auto-registered from the repository's `completions/` directory on `$fpath`).
- `--zsh-dir <dir>`: Link `functions/*` and `completions/*` into `<dir>` *(fallback default: `${XDG_DATA_HOME:-~/.local/share}/zsh/site-functions`)*.
- `--no-compile`: Skip `.zwc` wordcode compilation.
- `--no-zcompdump`: Skip clearing stale Zsh completion dump files (`$ZSH_COMPDUMP` / `${ZDOTDIR:-$HOME}/.zcompdump*`).
- `--dry-run`: Preview actions without modifying the filesystem.

### Zsh Plugin Managers, Package Managers & Direct Source

- **Oh My Zsh** (direct custom plugin clone):
  ```zsh
  git clone https://github.com/dstadulis/zsh-macos-apps.git "${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/plugins/zsh-macos-apps"
  # Add `zsh-macos-apps` to plugins=(...) in ~/.zshrc (after `macos`, before `zsh-autosuggestions`)
  ```
- **Zimfw** (`~/.zimrc` — uses [`init.zsh`](init.zsh), which loads `macos-apps.zsh` and registers both `functions/` and `completions/` on `$fpath`):
  ```zsh
  zmodule dstadulis/zsh-macos-apps
  ```
- **Antidote** (`~/.zsh_plugins.txt`):
  ```text
  dstadulis/zsh-macos-apps
  ```
- **Zinit** (`~/.zshrc`):
  ```zsh
  zinit light dstadulis/zsh-macos-apps
  ```
- **Sheldon** (`~/.config/sheldon/plugins.toml`):
  ```toml
  [plugins.zsh-macos-apps]
  github = "dstadulis/zsh-macos-apps"
  ```
- **Znap** (`~/.zshrc`):
  ```zsh
  znap source dstadulis/zsh-macos-apps
  ```
- **Homebrew** (local prefix checkout or custom tap):
  ```zsh
  # Clone into your Homebrew prefix (or package in a custom tap installing under share/zsh-macos-apps):
  git clone https://github.com/dstadulis/zsh-macos-apps.git "$(brew --prefix)/share/zsh-macos-apps"
  # Then add to ~/.zshrc:
  source "$(brew --prefix)/share/zsh-macos-apps/zsh-macos-apps.plugin.zsh"
  ```
- **Nix / Home Manager**:
  ```nix
  # In Home Manager (`home.nix`), point `programs.zsh.plugins` at a fetched source derivation:
  programs.zsh.plugins = [
    {
      name = "zsh-macos-apps";
      file = "zsh-macos-apps.plugin.zsh";
      src = pkgs.fetchFromGitHub {
        owner = "dstadulis";
        repo = "zsh-macos-apps";
        rev = "v1.0.0";
        hash = "sha256-...";
      };
    }
  ];
  ```
  Read-only `/nix/store` paths work cleanly out of the box without `.zwc` compilation (running `macos-apps compile` on a read-only store path safely reports the directory is not writable and exits non-zero without side effects). Both `/Applications/Nix Apps` and `$HOME/Applications/Home Manager Apps` are scanned automatically.
- **Direct Source** (no plugin manager):
  ```zsh
  ZSH_MACOS_APPS_MAP_INSTALLED=1
  source /path/to/zsh-macos-apps/zsh-macos-apps.plugin.zsh
  ```
  Source the plugin **after** `compinit` (or set `ZSH_MACOS_APPS_DEFER_INIT=1` / run `macos-apps reload` afterwards) so dynamic per-app tab completions attach to `$_comps`.

### Uninstallation

```sh
./uninstall.sh                  # Removes owned plugin/completion symlinks, .zwc wordcode, and stale .zcompdump*
./uninstall.sh --purge-cache    # Also removes ${XDG_CACHE_HOME:-~/.cache}/zsh-macos-apps
./uninstall.sh --no-zcompdump   # Keep existing completion dump files
./uninstall.sh --dry-run        # Preview removals without modifying the filesystem
```

Also supports `--zsh-dir <dir>` to clean a custom `site-functions` target. [`uninstall.sh`](uninstall.sh) verifies that every unlinked file is a symlink resolving into this repository and **never** deletes real directories, git clones, or user files. Remove `zsh-macos-apps` from `plugins=(...)` (or your `source` line) in `~/.zshrc`.

---

## Repository Layout

```text
zsh-macos-apps/
├── .editorconfig                   # Cross-editor LF / UTF-8 / indentation rules
├── .gitattributes                  # LF normalization, GitHub Linguist Shell mapping, .zwc binary
├── .gitignore                      # Ignore .zwc*, .zcompdump*, *.tmp*, editor backups, .DS_Store
├── .github/
│   ├── dependabot.yml              # Weekly GitHub Actions dependency updates
│   ├── PULL_REQUEST_TEMPLATE.md    # Pull request verification checklist
│   ├── ISSUE_TEMPLATE/
│   │   ├── bug_report.yml          # Structured bug report form
│   │   ├── config.yml              # Private security advisory & docs links
│   │   └── feature_request.yml     # Structured feature request form
│   └── workflows/
│       └── ci.yml                  # SHA-pinned [ubuntu-latest, macos-latest] lint/test/.zwc/hygiene CI
├── macos-apps.zsh                  # Core pure-Zsh app discovery, URL normalization, collision guard & dispatcher
├── zsh-macos-apps.plugin.zsh       # Zsh Plugin Standard / Oh My Zsh entrypoint
├── init.zsh                        # Zimfw entrypoint
├── functions/
│   └── macos-apps                  # Autoloaded `macos-apps` management CLI
├── completions/
│   ├── _macos-apps                 # Tab completion for `macos-apps` subcommands & discovered apps
│   └── _macos_apps_cmd             # Tab completion for bound app commands (`safari`, `preview`, ...)
├── tests/
│   └── run_tests.zsh               # Hermetic mock-`open`, security, strict-options, PTY & live Cryptex test suite
├── install.sh                      # Portable symlink installer (--omz-plugin, --omz-custom, --zsh-dir, --no-compile, --no-zcompdump, --dry-run)
├── uninstall.sh                    # Ownership-verified uninstaller (--zsh-dir, --purge-cache, --no-zcompdump, --dry-run)
├── Makefile                        # lint, test, zcompile, clean, bench, check, install, uninstall targets
├── CHANGELOG.md                    # Keep a Changelog release history
├── CODE_OF_CONDUCT.md              # Contributor Covenant v2.1
├── CONTRIBUTING.md                 # Engineering invariants, verification workflow, Conventional Commits & DCO
├── LICENSE                         # MIT License
├── README.md                       # Documentation & configuration reference
└── SECURITY.md                     # Vulnerability disclosure policy & security architecture
```

---

## Verification

Run the full syntax lint, hermetic/security/PTY test suite (isolated `0700` temp directory with a mock `open` recorder — zero GUI windows opened, zero host dotfile changes), and cold-load benchmark:

```sh
make check
```

Individual Makefile targets:
- `make lint` — Per-file `zsh -n` syntax verification across all 9 plugin, function, completion, installer, and test scripts plus executable-bit checks.
- `make test` — Runs `lint` and `zsh -f ./tests/run_tests.zsh` (including security regressions, strict Zsh options, real PTY `<TAB>` completion, Linux `OSTYPE` guard, and live macOS Cryptex verification).
- `make zcompile` — Compiles all 6 Zsh wordcode files (`macos-apps.zsh.zwc`, `zsh-macos-apps.plugin.zsh.zwc`, `init.zsh.zwc`, `functions/macos-apps.zwc`, `completions/_macos-apps.zwc`, `completions/_macos_apps_cmd.zwc`).
- `make clean` — Removes all generated `.zwc`, `.zwc.old`, and `.zcompdump*` files.
- `make bench` — Measures cold load time with `ZSH_MACOS_APPS_MAP_INSTALLED=1` on macOS (cleanly skips on non-Darwin hosts).
- `make check` — Runs `test` and `bench`.
- `make install` / `make uninstall` — Wrappers for `./install.sh` and `./uninstall.sh`.

---

## Governance & License

- Released under the [MIT License](LICENSE).
- See [CONTRIBUTING.md](CONTRIBUTING.md), [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md), [SECURITY.md](SECURITY.md), and [CHANGELOG.md](CHANGELOG.md).
