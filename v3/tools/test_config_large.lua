-- Config at Large (12x16 text) in the shortest window it can get, 360x336
-- (a 640x360 screen): everything fits without overlapping, taller windows
-- spread the sections out, and taps hit the buttons drawn under them.

local G = GAME
local function tap(x, y) G:on_touch(x, y, false); G:on_touch(x, y, true) end
local function mid(y, h) return y + h // 2 end

TEXT_AT, RECTS = {}, {}
G:redraw()
local fits, what = drawn_inside_window()
if fits then fits, what = drawn_text_clear() end
ok(fits, "every section fits 336 px, text not overlapping" .. (what and (": " .. what) or ""))

local L = G.L
for _, h in ipairs({ 336, 456, 576 }) do
  local M = ConfigApp.layout(12, 16, 360, h)
  ok(M.RESTART_BTN_Y + M.RESTART_BTN_H <= h - 2, "RESTART ends inside a " .. h .. " px window")
end
ok(ConfigApp.layout(12, 16, 360, 456).SYSTEM_LABEL_Y > L.SYSTEM_LABEL_Y, "a taller window spreads the sections out")

CALLS = {}
tap(L.FONT_BTN2_X + 10, mid(L.FONT_BTN_Y, L.FONT_BTN_H))
eq(CALLS[1], { "set_font_scale", 2 }, "a tap on LARGE picks Large")
CALLS = {}
tap(L.WINDOW_W - 10, mid(G:volume_btn_y(), L.BTN_SIZE))
eq(CALLS[1], { "set_volume", 60 }, "+ is at the right edge of the wider window")
tap(L.BAR_X + 10, mid(L.RESTART_BTN_Y, L.RESTART_BTN_H))
ok(G.restart_armed, "RESTART arms where it's drawn")
