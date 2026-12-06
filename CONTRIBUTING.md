# Contributing to `zsh-macos-apps`

Contributions keeping `zsh-macos-apps` fast, zero-fork at startup, security-hardened, strict-option clean, and portable across macOS and non-Darwin Zsh setups are welcome. Please review our [Code of Conduct](CODE_OF_CONDUCT.md) and [Security Policy](SECURITY.md) before opening issues or pull requests.

---

## Core Engineering Invariants

1. **Zero-fork startup & map persistence**: Sourcing [`zsh-macos-apps.plugin.zsh`](zsh-macos-apps.plugin.zsh) (or [`init.zsh`](init.zsh) / [`macos-apps.zsh`](macos-apps.zsh)) must perform **0 `fork(2)` calls**, **0 `eval` calls**, and emit **0 bytes to stdout/stderr** (Powerlevel10k instant-prompt safe). Persisted map writes (`ZSH_MACOS_APPS_MAP_FILE`) must remain zero-fork via `zsh/system` (`sysopen`) + `zsh/files` (`zf_mkdir`/`zf_mv`/`zf_rm`) with a graceful `/usr/bin/mktemp` + `/bin/*` fallback only on stripped Zsh builds.
2. **Strict Zsh option & cross-platform safety**: Every public function, autoloaded CLI command, and completion function must run under `emulate -L zsh` (and `_comp_options` in completions) and pass cleanly under `setopt nounset warn_create_global ksh_arrays sh_word_split err_exit no_aliases no_function_argzero` as well as empty `PATH=""`. Non-Darwin hosts (`OSTYPE != darwin*`) must return `0` immediately without mutating `$fpath`, `PMSPEC`, or user namespaces unless `ZSH_MACOS_APPS_FORCE_OS=1` is set.
3. **Security-by-default**:
   - Never index associative arrays with untrusted keys inside arithmetic `(( ... ))` expressions (use `[[ "${assoc[$key]}" == "1" ]]` instead).
   - Always disable `bare_glob_qual`, `extended_glob`, `brace_ccl`, `ksh_glob`, and `sh_glob` before expanding `$~raw` local wildcards, and never glob URL-like or parenthesized tokens.
   - Always refuse symlink and existing directory targets and create temporary files atomically with mode `0600` (`O_CREAT|O_EXCL|O_NOFOLLOW`).
   - Parse `Info.plist` files structurally (via lazy, memoized `/usr/bin/plutil`) with `-f && ! -L` and size bounds.
4. **Zsh Plugin Standard & non-destructive UX**:
   - Ship a single `zsh-macos-apps.plugin.zsh` entrypoint at the repository root (plus [`init.zsh`](init.zsh) for Zimfw) honoring `$ZERO`, `funcfiletrace`, `PMSPEC`, and leak-free `zsh_macos_apps_plugin_unload`.
   - Never shadow Zsh reserved words, shell builtins, or existing aliases/functions/commands without explicit user opt-in; never overwrite user-defined functions on reload; keep `macos-apps doctor` strictly read-only; and never launch real macOS GUI windows in tests.

---

## Repository Layout

| Path | Responsibility |
| :--- | :--- |
| [`macos-apps.zsh`](macos-apps.zsh) | Core pure-Zsh app discovery, URL normalization, collision guard, dispatcher, and unload hook |
| [`zsh-macos-apps.plugin.zsh`](zsh-macos-apps.plugin.zsh) | Zsh Plugin Standard / Oh My Zsh entrypoint (`$ZERO`, `funcfiletrace`, `PMSPEC`) |
| [`init.zsh`](init.zsh) | Zimfw entrypoint |
| [`functions/macos-apps`](functions/macos-apps) | Autoloaded `macos-apps` management CLI (`list`, `map`, `open`, `dry-run`, `which`, `reload`, `compile`, `doctor`) |
| [`completions/_macos-apps`](completions/_macos-apps) | Interactive `compsys` tab completion for `macos-apps` subcommands and discovered apps |
| [`completions/_macos_apps_cmd`](completions/_macos_apps_cmd) | Interactive `compsys` tab completion for bound app launchers (`safari`, `preview`, …) |
| [`install.sh`](install.sh) / [`uninstall.sh`](uninstall.sh) | Portable symlink installer and ownership-verified safe uninstaller |
| [`tests/run_tests.zsh`](tests/run_tests.zsh) | Hermetic mock-`open`, security regression, strict-options, real PTY `<TAB>`, and live Cryptex test suite |
| [`Makefile`](Makefile) | `lint`, `test`, `zcompile`, `clean`, `bench`, `check`, `install`, and `uninstall` targets |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | SHA-pinned `[ubuntu-latest, macos-latest]` lint, test, `.zwc`, bench, and OPSEC hygiene CI |

---

## Development & Verification Workflow

### 1. Run the Full Verification Suite

All tests run in isolated `0700` temporary directories with a mock `open` recorder — zero GUI windows are launched and zero host dotfiles are modified:

```sh
make check
```

Individual targets:

```sh
make lint      # Per-file `zsh -n` syntax check across all 9 scripts + executable-bit checks
make test      # Runs `lint` + hermetic, security, strict-options, PTY <TAB>, non-Darwin & Cryptex suite
make bench     # Measures cold startup latency on macOS (clean no-op on non-Darwin)
```

### 2. Verify `.zwc` Wordcode Compilation & Cleanup

Before opening a pull request, verify all 6 wordcode files compile cleanly and leave no build artifacts behind:

```sh
make zcompile && make clean
```

Never commit `.zwc`, `.zwc.old`, `.zcompdump*`, or `.DS_Store` files.

### 3. Testing Expectations

- **Strict Zsh options**: Add regressions covering `nounset`, `ksh_arrays`, `sh_word_split`, `err_exit`, `no_aliases`, `no_function_argzero`, and `PATH=""` whenever modifying discovery, dispatch, or map persistence.
- **Zero-fork invariant**: Verify `sysparams[pid]` remains unchanged across cold plugin load (including `ZSH_MACOS_APPS_MAP_FILE` persistence when `zsh/system` and `zsh/files` are available).
- **Real PTY `<TAB>` completions**: Any change to [`completions/_macos-apps`](completions/_macos-apps) or [`completions/_macos_apps_cmd`](completions/_macos_apps_cmd) must pass the live `python3` `pty` completion suite under default options, `setopt complete_aliases`, and `setopt ksh_arrays` with zero `_alternative:` / `_arguments:` / `bad option` errors.
- **macOS version portability**: Verify both macOS 13+ Cryptex symlink layouts and macOS 10.15–12 Monterey `/Applications/Safari.app` + `System Preferences.app` layouts in [`tests/run_tests.zsh`](tests/run_tests.zsh).

---

## Commit & Pull Request Conventions

- **Conventional Commits**: Format commit subjects as `<type>(<optional-scope>): <imperative summary>` (e.g., `feat(core): ...`, `fix(completions): ...`, `test: ...`, `ci: ...`, `docs: ...`, `chore: ...`) followed by a blank line and an explanatory body.
- **Bisect-safe atomic history**: Every commit must leave the repository in a clean, runnable, and testable state so `git bisect` succeeds at every revision.
- **Developer Certificate of Origin (DCO)**: Sign off every commit with `git commit -s` (`Signed-off-by: Your Name <email>`), certifying that you have the right to submit your contribution under the project license.
- **Zero workstation/PII leaks**: Ensure no personal home paths, private hostnames, workstation-specific app names, or local `file://` links appear in code, tests, docs, or commit messages.

---

## License

Unless you explicitly state otherwise, any contribution intentionally submitted for inclusion in this repository shall be licensed under the [MIT License](LICENSE).
