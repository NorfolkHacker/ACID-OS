-- A long [set] is scanned whole for every character it is tried on.
local n = 200000
string.find(("b"):rep(n), "[" .. ("a"):rep(n) .. "]")
while true do acid_poll_event(10) end
