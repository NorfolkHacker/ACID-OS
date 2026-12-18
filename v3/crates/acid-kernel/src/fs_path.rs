//! Path guard for the Lua fs calls, reads and writes alike. Apps may only
//! use paths under the two roots, with no `..` or `.` segments, empty
//! segments, absolute paths, NULs or backslashes. Windows adds its own
//! traps, refused on every system so a path means the same everywhere: a
//! `:` (a drive letter mid-path, `C:/...` or `C:x`, replaces everything
//! before it when joined; `x:y` names a hidden data stream), device names
//! such as `CON` or `COM1`, and names ending in `.` or a space, which Windows
//! silently trims.

/// The only directory trees apps may touch.
pub use acid_platform::FS_ROOTS;

pub fn fs_path_is_allowed(path: &str) -> bool {
    if path.is_empty() || path.starts_with('/') || path.contains('\0') || path.contains('\\') {
        return false;
    }
    if path.contains(':') {
        return false;
    }
    if path.split('/').any(|seg| seg.is_empty() || seg == ".." || seg == "." || seg.ends_with(['.', ' ']) || is_device_name(seg)) {
        return false;
    }
    FS_ROOTS.iter().any(|r| {
        path == *r || path.strip_prefix(r).is_some_and(|rest| rest.starts_with('/'))
    })
}

/// Windows treats these as devices whatever their extension (`con.txt` too).
fn is_device_name(seg: &str) -> bool {
    let stem = seg.split('.').next().unwrap_or(seg).trim_end();
    let numbered = |prefix: &str| {
        stem.len() == 4
            && stem[..3].eq_ignore_ascii_case(prefix)
            && stem.as_bytes()[3].is_ascii_digit()
    };
    ["CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$"].iter().any(|d| stem.eq_ignore_ascii_case(d))
        || (stem.is_char_boundary(3) && (numbered("COM") || numbered("LPT")))
}

#[cfg(test)]
mod tests {
    use super::fs_path_is_allowed;

    #[test]
    fn both_roots_and_paths_under_them_are_allowed() {
        for ok in ["v3/apps", "v3/apps/desktop.lua", "v3/apps/lib/acid_app.lua", "v3/fsroot", "v3/fsroot/Help/about.txt"] {
            assert!(fs_path_is_allowed(ok), "{ok:?} should be allowed");
        }
    }

    #[test]
    fn names_that_only_look_like_devices_are_allowed() {
        for ok in ["v3/fsroot/Home/console.txt", "v3/fsroot/Home/com10", "v3/fsroot/Home/comx", "v3/fsroot/Home/a.b.c", "v3/fsroot/Home/nulls"] {
            assert!(fs_path_is_allowed(ok), "{ok:?} should be allowed");
        }
    }

    #[test]
    fn everything_else_is_rejected() {
        for bad in [
            "", "/v3/apps", "v3/apps/../crates/x", "..", "v3/apps//x", "v3/apps/", "v3/appsx",
            "v3/fsroot2/x", "v3", "v3/crates/acid-os", "v3/apps/a\0b", "v3\\apps", "./v3/apps",
            "v3/apps/./x.lua", "v3/fsroot/Source/.",
            "v3/fsroot/Home/C:/Users/x/secret", "v3/fsroot/Home/C:x", "v3/apps/D:evil.lua", "v3/apps/x.lua:stream",
            "v3/fsroot/Home/CON", "v3/fsroot/Home/con.txt", "v3/fsroot/Home/COM1", "v3/fsroot/Home/lpt9.lua",
            "v3/fsroot/Home/nul", "v3/fsroot/Home/CONOUT$", "v3/fsroot/Home/x.", "v3/fsroot/Home/x ", "v3/apps/lib. /x",
        ] {
            assert!(!fs_path_is_allowed(bad), "{bad:?} should be rejected");
        }
    }
}
