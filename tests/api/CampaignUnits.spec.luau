--!strict
-- Rodustry: original file (GPL-3.0).
-- Units in a campaign that a server holds: several that are sent somewhere at once go there, in a formation, as they do in
-- any other world.
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local UnitTypes: any = require("../../src/core/content/UnitTypes")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

return keep({ Core, Vars, FileSystem }, {
	["units that are commanded together go in a formation"] = hostcampaign.closing(function()
		local world = hostcampaign.create()
		world:join({ id = "a", name = "Ana", owner = true })
		world:step(2)
		local core = hostcampaign.core()
		local one = UnitTypes.flare:spawn(core.team, core.x, core.y + 40)
		local other = UnitTypes.flare:spawn(core.team, core.x + 30, core.y + 40)
		world:step(1)
		local to = { x = core.x, y = core.y + 160 }
		assert.equal(
			{ world:apply("a", { type = "commandUnits", unitIds = { one.id, other.id }, posTarget = to }) },
			{ true }
		)
		for _, unit in { one, other } do
			assert.equal(unit:command().targetPos.y, to.y)
			assert.equal(unit:command().group.valid, true)
		end
		assert.equal(rawequal(one:command().group, other:command().group), true)
	end),
})
