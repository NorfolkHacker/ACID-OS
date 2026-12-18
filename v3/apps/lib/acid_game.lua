-- AcidGame: the base for games that run on a fixed tick rather than only
-- reacting to events. on_tick fires every TICK_MS milliseconds, paced by
-- acid_now_ms; events are delivered in between. If a tick runs late, the
-- schedule resets from now instead of firing a burst of catch-up ticks.
-- The loop keeps its own `running`, so quit() does not end a game; only a
-- close event does.

AcidGame = AcidApp:extend("AcidGame")
AcidGame.TICK_MS = 50

function AcidGame:on_tick() end

function AcidGame:start()
  self:on_create()
  local running = true
  local tick = self.TICK_MS
  local next_tick_at = acid_now_ms() + tick
  while running do
    local remaining = next_tick_at - acid_now_ms()
    if remaining < 0 then remaining = 0 end
    local kind, a, b, c = acid_poll_event(remaining)
    if kind == "close" then
      running = false
    elseif kind == "moved" then
      acid_notify_redraw_done()
    elseif kind == "resized" then
      self:on_resize(a, b)
    elseif kind == "key" then
      self:on_key(a, b)
    elseif kind == "touch" then
      self:on_touch(a, b, c)
    end
    if running and acid_now_ms() >= next_tick_at then
      self:on_tick()
      next_tick_at = next_tick_at + tick
      if next_tick_at < acid_now_ms() then
        next_tick_at = acid_now_ms() + tick
      end
    end
  end
  self:on_destroy()
end

-- ---- sound effects ----
-- A sound effect is a note plus an arpeggio (none if count is 0), gated
-- off after `ticks` ticks.
-- Call tick_sfx from on_tick; on_destroy silences anything still playing.

function AcidGame:trigger_sfx(voice, notes, count, rate_ms, volume, ticks)
  self.sfx = self.sfx or {}
  -- One gate per voice: a retrigger replaces the earlier one, so its
  -- note-off can't cut the new note short.
  for i = #self.sfx, 1, -1 do
    if self.sfx[i].voice == voice then table.remove(self.sfx, i) end
  end
  acid_play_note(voice, notes[1], volume)
  if count > 0 then
    acid_trigger_arp(voice, notes[1], notes[2], notes[3], notes[4], count, rate_ms)
  end
  self.sfx[#self.sfx + 1] = { voice = voice, ticks = ticks }
end

-- Plays self.SFX[name]: a table of voice, notes, count, rate, volume, ticks.
function AcidGame:play_sfx(name)
  local s = self.SFX[name]
  self:trigger_sfx(s.voice, s.notes, s.count, s.rate, s.volume, s.ticks)
end

function AcidGame:tick_sfx()
  if not self.sfx then return end
  for i = #self.sfx, 1, -1 do
    local s = self.sfx[i]
    s.ticks = s.ticks - 1
    if s.ticks <= 0 then
      acid_stop_note(s.voice)
      table.remove(self.sfx, i)
    end
  end
end

function AcidGame:stop_all_sfx()
  if not self.sfx then return end
  for _, s in ipairs(self.sfx) do acid_stop_note(s.voice) end
  self.sfx = {}
end

function AcidGame:on_destroy()
  self:stop_all_sfx()
end

-- ---- text ----
-- Draw over self.BG_COLOR; centred uses self.w and self.cw.

function AcidGame:text(s, x, y, color)
  acid_draw_text(s, x, y, color, self.BG_COLOR)
end

function AcidGame:centred(s, y, color)
  self:text(s, (self.w - #s * self.cw) // 2, y, color)
end

-- A one-pixel rectangle outline.
function AcidGame.box(x, y, w, h, c)
  acid_fill_rect(x, y, w, 1, c)
  acid_fill_rect(x, y + h - 1, w, 1, c)
  acid_fill_rect(x, y, 1, h, c)
  acid_fill_rect(x + w - 1, y, 1, h, c)
end
