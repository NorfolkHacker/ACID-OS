-- Acid Tracker at Large (12x16 text): it fits the shortest window it can
-- get (640x336, a 640x360 screen) and the usual one (640x456), with fewer
-- tracks and rows than at Normal, and notes still go in.
local G = GAME
local function key(c) G:on_key(type(c) == "string" and c:byte() or c, true) end
local function fits(what)
  TEXT_AT, RECTS = {}, {}
  G:redraw()
  local a, why = drawn_inside_window()
  local b, why2 = drawn_text_clear()
  ok(a and b, what .. (why and (": " .. why) or "") .. (why2 and (": " .. why2) or ""))
end

fits("everything fits 640x336")
eq(G.L.visible, 4, "four tracks show side by side at 640 wide")
ok(G.L.rows >= 6, "and at least six rows (" .. G.L.rows .. ")")
key(" ")
TEXT_AT = {}
G:redraw()
local status = ""
for _, t in ipairs(TEXT_AT) do if t[1]:find("^ORD ") then status = t[1] end end
eq(status, "ORD 00/00 PAT 00 ROW 00/0F SPD 6 OCT 4 INS 01 [EDIT]", "a status line too wide for 52 columns squeezes, keeping [EDIT]")
key("q")
eq(G.E.dirty, true, "a note typed in edit mode goes in")
fits("and the grid still fits with it")
resize_app(640, 456)
local a, why = drawn_inside_window()
local b, why2 = drawn_text_clear()
ok(a and b, "everything fits 640x456" .. (why and (": " .. why) or "") .. (why2 and (": " .. why2) or ""))
ok(G.L.rows >= 16, "where a whole 16-row pattern shows (" .. G.L.rows .. ")")
