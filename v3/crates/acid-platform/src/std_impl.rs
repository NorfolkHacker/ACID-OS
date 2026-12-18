//! The std-backed pieces shared by every hosted Platform (acid-hosted and
//! acid-testkit), so neither has its own copy.

use alloc::{string::String, string::ToString, vec::Vec};
use std::path::PathBuf;
use std::sync::{Condvar, Mutex};
use std::time::Duration;

pub mod carts;
pub mod sysinfo;
pub mod userdata;

use crate::{Fs, FsError, Signal, SpawnError, TaskFn};

#[derive(Default)]
pub struct StdSignal {
    flag: Mutex<bool>,
    cv: Condvar,
}

impl StdSignal {
    pub fn new() -> Self {
        Self::default()
    }
}

impl Signal for StdSignal {
    fn notify(&self) {
        *self.flag.lock().unwrap() = true;
        self.cv.notify_one();
    }

    fn wait_timeout(&self, ms: u32) -> bool {
        let guard = self.flag.lock().unwrap();
        let (mut guard, _) = self
            .cv
            .wait_timeout_while(guard, Duration::from_millis(ms as u64), |set| !*set)
            .unwrap();
        let was_set = *guard;
        *guard = false;
        was_set
    }
}

/// Files under `root`, addressed by repo-relative paths.
///
/// With a user directory (see `userdata`), the user's own files live there
/// instead of in the repository, so upgrading the OS never touches them:
/// `v3/fsroot/Home` and `v3/fsroot/Tmp` are its `Home` and `Tmp`, and the
/// top level of `v3/apps` also shows its `apps` (installed carts), which
/// win over a repository file of the same name. A new file at the top of
/// `v3/apps` goes there too.
pub struct StdFs {
    root: PathBuf,
    user: Option<PathBuf>,
}

/// fsroot folders that live wholly in the user directory.
const USER_MOUNTS: [(&str, &str); 2] = [("v3/fsroot/Home", userdata::HOME), ("v3/fsroot/Tmp", userdata::TMP)];

/// The largest file `read` returns.
const READ_MAX_BYTES: u64 = 32 << 20;

/// The fsroot folder that is a symlink to `v3/apps` in the repository.
const SOURCE_LINK: &str = "v3/fsroot/Source";

fn exists(p: &std::path::Path) -> bool {
    std::fs::symlink_metadata(p).is_ok()
}

impl StdFs {
    pub fn new(root: impl Into<PathBuf>) -> Self {
        Self { root: root.into(), user: None }
    }

    /// Keeps the user's files in `user` (made ready by `userdata::prepare`).
    pub fn with_user_dir(root: impl Into<PathBuf>, user: impl Into<PathBuf>) -> Self {
        Self { root: root.into(), user: Some(user.into()) }
    }

    /// The saved settings, when there's a user directory and they were saved.
    pub fn load_settings(&self) -> Option<String> {
        std::fs::read_to_string(self.user.as_ref()?.join(userdata::SETTINGS)).ok()
    }

    /// Saves the settings in the user directory: written beside it first,
    /// then renamed over it, so a crash never leaves half a file. A failure
    /// is reported and otherwise ignored; the settings still apply this run.
    pub fn save_settings(&self, text: &str) {
        let Some(user) = &self.user else { return };
        let path = user.join(userdata::SETTINGS);
        let tmp = user.join(".settings.txt.new");
        if let Err(e) = std::fs::write(&tmp, text).and_then(|()| std::fs::rename(&tmp, &path)) {
            let _ = std::fs::remove_file(&tmp);
            std::eprintln!("Acid OS v3: could not save settings to {}: {e}", path.display());
        }
    }

    /// Where `path` is on the host disk.
    fn full(&self, path: &str) -> PathBuf {
        // Git checks a symlink out as a small text file where symlinks
        // aren't available (Windows by default). Source then still means
        // v3/apps, as the link would.
        if let Some(rest) = path.strip_prefix(SOURCE_LINK)
            && (rest.is_empty() || rest.starts_with('/'))
            && !self.root.join(SOURCE_LINK).is_dir()
        {
            return self.full(&alloc::format!("v3/apps{rest}"));
        }
        let Some(user) = &self.user else { return self.root.join(path) };
        for (prefix, sub) in USER_MOUNTS {
            if path == prefix {
                return user.join(sub);
            }
            if let Some(rest) = path.strip_prefix(prefix).and_then(|r| r.strip_prefix('/')) {
                return user.join(sub).join(rest);
            }
        }
        if let Some(name) = path.strip_prefix("v3/apps/")
            && !name.is_empty()
            && !name.contains('/')
            && name != "."
            && name != ".."
        {
            let mine = user.join(userdata::APPS).join(name);
            if exists(&mine) || !exists(&self.root.join(path)) {
                return mine;
            }
        }
        self.root.join(path)
    }

    /// Every host directory that holds part of `dir`.
    fn homes_of(&self, dir: &str) -> Vec<PathBuf> {
        let mut v = alloc::vec![self.full(dir)];
        if let Some(user) = &self.user {
            match dir {
                "v3/apps" => v.push(user.join(userdata::APPS)),
                "v3/fsroot" => v.extend([user.join(userdata::HOME), user.join(userdata::TMP)]),
                _ => {}
            }
        }
        v
    }

    /// The real places the roots are, every spelling resolved.
    fn real_roots(&self) -> Vec<PathBuf> {
        crate::FS_ROOTS.iter().flat_map(|r| self.homes_of(r)).filter_map(|p| std::fs::canonicalize(p).ok()).collect()
    }

    /// Where `path` really lives: the path itself when it exists (symlinks
    /// resolved), otherwise its parent directory resolved plus the final name.
    fn real_location(&self, path: &str) -> Option<PathBuf> {
        let full = self.full(path);
        if let Ok(p) = std::fs::canonicalize(&full) {
            return Some(p);
        }
        // A dangling symlink exists; writing through it would create its target.
        if std::fs::symlink_metadata(&full).is_ok() {
            return None;
        }
        let parent = std::fs::canonicalize(full.parent()?).ok()?;
        Some(parent.join(full.file_name()?))
    }

    /// Spec §13.2: a write, rename or delete must really land inside one of
    /// the two roots, wherever a symlink on the way points.
    fn may_change(&self, path: &str) -> Result<(), FsError> {
        let real = self.real_location(path).ok_or_else(|| FsError::Other("bad path".into()))?;
        let inside = self.real_roots().iter().any(|root| real.starts_with(root));
        if inside { Ok(()) } else { Err(FsError::Other("bad path".into())) }
    }

    /// Where a read, list or size really goes: `full` with every symlink
    /// resolved, refused unless it is inside one of the roots or the
    /// repository. Without this a link in Home (unzip restores them) would
    /// let a cart read any file the user can.
    fn may_see(&self, full: &std::path::Path) -> Result<PathBuf, FsError> {
        let real = std::fs::canonicalize(full).map_err(map_io)?;
        let repo = std::fs::canonicalize(&self.root).ok();
        let inside = self.real_roots().iter().chain(repo.iter()).any(|root| real.starts_with(root));
        if inside { Ok(real) } else { Err(FsError::Other("bad path".into())) }
    }
}

/// A second line of defence under the kernel's path guard: a path is used
/// only if it stays relative and every part is a plain name. On Windows a
/// drive letter mid-path (`C:/x`, `C:x`) would otherwise replace the root
/// it is joined to.
fn plain(path: &str) -> Result<(), FsError> {
    let ok = !path.is_empty()
        && !path.contains([':', '\\', '\0'])
        && !path.split('/').any(str::is_empty)
        && std::path::Path::new(path).components().all(|c| matches!(c, std::path::Component::Normal(_)));
    if ok { Ok(()) } else { Err(FsError::Other("bad path".into())) }
}

pub(crate) fn map_io(e: std::io::Error) -> FsError {
    if e.kind() == std::io::ErrorKind::NotFound {
        FsError::NotFound
    } else {
        FsError::Other(e.to_string())
    }
}

impl Fs for StdFs {
    fn is_installed(&self, path: &str) -> bool {
        let Some(user) = &self.user else { return false };
        plain(path).is_ok() && path.starts_with("v3/apps/") && self.full(path).starts_with(user.join(userdata::APPS))
    }

    fn resolves_into(&self, path: &str, dir: &str) -> bool {
        if plain(path).is_err() {
            return false;
        }
        let Some(real) = self.real_location(path) else { return false };
        self.homes_of(dir).iter().filter_map(|d| std::fs::canonicalize(d).ok()).any(|target| real.starts_with(&target))
    }

    fn read(&self, path: &str) -> Result<Vec<u8>, FsError> {
        plain(path)?;
        let full = self.may_see(&self.full(path))?;
        let meta = std::fs::metadata(&full).map_err(map_io)?;
        // Only plain files: opening a FIFO or a device could block the app's
        // thread inside the host call, where no watchdog can stop it.
        if !meta.is_file() {
            return Err(FsError::Other(if meta.is_dir() { "is a directory" } else { "not a file" }.into()));
        }
        // A huge file would otherwise be read whole and could exhaust memory.
        if meta.len() > READ_MAX_BYTES {
            return Err(FsError::Other("too big".into()));
        }
        let mut data = Vec::new();
        std::io::Read::read_to_end(&mut std::io::Read::take(std::fs::File::open(&full).map_err(map_io)?, READ_MAX_BYTES + 1), &mut data).map_err(map_io)?;
        if data.len() as u64 > READ_MAX_BYTES {
            return Err(FsError::Other("too big".into()));
        }
        Ok(data)
    }

    fn list(&self, dir: &str) -> Result<Vec<String>, FsError> {
        plain(dir)?;
        let mut names: Vec<String> = Vec::new();
        let homes = self.homes_of(dir);
        // The first is the folder itself; the others only add to it.
        names.extend(std::fs::read_dir(self.may_see(&homes[0])?).map_err(map_io)?.filter_map(|e| e.ok()).map(|e| e.file_name().to_string_lossy().into_owned()));
        if dir == "v3/apps" {
            for extra in &homes[1..] {
                if let Ok(rd) = self.may_see(extra).and_then(|p| std::fs::read_dir(p).map_err(map_io)) {
                    names.extend(rd.filter_map(|e| e.ok()).map(|e| e.file_name().to_string_lossy().into_owned()));
                }
            }
        }
        names.sort();
        names.dedup();
        Ok(names)
    }

    fn size(&self, path: &str) -> Result<u64, FsError> {
        plain(path)?;
        std::fs::metadata(self.may_see(&self.full(path))?).map(|m| m.len()).map_err(map_io)
    }

    /// Atomic: the data goes to a temporary file beside the target, which
    /// then replaces it. A failed write (a full disk, say) leaves the old
    /// file whole, never empty or cut short.
    fn write(&self, path: &str, data: &[u8]) -> Result<(), FsError> {
        plain(path)?;
        self.may_change(path)?;
        let full = self.full(path);
        let name = full.file_name().ok_or_else(|| FsError::Other("bad path".into()))?;
        let mut tmp_name = std::ffi::OsString::from(".");
        tmp_name.push(name);
        tmp_name.push(".acid-tmp");
        let tmp = full.with_file_name(tmp_name);
        let written = std::fs::write(&tmp, data).and_then(|()| std::fs::rename(&tmp, &full));
        if written.is_err() {
            let _ = std::fs::remove_file(&tmp);
        }
        written.map_err(map_io)
    }

    fn rename(&self, from: &str, to: &str) -> Result<(), FsError> {
        let bad = || FsError::Other("bad path".into());
        plain(from)?;
        plain(to)?;
        if crate::FS_ROOTS.contains(&from) || crate::FS_ROOTS.contains(&to) {
            return Err(bad());
        }
        self.may_change(from)?;
        self.may_change(to)?;
        // The check resolved a link's target but rename moves (or replaces)
        // the link itself, on either side.
        for p in [from, to] {
            if std::fs::symlink_metadata(self.full(p)).is_ok_and(|m| m.file_type().is_symlink()) {
                return Err(bad());
            }
        }
        // A root under another spelling (a link to it, say) is still a root.
        let roots = self.real_roots();
        for p in [from, to] {
            if self.real_location(p).is_some_and(|real| roots.contains(&real)) {
                return Err(bad());
            }
        }
        let (src, dst) = (self.full(from), self.full(to));
        match std::fs::rename(&src, &dst) {
            // Home and the repository can be on different disks: a file
            // moves by copy and delete instead.
            Err(e) if e.kind() == std::io::ErrorKind::CrossesDevices && std::fs::metadata(&src).is_ok_and(|m| m.is_file()) => {
                std::fs::copy(&src, &dst).map_err(map_io)?;
                std::fs::remove_file(&src).map_err(map_io)
            }
            r => r.map_err(map_io),
        }
    }

    fn delete(&self, path: &str) -> Result<(), FsError> {
        plain(path)?;
        self.may_change(path)?;
        let full = self.full(path);
        if std::fs::metadata(&full).map_err(map_io)?.is_dir() {
            return Err(FsError::Other("is a directory".into()));
        }
        std::fs::remove_file(&full).map_err(map_io)
    }
}

pub fn std_spawn(name: &str, f: TaskFn) -> Result<(), SpawnError> {
    // A thread name may not hold a NUL; std panics on one.
    std::thread::Builder::new()
        .name(name.replace('\0', "?"))
        .spawn(f)
        .map(|_| ())
        .map_err(|_| SpawnError)
}

#[cfg(test)]
mod fs_tests {
    use super::*;

    #[test]
    fn settings_are_kept_in_the_user_directory_only() {
        let dir = std::env::temp_dir().join(format!("acid-fs-settings-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let user = dir.join("user");
        std::fs::create_dir_all(&user).unwrap();
        let fs = StdFs::with_user_dir(&dir, &user);
        assert_eq!(fs.load_settings(), None, "nothing saved yet");
        fs.save_settings("volume = 40\n");
        fs.save_settings("volume = 60\n");
        assert_eq!(fs.load_settings().as_deref(), Some("volume = 60\n"), "the last save wins");
        let names: Vec<String> = std::fs::read_dir(&user).unwrap().map(|e| e.unwrap().file_name().to_string_lossy().into_owned()).collect();
        assert_eq!(names, ["settings.txt"], "no temporary file left behind");
        let no_user = StdFs::new(&dir);
        no_user.save_settings("volume = 1\n");
        assert_eq!(no_user.load_settings(), None, "without a user directory nothing is kept");
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn std_fs_size_is_the_file_length() {
        let dir = std::env::temp_dir().join(format!("acid-fs-size-{}", std::process::id()));
        std::fs::create_dir_all(dir.join("v3/fsroot")).unwrap();
        std::fs::write(dir.join("v3/fsroot/f.txt"), b"hello").unwrap();
        let fs = StdFs::new(&dir);
        assert_eq!(fs.size("v3/fsroot/f.txt"), Ok(5));
        assert_eq!(fs.size("v3/fsroot/missing.txt"), Err(FsError::NotFound));
        std::fs::remove_dir_all(&dir).unwrap();
    }

    #[cfg(unix)]
    fn os_tree(tag: &str) -> std::path::PathBuf {
        let root = std::env::temp_dir().join(format!("acid-fs-{tag}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(root.join("v3/apps")).unwrap();
        std::fs::create_dir_all(root.join("v3/fsroot/Home")).unwrap();
        std::fs::create_dir_all(root.join("outside")).unwrap();
        std::os::unix::fs::symlink("../apps", root.join("v3/fsroot/Source")).unwrap();
        std::os::unix::fs::symlink(root.join("outside"), root.join("v3/fsroot/Out")).unwrap();
        root
    }

    #[cfg(unix)]
    #[test]
    fn writes_follow_links_into_the_roots_and_refuse_links_out() {
        let root = os_tree("links");
        let fs = StdFs::new(&root);
        assert_eq!(fs.write("v3/fsroot/Home/new.txt", b"hi"), Ok(()), "a new file in a real directory");
        assert_eq!(std::fs::read(root.join("v3/fsroot/Home/new.txt")).unwrap(), b"hi");
        assert_eq!(fs.write("v3/fsroot/Source/x.lua", b"-- x"), Ok(()), "through the Source link into the apps root");
        assert!(root.join("v3/apps/x.lua").exists());
        let bad = Err(FsError::Other("bad path".into()));
        assert_eq!(fs.write("v3/fsroot/Out/evil.txt", b"x"), bad, "a link out of the roots is refused");
        assert!(!root.join("outside/evil.txt").exists());
        std::fs::write(root.join("outside/keep.txt"), b"k").unwrap();
        assert_eq!(fs.rename("v3/fsroot/Home/new.txt", "v3/fsroot/Out/moved.txt"), bad, "rename out is refused");
        assert_eq!(fs.delete("v3/fsroot/Out/keep.txt"), bad, "delete through a link out is refused");
        assert!(root.join("outside/keep.txt").exists());
        std::fs::remove_dir_all(&root).unwrap();
    }

    #[cfg(unix)]
    #[test]
    fn reads_follow_links_into_the_roots_and_refuse_links_out() {
        let root = os_tree("readlinks");
        let fs = StdFs::new(&root);
        std::fs::write(root.join("v3/apps/a.lua"), b"x").unwrap();
        let away = std::env::temp_dir().join(format!("acid-fs-away-{}", std::process::id()));
        std::fs::create_dir_all(&away).unwrap();
        std::fs::write(away.join("secret.txt"), b"s").unwrap();
        std::os::unix::fs::symlink(away.join("secret.txt"), root.join("v3/fsroot/Home/notes.txt")).unwrap();
        std::os::unix::fs::symlink(&away, root.join("v3/fsroot/Away")).unwrap();
        assert_eq!(fs.read("v3/fsroot/Source/a.lua"), Ok(b"x".to_vec()), "through the Source link into the apps root");
        let bad = Err(FsError::Other("bad path".into()));
        assert_eq!(fs.read("v3/fsroot/Home/notes.txt"), bad, "a file link out");
        assert_eq!(fs.size("v3/fsroot/Home/notes.txt").err(), bad.clone().err());
        assert_eq!(fs.read("v3/fsroot/Away/secret.txt"), bad, "a folder link out");
        assert_eq!(fs.list("v3/fsroot/Away").err(), bad.clone().err());
        assert_eq!(fs.list("v3/fsroot/Source"), Ok(vec!["a.lua".to_string()]));
        std::fs::remove_dir_all(&root).unwrap();
        std::fs::remove_dir_all(&away).unwrap();
    }

    #[cfg(unix)]
    #[test]
    fn a_fifo_is_refused_not_opened() {
        let root = os_tree("fifo");
        let fs = StdFs::new(&root);
        let fifo = root.join("v3/fsroot/Home/pipe.trk");
        assert!(std::process::Command::new("mkfifo").arg(&fifo).status().unwrap().success());
        assert_eq!(fs.read("v3/fsroot/Home/pipe.trk"), Err(FsError::Other("not a file".into())), "and does not block");
        std::fs::remove_dir_all(&root).unwrap();
    }

    #[cfg(unix)]
    #[test]
    fn resolves_into_follows_links() {
        let root = os_tree("resolves");
        let fs = StdFs::new(&root);
        std::fs::write(root.join("v3/apps/a.lua"), b"x").unwrap();
        assert!(fs.resolves_into("v3/fsroot/Source/a.lua", "v3/apps"), "a file through a link");
        assert!(fs.resolves_into("v3/fsroot/Source/new.lua", "v3/apps"), "a file not there yet");
        assert!(fs.resolves_into("v3/apps/a.lua", "v3/apps"));
        assert!(!fs.resolves_into("v3/fsroot/Home/a.lua", "v3/apps"), "outside it");
        assert!(!fs.resolves_into("v3/fsroot/Out/a.lua", "v3/apps"), "a link elsewhere");
        std::fs::remove_dir_all(&root).unwrap();
    }

    #[cfg(unix)]
    #[test]
    fn dangling_links_roots_and_links_are_refused() {
        let root = os_tree("fix1");
        let fs = StdFs::new(&root);
        let bad = Err(FsError::Other("bad path".into()));
        std::os::unix::fs::symlink(root.join("outside/new.txt"), root.join("v3/fsroot/Home/dl")).unwrap();
        assert_eq!(fs.write("v3/fsroot/Home/dl", b"x"), bad, "dangling link out");
        assert!(!root.join("outside/new.txt").exists());
        assert_eq!(fs.rename("v3/apps", "v3/fsroot/Home/x"), bad, "a root cannot be moved");
        assert_eq!(fs.rename("v3/fsroot", "v3/fsroot/Home/y"), bad);
        assert_eq!(fs.rename("v3/fsroot/Home", "v3/apps"), bad, "nor replaced");
        assert!(root.join("v3/apps").is_dir() && root.join("v3/fsroot").is_dir());
        assert_eq!(fs.rename("v3/fsroot/Source", "v3/fsroot/Home/app"), bad, "a link is not moved");
        assert!(root.join("v3/fsroot/Source").exists());
        fs.write("v3/fsroot/Home/x", b"x").unwrap();
        assert_eq!(fs.rename("v3/fsroot/Home/x", "v3/fsroot/Source"), bad, "a link is not replaced");
        assert!(std::fs::symlink_metadata(root.join("v3/fsroot/Source")).unwrap().file_type().is_symlink());
        assert!(root.join("v3/fsroot/Home/x").exists(), "the source stays put");
        std::os::unix::fs::symlink(root.join("v3/apps"), root.join("v3/fsroot/Home/appsroot")).unwrap();
        assert_eq!(fs.rename("v3/fsroot/Home/x", "v3/fsroot/Home/appsroot/."), bad, "a root under another spelling");
        assert!(root.join("v3/fsroot/Home/x").exists());
        std::fs::write(root.join("v3/apps/y.lua"), b"y").unwrap();
        std::os::unix::fs::symlink(root.join("v3/apps/y.lua"), root.join("v3/fsroot/Home/ylink")).unwrap();
        assert_eq!(fs.rename("v3/fsroot/Home/x", "v3/fsroot/Home/ylink"), bad, "a link to a file is not replaced");
        assert!(std::fs::symlink_metadata(root.join("v3/fsroot/Home/ylink")).unwrap().file_type().is_symlink());
        std::fs::remove_dir_all(&root).unwrap();
    }

    #[cfg(unix)]
    #[test]
    fn rename_and_delete_inside_the_roots() {
        let root = os_tree("ops");
        let fs = StdFs::new(&root);
        fs.write("v3/fsroot/Home/a.txt", b"a").unwrap();
        assert_eq!(fs.rename("v3/fsroot/Home/a.txt", "v3/fsroot/Home/b.txt"), Ok(()));
        assert_eq!(fs.read("v3/fsroot/Home/b.txt"), Ok(b"a".to_vec()));
        assert_eq!(fs.delete("v3/fsroot/Home/b.txt"), Ok(()));
        assert_eq!(fs.delete("v3/fsroot/Home/b.txt"), Err(FsError::NotFound));
        assert_eq!(fs.delete("v3/fsroot/Home"), Err(FsError::Other("is a directory".into())));
        assert_eq!(fs.write("v3/elsewhere.txt", b"x"), Err(FsError::Other("bad path".into())), "outside both roots");
        std::fs::remove_dir_all(&root).unwrap();
    }

    /// A repository and a user directory, as `userdata::prepare` leaves it.
    #[cfg(unix)]
    fn user_tree(tag: &str) -> (std::path::PathBuf, std::path::PathBuf) {
        let root = os_tree(tag);
        std::fs::write(root.join("v3/fsroot/Home/shipped.txt"), b"repo").unwrap();
        std::fs::create_dir_all(root.join("v3/fsroot/Tmp")).unwrap();
        std::fs::write(root.join("v3/apps/editor.lua"), b"-- editor").unwrap();
        let user = root.join("user");
        userdata::prepare(&root, &user).unwrap();
        (root, user)
    }

    #[cfg(unix)]
    #[test]
    fn home_and_tmp_live_in_the_user_directory() {
        let (root, user) = user_tree("user-home");
        let fs = StdFs::with_user_dir(&root, &user);
        assert_eq!(fs.read("v3/fsroot/Home/shipped.txt"), Ok(b"repo".to_vec()), "the starter file was copied in");
        assert_eq!(fs.write("v3/fsroot/Home/shipped.txt", b"mine"), Ok(()));
        assert_eq!(std::fs::read(user.join("Home/shipped.txt")).unwrap(), b"mine");
        assert_eq!(std::fs::read(root.join("v3/fsroot/Home/shipped.txt")).unwrap(), b"repo", "the repository is untouched");
        assert_eq!(fs.write("v3/fsroot/Tmp/t.txt", b"t"), Ok(()));
        assert!(user.join("Tmp/t.txt").exists() && !root.join("v3/fsroot/Tmp/t.txt").exists());
        assert_eq!(fs.rename("v3/fsroot/Home/shipped.txt", "v3/fsroot/Tmp/moved.txt"), Ok(()));
        assert_eq!(fs.list("v3/fsroot/Tmp"), Ok(alloc::vec!["moved.txt".into(), "t.txt".into()]));
        assert_eq!(fs.delete("v3/fsroot/Tmp/moved.txt"), Ok(()));
        assert!(fs.resolves_into("v3/fsroot/Home/x", "v3/fsroot"));
        assert!(!fs.resolves_into("v3/fsroot/Home/x", "v3/apps"));
        let bad = Err(FsError::Other("bad path".into()));
        assert_eq!(fs.rename("v3/fsroot/Home", "v3/fsroot/Tmp/h"), bad, "Home itself can't move");
        std::os::unix::fs::symlink(root.join("outside"), user.join("Home/out")).unwrap();
        assert_eq!(fs.write("v3/fsroot/Home/out/evil.txt", b"x"), bad, "a link out of Home is refused");
        // A write that fails leaves the old file whole: here the folder
        // can't take the temporary file.
        std::fs::write(user.join("Home/keep.txt"), b"old").unwrap();
        let mut ro = std::fs::metadata(user.join("Home")).unwrap().permissions();
        std::os::unix::fs::PermissionsExt::set_mode(&mut ro, 0o500);
        std::fs::set_permissions(user.join("Home"), ro.clone()).unwrap();
        assert!(fs.write("v3/fsroot/Home/keep.txt", b"new").is_err());
        std::os::unix::fs::PermissionsExt::set_mode(&mut ro, 0o700);
        std::fs::set_permissions(user.join("Home"), ro).unwrap();
        assert_eq!(std::fs::read(user.join("Home/keep.txt")).unwrap(), b"old");
        std::fs::remove_dir_all(&root).unwrap();
    }

    #[cfg(unix)]
    #[test]
    fn new_apps_go_to_the_user_directory_and_list_with_the_os_apps() {
        let (root, user) = user_tree("user-apps");
        let fs = StdFs::with_user_dir(&root, &user);
        assert_eq!(fs.write("v3/apps/mine.lua", b"-- mine"), Ok(()));
        assert!(user.join("apps/mine.lua").exists() && !root.join("v3/apps/mine.lua").exists());
        assert_eq!(fs.read("v3/apps/mine.lua"), Ok(b"-- mine".to_vec()));
        let names = fs.list("v3/apps").unwrap();
        assert!(names.contains(&"mine.lua".into()) && names.contains(&"editor.lua".into()), "{names:?}");
        assert_eq!(fs.write("v3/apps/editor.lua", b"-- edited"), Ok(()), "an OS app is changed where it is");
        assert_eq!(std::fs::read(root.join("v3/apps/editor.lua")).unwrap(), b"-- edited");
        assert!(fs.resolves_into("v3/apps/mine.lua", "v3/apps"), "an installed cart is still under Apps");
        assert!(fs.is_installed("v3/apps/mine.lua"), "an installed cart is never built-in");
        assert!(!fs.is_installed("v3/apps/editor.lua"), "an OS app is not installed");
        assert_eq!(fs.list("v3/apps").unwrap().iter().filter(|n| n.ends_with(".acid-tmp")).count(), 0, "a write leaves no temporary file");
        std::fs::write(user.join("apps/editor.lua"), b"-- shadow").unwrap();
        assert_eq!(fs.read("v3/apps/editor.lua"), Ok(b"-- shadow".to_vec()), "the user's copy wins");
        assert!(fs.is_installed("v3/apps/editor.lua"), "but loses built-in trust");
        assert_eq!(fs.delete("v3/apps/mine.lua"), Ok(()));
        assert!(!user.join("apps/mine.lua").exists());
        std::fs::create_dir_all(root.join("v3/apps/lib")).unwrap();
        assert_eq!(fs.write("v3/apps/lib/x.lua", b"x"), Ok(()));
        assert!(root.join("v3/apps/lib/x.lua").exists(), "below the top level, Apps is only the repository's");
        std::fs::remove_dir_all(&root).unwrap();
    }

    /// A checkout without symlinks (Windows by default) leaves Source as a
    /// text file holding the link's target. It still works as the link.
    #[test]
    fn source_as_a_plain_file_still_means_the_apps_folder() {
        let root = std::env::temp_dir().join(format!("acid-fs-plain-source-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(root.join("v3/apps")).unwrap();
        std::fs::create_dir_all(root.join("v3/fsroot/Home")).unwrap();
        std::fs::write(root.join("v3/fsroot/Source"), b"../apps").unwrap();
        std::fs::write(root.join("v3/apps/a.lua"), b"-- a").unwrap();
        let fs = StdFs::new(&root);
        assert_eq!(fs.read("v3/fsroot/Source/a.lua"), Ok(b"-- a".to_vec()));
        assert_eq!(fs.list("v3/fsroot/Source"), Ok(alloc::vec!["a.lua".to_string()]), "it lists as a folder");
        assert!(fs.resolves_into("v3/fsroot/Source/a.lua", "v3/apps"));
        assert_eq!(fs.write("v3/fsroot/Source/b.lua", b"-- b"), Ok(()));
        assert!(root.join("v3/apps/b.lua").exists());
        let bad = Err(FsError::Other("bad path".into()));
        assert_eq!(fs.rename("v3/fsroot/Source", "v3/fsroot/Home/apps"), bad, "the folder can't be moved");
        assert!(fs.delete("v3/fsroot/Source").is_err(), "or deleted");
        assert!(root.join("v3/fsroot/Source").is_file());
        assert_eq!(fs.read("v3/fsroot/Sourcery"), Err(FsError::NotFound), "only the exact name is redirected");
        std::fs::remove_dir_all(&root).unwrap();
    }

    /// Whatever reaches StdFs, a drive letter or absolute path never escapes
    /// the tree, even with a user directory mounted.
    #[test]
    fn drive_letters_and_absolute_paths_are_refused() {
        let root = std::env::temp_dir().join(format!("acid-fs-drive-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(root.join("repo/v3/apps")).unwrap();
        std::fs::create_dir_all(root.join("user/Home")).unwrap();
        let fs = StdFs::with_user_dir(root.join("repo"), root.join("user"));
        let bad = Some(FsError::Other("bad path".into()));
        let outside = root.join("outside.txt");
        std::fs::write(&outside, b"secret").unwrap();
        let abs = outside.to_string_lossy().replace('\\', "/");
        for p in [
            alloc::format!("v3/fsroot/Home/{abs}"),
            alloc::format!("v3/fsroot/Home/C:{abs}"),
            "v3/fsroot/Home/C:x".to_string(),
            "v3/apps/D:evil.lua".to_string(),
            "v3/fsroot/Home/../../outside.txt".to_string(),
            abs.clone(),
        ] {
            assert_eq!(fs.read(&p).err(), bad, "{p}");
            assert_eq!(fs.size(&p).err(), bad, "{p}");
            assert_eq!(fs.list(&p).err(), bad, "{p}");
            assert_eq!(fs.write(&p, b"x").err(), bad, "{p}");
            assert_eq!(fs.delete(&p).err(), bad, "{p}");
            assert!(!fs.resolves_into(&p, "v3/fsroot"), "{p}");
        }
        assert_eq!(std::fs::read(&outside).unwrap(), b"secret");
        std::fs::remove_dir_all(&root).unwrap();
    }
}
