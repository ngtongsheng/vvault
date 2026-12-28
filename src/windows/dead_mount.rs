//! The folder of a vault stays a link to the vault's volume when Windows did not take the link away: after the service
//! was killed, or when Windows no longer lists the folder for the volume. Once the volume is gone the link leads nowhere
//! and keeps the vault off, so it is removed here.
//!
//! This runs as the user, never in the service, whose own check of the mount folder refuses every link. Between the look
//! at the link and its removal another program can put something else there. Then only an empty folder or another link
//! goes, and only one that this user may delete: `remove_dir` never follows a link and refuses a folder with files.

use std::fs::{self, OpenOptions};
use std::io;
use std::os::windows::fs::{MetadataExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::thread;
use std::time::{Duration, Instant};

use crate::mount_folder::folder_error;
use crate::windows::hidden_process;

const FILE_ATTRIBUTE_REPARSE_POINT: u32 = 0x0000_0400;
const ERROR_FILE_NOT_FOUND: i32 = 2;
/// What `fsutil` prints for a mount point or junction, in every language. A symbolic link has another number.
const MOUNT_POINT_TAG: &str = "0xa0000003";
const LOOK_AGAIN: Duration = Duration::from_millis(100);
/// A volume goes a moment after its disk.
const VOLUME_GOES_WITHIN: Duration = Duration::from_secs(10);

/// `\\?\Volume{...}` if `target` is the top of a volume and nothing below it.
fn volume_device(target: &Path) -> Option<PathBuf> {
    let text = target.to_str()?;
    let device = text.strip_suffix('\\').unwrap_or(text);
    let guid = device.strip_prefix(r"\\?\Volume{")?.strip_suffix('}')?;
    let is_guid = guid.len() == 36
        && guid.char_indices().all(|(at, c)| match at {
            8 | 13 | 18 | 23 => c == '-',
            _ => c.is_ascii_hexdigit(),
        });
    is_guid.then(|| device.into())
}

fn is_mount_point(folder: &Path) -> io::Result<bool> {
    let out = hidden_process::command(hidden_process::FSUTIL)?
        .args(["reparsepoint", "query"])
        .arg(folder)
        .output()?;
    let text = String::from_utf8_lossy(&out.stdout).to_ascii_lowercase();
    Ok(out.status.success() && text.contains(MOUNT_POINT_TAG))
}

/// The volume that `folder` is a mount point of. `None` for everything else, and in doubt.
fn mounted_volume(folder: &Path) -> Option<PathBuf> {
    let attributes = fs::symlink_metadata(folder).ok()?.file_attributes();
    if attributes & FILE_ATTRIBUTE_REPARSE_POINT == 0 {
        return None;
    }
    let device = volume_device(&fs::read_link(folder).ok()?)?;
    is_mount_point(folder).ok()?.then_some(device)
}

pub fn is_volume_link(folder: &Path) -> bool {
    mounted_volume(folder).is_some()
}

/// Only Windows' answer that there is no device of that name counts. No access to the volume is asked for.
fn is_gone(device: &Path) -> bool {
    OpenOptions::new()
        .access_mode(0)
        .open(device)
        .is_err_and(|e| e.raw_os_error() == Some(ERROR_FILE_NOT_FOUND))
}

/// Removes `folder` if it is a link to a volume that is gone, and leaves everything else alone. Fails if a link to a
/// volume is still there after that.
pub fn remove(folder: &Path) -> io::Result<()> {
    remove_within(folder, VOLUME_GOES_WITHIN)
}

fn remove_within(folder: &Path, wait: Duration) -> io::Result<()> {
    let deadline = Instant::now() + wait;
    let Some(device) = mounted_volume(folder) else {
        return Ok(());
    };
    while !is_gone(&device) {
        if Instant::now() >= deadline {
            return Err(folder_error(
                folder,
                &"is still a link to a volume that Windows has",
                io::ErrorKind::InvalidInput,
            ));
        }
        thread::sleep(LOOK_AGAIN);
    }
    // The wait was long enough for the folder to become another volume's.
    if mounted_volume(folder).as_ref() != Some(&device) {
        return Err(folder_error(
            folder,
            &"changed while its old link was looked at",
            io::ErrorKind::InvalidInput,
        ));
    }
    fs::remove_dir(folder).map_err(|e| {
        folder_error(
            folder,
            &format!("is a link to a volume that is gone, and cannot be removed: {e}"),
            e.kind(),
        )
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::windows::mount::ensure_empty_folder;
    use std::process::Command;

    const NO_WAIT: Duration = Duration::ZERO;
    /// No volume has it.
    const GONE: &str = r"\\?\Volume{00000000-dead-4000-8000-00000000dead}\";

    struct TempDir(PathBuf);

    impl TempDir {
        fn new(name: &str) -> Self {
            let path = std::env::temp_dir().join(format!(
                "vvault-test-{}-dead-mount-{name}",
                std::process::id()
            ));
            let _ = fs::remove_dir_all(&path);
            fs::create_dir_all(&path).unwrap();
            Self(path)
        }
    }

    impl Drop for TempDir {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    /// A junction, which is what a mount point is too.
    fn junction(dir: &TempDir, target: &str) -> PathBuf {
        let script = dir.0.join("make-junction.ps1");
        fs::write(&script, include_str!("make-junction.test.ps1")).unwrap();
        let link = dir.0.join("link");
        let made = Command::new("powershell")
            .args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File"])
            .args([&script, &link])
            .arg(target)
            .output()
            .unwrap();
        assert!(made.status.success(), "no junction: {made:?}");
        assert!(is_link(&link));
        link
    }

    fn is_link(path: &Path) -> bool {
        fs::symlink_metadata(path).is_ok_and(|meta| meta.is_symlink())
    }

    #[test]
    fn a_link_to_a_volume_that_is_gone_makes_way_for_the_vault() {
        let dir = TempDir::new("gone");
        let link = junction(&dir, GONE);
        assert!(is_volume_link(&link));
        ensure_empty_folder(&link).unwrap_err();
        remove_within(&link, NO_WAIT).unwrap();
        assert!(!is_link(&link) && !link.exists());
        ensure_empty_folder(&link).unwrap();
    }

    #[test]
    fn a_link_to_a_volume_that_exists_stays() {
        let system = std::env::var("SystemDrive").unwrap();
        let out = Command::new("mountvol")
            .args([&format!("{system}\\"), "/L"])
            .output()
            .unwrap();
        let volume = String::from_utf8(out.stdout).unwrap();
        let dir = TempDir::new("live");
        let link = junction(&dir, volume.trim());
        assert!(is_volume_link(&link));
        let error = remove_within(&link, NO_WAIT).unwrap_err().to_string();
        assert!(error.contains("still a link to a volume"), "{error}");
        assert!(is_link(&link));
        // Not left to the clean-up, which must not meet the system's volume.
        fs::remove_dir(&link).unwrap();
    }

    #[test]
    fn other_links_and_folders_stay() {
        let below = format!("{GONE}folder");
        let targets = [r"C:\vvault-test-no-such-folder", &below];
        for (at, target) in targets.into_iter().enumerate() {
            let dir = TempDir::new(&format!("junction-{at}"));
            let link = junction(&dir, target);
            assert!(!is_volume_link(&link), "{target}");
            remove_within(&link, NO_WAIT).unwrap();
            assert!(is_link(&link), "{target}");
            ensure_empty_folder(&link).unwrap_err();
        }
        let dir = TempDir::new("folder");
        remove_within(&dir.0, NO_WAIT).unwrap();
        assert!(dir.0.is_dir());
        remove_within(&dir.0.join("missing"), NO_WAIT).unwrap();
    }

    #[test]
    fn a_symbolic_link_to_a_volume_that_is_gone_stays() {
        let dir = TempDir::new("symlink");
        // Needs an administrator or developer mode. CI has the right, so there it has to work.
        let link = dir.0.join("link");
        let made = std::os::windows::fs::symlink_dir(GONE, &link);
        if made.is_err() && std::env::var_os("CI").is_none() {
            eprintln!("not tested: no right to make symbolic links");
            return;
        }
        made.unwrap();
        assert!(!is_volume_link(&link));
        remove_within(&link, NO_WAIT).unwrap();
        assert!(is_link(&link));
    }

    #[test]
    fn only_the_top_of_a_volume_is_one() {
        let device = GONE.trim_end_matches('\\');
        for target in [GONE, device] {
            assert_eq!(volume_device(Path::new(target)), Some(device.into()));
        }
        for target in [
            r"\\?\Volume{00000000-dead-4000-8000-00000000dead}\folder",
            r"\\?\Volume{00000000-dead-4000-8000-00000000dead}\\",
            r"\\?\Volume{00000000-dead-4000-8000-00000000dead",
            r"\\?\Volume{00000000xdead-4000-8000-00000000dead}\",
            r"\\?\Volume{}\",
            r"C:\Volume{00000000-dead-4000-8000-00000000dead}\",
            r"C:\",
            "",
        ] {
            assert_eq!(volume_device(Path::new(target)), None, "{target}");
        }
    }
}
