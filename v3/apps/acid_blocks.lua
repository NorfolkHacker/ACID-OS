AcidBlocks = AcidGame:extend("AcidBlocks")

-- Constants are AcidBlocks.X fields. The grid is a 1-based list of ROWS rows
-- of COLS cells, `false` meaning empty; x/y values are 0-based and +1 is
-- added at each access.

AcidBlocks.WINDOW_W = 160
AcidBlocks.WINDOW_H = 160
AcidBlocks.TITLE_BAR_H = 16

AcidBlocks.BG_COLOR = 0x050607      -- THEME_BG
AcidBlocks.TEXT_COLOR = 0xD4E6DB    -- THEME_TEXT
AcidBlocks.GRID_LINE = 0x0B1712     -- THEME_PANEL

AcidBlocks.CELL = 8
AcidBlocks.COLS = 8
AcidBlocks.ROWS = 16
AcidBlocks.GRID_X = 4
AcidBlocks.GRID_Y = AcidBlocks.TITLE_BAR_H + 4
AcidBlocks.GRID_W = AcidBlocks.COLS * AcidBlocks.CELL
AcidBlocks.GRID_H = AcidBlocks.ROWS * AcidBlocks.CELL

AcidBlocks.PANEL_X = AcidBlocks.GRID_X + AcidBlocks.GRID_W + 8

-- One fall step every FALL_TICKS on_tick calls -- AcidGame's own TICK_MS
-- (50ms) times this is the real fall interval (10 * 50ms = 500ms/row).
AcidBlocks.FALL_TICKS = 10

-- Each piece: one cell layout per rotation state, as {x,y} pairs inside
-- a 4x4 box (rotated around that box's own center, not the cell grid),
-- with no wall-kick table. O has one physical rotation, listed 4 times so
-- PIECES[name][rotation + 1] is always valid regardless of rotation index.
AcidBlocks.PIECES = {
  I = { { {0,1},{1,1},{2,1},{3,1} }, { {2,0},{2,1},{2,2},{2,3} },
        { {0,2},{1,2},{2,2},{3,2} }, { {1,0},{1,1},{1,2},{1,3} } },
  O = { { {1,0},{2,0},{1,1},{2,1} }, { {1,0},{2,0},{1,1},{2,1} },
        { {1,0},{2,0},{1,1},{2,1} }, { {1,0},{2,0},{1,1},{2,1} } },
  T = { { {1,0},{0,1},{1,1},{2,1} }, { {1,0},{1,1},{2,1},{1,2} },
        { {0,1},{1,1},{2,1},{1,2} }, { {1,0},{0,1},{1,1},{1,2} } },
  S = { { {1,0},{2,0},{0,1},{1,1} }, { {1,0},{1,1},{2,1},{2,2} },
        { {1,0},{2,0},{0,1},{1,1} }, { {1,0},{1,1},{2,1},{2,2} } },
  Z = { { {0,0},{1,0},{1,1},{2,1} }, { {2,0},{1,1},{2,1},{1,2} },
        { {0,0},{1,0},{1,1},{2,1} }, { {2,0},{1,1},{2,1},{1,2} } },
  J = { { {0,0},{0,1},{1,1},{2,1} }, { {1,0},{2,0},{1,1},{1,2} },
        { {0,1},{1,1},{2,1},{2,2} }, { {1,0},{1,1},{0,2},{1,2} } },
  L = { { {2,0},{0,1},{1,1},{2,1} }, { {1,0},{1,1},{1,2},{2,2} },
        { {0,1},{1,1},{2,1},{0,2} }, { {0,0},{1,0},{1,1},{1,2} } },
}
-- A Lua table has no insertion order, so the piece order
-- (which the colours and piece index depend on) is spelled out.
AcidBlocks.PIECE_NAMES = { "I", "O", "T", "S", "Z", "J", "L" }

-- A distinct hue per piece from the 256-step colour wheel (AcidPalette,
-- loaded into every app), evenly spaced so all seven pieces read as
-- clearly different at a glance.
AcidBlocks.PIECE_COLORS = {}
local piece_i = 0
while piece_i < #AcidBlocks.PIECE_NAMES do
  AcidBlocks.PIECE_COLORS[#AcidBlocks.PIECE_COLORS + 1] = AcidPalette.hue(piece_i * 256 // #AcidBlocks.PIECE_NAMES)
  piece_i = piece_i + 1
end

AcidBlocks.VOICE = 6
AcidBlocks.FILTER_MODE_LP = 1
AcidBlocks.LINE_NOTES = { 60, 64, 67, 72 }
AcidBlocks.OVER_NOTES = { 40, 36, 32, 28 }

-- The 0-based index of name in PIECE_NAMES; names are always valid.
local function piece_index(name)
  for i, n in ipairs(AcidBlocks.PIECE_NAMES) do
    if n == name then return i - 1 end
  end
  return nil
end

local function new_row()
  local row = {}
  for x = 1, AcidBlocks.COLS do row[x] = false end
  return row
end

function AcidBlocks:on_create()
  -- A restart arrives while the game-over (or line) sound may still be
  -- gated; tick_sfx is the only note-off in normal flow, so stop the voice
  -- now and drop the pending tick count so tick_sfx doesn't act on it.
  acid_stop_note(AcidBlocks.VOICE)
  self.sfx_ticks = nil
  acid_configure_filter(180, 3, AcidBlocks.FILTER_MODE_LP)
  acid_configure_voice(AcidBlocks.VOICE, 1, 3, 40, 40, 60)
  self.grid = {}
  for y = 1, AcidBlocks.ROWS do self.grid[y] = new_row() end
  self.score = 0
  self.game_over = false
  self.fall_counter = 0
  self.next_name = self:random_piece_name()
  self:spawn_piece()
end

function AcidBlocks:random_piece_name()
  return AcidBlocks.PIECE_NAMES[acid_now_ms() % #AcidBlocks.PIECE_NAMES + 1]
end

function AcidBlocks:spawn_piece()
  self.piece_name = self.next_name
  self.next_name = self:random_piece_name()
  self.rotation = 0
  self.px = AcidBlocks.COLS // 2 - 2
  self.py = 0
  if not self:piece_fits(self.px, self.py, self.rotation) then self.game_over = true end
  if self.game_over then self:trigger_sfx(AcidBlocks.OVER_NOTES, 3, 25, 30, 3) end
end

function AcidBlocks:cells_for(name, rotation)
  return AcidBlocks.PIECES[name][rotation + 1]
end

function AcidBlocks:piece_fits(px, py, rotation)
  for _, cell in ipairs(self:cells_for(self.piece_name, rotation)) do
    local x = px + cell[1]
    local y = py + cell[2]
    if x < 0 or x >= AcidBlocks.COLS or y >= AcidBlocks.ROWS then return false end
    if y >= 0 then
      if self.grid[y + 1][x + 1] then return false end
    end
  end
  return true
end

function AcidBlocks:lock_piece()
  for _, cell in ipairs(self:cells_for(self.piece_name, self.rotation)) do
    local x = self.px + cell[1]
    local y = self.py + cell[2]
    if y >= 0 then
      self.grid[y + 1][x + 1] = AcidBlocks.PIECE_COLORS[piece_index(self.piece_name) + 1]
    end
  end
  self:clear_lines()
  self:spawn_piece()
end

function AcidBlocks:clear_lines()
  local cleared = 0
  local y = AcidBlocks.ROWS - 1
  while y >= 0 do
    local full = true
    for _, c in ipairs(self.grid[y + 1]) do
      if not c then full = false; break end
    end
    if full then
      table.remove(self.grid, y + 1)
      table.insert(self.grid, 1, new_row())
      cleared = cleared + 1
    else
      y = y - 1
    end
  end
  if cleared == 0 then return end
  self.score = self.score + cleared * cleared * 100
  self:trigger_sfx(AcidBlocks.LINE_NOTES, cleared > 2 and 4 or 2, 20, 35, 3)
end

function AcidBlocks:trigger_sfx(notes, count, rate_ms, volume, ticks)
  acid_play_note(AcidBlocks.VOICE, notes[1], volume)
  acid_trigger_arp(AcidBlocks.VOICE, notes[1], notes[2], notes[3], notes[4], count, rate_ms)
  self.sfx_ticks = ticks
end

function AcidBlocks:tick_sfx()
  if not self.sfx_ticks then return end
  self.sfx_ticks = self.sfx_ticks - 1
  if self.sfx_ticks <= 0 then
    acid_stop_note(AcidBlocks.VOICE)
    self.sfx_ticks = nil
  end
end

function AcidBlocks:on_tick()
  self:tick_sfx()
  if not self.game_over then
    self.fall_counter = self.fall_counter + 1
    if self.fall_counter >= AcidBlocks.FALL_TICKS then
      self.fall_counter = 0
      self:fall()
    end
  end
  self:draw()
end

function AcidBlocks:fall()
  if self:piece_fits(self.px, self.py + 1, self.rotation) then
    self.py = self.py + 1
  else
    self:lock_piece()
  end
end

-- The router repeats TOUCH every tick while the mouse is held, so act
-- once per press, or a held tap would keep moving or spinning the piece.
function AcidBlocks:on_touch(x, y, pressed)
  if not pressed then
    self.touch_held = false
    return
  end
  if self.touch_held then return end
  self.touch_held = true
  if self.game_over then
    self:on_create()
    self:draw()
    return
  end
  if x < AcidBlocks.WINDOW_W // 3 then
    self:move(-1)
  elseif x > AcidBlocks.WINDOW_W * 2 // 3 then
    self:move(1)
  else
    self:rotate_piece()
  end
  self:draw()
end

function AcidBlocks:on_key(code, pressed)
  if not pressed then return end
  if self.game_over then
    self:on_create()
    self:draw()
    return
  end
  if code == AcidKeys.LEFT then
    self:move(-1)
  elseif code == AcidKeys.RIGHT then
    self:move(1)
  elseif code == AcidKeys.UP then
    self:rotate_piece()
  elseif code == AcidKeys.DOWN then
    self:fall()
  end
  self:draw()
end

function AcidBlocks:move(dx)
  if self:piece_fits(self.px + dx, self.py, self.rotation) then
    self.px = self.px + dx
  end
end

function AcidBlocks:rotate_piece()
  local next_rotation = (self.rotation + 1) % 4
  if self:piece_fits(self.px, self.py, next_rotation) then
    self.rotation = next_rotation
  end
end

function AcidBlocks:draw()
  if not self:focused() then return end
  -- One frame, shown whole: no flash of the cleared window.
  acid_begin_frame()
  acid_clear_user_area()
  acid_draw_window_frame(self:window_title())
  self:draw_grid()
  self:draw_panel()
  if self.game_over then
    acid_draw_text("GAME OVER", AcidBlocks.GRID_X + 4, AcidBlocks.GRID_Y + AcidBlocks.GRID_H // 2 - 4, AcidBlocks.TEXT_COLOR, AcidBlocks.BG_COLOR)
  end
  acid_draw_window_border()
  acid_end_frame()
end

function AcidBlocks:draw_grid()
  acid_fill_rect(AcidBlocks.GRID_X, AcidBlocks.GRID_Y, AcidBlocks.GRID_W, AcidBlocks.GRID_H, AcidBlocks.GRID_LINE)
  local y = 0
  while y < AcidBlocks.ROWS do
    local x = 0
    while x < AcidBlocks.COLS do
      local color = self.grid[y + 1][x + 1]
      if color then
        acid_fill_rect(AcidBlocks.GRID_X + x * AcidBlocks.CELL + 1, AcidBlocks.GRID_Y + y * AcidBlocks.CELL + 1, AcidBlocks.CELL - 1, AcidBlocks.CELL - 1, color)
      end
      x = x + 1
    end
    y = y + 1
  end
  if not self.game_over then
    for _, cell in ipairs(self:cells_for(self.piece_name, self.rotation)) do
      local cx = self.px + cell[1]
      local cy = self.py + cell[2]
      if cy >= 0 then
        local color = AcidBlocks.PIECE_COLORS[piece_index(self.piece_name) + 1]
        acid_fill_rect(AcidBlocks.GRID_X + cx * AcidBlocks.CELL + 1, AcidBlocks.GRID_Y + cy * AcidBlocks.CELL + 1, AcidBlocks.CELL - 1, AcidBlocks.CELL - 1, color)
      end
    end
  end
end

function AcidBlocks:draw_panel()
  acid_draw_text("SCORE", AcidBlocks.PANEL_X, AcidBlocks.GRID_Y, AcidBlocks.TEXT_COLOR, AcidBlocks.BG_COLOR)
  acid_draw_text(tostring(self.score), AcidBlocks.PANEL_X, AcidBlocks.GRID_Y + 10, AcidBlocks.TEXT_COLOR, AcidBlocks.BG_COLOR)
  acid_draw_text("NEXT", AcidBlocks.PANEL_X, AcidBlocks.GRID_Y + 26, AcidBlocks.TEXT_COLOR, AcidBlocks.BG_COLOR)
  for _, cell in ipairs(self:cells_for(self.next_name, 0)) do
    local color = AcidBlocks.PIECE_COLORS[piece_index(self.next_name) + 1]
    acid_fill_rect(AcidBlocks.PANEL_X + cell[1] * 6, AcidBlocks.GRID_Y + 36 + cell[2] * 6, 5, 5, color)
  end
end

AcidBlocks:new():start()
