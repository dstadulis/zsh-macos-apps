# Security Policy

## Supported Versions

Security fixes are maintained for the current major release line:

| Version | Supported |
| :--- | :---: |
| `1.x` | Yes |
| `< 1.0` | No |

---

## Reporting a Vulnerability

**Please do not report security vulnerabilities through public GitHub issues, discussions, or pull requests.**

Instead, report suspected vulnerabilities privately through **[GitHub Private Vulnerability Reporting](https://github.com/dstadulis/zsh-macos-apps/security/advisories/new)**.

When submitting a report, please include:
1. Affected plugin version (`macos-apps version`), Zsh version (`zsh --version`), and macOS / OS version (`sw_vers` or `uname -a`).
2. Minimal reproduction steps (e.g., crafted `.app` bundle name, `Info.plist`, target argument, or `ZSH_MACOS_APPS_*` setting) using `--print-cmd` or `macos-apps dry-run` inside an isolated temporary directory.
3. Expected security invariant vs. observed behavior.

### Response Expectations

- **Initial acknowledgment**: Within 72 hours of submission.
- **Triage & fix**: Confirmed vulnerabilities receive a coordinated fix in [`macos-apps.zsh`](macos-apps.zsh) (or the affected script) along with hermetic regression coverage in `tests/run_tests.zsh`.
- **Coordinated disclosure**: Credit is provided in the GitHub Security Advisory and [`CHANGELOG.md`](CHANGELOG.md) unless anonymity is requested.

---

## Security Architecture & Controls

Because `zsh-macos-apps` inspects filesystem `.app` bundles, parses third-party `Info.plist` files, accepts arbitrary command-line arguments and URLs (even in `--print-cmd` / `dry-run` mode), and optionally persists sourceable Zsh map files, **all untrusted bundle names, plist payloads, arguments, and filesystem symlinks are treated as adversarial**.

| Threat Vector | Concrete Attack Example | `zsh-macos-apps` Defense |
| :--- | :--- | :--- |
| **Arithmetic Subscript Command Injection** | Crafted `.app` bundle path containing `$(...)` or backticks evaluated inside Zsh `(( assoc[$app_path] ))` | Never evaluates untrusted paths inside arithmetic `(( ... ))` expressions; URL-capability cache lookups use literal string comparison (`[[ "${_MACOS_APPS_URL_CAP_CACHE[$app_path]}" == "1" ]]`), and IPv4 octet arithmetic is strictly length-bounded and base-10 (`10#$oct`). |
| **Bare Glob Qualifier Execution (`(e:...:)` )** | Passing `*(e:payload:)` to `safari --print-cmd` or `macos-apps dry-run` during `noglob` local wildcard expansion | Local `$~raw` expansion runs inside an isolated anonymous function with `setopt local_options no_extended_glob no_bare_glob_qual no_brace_ccl no_ksh_glob no_sh_glob no_bad_pattern null_glob`, and skips globbing entirely for tokens containing `(`, `)`, `?*=*`, URI schemes, or normalized URLs. |
| **Temp-File Symlink Clobbering, Directory Targets, PID Races & Permissive Modes** | Pre-creating `map.zsh.tmp.$$ -> victim`, passing an existing directory to `map --write`, or running under `umask 0000` / empty `PATH=""` | `_macos_apps_write_map_file` refuses symlink targets (`[[ -L "$target_file" ]]`) and existing directory targets (`[[ -d "$target_file" || "$target_file" == */ ]]`) before touching temp files, validates regular readable files with a `zstat` size bound before slurping, and creates temporary files atomically with `0600` permissions and `O_CREAT\|O_EXCL\|O_NOFOLLOW` via `zsh/system` `sysopen -w -o creat,excl,nofollow -m 0600` + `zsh/files` `zf_mkdir`/`zf_mv`/`zf_rm` (falling back to `umask 077` + `/usr/bin/mktemp` + `/bin/*` if those modules are absent). |
| **Malicious or Ambiguous `Info.plist` Payloads** | Symlinked/oversized `Info.plist`, binary plist, or `LSApplicationQueriesSchemes` containing `https` causing non-browser apps to rewrite arguments | `_macos_apps_supports_http` requires `[[ -f "$plist" && ! -L "$plist" && -r "$plist" ]]` with a `10 MiB` `zstat` size bound and structurally extracts `CFBundleURLTypes` -> `CFBundleURLSchemes` via lazy, memoized `/usr/bin/plutil -extract CFBundleURLTypes json -o -` (handling both XML and binary plists case-insensitively), with a scoped XML `<key>CFBundleURLSchemes</key>` fallback on non-macOS hosts. |
| **Command Shadowing & Destructive Uninstallation** | Crafted `.app` shadowing `cd`/`eval`/POSIX binaries, `reload` destroying user functions, or `uninstall.sh` deleting a real git clone | Enforces lexical slug validation (rejecting `-rf`, `..`, purely numeric names) and a 5-layer collision guard (reserved words and builtins can never be shadowed); `_macos_apps_unregister_owned` verifies exact wrapper body before `unfunction`; [`uninstall.sh`](uninstall.sh) checks `[[ -L "$p" && "${p:A}" == "$REPO_DIR"/* ]]` before unlinking and never `rm -rf`s non-symlink directories. |

---

## Out of Scope

- Vulnerabilities inside upstream macOS `/usr/bin/open`, `/usr/bin/plutil`, Zsh itself, or launched third-party macOS applications.
- Explicit user-requested overrides (`ZSH_MACOS_APPS_ALLOW_SHADOW=1` with `ZSH_MACOS_APPS_MAP`, or custom `ZSH_MACOS_APPS_OPEN_BIN` wrappers).
