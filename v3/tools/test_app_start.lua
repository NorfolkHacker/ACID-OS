-- Loaded after the real lib/acid_app.lua and lib/acid_game.lua: start()
-- only creates the app and records it in GAME, so a test can drive it.
function AcidApp:start()
  self:on_create()
  GAME = self
end
AcidGame.start = AcidApp.start
function AcidApp:window_title() return "Test" end
function AcidApp:focused() return true end
