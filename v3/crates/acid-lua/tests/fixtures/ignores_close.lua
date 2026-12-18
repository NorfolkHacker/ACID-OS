-- Keeps polling after it is told to close, with no window left.
acid_clear_user_area(0)
while true do acid_poll_event(10) end
