# Vault
A password-locked vault file that opens as a normal folder on Windows and Mac.

<!-- template:start -->
## Shared rules
This block comes from `project-template`. Change it there; edits here are overwritten or block updates.

- Checks: `bash scripts/check.sh` before every commit. CI runs the same script.
- Dependencies: `bash scripts/audit.sh` looks for known security problems. It needs the network; run it before a release.
- Scripts start as `bash scripts/<name>.sh`; the executable bit is not reliable on Windows.
- Command line: a repo with `docs/cli-rules.md` follows it for output, exit codes, errors and folders.
- App: a repo with `docs/app-standard.md` follows it for parts, props, tokens, gallery and pictures; its own look is in `docs/design.md`.
- Branches: work lands on the GitHub default branch. Where that is `dev`, `main` moves only at a release.
- Release: steps and the manual list are in `docs/release.md`.
- Structure: read `docs/architecture.md` before a change that touches more than one part; update it in the same change.
- Decisions: `docs/decisions.md`, newest last. `## YYYY-MM-DD · Title`, then what was decided, then `Why:`. Optional lines:
  `Rejected:` and `Replaced by:`. Never delete an old entry; add `Replaced by:`.
- Shortcuts: one row in the table of `docs/debt.md`.
- Secrets: never commit them. The hook in `.githooks` scans staged files; turn it on once per clone with
  `git config core.hooksPath .githooks`.
<!-- template:end -->

Rust tool: a password-locked vault file that opens as a normal folder (or, on Windows, a drive) while on. Windows 11 and
macOS 27 on Apple silicon. Public repository, MIT OR Apache-2.0: https://github.com/ngtongsheng/vvault.

## Checks
- `bash scripts/check.sh` before every commit: `cargo fmt --check`, `cargo clippy --all-targets -D warnings`,
  `cargo test`, and on Windows a type-check of the Mac code. On Windows run it in Git Bash, not WSL. Rust comes from
  `rust-toolchain.toml`; if cargo is not on PATH, add `~/.cargo/bin`.
- `bash scripts/smoke.sh` builds the command and the window and runs each once in a temporary home. It turns no vault on.
- CI runs `check.sh` on Windows, which type-checks the Mac code, and `audit.sh` on Linux.
- `cfg` for a system goes on modules and items where the two meet, not inside functions. A test that needs one system is
  gated with its module. On a Mac, `cargo clippy --all-targets --target x86_64-pc-windows-msvc` finds most Windows
  errors.
- Mac checks: `check.sh` covers the unit tests. `cargo test --test mac_mount -- --ignored` mounts real vaults. A change
  to the mount guard, the order of opening or what the served disk shows needs `scripts/mac/privacy.sh target/release/vvault
  attacks protected`, then `races protected`, and `scripts/mac/redteam/`, all exit 0 (`docs/redteam-mac.md`). Few server
  kills per start of the Mac: after about 200, `diskarbitrationd` hung.
- `unsafe` is forbidden crate-wide. Fix lint causes; never silence lints to pass.
- Read the resolved version's docs before using a version-sensitive crate.
- Test crypto, format parsing and transforms. Skip glue.
- Open an issue before adding a dependency or changing the vault format or the CLI contract.
- The skill `skills/vvault/SKILL.md` states commands, flags, `--json` and exit codes: change it with the command line.

## Safety
- Passwords in tests and scripts are dummy values. Never use a real password or a real vault.
- Test vaults are small (64 MiB or less), live under the temp directory, and mount at temp folders.
- Tests that run the CLI redirect `APPDATA`, `USERPROFILE` and `HOME` to a temp directory so the real vault registry is never read or written.
- Elevated steps (MSI install and uninstall, the service, mounting, `scripts/redteam/run-elevated.ps1`) are for a
  human on a disposable machine. An agent shell cannot elevate and must not try to.
- On a Mac, **agents never use `sudo`** and never answer a macOS prompt. `scripts/mac/attack-account.sh` is started by a
  person.

## Docs map
- `README.md`: install and use. `SECURITY.md`: what is and is not protected, known limitations, how to report.
  `CONTRIBUTING.md`: rules for a pull request.
- `docs/install.md`: install, update, uninstall and install problems. `docs/guide.md`: everyday tasks, messages and limits.
- `docs/architecture.md`: parts, data and how it works. `docs/format.md`: the vault file layout.
- `docs/cli-rules.md`: command line rules; the skill names where `vvault` differs.
- `skills/vvault/SKILL.md`: driving Vault without a human (`--json`, exit codes).
- `docs/ui.md`: the components and how to add one; pictures of the gallery in `docs/images/`.
- `docs/decisions.md`: behaviour decisions. `docs/debt.md`: known shortcuts. `docs/redteam.md`: the attacker-style review;
  `docs/redteam-mac.md`: the one of the Mac and shared vaults. `docs/release.md`: releasing, the manual list and the Mac file.
- `docs/bench.md`, `docs/bench-owner.md`, `docs/two-vaults-owner.md`, `docs/msi-install-owner.md`: measurements and the
  maintainer-run scripts that need an installed build.
