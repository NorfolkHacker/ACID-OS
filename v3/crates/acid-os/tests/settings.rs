//! Config's settings survive a restart: boot applies what the platform kept,
//! before the desktop or any app opens.

use acid_kernel::layout::Screen;
use acid_os::boot_with;
use acid_testkit::FakePlatform;

#[test]
fn boot_applies_the_saved_settings_before_anything_opens() {
    let p = FakePlatform::new(FakePlatform::repo_root());
    p.set_saved_settings(Some("volume = 30\nwallpaper = off\nfont = large\n"));
    let k = boot_with(p.clone(), Screen::DEFAULT);
    assert_eq!((k.master_volume(), k.wallpaper_enabled(), k.font_scale()), (30, false, 2));
    let fm = acid_os::spawn_from_manifest(&k, "file_manager").expect("file manager opens");
    let size = k.with_state(|st| st.windows.by_task(fm).map(|w| (w.w, w.h)));
    assert_eq!(size, Some((440, 304)), "an app opened after boot is already Large");
}

#[test]
fn with_nothing_saved_boot_keeps_the_defaults() {
    let p = FakePlatform::new(FakePlatform::repo_root());
    let k = boot_with(p.clone(), Screen::DEFAULT);
    assert_eq!((k.master_volume(), k.wallpaper_enabled(), k.font_scale()), (100, true, 1));
    assert_eq!(p.saved_settings(), None, "booting alone writes nothing");
}
