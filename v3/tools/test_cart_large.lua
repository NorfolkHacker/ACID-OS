-- Load Cart at Large (12x16 text) in the shortest window it can get,
-- 600x336 (a 640x360 screen): the card list, a cart's details and the
-- footer fit without text overlapping, and taps hit what's drawn.

local HELLO_CART = "-- name: Hello Acid With A Rather Long Name Indeed\n-- w: 200\n-- h: 150\n-- desc: An example cart whose description runs well past the window\n\nHelloApp = {}\n"
CART_ROOTS = { "v3/carts" }
CART_FS["v3/carts"] = { "hello.cart" }
CART_FS["v3/carts/hello.cart"] = HELLO_CART
FS["v3/apps/lib"] = {}

local app = GAME
app:on_create()
local function tap(x, y) app:on_touch(x, y, false); app:on_touch(x, y, true) end
local function clean(what)
  local fits, why = drawn_inside_window()
  if fits then fits, why = drawn_text_clear() end
  ok(fits, what .. (why and (": " .. why) or ""))
end

TEXT_AT, RECTS = {}, {}
app:redraw()
clean("the card list fits at Large")
-- Rows are 20 px below a 20 px header: the first row is at 36..56.
tap(20, 40)
eq(app.screen, "browse", "a tap on the card's row, at its Large place, opens it")
app.selected = 0
tap(app:button_x(0) + 10, app:footer_y() + 10)
eq(app.screen, "confirm", "OPEN, where it's drawn, shows the cart's details")
TEXT_AT, RECTS = {}, {}
app:redraw()
clean("its details and the footer fit, long values cut short")
