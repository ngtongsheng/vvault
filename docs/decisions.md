# Decisions

Behaviour and design decisions, newest facts last within each entry. Each entry has a "Why:" line. Where a later change
replaced a decision, the entry ends with a "Superseded" line and a "Replaced by:" line.

## 2026-12-16 · loopback iSCSI works with Windows' built-in initiator
Tested first with a plain file and no crypto: the Microsoft initiator logged in to a std-only target on 127.0.0.1,
the 64 MiB disk was initialised, formatted NTFS and written, and a 32 MiB file hashed the same after disconnect and
reconnect (plain-file read about 530 MiB/s). No third-party driver is needed. This retired the main risk of the
design.
Why: without loopback iSCSI a mount would need a third-party driver, so this risk was tried first.

## 2026-12-16 · own minimal iSCSI target, no library
Ladder check on crates.io: `iscsi-target` 1.0.0 (one release, about 200 downloads, tested only against Linux
open-iscsi, pulls rand 0.8, md5, thiserror 1) and `snowscsi` 0.2.0 (56 downloads, embedded/USB/CD-ROM focus).
Neither is small and widely used, and neither was proven against the Microsoft initiator. Wrote a std-only target in
`src/iscsi/`: no digests, one connection per session, ERL 0, InitialR2T=Yes, one LUN of 512-byte blocks.
Why: neither library was small and widely used, and neither was proven against the Microsoft initiator.
Superseded in part: the first version had no authentication; normal sessions now need one-way CHAP with a fresh
secret per `on` (2026-12-21, `docs/redteam.md` RT-01).
Replaced by: in part: no authentication. Normal sessions now need one-way CHAP (`docs/redteam.md` RT-01).

## 2026-12-16 · static review: verdict proceed, findings fixed
Full static review of about 4,000 lines; 53 tests passed, `clippy --all-targets -D warnings` and `fmt --check` clean.
Crypto and format were correct and well tested: IEEE 1619 XTS vector 10 KAT; all 174 header bytes tamper-protected
(the header is 177 bytes since format version 2); wrong password and tamper share one error; Argon2id parameters
bounded before the run; iSCSI binds 127.0.0.1 only and owns its port before the initiator attaches; passwords are
redacted from Debug, logs and JSON parse errors. Findings:
- Medium: the service (SYSTEM) trusted `vaults.toml` paths fed into `unlock` and the mount step.
- Medium: `off` returned early if `mount::detach` failed, leaving the server and keys live.
- Medium: `off` on a vault that was not on reported "is off".
- Low: `receive_write_data` deferred non-DATA_OUT PDUs with no cap.
- Low: `Registry::save` wrote `app_dir()` regardless of the folder `load_from` used.
- Nit: the KDF ran before the socket bind.

Why: crypto and format were correct and well tested, so the findings did not stand against going on.
Superseded: all fixed by 2026-12-16. See "service acts on vault paths only as the client" below; `off` now stops the
server and drops the keys even if detach fails and says "is not on" for a vault that is not on; the deferral is
capped; `Registry::save` writes the folder it loaded from; the port is bound before the KDF runs.
Replaced by: 2026-12-16 · service acts on vault paths only as the client, for the service finding; the other findings
are fixed as the line above says.

## 2026-12-16 · v1 ships password-only; keyfile is the first optional factor
A second factor only helps if it feeds key derivation (a post-unlock check is bypassed by anyone with the file and
password). For a personal local Windows vault the return is low: it does not stop malware running as the unlocked
user, and every hard factor adds a lockout path. Decision: ship password-only and reserve a factor field in the
header so a factor can land later without a format rewrite. Order if added: keyfile (cheap, VeraCrypt parity), then
FIDO2 (portable hardware). TPM or Windows Hello was rejected as the first factor: it is machine-bound, which
conflicts with opening a vault on another machine.
Why: for a personal local vault a second factor adds little and each hard one adds a way to be locked out.

## 2026-12-16 · future macOS support: same UX, same crypto core, per-OS mount adapter
Requirement: a Mac user gets the same experience and security as on Windows, but the technology under it may differ;
a vault is not carried across OSes ("Mac opens a Mac-formatted vault only"). Model:
- One shared, audited crypto and format core (Argon2id, AES-256-XTS, XChaCha20-Poly1305 key wrap) reused verbatim on
  both OSes. macOS must not substitute its own encryption (APFS or FileVault images); only presentation and the guest
  filesystem differ, so the bytes-on-disk crypto stays identical.
- A per-OS "present as a folder" adapter behind the `BlockDevice` trait, chosen by `cfg!(target_os)`: Windows is the
  built-in iSCSI initiator, NTFS and a service (today); macOS would be FUSE (macFUSE), APFS and a LaunchDaemon.
  `create`, `on`, `off` and `status` stay identical.
- The header tags `guest_fs` and `adapter`, so a Windows/NTFS vault opened on a Mac fails cleanly ("wrong OS")
  instead of reading garbage. Vaults are OS-scoped by design.
- Security parity holds (no plaintext at rest, keys in RAM), but macFUSE is a third-party kernel extension: a larger
  trusted-code surface than Windows' built-in iSCSI. Recorded, not a blocker.
Only Windows is built. Mount stays behind `BlockDevice`, with no coupling between crypto and mount.
Why: a Mac user is to get the same experience and security as on Windows, with one crypto core to audit.
Superseded in part: there is no `install` command that detects the machine; the Windows service comes from the MSI.
Replaced by: in part: the `install` command. The Windows service comes from the MSI.
Superseded in part by "2026-12-26 · shared vaults: verdict and design": a shared vault is carried between Windows and
macOS, so "a Mac opens a Mac-formatted vault only" and "OS-scoped by design" hold for NTFS vaults alone. The Mac adapter
is not macFUSE, APFS and a LaunchDaemon, but the built-in NFS client, exFAT and no service. The shared crypto core and
the clean refusal of an NTFS vault stay.
Replaced by: 2026-12-26 · shared vaults: verdict and design, for vaults carried between systems and the Mac adapter.

## 2026-12-16 · master and XTS keys page-locked with `region` 4.0.2
`region::lock(ptr, len)` is safe and returns a `LockGuard` that calls `VirtualUnlock` on drop; the lock rounds to page
boundaries and returns `Error::last_os_error()` on failure. Key material lives in boxed slots at stable addresses
(`Locked<T>`), each page-aligned and page-sized (`#[repr(align(4096))]`) so its guard never shares a page with another
key or heap object: `MasterKey` locks the 64 key bytes, `SectorCipher` locks the expanded `Xts128<Aes256>` schedules.
Lock failure returns `VaultError::Lock` from `create` and `unlock`, never an unlocked fallback. The slots are 4096 bytes
on Windows only; elsewhere they are 16384, the page size of Apple silicon (2026-12-26, for the Mac). Drop order is explicit:
`Locked::drop` sets the value to `None` in place first (`Zeroizing` bytes, or the zeroize-on-drop AES schedule), then
the guard unlocks the still-mapped pages, then the slot frees. No key bytes are copied to unlocked heap after locking.
Why: keys must not reach the pagefile, and a vault whose keys cannot be locked must not open.

## 2026-12-16 · limits of key handling
- Only the master key and the XTS schedules are page-locked. The password and the wrapping key (KEK) are zeroised on
  drop but not locked.
- A forced kill of the service (for example `taskkill /f`) skips Rust `Drop`, so explicit zeroising does not run;
  process exit reclaims the memory.
- Hibernation writes RAM, including the locked keys, to `hiberfil.sys` while a vault is on. Not fixed; disable
  hibernation if that matters.
- Plaintext in the OS file cache, the Windows search index and thumbnails while a vault is on sits outside the vault.
  Not fixed.
- No test inspects the pagefile or the hibernation file, and none forces a real `VirtualLock` refusal.
- The pipe DACL is checked by a unit test that has Windows parse the descriptor
  (`ipc::tests::pipe_descriptor_round_trips_to_protected_system_and_group_only`), because PowerShell cannot read the
  ACL of `\\.\pipe\rsvault`.
- Not in v0.1.0: password change or rewrap, header repair, SCSI command queueing, a keyfile or FIDO2 factor, multi-user
  installs, macOS.

Why: not recorded

## 2026-12-16 · service acts on vault paths only as the client
The SYSTEM service no longer trusts paths in the user's `vaults.toml`. For `on` it impersonates the client, then reads
the registry, opens the vault file read/write and checks the mount folder (exists, is a folder, is empty, the client
can open it for write, not a junction or symlink: opened with `FILE_FLAG_OPEN_REPARSE_POINT`). It keeps the vault file
handle and serves that handle, not the path, then stops impersonating before the iSCSI target and mount.
Why: a path in a user's file must not give the SYSTEM service more access than that user has.
Superseded in part: the mount-folder race that was left open here is closed. The folder is held without delete sharing
until the mount finishes, and WMI replaced the PowerShell storage cmdlets (`src/mount.rs`, `src/storage.rs`).
Replaced by: in part: the open mount-folder race. The folder is held until the mount finishes, and WMI does the storage
steps.

## 2026-12-16 · up to ten vaults on at once
The first version always used port 3260, so only one vault could be on. Each vault now binds the first free port in
3260-3269 and sets the INQUIRY serial to the vault name, so up to ten vaults can be on at once.
Why: with one fixed port only one vault could be on.
Superseded: Windows picks the port, the serial is random and the limit is per account; see "service gaps closed" below.
Replaced by: 2026-12-24 · service gaps closed after the second review, for the ports, the serial and the limit.

## 2026-12-23 · installer adds PATH and grants the installing user directly
So that installing is the whole setup, the MSI adds the install folder to the system `PATH` and names the installing
user's SID in the pipe DACL and the `allowed-user` ACL, besides adding that user to `rsvault Users`. A sign-in token
made before the install cannot show the new group, so group-only access needed a sign-out. Cost: removing that user
from the group no longer revokes access; uninstall or reinstall does. Rejected: keeping the sign-out; admitting every
signed-in user. Behaviour that follows:
- Other accounts still need the group and a sign-out.
- A repair grants the group only, so it drops the direct grant.
- An install run as SYSTEM has no installing user and grants the group only.
- Upgrading from 0.1.2 or older recreates the group, because the old uninstall deletes it: members added by hand must
  be added again. Later upgrades keep the group.

Why: installing is to be the whole setup, without a sign-out.

## 2026-12-23 · the elevated install step creates the group
`setup.ps1`, run deferred as SYSTEM, creates `rsvault Users` and sets the service arguments. An immediate custom action
runs with the launching user's filtered token and cannot create a group, so installs from a normal session failed with
1603. Rejected: a bootstrapper; the service resolving the group by name.
Why: an immediate custom action cannot create a group, so installs from a normal session failed.

## 2026-12-23 · the Vault window is egui, in the same crate and MSI
A second binary, `rsvault-gui.exe`, with the Start menu shortcut and window title "Vault". The crate, folder and command
stay `rsvault`. egui and eframe are pure Rust, so the password stays in our own process memory. It calls the operations
in `src/ops/` instead of running the CLI, so no password goes over a pipe between processes. Closing the window leaves
vaults on, as the service serves them. It ships in the MSI only: the zip is the CLI without a service, where `on` and
`off` cannot work. Rejected: Tauri; Slint; shelling out to the CLI; locking on close; a separate installer.
Why: pure Rust keeps the password in our own process memory.
Superseded (names): see "2026-12-25 · rsvault is renamed to vvault".
Replaced by: 2026-12-25 · rsvault is renamed to vvault, for the names only.

## 2026-12-23 · the window draws with wgpu
eframe's `glow` renderer needs OpenGL 2.0 and the window exits without it, as seen in Windows
Sandbox. `wgpu` starts there. Cost: a larger MSI (about 7.6 MB). Rejected: `glow`.
Why: the `glow` renderer needs OpenGL 2.0, and the window exits without it.

## 2026-12-23 · what the window wipes of a password
The typed characters live in one wiped-on-drop buffer that never reallocates, and egui's `TextEdit` is given only
bullets, so its undo history and layout hold no password. Text in winit's and egui's input events (keys, paste, IME),
text set through accessibility and the Windows clipboard are not wiped: that needs changes inside those libraries, and
malware running as the user is already outside what rsvault protects against.
Why: wiping the rest needs changes inside those libraries, and malware running as the user is outside the protection
anyway.

## 2026-12-24 · components are a library module, the gallery is an example
The window's controls live in the public module `rsvault::ui`, one file each, and know nothing about vaults; the binary
keeps screens, state and the worker. The gallery and the window use the same code, and a component the window does not
use yet raises no dead-code lint. The gallery is a Cargo example, `examples/gallery/`: `clippy --all-targets` checks it
and it never ships in the MSI. Rejected: components inside the binary; a hidden gallery flag in the shipped exe; a
separate crate before a second app needs one.
Why: the gallery and the window use the same code, and one crate is enough until a second app needs the components.

## 2026-12-24 · New vault is a three-step wizard
Name and size, then folder or drive, then password. Each step checks only its own fields and shows its own error, and
going back keeps what was typed. Rejected: one long dialog.
- Escape does what the left button does: cancel on the first step, one step back on the later ones. A held Escape acts
  once. Rejected: Escape always closes.
- `Create` checks all steps again and opens the first that fails, as the command line can take the name while the dialog
  is open. Rejected: showing that error on the last step.
- A creation that fails in the background returns to the last step with the error and empty passwords. Name, size and
  place are kept. Rejected: starting over at the first step.

Why: not recorded

## 2026-12-24 · the window's size units are binary
The size is a whole number plus `MB`, `GB` or `TB`, at least 8 MB. They are the units the command line calls `M`, `G` and
`T`, so `1 GB` in the window is `--size 1G` (1024 MB), and the size shown on a vault's box is the number that was typed.
Why: the window and the command line must mean the same by a size.
Rejected: decimal units, which would make the window and the command line disagree; free text such as `64M`.
Replaced by: 2026-12-29, the window offers MB and GB only; the command line keeps `T`, and a bigger vault is typed in GB (filling 1 TB with random data is very slow).

## 2026-12-24 · service gaps closed after the second review
What changed in behaviour with the batch A fixes (record and reasons per finding in `docs/redteam.md`):
- Vaults that are on belong to (account, name). Two accounts can use one name, and the limit of ten is per account.
- The service opens a vault file with read sharing only: while a vault is on, nobody else can write, rename or delete it.
- Each vault gets a free loopback port and a random target name and disk serial number. The NTFS label is still the name.
- Argon2id costs above 256 MiB, 3 passes or 4 lanes are refused. No release wrote more; raising the default raises them.
- An account turns on one vault at a time. Requests of others wait only while a disk is attached or detached.
- Group members can connect to the pipe but not serve it, so a portable `rsvault.exe` of v0.3.0 or older cannot reach
  a newer service. The MSI replaces both sides together.
- The first `on` connects the disk twice and empties the volume in between. Rejected: taking ownership of what is found and
  repairing its access list, because the path can be swapped for a link while SYSTEM works on it.
- The log and the list of portals are in `service\` in the install folder, for SYSTEM and Administrators only.

Why: the second review found these gaps; the reason for each is in `docs/redteam.md`.

## 2026-12-24 · the oldest silent connection makes room
A target keeps at most 256 connections that have not proved the CHAP secret and drops the oldest for a new one; the
initiator's session is not among them. Such a connection is read without blocking, because Windows lets no thread wake
another's blocked read, and polled after 50 microseconds, doubling to 10 ms: a login must be over before a flood fills
the list. Rejected: dropping the new connection, which let any account keep the
initiator out; `shutdown` on the socket, which leaves the thread waiting.
Why: dropping the new connection would let any account keep the initiator out.

## 2026-12-24 · the service does not wait for a reply to be read
The reply is written into a pipe buffer that holds the largest one, and is not flushed. A flush waits for the client,
which could hold a service thread for ever. Rejected: a flush with a deadline, which needs a second thread.
Why: a flush waits for the client, which could hold a service thread for ever.

## 2026-12-24 · winget templates hold no version
`scripts/winget-manifest.ps1` takes version and hash from the release's `SHA256SUMS`, so the files in
`packaging/winget/` need no edit per release.
Why: the files then need no edit per release.

## 2026-12-25 · rsvault is renamed to vvault
Entries above keep the old name, as written at the time.
- The app name stays "Vault"; command, crate, repo, service, pipe, MSI and winget id are `vvault`, the window is
  `vvault-gui.exe`, the group `vvault Users`. One brand: a plain app name and a command with its first letter doubled.
  Rejected: a repo named `vault`, which is hard to find and was not free.
- The vault file format does not change (`RSVAULT2`, the `RSVAULT1` check, `.rsv`), so existing vaults open. Rejected:
  new magic.
- No fallback to old names in the code (settings folder, pipe, service, command alias): nobody used them yet. Rejected:
  a compatibility layer.
- The MSI keeps its `UpgradeCode`, so installing vvault removes rsvault in one run with one admin prompt; components
  whose install path changes get new GUIDs. Rejected: a separate uninstall.

Why: one brand: a plain app name, and a command with its first letter doubled.

## 2026-12-26 · `on` accepts long passwords
The service no longer refuses a password over 1024 bytes; the 64 KiB cap on a pipe message is the only upper bound of
`on`. A new vault has one limit, 8192 bytes, on the command line and in the window, which fits a message even when JSON
escapes every byte to six. A password of more than about 65,000 bytes still cannot turn a vault on.
Why: a vault with a longer password could be made and deleted but never turned on.
Rejected: `create` refusing over 1024 bytes and `on` staying as it was, which keeps existing vaults locked; a larger
message, which any client could make the service allocate before it is checked.

## 2026-12-26 · shared vaults: verdict and design
Shared vaults: yes

This allows building them. The release still waits for the checks under "Conditions". Evidence and limits:
`spikes/shared-vault/`, in `windows/privacy-result.md`, `windows/read-back-result.md` and `mac/real-mac-result.md`
(macOS 27.2.1, Apple M1).

**The bar.** Another ordinary account must not read or change the content of files in a vault that is on. Names in the
first folder, sizes, the volume's label and a forced close are limits that the docs must state, not a no. "Private" may
therefore be claimed for content, never for names. Administrators, root and programs running as the owner are outside
the bar.

**Design**
- Filesystem: exFAT in an MBR partition, as both systems read and write it without an extra driver. It has no journal
  and no permissions of its own, so each system closes the way to the volume. NTFS stays the default on Windows and
  opens only there.
- Windows, who gets in: the owner, SYSTEM and Administrators. The service marks the volume portable and has Windows put
  an access list on the volume device when it starts. The partition's first sector reads as zeros until that list has
  been read back.
- Mac, who gets in: the owner, and root with the services of macOS. The vault is served as one image file by our process
  to the built-in NFS client over a private socket and attached with `diskutil image attach --noMount`. A small C
  helper, the guard, has Disk Arbitration mount it with `nobrowse,nodev,nosuid,sync` in a folder whose parent is 0700,
  and refuses all other requests. File content reads as zeros until the volume is at that folder and nowhere else and
  the boot regions are hidden.
- No service on the Mac: nothing needs root. One process per vault that is on, as the user, holds the keys.
- macOS 27 or later on Apple silicon. The steps and their order: "What the Mac version has to do" in the spike's README.

**Evidence**
- Mac: no content byte came out of a protected vault in any run. The same attacker read content from a plain one through
  the folder, nodes, image, socket and mounts. Some attacks were never seen to work on a plain vault either and prove
  nothing; the result file marks them. The attacker ran inside the owner's session with the terminal's Full Disk Access,
  so stronger than a second login.
- Mac, damage: erasing the volume, erasing the disk and zeroing it left every file intact, also after a forced unmount
  for the first.
- Windows: with the method, every path, node and older handle was refused, and 150 attach races gave no file. A plain
  attach was read in all 15. This was on a **virtual disk**, not on iSCSI.
- Exchange: Windows read back what macOS 26 wrote with all hashes right and a clean `chkdsk`. macOS 27 read Windows'
  files likewise.

**Limits**
- Names, sizes and dates in the first folder of a Mac vault can show for a moment while it opens under attack: 5 of 130
  "steal" and 2 of 80 "swarm" rounds, over several versions of the code. Names in deeper folders are held back like
  content, by design and unit test.
- Always visible on the Mac: label, mount folder, path of the server's folder, size and space used. On Windows: that the
  disk exists, and its size.
- Someone at the Mac's screen can close a vault by force, make openings fail or slow (21 s once), and rename the volume.
  A rename changes the label in the vault. That it leaves the files alone follows from how exFAT stores a label; the
  script's result for "rename" does not show the comparison of the files separately.
- After a crash of the Mac server, that a mount would show only zeros is **inferred**. On the last version, after a
  restart of the Mac, the attacker got no mount in 60 kills, so there was none to look into. Earlier versions gave a few
  mounts in kill races: names, never content; the one that was traced came before the kill. The plain vault is no
  comparison, as its mounts came before the kill or at a time not known. What was seen: no node opened, and the boot
  region reading as zeros after a kill.
- While a Mac vault is on, `hdiutil attach` of an unrelated image fails. It costs comfort, not privacy.
- Both ways rest on undocumented behaviour. A new macOS or a large Windows update has to be tested again, and what
  cannot be confirmed fails closed.

**Not tested**
- Mac: a real second login by fast user switching, `ssh` on macOS 27, sleep, logout, power loss, a disk over 32 MiB, two
  vaults on at once.
- Mac: an attacker who **writes** into the mount it gets for a moment while a vault opens. The race program only read.
  The server holds such a write for up to 5 s until the owner has the volume; whether one can survive the change of
  mounts is not known.
- Mac: an **erase right after a forced unmount**. The server takes late writes for 1 s, and for up to 60 s while the
  volume is marked as in use, except to the boot regions. The erase after a forced unmount that was tried left the files
  intact, but came later.
- Mac: the races after the last change to the spike, which touched only the clean-up of `off`. The single attacks were
  run again.
- Windows: iSCSI, reconnects, sleep, a crash of the service with a shared vault on, and indexing or backup by services
  that read as SYSTEM.
- Windows showing the times of files written on a Mac that is not in UTC.

**Conditions.** Not proven is not shipped, so before the release:
- the attacks and races pass on the product's own code on the Mac, with the write and the early erase added;
- the attack table, the race and a reconnect pass over iSCSI on a real Windows PC. Until then nothing says that a shared
  vault is private on Windows.

If either lets content be read or changed, shared vaults do not ship.
Why: a new vault is to open on Windows and Mac, and in the tests another account got no content out of a protected Mac
vault.

Rejected:
- An access list alone on Windows: paths on the volume do not check it.
- `mount_exfat` on macOS 27: it needs a kernel extension a normal user cannot load. `mount -F -t exfat`: not supported
  for exFAT.
- `DADiskClaim`: the other account could still mount the disk.
- macFUSE: a third-party kernel extension. FSKit of our own: needs an Apple entitlement. A LaunchDaemon: nothing needs
  root.
- APFS: Windows cannot read it. UDF, and NTFS with a reader of our own on the Mac: not assessed, as exFAT works.
- Hiding the first folder's names until the owner has the volume: macOS keeps what it read, and the owner saw an empty
  folder.
- macOS 26 and older: another mount method with its own attacks to repeat.

## 2026-12-26 · shared vaults on the Mac: the two open attacks
Tested with the product's own code on macOS 27.2.1, Apple M1, with `scripts/mac/privacy.sh`. No content was read or
changed by the other account. How a Mac vault opens is in `docs/architecture.md`.

- **Writing while a vault opens.** A write before the volume is its owner's is refused at once, and that opening fails. The
  spike held it for up to 5 s instead. The guard let the writing attacker have no mount in 20 races, which proves little.
  So the guard was also frozen until macOS went on without it: the attacker had the volume 6 times in 4 openings and wrote
  there, 158 writes were refused, no opening went on, and all files were the same afterwards. On an ordinary image the
  same program changed or removed every file.
- **Erase around a forced unmount.** Late writes are not taken any more. The guard reports a volume as gone after 50 ms,
  and any write that a mounted volume never makes ends all writing. The last 1 MiB of the disk is in no partition. 16
  erases 20 ms apart, on a full volume: 0 of 12 rounds damaged, against 12 of 12 on an ordinary image. Files that the owner
  had finished writing were all there.
- **Rename.** The files are compared by themselves now: unchanged. The new name stays.

Why not only a shorter time for late writes: with 100 ms, erase writes came within it. The boot regions refused most, but
one 512-byte write to the last sector of the disk was taken, where a full volume has a file.

**Limits, for the docs**
- Someone at the screen can keep a vault from opening for as long as they go on, and close one by force. What is being
  written at that moment is lost.
- Names in the first folder can show while a vault opens under attack: in 1 of 100 races, and when the guard is stopped.
- After 30 kills the attacker had no mount, so that a mount would show only zeros then is still inferred.
- Other disk images open normally while vaults are on. One that is opened in the second in which a vault opens can fail.
- Sleep, a real second login and power loss are not tested. A logout was only imitated, by killing the server with its
  guard.

Why: the verdict left writing while a vault opens and an early erase untested, and the release waited for both.

Rejected: holding early writes until the owner has the volume, as the attacker's could end up in it.

## 2026-12-26 · shared vaults on Windows: the volume is closed over iSCSI
The method of the spike works over the real iSCSI connection, with two changes. Tested with the installed service on a hosted
Windows Server 2025 (build 26100.34034), not on a Windows 11 PC, which is still to do before the release.

- **A right list proves nothing.** On that build the list read back exactly as wanted, and another account still read a file.
  Windows has a second setting there, `HotplugSecureOpen`, 0 by default: only when it is 1, or not there at all, the list
  is checked for paths. The service sets it to 1 while the volume starts. It also starts the volume first with a list that
  keeps the service itself from deleting, and goes on only if Windows then refuses it. So a Windows that behaves
  differently again keeps the vault off instead of open.
- **The portable mark must not stay.** Windows uses the volume's registry key again for the next vault. With the mark left
  in it, an NTFS vault started with Windows' list for portable volumes, and another account read its raw volume. The
  existing case RT-08 found it. The mark is now taken back like the two settings, after a crash too, and before any vault
  turns on.

**Results** (`scripts/redteam/cases/RT-16-*.ps1`, eight passes on four hosted machines; by the end of the work, with the same
scripts, 14 passes on 7 machines)
- 25 attacks each by another member and by an outsider: all access denied. Without the protection 19 of 19 path attacks
  worked. The disk itself still opens without data access, so its existence and size show.
- Race while a vault turns on: 0 of 280 rounds opened or planted a file, the attacker found the volume in all of them.
  Without the protection 70 of 70.
- Lost connection: 40 of 40 gave the attacker nothing and the owner went on working. Windows kept the closed volume each
  time. In 8 more an administrator had opened the volume before: the service closed it and older handles died.
- Killing the service in between: the settings and the mark were back after its next start.
- Files made on a Mac had the right hashes on Windows, and the other way round.

**Not explained**
- A fifth machine with the same code did not finish the cases in 40 minutes, where the others took 15. It was cancelled and
  left no log, so it is not known whether the product, the test or the machine hung.
- In one of the eight passes the volume did not come back within 60 s after the test, not the service, had restarted its
  disk. The race without the protection has no numbers from that pass. If it happens to the service, the vault stays off.

**Limits, for the docs**
- An administrator who takes the disk offline and online opens the volume to every account until the next `on` or login.
- Services that run as SYSTEM, such as indexing and backup, can read the vault, as with NTFS.
- While a shared vault turns on, another portable drive that starts in the same moment gets the vault's list and stays
  closed to other accounts until it is plugged in again.
- Not tested: Windows 11, sleep, a connection that stays away until Windows drops the disk, and policies for removable
  drives.

Why: the method had been tried only on a virtual disk, and over iSCSI a right access list alone did not keep others out.

Rejected: a first list with the owner alone. It also kept Windows from taking the disk offline, so the vault could neither
open nor be detached.

## 2026-12-26 · the Mac app runs only programs of its own
`on` hands the password to `vvault` next to the running program, and that process runs `vvault-mount-guard` next to it.
Both are found after links are resolved. Each is run only if it is a file and not a link, it and its folder belong to
this account or root, and neither mode nor access list lets anybody else change them. The same holds for every folder
above, except that administrators may write there, as in Applications (added after RM-06 in `docs/redteam-mac.md`).

Why: a link in `~/.local/bin` must work, and another account must not be able to have its program run in our place.

Limits: this does not check what the file holds or its signature. An account that can replace the whole app, as an
administrator can in Applications, replaces the program that would check. An app that one
account copied there does not turn vaults on for another account.

Rejected: comparing a hash or signature built into `vvault`. Whoever can change the helper can change `vvault` next to
it.

## 2026-12-26 · only a new vault is formatted
Up to v0.4.1 a vault whose first data sector was lost could be taken for a new one: `on` then formatted it, and the names
and places of its files were gone. This held for NTFS vaults, where Windows' answer "no partition table" was enough, and
for shared vaults, which no release has made yet. Found by reading the code (RM-04 in `docs/redteam-mac.md`); no real case
is known.

Now "new" is something damage cannot make: `create` writes encrypted zeros to the first data sector, also with `--quick`.
The table in `docs/format.md` has every case. The answer comes from the vault file before the system sees the disk, and the
NTFS path refuses a disk without a partition table unless the vault is new.

- Vaults of all releases open as before. One made with `--quick` and never turned on is known by a data area of zeros
  only. Reading that takes a moment for a big one, once.
- A `--quick` vault whose first `on` was interrupted by an older version is refused. It cannot be told from a damaged one
  and holds no files.
- An older version still formats a damaged vault. Only an update helps.
- An old copy of the first sector, from before the first `on`, under newer data still reads as new.

Why: a damaged vault could be taken for a new one and formatted, which lost the names and places of its files.

Rejected: a mark in the header, as that needs a new format version. Looking only at the start of the data area, as damage
can take all of it.

## 2026-12-26 · a replaced vault file is saved under a new name
On a Mac, whoever can write the folder of a vault file can replace the file while the vault is on. Vault goes on writing to
the open file, which then has no name. When the vault closes, Vault compares the path with the open file. If they differ,
it saves the open one in `~/vvault` as `<name>-saved-<time>.rsv`, readable by the owner only, and `off` fails with that
name. The copy is encrypted like the original.

Why: before this, `off` said that all was well and the changes were gone. A sync program can do the same by accident.

Limits: a Mac that crashes, or a killed process, loses the open file. The copy needs room for the whole vault, and if
there is none the message says that the changes are lost. A renamed vault file is copied too, as Vault cannot tell where
it went.

Rejected: putting the file back in its place, as the other one may be wanted and its folder is open to others. A warning at
`create` and `add` for a folder that others can write: every USB stick is one on a Mac, and nothing is lost any more.

## 2026-12-26 · the mount table comes from the guard program
Vault asked `mount` and read its text. Another account can mount a disk at a folder whose name holds a forged line
(RM-07). `getmntinfo` gives fields, but needs `unsafe` in Rust, which this repo forbids. The guard program is C and is
there already, so `vvault-mount-guard mounts` prints the fields with a NUL after each.
Why: another account could mount a disk under a forged name, and reading the fields in Rust needs `unsafe`.

Rejected: a crate for one call. `statfs` alone, as it waits for a mount that does not answer.

## 2026-12-27 · the spike is removed
The spike for shared vaults, the folder that the entry "shared vaults: verdict and design" names, is deleted with its
temporary Windows workflow; the product holds its code. It is in git history, last at commit c7a2a53. What only its
notes said, and may be needed again:

**Windows**
- Why an access list alone fails: Windows checks a volume's list for paths only if the device has the flag
  `FILE_DEVICE_SECURE_OPEN`. `volmgr.sys` sets it for a removable or portable volume when `HotplugSecurityDescriptor`
  exists, and reads both when the volume starts (from reading the driver; the runs agree).
- Do not take the disk offline with `diskpart`: the Virtual Disk Service sometimes deleted the volume's registry key,
  in 7 and 9 of 40 restarts, and the volume came back as an ordinary one.
- A test on a virtual disk (VHD) misleads: the filter `FsDepends` puts the file's own list on the volume and sets the
  same flag, so the list alone seems to work.
- Do not create the volume's registry key by hand while the disk is offline: the volume then did not appear.

**Mac**
- Do not `umount` the NFS mount from outside while its server lives: it hung for minutes. The server unmounts itself.
- The guard must outlive its server. When it ended with it, another account mounted the disk that was left.
- The server must never wait without limit for `mount` during a write, as `mount` waits for that write.
- `diskutil image attach` keeps what it read, so what the device shows has to be compared, not assumed.
- `fsync` returned before the data reached the server until both mounts were `sync`.
- `open <folder>` showed no Finder window for the top folder of a volume mounted at a temp folder, with or without the
  protection; folders inside it opened. A folder outside the temp folder was not tried.
- With the spike, on an M1: `on` 1.1 to 1.35 s, `off` 0.15 to 0.3 s, 75 to 89 MB/s written with `fsync`, 423 to
  486 MB/s read, perhaps from the cache of the vault file. An ordinary image: about 1 GB/s written, 2 GB/s read.
- Time stamps: Windows' times show the same on the Mac. A Mac at UTC+8 stored its own with an offset of -8 h, which is
  the same moment; that Windows shows those right has not been looked at.

Why: the product holds the code of the spike.

## 2026-12-28 · a dead link in place of the mount folder is removed
A folder vault's folder is a link to its volume while the vault is on. `off` took away only the links that Windows lists.
After the service was killed, or when Windows no longer listed the folder, the link stayed, `off` said ok, and every `on`
was refused: "Cannot create a file when that file already exists". Both kinds of vault had this.

Now `on` first has the service drop what an earlier run left, if the folder is such a link and the vault is not on. Then
`on` and `off` remove the link (`src/windows/dead_mount.rs`), only if it is a mount point of a volume itself and Windows
says that there is no such volume. `off` fails if the link stays.

- This runs as the user. The service still refuses every link in the mount folder's path (RT-11).
- If something else is put there between the look and the removal, only an empty folder or a link can go, and only one that
  this user may delete anyway. Nothing is followed and no folder with files is removed.
- The attack run kills the service with a vault on and turns it on again (`Invoke-CrashTest`).
- On Windows Server 2025 a file that was saved without a flush less than a second before the kill was gone afterwards, 24
  of 24 times. Probably Windows still had it in memory; that was not measured. A file saved without a flush 30 s before
  the kill, and one that was flushed, were there with their content, 12 of 12 times each.
- Not tested: a power cut, which may leave the same link.

Why: the link that stayed made every later `on` fail.

Rejected: removing the link in the service, as SYSTEM would then delete at a path that a user controls.

## 2026-12-28 · checks on a Windows 11 PC and a Mac before 0.5.0
This adds to "Not tested" in the two entries of 2026-12-26 on shared vaults and in the one on their Mac results.

- On a Windows 11 Pro PC (build 26300), over iSCSI with the installed service: the attack table, the race and the
  reconnect pass, so the condition for shared vaults on Windows is met. A shared vault stayed on through a sleep of more
  than a minute, and its volume was closed to other accounts after it.
- On the Mac, a file in a shared vault opened after a sleep of two minutes.
- After the service was killed with a vault on, the first `off` took 59 to 61 s on that PC. Files saved 30 s before the
  kill and flushed files stayed; a file saved in the last second was lost, 4 of 4 times.
- Not tested: a connection that stays away until Windows drops the disk, policies for removable drives, power loss, a
  Windows crash and a real second login on the Mac.

Why: the docs said that Windows 11 and sleep were not tested.

## 2026-12-29 · the window follows the design system, tokens copied by hand
The Vault window looks like the other apps on the design system: its colours, Bricolage Grotesque, flat rounded cards,
pill controls, dialogs that fill the window, light only, sentence case. It stays egui, so the password stays in our own
process memory. Colours, type and measures are copied by hand from the design system's `tokens.css` into `src/ui`; a
value changes there first and is then copied here.

Why: one source for the numbers, without a webview or a build step that reads CSS.

Rejected: rebuilding the window in Tauri and React; values of its own.

## 2026-12-29 · vvault uses the shared project template
The repo takes its CI, licence texts, command line rules and the form of its docs from the shared project template.
Work lands on `dev`; `main` moves only at a release. The skill `skills/vvault/SKILL.md` replaces `docs/agents.md`, and
`scripts/install.sh` installs only the skill. The Mac code is type-checked on Windows, with no hosted Mac. The
dependency check looks at the two systems Vault is built for, Windows on x86-64 and macOS on Apple silicon.
Why: the shared parts are kept in one place. `on` and `off` need the service, which only the MSI installs, and a second
`vvault` could hide the installed one. Vault needs macOS 27, and no hosted Mac is used. Advisories in crates that only
Linux builds use say nothing about Vault.
Rejected: two texts for agents; `cargo install` or starting the MSI from `install.sh`; a hosted Mac job; an ignore line
for each such advisory.
