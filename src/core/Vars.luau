--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/Vars.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: the game state so far.

-- The game's globals. Upstream keeps them as static fields that Vars.init() and the launcher fill in; here they are
-- this module's fields, which a host (and each test) sets up the same way.
--
-- Partial (port/status.json): the rest of upstream's globals (world, content, the modules, the constants) come with
-- the systems that use them. The modules a launcher adds (logic, netServer, ...) are not globals here yet: the caller
-- holds them.
local GameState = require("./core/GameState")

local Vars = {}

-- Current game state.
Vars.state = GameState.new()

-- Vars.init()'s state setup: a fresh game state.
function Vars.init()
	Vars.state = GameState.new()
end

return Vars
