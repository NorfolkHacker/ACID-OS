-- Geometry shared between EditorApp and its mixins (EditorCmd, EditorTouch).
--
-- The constants live on this one table, and every module reads them from
-- here (EditorLayout.LINE_H) rather than reaching into its includer.
EditorLayout = {}

-- 420x280 at Normal gives 25 lines of 65 columns; the window is what
-- acid_window_size reports.
local CW, CH = acid_font_size()
EditorLayout.TITLE_BAR_H = 16  -- must match the kernel's title bar
EditorLayout.LINE_H = CH + 2
EditorLayout.CHAR_W = CW

EditorLayout.TEXT_Y = EditorLayout.TITLE_BAR_H

EditorLayout.GUTTER_CHARS = 4
EditorLayout.GUTTER_W = EditorLayout.GUTTER_CHARS * EditorLayout.CHAR_W
EditorLayout.TEXT_X = EditorLayout.GUTTER_W + 2

-- Everything derived from the window size. Called once below, then again
-- by EditorApp:on_resize.
--
-- The status line sits at the bottom of the window: command mode raises
-- its strip above it, and a command surface that grows upward from the
-- bottom edge doesn't push the text you're looking at around.
function EditorLayout.compute(w, h)
  EditorLayout.WINDOW_W = w
  EditorLayout.WINDOW_H = h
  EditorLayout.STATUS_Y = h - EditorLayout.LINE_H
  -- The scroll bar's column, just inside the right border (lib/
  -- acid_scrollbar.lua, which the manifest loads first); text stops
  -- short of it.
  EditorLayout.BAR_X = w - 1 - AcidScrollbar.WIDTH
end
EditorLayout.compute(acid_window_size())

-- Files whose bad save would break the editor itself: they get a .bak and
-- can't be run with ESC !. Matched as an exact path under either root, so
-- a user's Home/editor.lua never matches. Called as self:own_source(path).
EditorLayout.OWN_SOURCE_ROOTS = { "v3/apps/", "v3/fsroot/Source/" }
EditorLayout.OWN_SOURCE_RELATIVE_PATHS = {
  "editor.lua",
  "editor/buffer.lua",
  "editor/hl.lua",
  "editor/cmdbar.lua",
  "editor/layout.lua",
  "editor/touch.lua",
  "lib/acid_app.lua",
  "lib/acid_scrollbar.lua",
  "lib/acid_keys.lua",
}

function EditorLayout.own_source(self, path)
  for _, root in ipairs(EditorLayout.OWN_SOURCE_ROOTS) do
    if path:sub(1, #root) == root then
      local rel = path:sub(#root + 1)
      for _, known in ipairs(EditorLayout.OWN_SOURCE_RELATIVE_PATHS) do
        if known == rel then return true end
      end
    end
  end
  return false
end
