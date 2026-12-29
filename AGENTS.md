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

Rust tool that creates a password-locked vault file and toggles it on (a normal folder, or on Windows
a drive) or off (only an opaque file left). Works on Windows 11 and on macOS 27 on Apple silicon. One crate: library plus the `vvault` and `vvault-gui`
binaries. Dual licensed MIT OR Apache-2.0. Repository: https://github.com/ngtongsheng/vvault.

## Layout
| Path | Holds |
|---|---|
| `src/main.rs`, `src/cli.rs`, `src/output.rs`, `src/console.rs` | the CLI: clap commands, JSON and human output, exit codes, prompts |
| `src/bin/vvault-gui/` | the Vault window (`vvault-gui.exe`, egui): view state, screens, dialogs, the vault box, the worker |
| `src/ui/` | `vvault::ui`: the components the window is built from, with their tokens and the password field; nothing about vaults |
| `examples/gallery/` | every component in every state (`cargo run --example gallery`); never shipped |
| `src/ops/` | status, create, add, on, off and delete, shared by the CLI and the window; prints and prompts nothing |
| `src/vault/` | vault file format, Argon2id key derivation, AES-256-XTS sectors, page-locked keys |
| `src/iscsi/` | the loopback iSCSI target, including one-way CHAP (`chap.rs`); used on Windows, plain TCP, so its tests run on both |
| `src/windows/platform.rs`, `src/mac/platform.rs` | the same functions for each system: home and app folder, on, off, what is on, the file manager. `ops` calls only these, as `crate::platform` |
| `src/windows/`: `service.rs`, `ipc.rs`, `server.rs` | the LocalSystem service, the named-pipe protocol, one target per vault that is on |
| `src/windows/`: `mount.rs`, `storage.rs`, `volume_acl.rs`, `automount.rs`, `saved_settings.rs` | attach and detach through the Windows initiator (WMI), the volume access list, settings that are put back |
| `src/mac/`: `server_client.rs`, `server.rs`, `opening.rs`, `run_folder.rs`, `served_file.rs`, `closing_note.rs` | on and off, the process that serves one vault, the order of opening, what a running vault leaves on disk, what the owner is told later |
| `src/mac/`: `guarded_disk.rs`, `mount_guard.rs`, `mount-guard.c`, `private_folder.rs` | what keeps other accounts out of an open vault; run `scripts/mac/privacy.sh` and `scripts/mac/redteam/` after a change to these |
| `src/registry.rs` | the per-user list of vaults, `%APPDATA%\vvault\vaults.toml` or `~/Library/Application Support/vvault/vaults.toml` |
| `tests/` | `vault.rs`, `loopback.rs`, `cli.rs`, `redteam.rs` (red-team proofs of concept), `mac_mount.rs` (real mounts on a Mac: `cargo test --test mac_mount -- --ignored`) |
| `scripts/` | `check.sh`, MSI build and install test, `build-mac.sh` (the Mac app and zip), benchmark, two-vault run, red-team runner; `mac/` attacks an open vault from a second account |
| `wix/`, `packaging/winget/`, `packaging/macos/` | MSI definition and its install-time script, winget manifest, the app's `Info.plist` |

## Checks
- `bash scripts/check.sh` before every commit: `cargo fmt --check`, `cargo clippy --all-targets -D warnings`,
  `cargo test`. On Windows run it in Git Bash, not WSL. Rust comes from `rust-toolchain.toml`; `mise install` fetches it, and
  `mise exec -- bash scripts/check.sh` works when cargo is not on PATH.
- `cfg` for a system goes on modules and items where the two meet, not inside functions. A test that needs one system is
  gated with its module. On a Mac, `cargo clippy --all-targets --target x86_64-pc-windows-msvc` finds most Windows
  errors; CI runs the Windows tests and type-checks the Mac code.
- Mac checks: `check.sh` covers the unit tests. `cargo test --test mac_mount -- --ignored` mounts real vaults. A change
  to the mount guard, the order of opening or what the served disk shows needs `scripts/mac/privacy.sh target/release/vvault
  attacks protected`, then `races protected`, and `scripts/mac/redteam/`, all exit 0 (`docs/redteam-mac.md`). Few server
  kills per start of the Mac: after about 200, `diskarbitrationd` hung.
- `unsafe` is forbidden crate-wide. Fix lint causes; never silence lints to pass.
- Read the resolved version's docs before using a version-sensitive crate.
- Test crypto, format parsing and transforms. Skip glue.
- Open an issue before adding a dependency or changing the vault format or the CLI contract.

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
- `docs/install.md`: install, update, uninstall and install problems. `docs/guide.md`: everyday tasks, messages and limits.
- `docs/architecture.md`: how it works. `docs/format.md`: the vault file layout.
- `skills/vvault/SKILL.md`: driving Vault without a human (`--json`, exit codes).
- `docs/ui.md`: the components and how to add one; pictures of the gallery in `docs/images/`.
- `docs/decisions.md`: behaviour decisions. `docs/debt.md`: known shortcuts. `docs/redteam.md`: the attacker-style review;
  `docs/redteam-mac.md`: the one of the Mac and shared vaults. `docs/release.md`: releasing, the Mac file too.
- `docs/bench.md`, `docs/bench-owner.md`, `docs/two-vaults-owner.md`, `docs/msi-install-owner.md`: measurements and the
  maintainer-run scripts that need an installed build.
