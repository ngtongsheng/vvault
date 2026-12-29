# Releasing

The tag starts `.github/workflows/release.yml`, which builds the Windows files and makes the GitHub release. The Mac
file is built by hand from the same tag, on a Mac with Apple silicon and macOS 27, and added to that release. No hosted
Mac and no Apple account is used.

## Commands
Run them in this order. Stop at the first one that fails.

1. Version: set it in `Cargo.toml`, then run `cargo check` so that `Cargo.lock` follows.
2. Changelog: `uvx git-cliff@2.14.2 --tag v1.2.3 -o CHANGELOG.md`, then commit and push it with the version.
3. Checks: `bash scripts/check.sh` and `bash scripts/audit.sh`.
4. Smoke test: `bash scripts/smoke.sh`.
5. [Manual list](#manual-list) below, when the change touches one of its checks.
6. Tag: merge `dev` into `main`, push, then `git tag -a v1.2.3 -m "v1.2.3" origin/main` and `git push origin v1.2.3`.
7. Build and publish:
   1. The tag starts `release.yml`, which makes the MSI, the zip, `SHA256SUMS` and the GitHub release. Wait for it.
   2. Add the [Mac file](#mac-file).
   3. A person installs the MSI from the release (administrator prompt, every vault off), then runs
      `bash scripts/install.sh` for the skill.
   4. winget: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/winget-manifest.ps1 -Sha256Sums <path of the
      release's SHA256SUMS>` writes the manifests to `target\winget`; the maintainer sends them to
      [winget-pkgs](https://github.com/microsoft/winget-pkgs).

A pushed tag is never moved or reused; a fix gets the next patch version.

## Manual list
At most 10 checks that need ears, eyes or hardware; everything else belongs in `scripts/check.sh` or the smoke test. A
person does them, with dummy passwords and new test vaults. A release waits for a check only when the change since the
last tag touches its files; the release notes name the checks that were skipped.

| # | Do | Expect | Files |
|---|---|---|---|
| 1 | With the installed service, turn a new vault on, save a file, `off`, `on` | No administrator prompt; the file is there; nothing is left in the folder while off | `src/windows/`, `src/iscsi/`, `src/vault/`, `src/ops/` |
| 2 | Turn on a vault made with `--drive` | It shows as that drive in Explorer and is gone after `off` | `src/windows/`, `src/bin/vvault-gui/drive_letters.rs` |
| 3 | Use one shared vault on Windows, then on a Mac, then on Windows | Each system reads the files the other saved | `src/vault/`, `src/windows/`, `src/mac/` |
| 4 | Let the PC and the Mac sleep for some minutes with a vault on | The vault is still on and its files open | `src/windows/`, `src/iscsi/`, `src/mac/` |
| 5 | Install the MSI over the last released version | It updates; vault list and vaults are as before and turn on | `wix/`, `scripts/build-msi.ps1`, `src/windows/service.rs` |
| 6 | Look through the window's screens and dialogs | Nothing is cut off, overlaps or has the wrong colour | `src/bin/vvault-gui/`, `src/ui/`, `assets/` |
| 7 | The five [Mac checks](#mac-checks) | All hold | `src/mac/`, `src/bin/vvault-gui/`, `packaging/macos/`, `scripts/build-mac.sh` |
| 8 | The attack run, `scripts/redteam/run-elevated.ps1`, on a disposable machine ([how](../CONTRIBUTING.md#which-tests-run-where)) | It passes | `src/windows/`, `src/iscsi/`, `scripts/redteam/` |
| 9 | The [Mac attacks](redteam-mac.md#run-it-again) and races | All exit 0 | `src/mac/` |

## Mac file

After the release of the tag exists:

```bash
git fetch origin --tags
git switch --detach v<version>
bash scripts/build-mac.sh
gh release upload v<version> target/mac/vvault-<version>-aarch64-macos.zip target/mac/SHA256SUMS-macos
```

The script makes `Vault.app` with the window, the command and the mount helper, signs it ad hoc and zips it. It stops if
a program needs more than macOS or holds a path of the computer that built it.

## Mac checks

Before the upload, with the app unpacked from the zip:

1. It opens past macOS's warning and shows its icon and the new version.
2. A new vault turns on, shows in Finder, takes a file and turns off.
3. The same vault turns on again and the file is there.
4. `vvault`, through the link below, turns it on and off.
5. A vault that is on still works after sleep and wake.

## Command on a Mac

With `Vault.app` in Applications, this puts `vvault` in `~/.local/bin`, which has to be in `PATH`:

```bash
mkdir -p ~/.local/bin && ln -sf /Applications/Vault.app/Contents/MacOS/vvault ~/.local/bin/vvault
```

`on` runs the programs inside the app only if they belong to the account that asks, or to root, and no other account
can change them. So on a Mac with several accounts, each needs a copy of the app of its own.
