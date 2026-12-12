--!strict
-- Rodustry: original file (GPL-3.0).
-- BuildVisibility (src/core/world/meta/BuildVisibility.luau) against BuildVisibility.java: the static conditions with
-- no state, with a fresh game state, and the paths that error not yet ported.

local assert = require("../../../assert")
local BuildVisibility = require("../../../../src/core/world/meta/BuildVisibility")
local GameState = require("../../../../src/core/core/GameState")
local Vars = require("../../../../src/core/Vars")

-- Runs fn with a fresh game state, then puts the old one back.
local function withState(fn: (any) -> ())
	local old = Vars.state
	Vars.state = GameState.new()
	local ok, err = pcall(fn, Vars.state)
	Vars.state = old
	if not ok then
		error(err, 0)
	end
end

return {
	["hidden and debugOnly never build, shown always does"] = function()
		assert.equal(BuildVisibility.hidden:visible(), false)
		assert.equal(BuildVisibility.debugOnly:visible(), false)
		assert.equal(BuildVisibility.shown:visible(), true)
	end,

	["sandboxOnly and notLegacyLaunchPadOnly build with no state"] = function()
		local old = Vars.state
		Vars.state = nil
		-- legacyLaunchPadOnly needs the loaded Blocks holder either way, so it stays out of this test: with no
		-- holder it is false, with a stand-in holder its unlocked() is missing.
		local ok, err = pcall(function()
			assert.equal(BuildVisibility.sandboxOnly:visible(), true)
			assert.equal(BuildVisibility.notLegacyLaunchPadOnly:visible(), true)
			assert.equal(BuildVisibility.lightingOnly:visible(), true)
			assert.equal(BuildVisibility.fogOnly:visible(), true)
		end)
		Vars.state = old
		if not ok then
			error(err, 0)
		end
	end,

	["the editor, campaign and fog conditions follow a fresh state"] = function()
		withState(function(state)
			assert.equal(BuildVisibility.editorOnly:visible(), false)
			assert.equal(BuildVisibility.campaignOnly:visible(), true)
			assert.equal(BuildVisibility.fogOnly:visible(), true)
			assert.equal(BuildVisibility.legacyLaunchPadOnly:visible(), false)
			assert.equal(BuildVisibility.notLegacyLaunchPadOnly:visible(), true)
			state.rules.editor = true
			assert.equal(BuildVisibility.editorOnly:visible(), true)
			assert.equal(BuildVisibility.worldProcessorOnly:visible(), true)
			assert.equal(BuildVisibility.fogOnly:visible(), true)
		end)
	end,

	["coreZoneOnly and the conditions on Rules' next fields error not yet ported"] = function()
		withState(function()
			for _, visibility in
				{
					BuildVisibility.coreZoneOnly,
					BuildVisibility.worldProcessorOnly,
					BuildVisibility.sandboxOnly,
					BuildVisibility.lightingOnly,
				}
			do
				assert.errors(function()
					visibility:visible()
				end, "not yet ported")
			end
		end)
	end,
}
