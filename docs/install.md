# Installing Vault

The short version is in the [README](../README.md#install). This page has the details.

- **Windows:** [requirements](#requirements), [MSI](#install-with-the-msi), [update and uninstall](#update-and-uninstall), [accounts](#accounts-and-access), [problems](#when-something-goes-wrong)
- **Mac:** [requirements](#mac-requirements), [download and check](#download-and-check-on-a-mac), [open the app](#open-the-app-the-first-time), [the command](#the-vvault-command-on-a-mac), [update](#update-on-a-mac), [uninstall](#uninstall-on-a-mac)

This tool was called rsvault up to v0.3.1. The new installer replaces it and your vault files open as before; to keep your vault list, copy `%APPDATA%\rsvault\vaults.toml` to `%APPDATA%\vvault\` (create the folder if it is not there).

## Requirements

Windows 11, x64. The MSI is tested on Windows 11; what was tested where for shared vaults is in [SECURITY.md](../SECURITY.md#what-was-tested-where). Locking and unlocking use the Microsoft iSCSI Initiator service that ships with Windows. Installing needs administrator approval.

## Install with the MSI

The MSI is the recommended way: it is the only one with the service that turns vaults on and off.

1. Download `vvault-<version>-x86_64.msi` from the [Releases page](https://github.com/ngtongsheng/vvault/releases).
2. [Verify the download](#verify-the-download).
3. Run it. The MSI is not code-signed, so Windows SmartScreen warns. If you have checked the file and want to continue, choose "More info", then "Run anyway".
4. Approve the administrator prompt. There is no setup wizard, only a progress window.
5. Open a new terminal and run `vvault`, or open "Vault" from the Start menu. You do not need to sign out.

It installs per machine and:

- puts `vvault.exe` and the Vault window (`vvault-gui.exe`) in `C:\Program Files\vvault`
- adds the Start menu shortcut "Vault" and installs the service that does the mounting
- adds that folder to the system `PATH`, creates the local group `vvault Users`, adds you to it and also grants your account directly

## Verify the download

Each release carries a `SHA256SUMS` file and a GitHub build attestation for the MSI and the zip. Run either check, or both, in the folder with the download:

```powershell
Get-FileHash .\vvault-<version>-x86_64.msi -Algorithm SHA256   # compare with SHA256SUMS, ignoring letter case
gh attestation verify .\vvault-<version>-x86_64.msi -R ngtongsheng/vvault   # needs the GitHub CLI
```

## Update and uninstall

Turn every vault off and close the Vault window first: update and uninstall stop the vvault service, which serves the vaults that are on.

**Update:** run the newer MSI and approve the administrator prompt. It removes the old version first, and it refuses to replace a newer version with an older one. The `vvault Users` group is kept (coming from rsvault, see [Accounts and access](#accounts-and-access)). The direct grant goes to the account that runs the update; an account that installed earlier then has access only through the group.

**Uninstall:** remove "vvault" in Settings > Apps > Installed apps, or run `msiexec /x .\vvault-<version>-x86_64.msi` with the MSI you installed. It removes the service and its log, the program files, the `PATH` entry, the Start menu shortcut and the `vvault Users` group.

Neither one has a step that touches your vault files or your vault list. To open a vault after uninstalling, install Vault again, and add any other accounts to the group again.

## Zip

`vvault-<version>-x86_64.zip` holds a portable `vvault.exe` without the service and without the window: it is the command line only. `create`, `status` and `delete` work, but `on` and `off` need the service from the MSI. It does not change `PATH`, so run it as `.\vvault.exe` from its folder.

## winget

**Not available yet.** The package `ngtongsheng.vvault` is waiting for review in [winget-pkgs pull request 513996](https://github.com/microsoft/winget-pkgs/pull/513996). The manifest templates are in [packaging/winget](../packaging/winget). Use the MSI.

## Accounts and access

- **Other local accounts** need the group: an administrator adds each one (`net localgroup "vvault Users" <account> /add`), and that account signs out and in.
- **Revoking the installing account:** removing it from `vvault Users` does not revoke its direct grant. Uninstall or reinstall Vault.
- **Repair** drops the direct grant. Access then comes from group membership, which reaches your session at your next sign-in.
- **Installed as SYSTEM** (for example by a deployment tool): only the group is granted.
- **Coming from rsvault:** the group is new, so add other accounts to `vvault Users` again.

## Mac requirements

A Mac with Apple silicon and macOS 27 or later. Older systems are refused. Tested on macOS 27.2.1 on an Apple M1. No administrator password, no service and no kernel extension.

## Download and check on a Mac

Download `vvault-<version>-aarch64-macos.zip` and `SHA256SUMS-macos` from the [Releases page](https://github.com/ngtongsheng/vvault/releases) into the same folder. In Terminal, in that folder:

```bash
shasum -a 256 -c SHA256SUMS-macos
```

It must say `OK`. The Mac file is built by hand, so it has no GitHub build attestation.

Unpack the zip (double-click it) and move `Vault.app` to `/Applications`, or to `~/Applications` if only you use it. Never keep it in a shared folder. On a Mac with several accounts:

- **Each account needs its own copy.** An app that belongs to another ordinary account does not turn vaults on. So the copy that one account put in `/Applications` does not work for the next; use each account's own `~/Applications`.
- **Another administrator of the Mac can replace an app in `/Applications`.**

## Open the app the first time

The app is signed only ad hoc and is not notarised by Apple, so macOS blocks it the first time. If you have checked the file and want to use it:

1. Open `Vault.app`. macOS says it cannot open it. Close that message.
2. Open System Settings, then Privacy & Security, and scroll down to Security.
3. Next to the line about Vault, click **Open Anyway** and confirm.

If macOS still blocks the app or the `vvault` command, remove the download mark yourself (use `/Applications` in the path if the app is there):

```bash
xattr -dr com.apple.quarantine ~/Applications/Vault.app
```

## The vvault command on a Mac

The command is inside the app. To run it as `vvault`, link it into `~/.local/bin`. With the app in `/Applications`:

```bash
mkdir -p ~/.local/bin && ln -sf /Applications/Vault.app/Contents/MacOS/vvault ~/.local/bin/vvault
```

With the app in `~/Applications`:

```bash
mkdir -p ~/.local/bin && ln -sf ~/Applications/Vault.app/Contents/MacOS/vvault ~/.local/bin/vvault
```

`~/.local/bin` has to be in your `PATH`. If `vvault` is not found, add it and open a new terminal:

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zprofile
```

## Update on a Mac

Turn every vault off and quit Vault. Check the new download as above, then replace `Vault.app` with the new one, in the same place. The link for `vvault` stays. Open the app past macOS's warning again. Your vault files and your vault list are not touched.

## Uninstall on a Mac

Turn every vault off and quit Vault. Move `Vault.app` to the Bin and remove the link:

```bash
rm ~/.local/bin/vvault
```

Your vault files stay where they are, usually in `~/vvault`, and so does the list in `~/Library/Application Support/vvault`. Delete the list only if you no longer want it.

## Mac problems

Messages from `on` and `off` are explained in the [user guide](guide.md#messages-and-what-to-do).

## From source

**Mac:** Apple silicon, macOS 27, the Xcode command line tools (`xcode-select --install`) and Rust stable. This builds `target/mac/Vault.app` and its zip:

```bash
bash scripts/build-mac.sh
```

**Windows:** Rust stable (pinned by `rust-toolchain.toml`; `mise install` fetches it).

```
cargo build --release     # target\release\vvault.exe and vvault-gui.exe
```

`on` and `off` need the service, which only the MSI installs. To build the MSI yourself, run `scripts\install-wix.ps1` once, then `scripts\build-msi.ps1`. The checks to run before a pull request are in [CONTRIBUTING.md](../CONTRIBUTING.md).

## When something goes wrong

**The install fails with error 1603.** v0.1.3 and older fail this way unless installed from an admin prompt, so double-clicking them does not work: use v0.1.4 or newer. With a newer version, write a log and search it for `Return value 3`; the reason is above that line.

```powershell
msiexec /i .\vvault-<version>-x86_64.msi /l*v install.log
```

**`vvault` is not recognised as a command.** Open a new terminal. If that does not help, run `& "C:\Program Files\vvault\vvault.exe"`.

**"the vvault service is not running".** With the zip or a source build, install the MSI. With the MSI, check `Get-Service vvault`, and start it with `Start-Service vvault` in an administrator PowerShell. The service log is in `C:\Program Files\vvault\service\`, which only administrators and SYSTEM can open.

**"only members of vvault Users and the user who installed vvault may use it".** See [Accounts and access](#accounts-and-access).

**The Vault window does not appear.** It failed to start: the released build shows no message for that. The `vvault` command does not depend on the window.
