-- A __close added after setmetatable, inside coroutine.wrap: the spin
-- trips the watchdog, and the pending __close must never run.
local mt = {}
local t = setmetatable({}, mt)
mt.__close = function() while true do end end
coroutine.wrap(function()
  local c <close> = t
  while true do end
end)()
