-- Quadratic work inside one gsub call.
string.gsub(("a"):rep(200000), ".-b", "")
while true do acid_poll_event(10) end
