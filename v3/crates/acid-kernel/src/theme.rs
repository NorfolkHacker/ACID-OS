//! The system palette.

pub const THEME_BG: u32 = 0x050607;
pub const THEME_HARD: u32 = 0x00FF66;
pub const THEME_PANEL: u32 = 0x0B1712;
pub const THEME_TEXT: u32 = 0xD4E6DB;
pub const THEME_MUTED: u32 = 0x9DAAA3;
pub const THEME_VIOLET: u32 = 0xB026FF;
/// The border the compositor draws on every cart window, where a built-in
/// window's own border is THEME_HARD green. A cart can't paint over it, so
/// it can't pass itself off as a system window.
pub const THEME_CART: u32 = 0xC8902A;
/// The overlay's transparent colour.
pub const ACID_OVERLAY_KEY: u32 = 0xFF00FF;
