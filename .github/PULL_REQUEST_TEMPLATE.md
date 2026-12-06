## Summary

<!-- Concise summary of what changed and why. -->

## Related Issue

<!-- E.g., Fixes #123 or N/A -->

## Verification Checklist

- [ ] `make check` passes locally (`lint`, hermetic + PTY `<TAB>` + Cryptex `test`, and `bench`)
- [ ] `make zcompile && make clean` compiles all 6 `.zwc` wordcode files and leaves zero `.zwc*` artifacts
- [ ] Zero-fork startup & strict Zsh options hold (`emulate -L zsh`, `nounset`, `warn_create_global`, `ksh_arrays`, `sh_word_split`, `no_function_argzero`, `PATH=""`, and clean `zsh_macos_apps_plugin_unload`)
- [ ] Commits follow [Conventional Commits](https://www.conventionalcommits.org/), are bisect-safe, and include a DCO `Signed-off-by:` trailer (`git commit -s`)
- [ ] Updated `README.md`, `CHANGELOG.md`, `functions/macos-apps`, and `completions/*` if user-facing behavior or configuration changed
- [ ] Zero hardcoded local paths, workstation-specific app names, `.DS_Store`, or `.zwc` artifacts in the diff
