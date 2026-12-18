-- Headless tests for the shared helpers: AcidText, AcidPalette.scaled and
-- AcidGame's sound effects and text.

group("AcidText")
eq(AcidText.split_lines("a\n\nb\n\n"), { "a", "", "b" }, "blank lines inside are kept, trailing ones dropped")
eq(AcidText.split_lines(""), {}, "an empty text has no lines")
eq(AcidText.trim("  x y \t"), "x y", "trim keeps inner spaces")
eq(AcidText.trim("   "), "", "an all-space string trims to empty")
eq(AcidText.trim("a" .. string.rep(" ", 20000) .. "b"), "a" .. string.rep(" ", 20000) .. "b", "a long inner run is fine")
eq(AcidText.to_i(" -42px"), -42, "to_i reads the leading number")
eq(AcidText.to_i("x"), 0, "and 0 when there is none")
FS["m.app.toml"] = "# comment\nname = Thing\n  w=200 \nbad line\nh = 100\n"
eq(AcidText.read_manifest("m.app.toml"), { name = "Thing", w = "200", h = "100" }, "read_manifest skips comments and bad lines")
eq(AcidText.read_manifest("missing.app.toml"), nil, "and is nil for a missing file")

group("AcidPalette.scaled")
eq(AcidPalette.scaled(0xFF8040, 50), 0x7F4020, "each channel is scaled")
eq(AcidPalette.scaled(0xFF8040, 0), 0, "0 percent is black")

group("AcidGame sound effects")
local G = AcidGame:extend("TestGame")
G.SFX = { hit = { voice = 2, notes = { 40, 44, 47, 52 }, count = 4, rate = 30, volume = 90, ticks = 2 } }
local g = G:new()
NOTES = {}
g:play_sfx("hit")
eq(NOTES[1], { "play", 2, 40, 90 }, "play_sfx plays the first note")
eq(NOTES[2], { "arp", 2, 40, 44, 47, 52, 4, 30 }, "and starts the arpeggio")
g:tick_sfx()
g:play_sfx("hit")
NOTES = {}
g:tick_sfx()
eq(#NOTES, 0, "a retrigger replaces the old gate, so the old note-off can't cut it short")
g:tick_sfx()
eq(NOTES, { { "stop", 2 } }, "the new note stops after its own ticks")
g:play_sfx("hit")
NOTES = {}
g:on_destroy()
eq(NOTES, { { "stop", 2 } }, "closing the game silences what's still playing")
ok(pcall(function() G:new():on_destroy() end), "on_destroy is safe before any sound")
NOTES = {}
g:trigger_sfx(3, { 30 }, 0, 0, 70, 1)
eq(NOTES, { { "play", 3, 30, 70 } }, "a count of 0 plays the note with no arpeggio")

group("AcidGame text")
TEXT_AT = {}
local t = G:new()
t.BG_COLOR, t.w, t.cw = 0x111111, 100, 6
t:centred("HELLO", 20, 0xFFFFFF)
eq(TEXT_AT, { { "HELLO", 35, 20 } }, "centred puts the text in the middle of the window")
