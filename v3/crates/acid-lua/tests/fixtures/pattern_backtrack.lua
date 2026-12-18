-- Exponential backtracking inside one C call, where the hook never runs.
string.find(("a"):rep(3000), ("a-"):rep(12) .. "b")
while true do acid_poll_event(10) end
