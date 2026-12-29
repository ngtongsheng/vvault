# Using Vault

This guide takes you through the everyday tasks on Windows and on a Mac, after you have [installed Vault](install.md). Each task is shown in the Vault window first, then as a command. Where a Mac differs, it says so.

Vault is a beta. **If you lose a password, the files in that vault are gone.** Keep a backup: backups are your job.

- [Before you start](#before-you-start)
- [Make a vault](#make-a-vault)
- [Turn it on](#turn-it-on)
- [Work in it](#work-in-it)
- [Turn it off](#turn-it-off)
- [Shared vaults: Windows and Mac](#shared-vaults-windows-and-mac)
- [Move a vault to another computer](#move-a-vault-to-another-computer)
- [Delete a vault](#delete-a-vault)
- [Back up and restore](#back-up-and-restore)
- [If you lose the password](#if-you-lose-the-password)
- [What others on this computer can see](#what-others-on-this-computer-can-see)
- [What stays outside the vault](#what-stays-outside-the-vault)
- [Messages and what to do](#messages-and-what-to-do)
- [Limits](#limits)

## Before you start

A vault is one file, named like `taxes.rsv`. While it is **on**, you see it as a normal folder or drive. While it is **off** (locked), only the file is left, and it cannot be read without the password.

**The window:** open "Vault" from the Start menu, or on a Mac from Applications. It writes names and buttons in capitals.

<img src="images/window-locked.png" width="300" alt="The Vault window with three locked vaults">

Each box is one vault. Click the box to turn the vault on or off. The `···` button opens its menu. The folder button in the title bar adds a vault file that you already have.

On a Mac the window is the same, with its close and minimise buttons on the left:

<img src="images/window-mac.png" width="300" alt="The Vault window on a Mac: documents is on and shown in red, photos and taxes are locked">

**The command line:** open a terminal and type the command. It works on the same list of vaults as the window. To use Vault from scripts, see [Vault for agents](../skills/vvault/SKILL.md).

## Make a vault

Click **+ New vault**. There are three steps.

**1. Name and size.** A name has up to 32 letters, digits and `-`, and does not start or end with `-`. Type the size as a whole number, then choose MB, GB or TB. The smallest is 8 MB, or 32 MB for a [shared vault](#shared-vaults-windows-and-mac), which every vault made on a Mac is. `1 GB` here means 1024 MB.

<img src="images/window-new-1.png" width="300" alt="Step 1: name and size">

**The size is fixed.** You cannot make a vault bigger or smaller later. The file takes its full size on your disk as soon as it is made.

**2. Folder or drive.** This is how the vault appears when it is on. You cannot change it later. A Mac has no drive letters: you only choose the folder, which is `~/vvault` unless you pick another (see [the mount folder rule](#the-mount-folder-rule-on-a-mac)).

On Windows this step also asks what the vault **opens on**: Windows only, or Windows and Mac.

- **Folder:** the vault file and the vault's folder go in `C:\Users\you\vvault`. Use the folder button to pick another place on this PC. The vault's own folder appears when the vault is on.

  <img src="images/window-new-2.png" width="300" alt="Step 2: show as a folder">

- **Drive:** pick a free letter. In the window, the vault file of a drive vault always goes in `C:\Users\you\vvault`.

  <img src="images/window-new-2-drive.png" width="300" alt="Step 2: show as a drive letter">

**3. Password.** Type it twice, then click **Create**. Choose a long one that is hard to guess, and store it somewhere safe.

<img src="images/window-new-3.png" width="300" alt="Step 3: password and repeat password">

The box says `CREATING` until the file is written. Vault writes the whole file, so a large vault takes much longer than a small one: 64 MB took under a second on the test PC, and a 100 GB vault writes about 1,600 times as much. The window will not close while it works.

Command line (it asks for the folder and the password):

```
vvault create taxes --size 1G
```

Add `--shared` for a vault that opens on Windows and Mac. On Windows add `--drive R` for a drive letter. Add `--path` and `--mount` to choose the vault file and the folder yourself.

`--quick` is on the command line only. It skips the writing, so it is much faster for a big vault. The cost: unused space in the file is left as zeros, so anyone who has the file can tell roughly how much of it you have used. The file still takes its full size.

## Turn it on

Click the locked box, type the password, and click **Turn on**.

<img src="images/window-turn-on.png" width="300" alt="The Turn on dialog asking for a password">

The box turns red. On Windows the vault opens in Explorer, and the first time takes longer, because Windows formats the new vault.

On a Mac the vault is the folder of its name, usually `~/vvault/taxes`, and Vault asks Finder to open it. The disk is mounted so that macOS does not list it on the desktop or in the Finder sidebar.

Command line:

```
vvault on taxes
```

An on vault in Explorer, here `documents`, shown as drive `R:`:

<img src="images/explorer-on.png" width="387" alt="Explorer showing the files on drive R:, named documents">

## Work in it

Use the folder or drive like any other. Open, save, copy and delete files there.

- **To open it again:** `···`, then **Open folder**. Do not click the red box for this: that turns the vault off.
- **On a Mac,** macOS may add files whose names start with `._` next to yours. You may see them on Windows.
- **Free space:** `vvault status` shows it for vaults that are on. When the vault is full you cannot make it bigger.
- **To move files in:** copy them, check the copies open, then delete the originals. The originals may still be in the Recycle Bin, the Bin or a backup.
- **While it is off:** do not save files into the place where a folder vault appears. They would not be encrypted, and the vault would not turn on until you move them out.

Command line, to list your vaults with their state, file and folder or drive:

```
vvault status
```

## Turn it off

First save your work and close the files. Vault does not check for open files, so unsaved changes can be lost.

Then click the red box. It does not ask for the password. The folder or drive goes away. On a Mac, a vault with a file that is still open stays on and says so.

Command line:

```
vvault off taxes
```

**Closing the window does not turn a vault off.** Locking the screen does not either.

- **Windows:** signing out leaves it on. Restarting or shutting down the PC turns it off.
- **Mac:** logging out, restarting and shutting down end it. Turn vaults off first: a vault that is cut off like this can lose what was not saved. A shared vault stayed usable after a sleep of two minutes; longer sleep has not been tested.

## Shared vaults: Windows and Mac

There are two kinds of vault. `vvault status` shows the kind in its last column.

| Kind | Made by | Opens on Windows | Opens on a Mac |
|---|---|---|---|
| `ntfs` | Windows, unless you choose otherwise | yes | no, the window says `WINDOWS ONLY` |
| `shared` | every Mac; Windows with `--shared` or "Windows and Mac" | yes | yes |

You choose the kind when you make the vault and cannot change it later. To make files from an `ntfs` vault open on a Mac, copy them into a new shared vault.

A shared vault holds exFAT, which both systems read. It is at least 32 MB. **exFAT has no journal:** a crash, a power cut or an unplugged disk can damage files more easily than in an NTFS vault, so keep a backup.

**On Windows, a power cut or a Windows crash while a vault is on may lose or damage what you saved last, in both kinds of vault.** This has not been tested. Turn a vault off when you are done with it.

**Vault v0.4.1 and older** cannot open a shared vault. They say `corrupt vault header: unknown guest filesystem 3`. The file is not damaged and they do not change it: update Vault on that computer.

### The mount folder rule on a Mac

The folder that the vault's folder is in must be one that only you can open, on a disk that keeps track of who owns a folder. `~/vvault` is one. A folder that others can open, or one on a disk that does not keep owners, such as most USB sticks, is refused. The vault **file** can be anywhere.

## Move a vault to another computer

1. **Turn the vault off** and wait until it says so.
2. Copy the `.rsv` file, or plug its disk into the other computer.
3. There, click the folder button in the title bar and pick the file, or run `vvault add <file>`. No password is asked. The vault gets the file's name; `--name` gives another.
4. Turn it on with the same password.

**Use a vault file on one computer at a time.** If a sync program or a shared disk brings it to two computers, turn it off on one, let the copying finish, and only then turn it on on the other. Otherwise changes can be lost or the file damaged.

The added vault appears in a folder in `~/vvault`, or `C:\Users\you\vvault`, also if it was a drive vault before. The file stays where you added it from, so copy it first if that is a USB stick you want to take away.

## Delete a vault

**Deleting removes the vault file and everything in it. It does not go to the Recycle Bin and cannot be undone.** Copy out what you want to keep first.

Click `···` on the box, then **Delete**. Type the password and click **Delete**.

<img src="images/window-menu.png" width="300" alt="The menu of a locked vault with Delete">

If the vault is on, it is turned off and then deleted, but only after the password is accepted. A wrong password changes nothing.

Command line (it asks for the password):

```
vvault delete taxes
```

**To take a vault off the list but keep its file:** move the file somewhere else first, then delete the vault. No password is needed when the file is gone.

## Back up and restore

Vault makes no backups. A backup is a copy of the vault file.

**Back up**

1. **Turn the vault off.** A copy made while it is on can be half written and useless.
2. Find the file. It is usually in `%USERPROFILE%\vvault` (paste that into Explorer's address bar), or `~/vvault` on a Mac. `vvault status` shows the exact place.
3. Copy the `.rsv` file to another disk or to your backup service.

The copy opens with the same password. It holds your files as they were when you copied it.

Command line, to find the file (then copy it in Explorer or Finder):

```
vvault status
```

**Restore, when the vault is still on the list:** turn it off, then copy your backup over the vault file, under the same file name.

**Restore on another computer, or after deleting the vault:** add your copy of the file with the folder button or `vvault add <file>`, as in [Move a vault to another computer](#move-a-vault-to-another-computer). Keep your backup copy until you have seen your files.

## If you lose the password

**The files are gone.** There is no recovery key and no reset, and nobody can open the vault for you.

To remove the dead vault from the list, delete its `.rsv` file in Explorer or Finder, then delete the vault (`···`, then **Delete**, or `vvault delete taxes`).

Vault also cannot change a password. There is no command and no button for it.

## What others on this computer can see

- **While a vault is on:** other ordinary accounts cannot read or change its files. An administrator can read it.
- **A shared vault shows more.** Others can see that it is there, its size and, on a Mac, its name, its folder and its file. On a Mac the names in its first folder can show for a moment while it opens under attack, and somebody at the screen can force it closed, keep it from opening and rename it.
- **Anyone using your signed-in session**, and any program running as you, can read an on vault. Turn it off before you walk away.
- **While it is off:** others see at most an unreadable file. Anyone who can reach that file can still copy, damage or delete it.
- **Vault names are not secret.** A name can be seen by other accounts on the PC, so do not put private words in it.

The full list is in [SECURITY.md](../SECURITY.md).

## What stays outside the vault

The vault protects the files inside it, not the traces that opening them leaves on the PC:

- recent-file lists in Windows, macOS and your apps, which show file names
- thumbnails of pictures and videos
- search indexes
- the swap and hibernation files
- the clipboard, which keeps a pasted password or text until something replaces it
- copies that apps save elsewhere, such as temporary or autosave files

## Messages and what to do

`...` stands for a name, a letter or a path.

**When making a vault**

| Message | What to do |
|---|---|
| `a Mac has no drive letters; leave out --drive` | Leave out `--drive`. |
| `A vault for Windows and Mac is at least 32 MB.` or `... has to be at least 32 MiB` | Make it bigger. |
| `... can be opened by other accounts ...`, `... ignores who owns a folder`, `... access list that lets others in` or `... can be replaced by other accounts ...` | On a Mac: follow [the mount folder rule](#the-mount-folder-rule-on-a-mac). Use a folder in `~/vvault`. |
| `That name is taken.` or `... is already used by another vault` | Pick another name or folder. |
| `Use A-Z, 0-9 and inner -, at most 32 characters.` or `vault name ... of a-z, 0-9 and inner '-'` | Change the name. On the command line, use small letters. |
| `The smallest vault is 8 MB.` or `size must be a multiple of 512 bytes and at least ...` | Make it bigger. |
| `The passwords do not match.` | Type both again. |
| `... already exists` | A file with this vault's file name is there, perhaps from a creation that was cut short. Pick another name, or move the file away. |
| `mount folder ... is not empty` | The vault's folder has files in it. Move them out, or pick another name or folder. |
| `No drive letter is free.` | Unplug a drive, or choose Folder. |
| `Wait until ... is created.` or `Still creating ...` | Let the first vault finish. |
| `vault I/O failed: ...` | Windows could not write the file. Check the disk has room for the whole vault. |

**When turning a vault on or off**

| Message | What to do |
|---|---|
| `wrong password, or the vault header was modified` | Type it again; check Caps Lock and the keyboard language. If you are sure it is right, restore a backup. |
| `turning a vault on needs macOS 27 or later ...` | Update macOS. |
| `... opens only on Windows ...` or `WINDOWS ONLY` | It is an NTFS vault. Open it on Windows, or see [Shared vaults](#shared-vaults-windows-and-mac). |
| `corrupt vault header: unknown guest filesystem 3` | A shared vault on Vault v0.4.1 or older. Update Vault. |
| `... did not turn on: macOS could not read or write its disk ...` | On a Mac: try again. Check the disk with the vault file, and whether another account is at work. |
| `the volume could not be mounted at its folder ...` | On a Mac: a program, maybe of another account, refuses it. Try again, or restart the Mac. |
| `another program changed the disk while the vault was opened ...` or `... tried to change the volume ...` | On a Mac: nothing was saved. Try again. |
| `the volume in the vault is not in order, and nothing was changed ...` | On a Mac: keep the file. Turn it on in Windows and check the disk there, or use a backup. |
| `... is in use and stays on ...` | On a Mac: close the files, windows and terminals that use the folder, then turn it off again. |
| `... its process ended with an error ...` | On a Mac: it is off. Turn it on and look at what you changed last. |
| `... was not turned off properly; what was left is cleaned up` | On a Mac: it is off now. Turn it on and look at what you changed last. |
| `... is being turned on or off; try again in a moment` | Wait, then try again. |
| `vvault-mount-guard is missing ...` or `... could have been changed by another account, so it is not run ...` | On a Mac: replace `Vault.app` with a fresh copy of your own. |
| `the vvault service is not running ...` or `cannot reach the vvault service` | See [when something goes wrong](install.md#when-something-goes-wrong). The window then shows `STATE UNKNOWN`. |
| `only members of vvault Users and the user who installed vvault may use it` | An administrator has to [add your account](install.md#accounts-and-access). |
| `mount folder ... is not empty` | Move the files in that folder elsewhere, then try again. |
| `drive ... is already in use` | Unplug or disconnect whatever has the vault's letter. |
| `... is a junction or symbolic link` or `... is not a full path on a local drive` | A folder vault must appear in an ordinary folder on a disk in this PC. |
| `... is already on` | Nothing to do. |
| `vault file ... is in use ...` | The same file is on under another name, or another program or account has it open and locked. Close that first. |
| `... could be replaced by another account, as ... is open to them ...` | On a Mac: the app is in a folder that others can change. Move it to Applications. |
| `... was replaced or taken away while ... was on ...` | On a Mac: something put another file in the place of the vault file, for example a sync program. Your last changes are in the file that the message names. Add it with `vvault add`, compare both, then delete one. |
| `something else than Vault took its volume away ...` | On a Mac: a forced unmount, a logout or another account closed the vault. What was saved is there; look at files that were open. |
| `not everything could be written to the vault file ...` | On a Mac: the disk with the vault file was full, failed or was unplugged. The vault is off. Make room or plug it in, turn the vault on and look at what you changed last. |
| `its process ended before it was done ...` | On a Mac: a crash, a logout or a restart while the vault was on. The vault is on again; look at files that were open. |
| `... vaults are on; turn one off first` | Turn one off. |
| `the vault file is missing` or `FILE MISSING` | Put the file back (plug its disk in), or delete the vault from the list. |
| `... macOS did not let go of its disk ...` | On a Mac: the vault is off. Restart the Mac if it does not turn on again. |
| `... the primary vault header is damaged ...` | The vault is on: copy your files out and make a new vault. |
| `the start of the disk in this vault is damaged ...` | Nothing was changed, and your files may still be in the file. Keep it, and turn on a backup copy if you have one. If the vault never held files, delete it and create it again. |

**When deleting a vault**

If the message starts with `mount folder` and says it is not empty, the vault's folder has files of yours in it. **Nothing has been deleted:** the vault file is still there and the vault is still on the list, though a vault that was on is now off. Move your files out of the folder, then delete the vault again.

## After an update from v0.4.1 or older

- v0.4.1 and older can take a damaged vault for a new one and format it, so that the names and places of its files are gone. **Only an update protects a vault from this**, on every computer that opens it.
- A vault made with `--quick` whose first `on` was interrupted by an older version is now refused as damaged. It holds no files: delete it and make it again.

## Limits

- Windows 11, 64-bit, or a Mac with Apple silicon and macOS 27 or later.
- A shared vault is at least 32 MB and smaller than 2 TB.
- A vault is at least 8 MB. Its file is about 2 MB bigger than the size you chose, and the folder or drive holds a little less.
- You cannot change a vault's size, password or drive letter. There is no command to rename a vault.
- The password of a new vault can be up to 8192 bytes (8192 plain English characters). An older vault with a longer one can be turned on from the command line.
- One account can have 10 vaults on at once.
- On a Mac, another disk image can fail to open during the second in which a vault opens. Try again.
- The window makes one vault at a time.
- On Windows, the window and turning vaults on and off need the [MSI install](install.md#install-with-the-msi).
