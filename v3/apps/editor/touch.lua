-- Touch editing: tap to place the cursor, drag to select, tap the gutter
-- for a whole line, tap the status line for command mode, tap a command
-- on the strip to run it.
--
-- The reference editor this one learns from is keyboard-only. The
-- hardware target is a tablet, so this is the half that matters
-- there -- and it is the same command surface the keyboard drives, not a
-- second one bolted on.
--
-- Press and release are tracked explicitly rather than with the usual
-- press-once-per-hold guard, because dragging is exactly the case that
-- guard exists to suppress. The one-shot targets -- the strip and the
-- status line -- keep the guard, via self.tap_consumed.
--
-- A mixin of EditorApp (see mixin() in editor.lua): its functions are
-- copied onto the class. Geometry is read from EditorLayout and the
-- command strip's table from EditorCmd, by qualified name.
EditorTouch = {}

function EditorTouch.editor_touch(self, x, y, pressed)
  local L = EditorLayout
  if not pressed then
    self.touch_down = false
    self.tap_consumed = false
    self.bar_grab = nil
    -- Every fresh press re-initialises this anyway (via `fresh or` in
    -- touch_gutter), but clearing it here means no "anchored" claim
    -- outlives the gesture that made it.
    self.gutter_anchored = false
    return false
  end

  local fresh = not self.touch_down
  self.touch_down = true

  -- A thumb drag follows every held sample, wherever it goes, and touches
  -- nothing but the view.
  if self.bar_grab then return self:drag_scrollbar(y) end

  -- One-shot targets first, and only on the press that started the
  -- hold: holding a finger on the strip must not re-run its command
  -- every frame.
  if fresh then
    if self:touch_command_strip(x, y) then return true end
    if self:touch_status(x, y) then return true end
    if self:touch_scrollbar(x, y) then return true end
  end
  if self.tap_consumed then return false end
  if y < L.TEXT_Y or y >= L.STATUS_Y then return false end
  -- A prompt (find/goto/save-as) is modal: cmd_prompt_submit reads
  -- buf.cx/buf.cy to decide where the pending command acts from, so a
  -- tap that moved the cursor underneath it would silently corrupt that
  -- command, and a drag would toggle a mark underneath it. Taps in the
  -- text/gutter are ignored while a prompt is up, as the strip's are
  -- (touch_command_strip).
  if self:cmd_prompt_active() then return false end

  -- Reaching here means the tap/drag lands on the text or the gutter --
  -- real editing surface, on the same footing as any non-ESCAPE keypress
  -- on the keyboard path (editor.lua's on_key). Disarm quit here, or tap
  -- q, edit by touch, tap q again would close and discard those edits.
  -- The strip and the status line are deliberately not covered: the
  -- strip already disarms via cmd_run for any letter but "q", and the
  -- status line is the only way to cancel a prompt with no keyboard.
  self.quit_armed = false
  if x < L.GUTTER_W then
    return self:touch_gutter(y, fresh)
  end
  return self:touch_text(x, y, fresh)
end

-- A press on the scroll bar pages the view a screenful or grabs the
-- thumb. The rest of a paging press's hold is consumed, so it never turns
-- into a text selection.
function EditorTouch.touch_scrollbar(self, x, y)
  local bx, by, h = self:bar_geometry()
  local total, visible = self.buf:line_count(), self:visible_lines()
  if not AcidScrollbar.needed(total, visible) or not AcidScrollbar.hit(bx, by, h, x, y) then
    return false
  end
  local offset, grab = AcidScrollbar.press(h, total, visible, self.scroll_y, y - by)
  self.scroll_y = offset
  self.bar_grab = grab
  if grab == nil then self.tap_consumed = true end
  return true
end

-- Returns whether the view moved, so on_touch redraws only then.
function EditorTouch.drag_scrollbar(self, y)
  local _, by, h = self:bar_geometry()
  local offset = AcidScrollbar.drag(h, self.buf:line_count(), self:visible_lines(), self.bar_grab, y - by)
  if offset == self.scroll_y then return false end
  self.scroll_y = offset
  return true
end

function EditorTouch.touch_command_strip(self, x, y)
  local L = EditorLayout
  if not self:cmd_active() then return false end
  if self:cmd_prompt_active() then return false end
  local sy = self:cmd_strip_y()
  if y < sy or y >= L.STATUS_Y then return false end
  local row = (y - sy) // L.LINE_H
  local cells = EditorCmd.CMD_ROWS[row + 1]
  if cells == nil then return true end
  local col = (x - 2) // (EditorCmd.CMD_CELL_CHARS * L.CHAR_W)
  local cell = cells[col + 1]
  if cell == nil or col < 0 then
    self:cmd_close()
  else
    self:cmd_close()
    self:cmd_run(cell[1])
  end
  self.tap_consumed = true
  return true
end

function EditorTouch.touch_status(self, x, y)
  if y < EditorLayout.STATUS_Y then return false end
  -- Deliberately NOT guarded by cmd_prompt_active, unlike the strip,
  -- text and gutter. On the target hardware there is no keyboard and
  -- so no ESC: a tap on the status line is the only way to cancel a
  -- find/goto/save-as prompt that was opened by tapping.
  if self:cmd_active() then
    self:cmd_close()
  else
    self:cmd_open()
  end
  self.tap_consumed = true
  return true
end

function EditorTouch.touch_gutter(self, y, fresh)
  local L = EditorLayout
  local row = (y - L.TEXT_Y) // L.LINE_H + self.scroll_y
  -- Same dead band as touch_text: the gutter only draws visible_lines
  -- rows, so a tap in the sliver just above STATUS_Y can compute a row
  -- that is real (< line_count) but was never on screen. Clamp to the
  -- last visible row before the line_count check, as touch_text does.
  local max_visible_row = self.scroll_y + self:visible_lines() - 1
  if row > max_visible_row then row = max_visible_row end
  -- The out-of-range check must not skip initialisation for the rest of
  -- the hold: a hold's first event can land below the last line (we
  -- return here) while a later event in the same hold lands on a real
  -- row with `fresh` already false. Without gutter_anchored, that event
  -- would extend whatever mark an earlier, unrelated gesture left behind
  -- (selections persist across releases).
  if row >= self.buf:line_count() then
    if fresh then self.gutter_anchored = false end
    return false
  end
  if fresh or not self.gutter_anchored then
    self.buf:clear_mark()
    self.buf:set_cursor(0, row)
    self.buf:toggle_mark()
    self.gutter_anchored = true
  end
  -- Extending down the gutter selects whole lines: the mark stays at the
  -- start of the first, the cursor runs to the end of the current.
  self.buf:set_cursor(#self.buf:line(row), row)
  self:ensure_scroll()
  return true
end

function EditorTouch.touch_text(self, x, y, fresh)
  local L = EditorLayout
  local row = (y - L.TEXT_Y) // L.LINE_H + self.scroll_y
  -- Only rows scroll_y..scroll_y+visible_lines-1 are drawn; a tap in the
  -- sliver just above the status line computes a real but undrawn line
  -- index. Clamping to line_count alone isn't enough on a buffer longer
  -- than the screen: landing the cursor on that unseen line makes
  -- ensure_scroll yank the viewport from a tap that hit nothing visible.
  local max_visible_row = self.scroll_y + self:visible_lines() - 1
  if row > max_visible_row then row = max_visible_row end
  if row >= self.buf:line_count() then row = self.buf:line_count() - 1 end
  local col = (x - L.TEXT_X) // L.CHAR_W + self.scroll_x
  if col < 0 then col = 0 end
  -- A continuation with no anchor is treated as a fresh press. drag_from
  -- is only assigned in the `fresh` branch below, and two routes reach
  -- here with fresh == false and no anchor: (1) a press starts in the
  -- gutter below the last line (touch_gutter returns early) and drags
  -- into the text -- routine on any file shorter than the window; (2) a
  -- hold starts in the text while a prompt is open (editor_touch returns
  -- before touch_text runs), the prompt is cancelled with ESC while still
  -- held, and the hold then moves. Indexing a nil drag_from would raise
  -- and take the app down, unsaved work and all.
  if self.drag_from == nil then fresh = true end
  if fresh then
    self.buf:clear_mark()
    self.buf:set_cursor(col, row)
    self.drag_from = { self.buf.cx, self.buf.cy }
    self:ensure_scroll()
    return true
  end
  -- Continuing a hold: this is a drag, so anchor a mark at wherever the
  -- press landed and let the cursor run.
  if not self.buf:mark_set() then
    self.buf:set_cursor(self.drag_from[1], self.drag_from[2])
    self.buf:toggle_mark()
  end
  self.buf:set_cursor(col, row)
  self:ensure_scroll()
  return true
end
