--!strict
-- Rodustry: original file (GPL-3.0).
-- What a new instance of each class has that a content pack can name, and what init and postInit make of it, held to
-- Java's field by field (tools/extract/VectorsModDefaults.java). A pack's new content starts from these values, and
-- the base game's, which the content check compares, is filled from a dump that hides them.
local fs = require("@lune/fs")

local Class = require("../../../src/core/java/Class") :: any
local Mathf = require("../../../src/core/arc/math/Mathf")
local Throwable = require("../../../src/core/java/Throwable") :: any
local Time = require("../../../src/core/arc/util/Time") :: any
local Vars = require("../../../src/core/Vars") :: any
local assert = require("../../assert")
local keep = require("../../keep")
local lib = require("../../../tools/content/lib") :: any
local parity = require("../../../tools/content/parity") :: any

local SEED = 1

-- What differs from Java, by class and field, and why. The spec fails on one that no longer does.
local KNOWN: { [string]: string } = {
	-- Two classes that Java's annotation processors read, which no code makes.
	["mindustry.entities.GroupDefs"] = "an annotation's holder",
	["mindustry.world.blocks.logic.LogicDisplay$DisplayCmdStruct"] = "an annotation's holder",
	-- One table has one field of a name, where Java's subclass hides its superclass's.
	["mindustry.entities.bullet.LaserBoltBulletType.height@mindustry.entities.bullet.BasicBulletType"] = "SPRITE_HEIGHT",
	["mindustry.entities.bullet.LaserBoltBulletType.width@mindustry.entities.bullet.BasicBulletType"] = "SPRITE_WIDTH",
	["mindustry.world.blocks.campaign.LaunchPad.lightColor@mindustry.world.Block"] = "read for blocks without a building",
	["mindustry.world.blocks.power.NuclearReactor.lightColor@mindustry.world.Block"] = "read for blocks without a building",
	-- Arrays that start with nothing in them, whose length the code knows.
	["mindustry.game.Rules.teams"] = "filled as a team is asked for",
	["mindustry.game.Rules$TeamRules.values"] = "filled as a team is asked for",
	["mindustry.type.weather.RainWeather.splashes"] = "sprites, which load finds",
}

local data: { [string]: any } = lib.decode(fs.readFile("data/upstream/vectors/mod-defaults.json"))

-- Every field a class's instance has in Java, with those its init changed if asked for.
local function expected(name: string, init: boolean): { [string]: any }
	local entry = data[name]
	local out = if entry.from ~= nil then expected(entry.from, false) else {}
	for field, value in entry.new do
		out[field] = value
	end
	if init then
		for field, value in entry.init do
			out[field] = value
		end
	end
	out["$class"] = name
	return out
end

return keep({ Vars, Time }, {
	["a new instance of each class has Java's values, and so it does after init"] = function()
		parity.build()
		local base = Vars.content
		local names: { string } = {}
		for name in data do
			table.insert(names, name)
		end
		table.sort(names)
		assert.truthy(#names > 350, `{#names} classes`)

		local failures: { string } = {}
		local met: { [string]: boolean } = {}
		local function differ(key: string, why: string)
			if KNOWN[key] ~= nil then
				met[key] = true
			else
				table.insert(failures, `{key}: {why}`)
			end
		end
		local seed = Mathf.rand
		-- The vectors' game never ran a frame.
		Time.setInternalTime(0)
		for _, name in names do
			local entry = data[name]
			Vars.content = base:copy()
			seed:setSeed(SEED)
			local class = Class.forName(name)
			local ok, made = pcall(class.newInstance, class, if entry.named then "made" else nil)
			if not ok then
				differ(name, tostring(made))
				continue
			end
			local function check(when: string, init: boolean)
				for _, found in parity.fields(expected(name, init), made) do
					differ(`{name}.{found.field}`, `{when}: {found.why}`)
				end
			end
			check("new", false)
			if entry.init ~= nil or entry.throws ~= nil then
				local done, thrown = pcall(function()
					made:init()
					made:postInit()
				end)
				if entry.throws ~= nil then
					local got = if done then "nothing" else Throwable.of(thrown).className
					if got ~= entry.throws then
						differ(name, `init: expected {entry.throws}, threw {got}`)
					end
				elseif not done then
					differ(name, `init: {thrown}`)
				else
					check("after init", true)
				end
			end
		end
		assert.none(failures, "differ from Java's")
		for key in KNOWN do
			assert.truthy(met[key], `{key} doesn't differ any more: take it off KNOWN`)
		end
	end,
})
