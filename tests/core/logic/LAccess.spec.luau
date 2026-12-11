--!strict
-- Rodustry: original file (GPL-3.0).
-- LAccess (src/core/logic/LAccess.luau): its constants and the arrays its static block builds.
local assert = require("../../assert")
local LAccess = require("../../../src/core/logic/LAccess")

local function names(list: { LAccess.LAccess }): string
	local out = {}
	for _, l in list do
		table.insert(out, l.name)
	end
	return table.concat(out, " ")
end

return {
	["all holds the 77 constants by ordinal"] = function()
		assert.equal(#LAccess.all, 77)
		for i, l in LAccess.all do
			assert.equal(l.ordinal, i - 1, l.name)
		end
		assert.equal(LAccess.all[1], LAccess.totalItems)
		assert.equal(LAccess.all[77], LAccess.color)
	end,

	["params and isObj come from the constructor"] = function()
		assert.equal(#LAccess.x.params, 0)
		assert.equal(LAccess.x.isObj, false)
		assert.equal(table.concat(LAccess.shoot.params, " "), "x y shoot")
		assert.equal(LAccess.shoot.isObj, false)
		assert.equal(table.concat(LAccess.shootp.params, " "), "unit shoot")
		assert.equal(LAccess.shootp.isObj, true)
		assert.equal(LAccess.config.isObj, true)
	end,

	["the camera's four are privileged, and no other"] = function()
		local privileged = {}
		for _, l in LAccess.all do
			if l.privileged then
				table.insert(privileged, l.name)
			end
		end
		assert.equal(table.concat(privileged, " "), "cameraX cameraY cameraWidth cameraHeight")
	end,

	["senseable, senseablePrivileged, controls and settable"] = function()
		assert.equal(#LAccess.senseablePrivileged, 75)
		assert.equal(#LAccess.senseable, 71)
		assert.equal(names(LAccess.controls), "enabled shoot shootp config color")
		assert.equal(
			names(LAccess.settable),
			"x y velocityX velocityY rotation speed armor health shield team flag totalPower payloadType bulletTime "
				.. "bulletLifetime"
		)
		for _, l in LAccess.senseable do
			assert.truthy(#l.params <= 1 and not l.privileged, l.name)
		end
	end,
}
