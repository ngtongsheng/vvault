<div align="center">

<img src="docs/images/icon.png" width="96" alt="Vault icon">

# Vault

**Password-locked vault files for Windows and Mac: a normal folder while on, only an opaque file while off.**

[![Latest release](https://img.shields.io/github/v/release/ngtongsheng/vvault)](https://github.com/ngtongsheng/vvault/releases/latest)
[![CI](https://github.com/ngtongsheng/vvault/actions/workflows/ci.yml/badge.svg?branch=dev)](https://github.com/ngtongsheng/vvault/actions/workflows/ci.yml)
[![Licence: MIT OR Apache-2.0](https://img.shields.io/badge/licence-MIT%20OR%20Apache--2.0-blue)](#licence)

[**Download for Windows 11 (x64) or macOS 27 (Apple silicon)**](https://github.com/ngtongsheng/vvault/releases/latest)

</div>

> **Beta.** No outside human has reviewed it, and the vault format and the command line may change before 1.0. There is no recovery key and no reset: **if you lose the password, the files are gone.** Keep backups and do not rely on it for secrets whose loss would be serious.

<p align="center">
<img src="docs/images/window-on.png" width="378" alt="The Vault window: the documents vault is on as drive R: and shown as a coral card, photos and taxes are locked">
</p>

## Install

**Windows**

1. Download `vvault-<version>-x86_64.msi` from the [latest release](https://github.com/ngtongsheng/vvault/releases/latest).
2. The MSI is not code-signed, so Windows SmartScreen warns: [check the file](docs/install.md#verify-the-download) first.
3. Run it and approve the administrator prompt.
4. Open "Vault" from the Start menu, or open a new terminal and run `vvault`.

**Mac**

1. Download `vvault-<version>-aarch64-macos.zip` from the same release and [check it](docs/install.md#download-and-check-on-a-mac).
2. Unpack it and move `Vault.app` to Applications.
3. The app is not notarised, so macOS stops it the first time: [open it](docs/install.md#open-the-app-the-first-time) once by hand.

This tool was called rsvault up to v0.3.1. The new installer replaces it and your vault files open as before; to keep your vault list, copy `%APPDATA%\rsvault\vaults.toml` to `%APPDATA%\vvault\`.

The [install guide](docs/install.md) covers requirements, the `vvault` command on a Mac, update and uninstall, the zip, winget (not available yet), other accounts, building from source and problems.

## Quick start

These examples are from Windows; a Mac has the same commands. Create a vault. The password was piped in here; without `--password-stdin`, Vault asks for it.

```
> vvault create documents --size 64M --password-stdin
filling 64 MiB with random-looking data ...
created documents: C:\Users\me\vvault\documents.rsv (64 MiB), mount folder C:\Users\me\vvault\documents
```

List your vaults (here there are three):

```
> vvault status
NAME       STATE  FREE  FILE                               MOUNT
documents  off    -     C:\Users\me\vvault\documents.rsv  C:\Users\me\vvault\documents\
photos     off    -     C:\Users\me\vvault\photos.rsv     C:\Users\me\vvault\photos\
taxes      off    -     C:\Users\me\vvault\taxes.rsv      C:\Users\me\vvault\taxes\
```

Turn a vault on (it asks for the password, then opens in Explorer) and off again:

```
> vvault on photos
photos is on at C:\Users\me\vvault\photos\

> vvault off photos
photos is off
```

All the everyday commands:

```
vvault create          # name, size (min 8 MiB, shared 32 MiB), folder, password
vvault add <file>      # put a vault file that is already there on the list
vvault on <name>       # unlock and mount; opens Explorer or Finder
vvault status          # name, state, free space, file, mount point
vvault off <name>      # unmount; only the encrypted file stays
vvault delete <name>   # asks for the password, then deletes file, folder and registry entry
```

Vault names are 1 to 32 characters of `a-z`, `0-9` and inner `-`. Pass `--drive R` to `create` on Windows to show the vault as a drive letter instead of a folder, `--path` and `--mount` to choose the file and the mount folder, and `--quick` to skip the random fill (faster, but unused space shows as zeros). Run `vvault <command> --help` for the rest.

**Shared vaults:** make one with `create --shared` (every vault made on a Mac is one) and the same file opens on Windows and on a Mac, on one computer at a time.

![Off: the vault file is opaque bytes, with no folder and no keys in memory. On: the vvault service decrypts it into a normal folder or drive.](docs/architecture/01-off-and-on.svg)

## How it works

1. A vault is one file: a 1 MiB header, the encrypted data, and a backup header. The format is in [docs/format.md](docs/format.md).
2. Your password goes through Argon2id to a key that unwraps a random master key (XChaCha20-Poly1305). The data is encrypted with AES-256-XTS.
3. `vvault on` asks the vvault service (LocalSystem, installed by the MSI) to unlock the file and serve it as an iSCSI disk on 127.0.0.1, protected by a one-time CHAP secret.
4. Windows' built-in iSCSI initiator connects to it, formats it NTFS the first time, and attaches it as a folder or drive that only you (plus SYSTEM and Administrators) can open.
5. `vvault off` detaches the volume, stops the server and drops the keys.

Those steps are for Windows. A Mac has no service: one process per vault serves the disk to macOS itself. More in [docs/architecture.md](docs/architecture.md).

## Security

- Protects: a stolen or copied vault file cannot be read without the password (a weak one can be guessed), and other non-administrator accounts cannot read or change the files in a vault you turned on.
- Does not protect: against an administrator, SYSTEM or malware running as you, or against traces left outside the vault (recent files, thumbnails, swap).
- Not private in a shared vault: its name, its size, and on a Mac sometimes the names in its first folder. Somebody at the Mac's screen can force it closed.
- Shared vaults use exFAT, which has no journal: a crash can damage files more easily. Backups are your job.
- The data area has no tamper detection, and a few local denial-of-service issues are known.

[SECURITY.md](SECURITY.md) lists what is and is not protected, every known limitation and how to report a vulnerability.

## The Vault window

"Vault", in the Start menu or in Applications, does the everyday tasks without a terminal, on the same vault list as `vvault`. On Windows it ships only in the MSI, from v0.2.0. Click "+ New vault" to make one. Click a locked box and enter its password to turn it on; click an on box to turn it off. The [user guide](docs/guide.md) walks through every task, in the window and on the command line.

**Closing the window leaves vaults on.** Turn them off first if you want them locked. What the window does not wipe from memory is listed in [SECURITY.md](SECURITY.md#known-limitations).

## Automation

Every command takes `--json`, reads the password from stdin with `--password-stdin`, and uses stable exit codes, so scripts and agents can drive Vault without prompts. See [skills/vvault/SKILL.md](skills/vvault/SKILL.md).

## Development

`bash scripts/check.sh` runs the checks; on Windows in Git Bash. Work lands on `dev`, and `main` moves only at a release.
[CONTRIBUTING.md](CONTRIBUTING.md) has the rules, [docs/architecture.md](docs/architecture.md#parts) the parts of the code.

## Licence

Dual licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option. The window embeds the Bricolage Grotesque font, under the [SIL Open Font License](assets/fonts/OFL.txt).
