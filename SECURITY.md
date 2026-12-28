# Security

Vault is a beta. No outside human has reviewed it, and the vault format and the command line may change before 1.0. Do not rely on it for secrets whose loss would be serious.

## Supported versions

Only the latest 0.x release gets security fixes. There is no backport to older releases.

## Reporting a vulnerability

Use GitHub private vulnerability reporting: open the repository's **Security** tab at https://github.com/ngtongsheng/vvault/security and choose **Report a vulnerability**. Do not open a public issue for a security problem. No email address is offered.

Include the version (`vvault --version`), what you did, what you expected and what happened. Reports are handled on a best-effort basis by one maintainer, with no response-time promise. The known limitations below are already tracked and do not need a report. The `RT-nn` numbers refer to the attacker-style reviews in [docs/redteam.md](docs/redteam.md), the `RM-nn` numbers to the one of the Mac and shared vaults in [docs/redteam-mac.md](docs/redteam-mac.md).

## Scope of these notes

A vault is one encrypted file; Vault mounts it as a folder or drive only while you hold it on. These notes cover both
front ends, the `vvault` command and the Vault window, on Windows and on a Mac.

There are two kinds of vault. An **NTFS vault** opens on Windows only. A **shared vault** is exFAT and opens on Windows
and on a Mac; every vault made on a Mac is one. What protects a shared vault that is on is under
[Shared vaults](#shared-vaults).

**Backups are your job.** Vault makes none. exFAT has no journal, so a crash, a power cut or an unplugged disk can damage
the files in a shared vault more easily than in an NTFS one.

## What Vault protects against
- A stolen or copied vault file: the contents are encrypted with AES-256-XTS under a key derived from your password
  with Argon2id. Without the password the file is opaque, and a modified header is rejected.
- Other accounts on the same PC, while an NTFS vault is on: only the account that turned it on (plus SYSTEM and
  Administrators) can open the mounted volume. Other members of the `vvault Users` group cannot read it, list it or
  turn it off. The decrypted data is served to Windows over a loopback iSCSI target that requires a one-time
  CHAP secret, generated for each `on` and known only to the service.
- Other ordinary accounts, while a shared vault is on, on either system: they cannot read or change the content of the
  files. They can see more than with an NTFS vault; see [Shared vaults](#shared-vaults).
- Another program pretending to be the vvault service (Windows): the command-line tool and the Vault window check that
  the named pipe belongs to the real service before they send your password.
- A password is not logged, and a failed request does not echo your input.

## What it does not protect against
- An administrator or SYSTEM on Windows, or an administrator or root on a Mac. They can read the mounted volume, the
  memory of Vault and the password you type. Treat an administrator as able to read an on vault.
- Malware running as you. While a vault is on it has your access to the plaintext.
- Anything beyond the access rules above while a vault is on. Turn it off when you are done: off leaves only the
  encrypted file.
- Tampering with the data area. XTS gives confidentiality, not integrity: someone who can write the vault file can
  corrupt or change sectors, and Vault does not detect it. Only the header is authenticated. Keep backups.
- A weak password. Argon2id slows guessing but cannot save a guessable password.
- Traces outside the vault: file names in recent-file lists, thumbnails, search indexes and swap or hibernation
  files can reveal content that was opened from a mounted vault.
- A remote attacker is not in the picture: on Windows the data path is loopback only, on a Mac a private Unix socket,
  and Vault opens no other network service.

## Shared vaults

**"Private" means the content of files, never names.** Another ordinary account cannot read or change what is in your
files. Administrators, root and programs that run as you are not covered.

### On a Mac

macOS has no owners on exFAT, and lets whoever sits at the screen mount, unmount and erase disks. Vault closes the way to
the folder, has a small helper refuse other mounts, and shows the files only after the volume is yours alone
([how](docs/architecture.md#on-a-mac)).

- **Always visible to other accounts:** the vault's name, which is the label of the volume, the folder it is in, the path
  of the vault file, and the size and space used.
- **Names in the first folder** of a vault can show for a moment, with sizes and dates, while it opens under attack. Names
  in deeper folders are held back like the content of files. Do not put private words in the names of files and folders in
  the first folder.
- **Somebody at the screen** (another account, by fast user switching) can force a vault closed, keep it from opening for
  as long as they go on, and rename the volume (RM-03, RM-08). What a program had not saved is lost. Vault says at the next
  `off` or `on` that something else took the volume away.
- **The mount folder** has to be in a folder that only you can open, on a disk that keeps owners. `~/vvault` is one. Vault
  refuses others.
- **The app** is run only if no other account but an administrator can change it or a folder above it. An administrator can
  replace an app in Applications. It is not notarised, and Vault does not check what its own programs hold.
- A vault file that another account or a sync program replaces while the vault is on is saved under a new name when the
  vault closes, and `off` says so (RM-05). A crash or a kill before that loses what was written since it was replaced.
- The protection relies on behaviour of macOS that Apple does not document. A new macOS has to be tested again, and
  what Vault cannot confirm keeps the vault off.

### On Windows

exFAT has no access lists, so the service closes the volume as a whole, before a filesystem can be seen on it
([how](docs/architecture.md#a-shared-vault-on-windows)).

- Another account can see that the disk exists and how large it is.
- An administrator who takes the disk offline and online opens it to **every** account, until the vault is turned on again
  or Windows logs in to it again.
- Services that run as SYSTEM, such as search indexing and backup, can read the vault, as they can an NTFS one.
- A portable drive that is plugged in in the second in which a shared vault turns on gets the vault's access list, and
  stays closed to other accounts until it is plugged in again (RM-02).
- The method is not documented by Microsoft. Test it again after a large Windows update. What Vault cannot confirm keeps
  the vault off.

## What was tested where

**Mac:** macOS 27.2.1 on an Apple M1, one machine, vaults of 32 MiB, with a second standard account whose attacks ran
inside the session at the screen with the rights of the terminal, so with more than a second login would have. No attack
that ran read or changed a file in a vault that was on. The scripts are in `scripts/mac/`; the report is
[docs/redteam-mac.md](docs/redteam-mac.md). That no content can come out by a mount after the server was killed is
inferred: the attacker never got a mount then.

**Windows, shared vaults:** over iSCSI with the installed service on hosted Windows Server 2025 machines and on one
Windows 11 Pro PC (build 26300). Attacks by another member and by an outsider, the race while a vault opens and lost
connections gave the attacker no file. The same race without the protection did. After the service was killed, the
settings of the PC were back at its next start.

**Sleep:** on that Windows 11 PC, a shared vault of 32 MB stayed on through a sleep of more than a minute. The connection
dropped, was made again, and the volume's access list was closed to other accounts again; no attack ran after the sleep.
On the Mac, a file in a shared vault of 32 MB opened after a sleep of two minutes; nothing else was checked then.

**Not tested:** a real second login by fast user switching, `ssh` on macOS 27, power loss, a vault file on a network
share, and on Windows a connection that stays away until Windows drops the disk, and policies for removable drives (the
Windows 11 PC had none). A logout on the Mac was only imitated, by killing the processes.

On Windows, a power cut or a Windows crash while a vault is on, of either kind, may lose or damage what was saved last,
even if the program made sure that it was saved. This follows from the code and was not measured.

## Known limitations
- The Vault window cannot wipe every copy of a password you enter. Its own password buffer never moves and is wiped
  when dropped, and egui's text field is given only bullets. Not wiped: the typed, pasted or IME-composed text that
  winit and egui hold as input events before it reaches that buffer, text set by accessibility tools, and the
  clipboard, which keeps a pasted password until something replaces it. The buffer is not locked into RAM.
- Closing the Vault window leaves vaults on. Turn them off to lock them.
- v0.4.1 and older can format a damaged vault: if the first sector of a used vault is lost, `on` takes it for a new one
  and the names and places of the files are gone (RM-04, found by reading the code, no real case known). **Only an update
  protects a vault from this.** 0.5.0 refuses such a vault and leaves the file as it is. It also refuses a vault made with
  `--quick` whose first `on` was interrupted by an older version; that one holds no files.
- On a Mac, Cmd-Q or Quit from the Dock while a new vault is being filled leaves a file that does not unlock. The close
  button and Cmd-W wait.
- The account that installs Vault is granted directly on the service pipe and the `allowed-user`
  marker, besides the `vvault Users` group, so it needs no sign-out. Removing that account from the group does not
  revoke its access: uninstall or reinstall Vault. A repair drops the direct grant. An install run as SYSTEM grants
  the group only. Upgrading from 0.1.2 or older recreates the group, so members added by hand must be added again.
- v0.3.0 and earlier, update if you have it: another local account can stop vaults from turning on (RT-02, RT-12),
  learn the names of vaults that are on (RT-14) or, by winning a race on the first `on` of a new vault, keep a folder
  of its own inside it (RT-09). Vault names are shared by all accounts, so a name that is on blocks everyone else's
  vault of that name (RT-07). A member of `vvault Users` can stall everyone's requests with a crafted vault file (RT-04) or through the service pipe, and fill the
  system drive through the service log, which every account can read. Helper programs are started by name (RT-05),
  and in a rare case the volume's access list could be set for the wrong account (RT-10). Later versions fix these;
  what is left of them is listed below.
- v0.1.0 only, update if you have it: a group member can mount their own vault over an empty folder they have no rights to
  (RT-11, RT-13), and any local account can make the service use a lot of memory while a vault is on (RT-12). Later
  versions fix these.
- A program on the same PC, under any account, can still delay or block turning a vault on by flooding it with new
  loopback connections. Connections that merely stay open no longer do this; a fast enough flood does, more easily
  on a busy PC (RT-12).
- An account that keeps racing can make the first `on` of a new vault fail. It gets no access to the vault (RT-09).
- The name of a vault is also the label of its volume, so it is not a secret from other accounts on the PC (RT-14).
- A vault file on storage that stops responding can delay turning other vaults on and off (RT-04).
- The iSCSI link uses one-way CHAP with MD5, which the Microsoft initiator accepts. It authenticates the
  initiator to the target, not the other way round; the service holds the port while the vault is on, so there is
  no other target to be fooled by.
- `src/iscsi/chap.rs` contains a hand-written MD5 (RFC 1321) because CHAP requires it. It is used only for the
  CHAP response over a fresh random challenge on the loopback link. It is not used for vault encryption or for
  password hashing, which are AES-256-XTS, XChaCha20-Poly1305 and Argon2id. Hand-written code like this has had no
  outside review.

## Review status
No outside human has reviewed Vault. The findings above come from two attacker-style reviews done by the project's
own agents. The second one's reviewer had not seen the first report, but had seen a project planning page that said
known gaps existed, without naming them. Fixes are checked by automated tests, and what needs a
real mount by an elevated run on one machine. The run for the second review reproduced RT-02, RT-07, RT-09 and RT-14 on
v0.3.0 and showed them closed by the fixes. Not every finding has a live case: the fixes for RT-04, RT-05, RT-10,
RT-12 and the service pipe and log were not attacked in that run.

A third review, of the Mac version and shared vaults, was also done by the project's own agents
([docs/redteam-mac.md](docs/redteam-mac.md)). Its Mac attacks ran; its Windows part is by reading. No high or medium
finding is open. Not every fix was run on a real mount: the one for RM-04 rests on unit tests and reading.

Treat Vault as unreviewed software and do not rely on it for secrets whose loss would be serious.
