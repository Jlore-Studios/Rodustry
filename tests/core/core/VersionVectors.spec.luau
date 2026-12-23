--!strict
-- Rodustry: original file (GPL-3.0).
-- Version (src/core/core/Version.luau) against Java's, beside Version.spec: what init makes of a file's text, and isAtLeast, from
-- data/upstream/vectors/liquids-services.json.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")
local Version: any = require("../../../src/core/core/Version")

local NULL = "null"
local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-services.json"), { null = NULL })

local function text(s: any): any
	return if s == nil then NULL else s
end

local function unknown()
	for _, field in { "type", "modifier", "commitHash", "buildDate" } do
		Version[field] = "unknown"
	end
	Version.number, Version.build, Version.revision, Version.isSteam = 0, 0, 0, false
end

return keep({ Version }, {
	["init reads version.properties as Java does"] = function()
		for i, step in java.version do
			unknown()
			Version.enabled = step[2]
			local ok = pcall(Version.init, step[1])
			local label = `{i}: {step[1]}`
			assert.equal(ok, step[3] == NULL, label)
			assert.equal(
				{
					text(Version.type),
					Version.number,
					text(Version.modifier),
					text(Version.commitHash),
					text(Version.buildDate),
					Version.isSteam,
					Version.build,
					Version.revision,
					Version.buildString(),
					if Version.type == nil then NULL else Version.combined(),
				} :: { any },
				{ table.unpack(step, 4, 13) },
				label
			)
		end
	end,

	["isAtLeast compares as Java does"] = function()
		for _, step in java.compared do
			local str: any = if step[1] == NULL then nil else step[1]
			local label = `{step[1]} {step[2]}.{step[3]}`
			assert.equal(Version.isAtLeast(step[2], step[3], str), step[4], label)
			if str ~= nil then
				Version.build, Version.revision = step[2], step[3]
				assert.equal(Version.isAtLeast(str), step[4], label)
			end
		end
	end,
})
