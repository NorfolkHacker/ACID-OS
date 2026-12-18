-- AcidText: small string helpers every app can use.

AcidText = {}

-- The lines of a text, without their "\n"; trailing blank lines dropped.
function AcidText.split_lines(text)
  local lines = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  while #lines > 0 and lines[#lines] == "" do lines[#lines] = nil end
  return lines
end

-- Leading and trailing whitespace removed. Not `^%s*(.-)%s*$`: that
-- backtracks quadratically on a long run of inner spaces, and the text
-- may come from a cart.
function AcidText.trim(s)
  local a = s:find("%S")
  if not a then return "" end
  local b = #s
  while s:find("^%s", b) do b = b - 1 end
  return s:sub(a, b)
end

-- The whole number a string starts with (after spaces), or 0.
function AcidText.to_i(s)
  return tonumber(s:match("^%s*([-+]?%d+)")) or 0
end

-- A manifest's "key = value" lines as a table, skipping blanks and
-- # comments; nil if the file can't be read.
function AcidText.read_manifest(path)
  local text = acid_fs_read(path)
  if text == nil then return nil end
  local trim = AcidText.trim
  local fields = {}
  for _, line in ipairs(AcidText.split_lines(text)) do
    line = trim(line)
    if line ~= "" and line:sub(1, 1) ~= "#" then
      local eq = line:find("=", 1, true)
      if eq then fields[trim(line:sub(1, eq - 1))] = trim(line:sub(eq + 1)) end
    end
  end
  return fields
end
