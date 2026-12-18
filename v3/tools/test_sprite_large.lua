-- Sprite Paint at Large (12x16 text): the side column's buttons, swatches
-- and picker are twice the size, everything fits the shortest window it
-- can get (640x336) and the usual one (640x456), and taps hit them.
local G = GAME

TEXT_AT, RECTS = {}, {}
G:redraw()
sp_fits("everything fits 640x336")
eq({ G.L.buttons[1].w, G.L.buttons[1].h, G.L.swatches[1].w }, { 64, 24, 40 }, "buttons and swatches are twice the size")
sp_tap(sp_button("fill"))
eq(G.tool, "fill", "a tool button works where it's drawn")
sp_tap(sp_swatch("3"))
sp_tap(sp_swatch("3"))
eq(G.picker_open, true, "a second tap on a swatch opens the picker")
TEXT_AT, RECTS = {}, {}
G:redraw()
sp_fits("and the picker fits the side column")
G.picker_open = false
resize_app(640, 456)
sp_fits("everything fits 640x456")
ok(G.L.preview2 ~= nil, "where the 2x preview has room too")
