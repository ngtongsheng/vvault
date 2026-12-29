# Contributing to Vault

Vault runs on Windows and Mac. Build and test with Rust stable (pinned by `rust-toolchain.toml`; `rustup` gets it). A Mac needs Apple silicon, macOS 27 and the Xcode command line tools.

## Before a pull request

Pull requests go to `dev`; `main` moves only at a release.

Run the full check (on Windows in Git Bash, not WSL):

```
bash scripts/check.sh
```

It runs `cargo fmt --check`, `cargo clippy -D warnings` and `cargo test`, and on Windows also type-checks the Mac code.

- `bash scripts/audit.sh` looks for known security problems in the dependencies (needs `cargo-deny` and the network).
- `bash scripts/smoke.sh` builds the command and the window and runs each once in a temporary home, with no vault turned on.

## Rules

- `unsafe` is forbidden crate-wide. Fix the cause of a lint; do not silence lints to pass checks.
- Open an issue before adding a dependency.
- Open an issue before changing the vault format or the CLI contract.

## Which tests run where

- `cargo test` runs everywhere. CI runs the Windows tests and type-checks the Mac code; the Mac tests run on a Mac only.
- On a Mac, `cargo test --test mac_mount -- --ignored` mounts real vaults of dummy data.
- On a Mac, a change to the mount guard, to the order in which a vault opens or to what the served disk shows needs the attacks and races again: `scripts/mac/privacy.sh` and `scripts/mac/redteam/`. They need a second account, which `scripts/mac/attack-account.sh` makes and only a person starts, with `sudo`. See [docs/redteam-mac.md](docs/redteam-mac.md#run-it-again).
- `scripts/msi-install-test.ps1` starts from a normal PowerShell window and asks for UAC approval to install and uninstall the MSI. `scripts/redteam/run-elevated.ps1` needs an elevated Windows PowerShell 5.1 window, a `vvault` MSI at `target\redteam\baseline.msi` (an rsvault release does not work as a baseline) and the MSI of this version from `scripts/build-msi.ps1`. Both scripts change the machine (service, local group, local accounts): prefer a disposable test machine. The red-team runner removes an installed Vault only when every vault is off and installs the baseline MSI at the end; after an interrupted run, start it again with `-Cleanup`.
- `scripts/bench.ps1` and `scripts/two-vaults.ps1` need the MSI installed and run from a normal window; see `docs/bench-owner.md` and `docs/two-vaults-owner.md`.

## Security

Report vulnerabilities privately, as [SECURITY.md](SECURITY.md#reporting-a-vulnerability) says, not in a public issue.

## Licence

Vault is dual licensed under MIT OR Apache-2.0. Under Apache-2.0 section 5, any contribution you intentionally submit is licensed under the same terms, without additional terms or conditions, unless you state otherwise.
