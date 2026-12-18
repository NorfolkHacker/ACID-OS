//! The settings Config keeps between runs: volume, wallpaper and font size,
//! saved by the platform as a few `key = value` lines. Dev mode is left out
//! on purpose: it is off at every start.

use alloc::format;
use alloc::string::String;

/// What a settings file says. A missing or unreadable line leaves its
/// setting at the kernel's default.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct Settings {
    pub volume: Option<i32>,
    pub wallpaper: Option<bool>,
    pub font_scale: Option<i32>,
}

impl Settings {
    /// Reads `key = value` lines. Unknown keys, bad values and anything
    /// else are skipped, so an old or hand-edited file still loads.
    pub fn parse(text: &str) -> Settings {
        let mut s = Settings::default();
        for line in text.lines() {
            let Some((key, value)) = line.split_once('=') else { continue };
            let value = value.trim();
            match key.trim() {
                "volume" => {
                    s.volume = value.parse::<i32>().ok().filter(|v| (0..=100).contains(v));
                }
                "wallpaper" => {
                    s.wallpaper = match value {
                        "on" => Some(true),
                        "off" => Some(false),
                        _ => None,
                    };
                }
                "font" => {
                    s.font_scale = match value {
                        "normal" => Some(1),
                        "large" => Some(2),
                        _ => None,
                    };
                }
                _ => {}
            }
        }
        s
    }

    /// The file's text for these values.
    pub fn format(volume: i32, wallpaper: bool, font_scale: i32) -> String {
        format!(
            "# Acid OS settings, written by Config.\nvolume = {}\nwallpaper = {}\nfont = {}\n",
            volume.clamp(0, 100),
            if wallpaper { "on" } else { "off" },
            if font_scale >= 2 { "large" } else { "normal" },
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_is_written_reads_back() {
        let text = Settings::format(70, false, 2);
        assert_eq!(text, "# Acid OS settings, written by Config.\nvolume = 70\nwallpaper = off\nfont = large\n");
        assert_eq!(Settings::parse(&text), Settings { volume: Some(70), wallpaper: Some(false), font_scale: Some(2) });
        assert_eq!(Settings::parse(&Settings::format(0, true, 1)), Settings { volume: Some(0), wallpaper: Some(true), font_scale: Some(1) });
    }

    #[test]
    fn a_damaged_file_keeps_only_what_it_can_read() {
        let s = Settings::parse("volume=150\n wallpaper = maybe\nfont=large\nnonsense\ncolour = red\n");
        assert_eq!(s, Settings { volume: None, wallpaper: None, font_scale: Some(2) });
        assert_eq!(Settings::parse(""), Settings::default());
        assert_eq!(Settings::parse("volume = 40\r\nwallpaper = off\r\n").wallpaper, Some(false), "Windows line ends");
    }
}
