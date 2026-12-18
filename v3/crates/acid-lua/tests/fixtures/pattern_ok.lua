-- Ordinary patterns over a lot of text stay within the budget.
local text = ("hello world\n"):rep(300000)
assert(#text:match("[^\n]*") == 11)
assert(select(2, text:gsub("[%w_]+", "")) == 600000)
assert(("(" .. ("()"):rep(100000) .. ")"):find("%b()") == 1)
while true do acid_poll_event(10) end
