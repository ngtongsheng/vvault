//! What the owner has to know about the last time a vault was closed. The process that served it leaves the note, as
//! nobody may be waiting then, and the next `off` or `on` of that vault says it once.

use std::fs;
use std::io;
use std::path::{Path, PathBuf};

/// Next to the run folders. Without a dot, so it is not taken for one.
fn path(folder: &Path, vault: &str) -> PathBuf {
    folder.join(format!("note-{vault}"))
}

pub fn leave(folder: &Path, vault: &str, note: &str) -> io::Result<()> {
    fs::write(path(folder, vault), note)
}

/// Only if there is no note yet.
pub fn leave_first(folder: &Path, vault: &str, note: &str) -> io::Result<()> {
    match path(folder, vault).try_exists()? {
        true => Ok(()),
        false => leave(folder, vault, note),
    }
}

/// The note, which is gone then.
pub fn take(folder: &Path, vault: &str) -> io::Result<Option<String>> {
    let path = path(folder, vault);
    match fs::read_to_string(&path) {
        Ok(note) => fs::remove_file(&path).map(|()| Some(note)),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_note_is_said_once_and_for_its_vault_only() {
        let dir = std::env::temp_dir().join(format!("vvault-note-{}", std::process::id()));
        fs::create_dir(&dir).unwrap();
        leave(&dir, "a", "look at this").unwrap();
        assert_eq!(take(&dir, "b").unwrap(), None);
        assert_eq!(take(&dir, "a").unwrap().as_deref(), Some("look at this"));
        assert_eq!(take(&dir, "a").unwrap(), None);
        leave_first(&dir, "a", "first").unwrap();
        leave_first(&dir, "a", "second").unwrap();
        assert_eq!(take(&dir, "a").unwrap().as_deref(), Some("first"));
        fs::remove_dir_all(&dir).unwrap();
    }
}
