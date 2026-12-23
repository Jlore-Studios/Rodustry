--!strict
-- Rodustry: original file (GPL-3.0).
-- What a second reading of the port next to upstream's Java found to differ, held to Java's:
-- tools/extract/VectorsUnitsReading.java says what each case is.
local fs = require("@lune/fs")

local assert = require("../assert")
local json = require("../../tools/json")
local keep = require("../keep")

local BuildPayload = require("../../src/core/world/blocks/payloads/BuildPayload") :: any
local ByteArrayInputStream = require("../../src/core/java/ByteArrayInputStream") :: any
local ContentLoader = require("../../src/core/core/ContentLoader")
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local EntityMapping = require("../../src/core/gen/EntityMapping") :: any
local I18NBundle = require("../../src/core/arc/util/I18NBundle") :: any
local ItemModule = require("../../src/core/world/modules/ItemModule") :: any
local Items = require("../../src/core/content/Items") :: any
local ItemStack = require("../../src/core/type/ItemStack") :: any
local InputStreamReader = require("../../src/core/java/InputStreamReader") :: any
local Item = require("../../src/core/type/Item") :: any
local JsonIO = require("../../src/core/io/JsonIO") :: any
local Locale = require("../../src/core/java/Locale") :: any
local MapLocales = require("../../src/core/type/MapLocales") :: any
local MapObjectives = require("../../src/core/game/MapObjectives") :: any
local Num = require("../../src/core/java/Num") :: any
local Planets = require("../../src/core/content/Planets") :: any
local Settings = require("../../src/core/arc/Settings") :: any
local StringMap = require("../../src/core/arc/struct/StringMap") :: any
local Team = require("../../src/core/game/Team") :: any
local Teams = require("../../src/core/game/Teams") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local UnitType = require("../../src/core/type/UnitType") :: any
local UnitTypes = require("../../src/core/content/UnitTypes") :: any
local Vars = require("../../src/core/Vars") :: any

local f32 = Num.f32

local vectors = json.decode(fs.readFile("data/upstream/vectors/units-reading.json"))

-- The parts of a file handle that a bundle uses, over a file's text.
local function handle(text: string): any
	local self = {}
	function self.name(_: any): string
		return "bundle"
	end
	self.path = self.name
	function self.exists(_: any): boolean
		return true
	end
	function self.sibling(_: any, _other: string): any
		return self
	end
	function self.read(_: any): any
		return ByteArrayInputStream.new(buffer.fromstring(text))
	end
	function self.reader(_: any, charset: string): any
		return InputStreamReader.new(self:read(), charset)
	end
	return self
end

-- The base game's content, as the recorder makes it.
local function load()
	Core.settings = Settings.new()
	Core.settings:setJson(JsonIO.json)
	Vars.init()
	Vars.content = ContentLoader.new()
	Vars.content:createBaseContent()
	Vars.content:init()
end

return keep({ Core, Time, Vars }, {
	["a sector's icon is a character, and one that isn't known the character 0"] = function()
		load()
		local sector = Planets.serpulo.sectors:get(3)
		sector.info.icon = "power"
		assert.equal(utf8.codepoint(sector:iconChar(), 1), vectors["sector icon"][1])
		sector.info.icon = "no-such-icon"
		assert.equal(utf8.codepoint(sector:iconChar(), 1), vectors["sector icon unknown"][1])
	end,

	["Item.getAllOres has the item of each ore, in the blocks' order"] = function()
		load()
		local names = {}
		for _, item in Item.getAllOres() do
			table.insert(names, item.name)
		end
		assert.equal(table.concat(names, " "), table.concat(vectors["item ores"], " "))
	end,

	["a marker's text is the phone's, on a phone, where the map or the bundle has one"] = function()
		load()
		Core.settings:put("locale", "en")
		local at = 0
		for _, phone in { false, true } do
			for has = 0, 15 do
				local texts = (if bit32.btest(has, 4) then "key.mobile = bundle mobile\n" else "")
					.. (if bit32.btest(has, 8) then "key = bundle\n" else "")
				Core.bundle = I18NBundle.createBundle(handle(texts), Locale.ENGLISH)
				local map = StringMap.new()
				if bit32.btest(has, 1) then
					map:put("key.mobile", "map mobile")
				end
				if bit32.btest(has, 2) then
					map:put("key", "map")
				end
				Vars.state.mapLocales = MapLocales.new()
				Vars.state.mapLocales:put("en", map)
				Vars.mobile = phone
				at += 1
				local label = `phone {phone}, texts {has}`
				assert.equal(MapObjectives.ObjectiveMarker.fetchText("@key"), vectors["marker texts"][at], label)
			end
		end
	end,

	["a stack is enough when it has the float product, rounded"] = function()
		load()
		for tenths = 1, 19 do
			local multiplier = f32(tenths / 10)
			local least = {}
			for amount = 1, 60 do
				local items = ItemModule.new()
				while not items:has({ ItemStack.new(Items.copper, amount) }, multiplier) do
					items:add(Items.copper, 1)
				end
				table.insert(least, items:get(Items.copper))
			end
			assert.equal(least, vectors["stacks enough"][tenths], `times {multiplier}`)
		end
	end,

	["a unit's research costs the whole part of the float product"] = function()
		load()
		for tenths = 1, 19 do
			local costs = {}
			for amount = 1, 60 do
				local unit = UnitType.new(`reading-{tenths}-{amount}`)
				function unit.getRequirements(_: any): any
					return ItemStack.with(Items.copper, amount * 10)
				end
				unit.researchCostMultiplier = f32(tenths / 10)
				local out = unit:researchRequirements()
				table.insert(costs, if #out == 0 then 0 else out[1].amount)
			end
			assert.equal(costs, vectors["research cost"][tenths], `times {tenths / 10}`)
		end
	end,

	["a team counts its clusters again once more than ten ticks have passed, as floats add"] = function()
		load()
		local unit = UnitTypes.dagger:create(Team.sharded)
		local counts = {}
		for i = 0, 59 do
			local data = Teams.TeamData.new(Team.sharded)
			data.units:add(unit)
			Time.time = f32(1014 + f32(i / 7))
			unit:set(0, 0)
			data:getClustered(0, 0)
			Time.time = f32(Time.time + 10)
			unit:set(4000, 4000)
			table.insert(counts, data:getClustered(4000, 4000))
		end
		assert.equal(counts, vectors.clustered)
	end,

	["a module's sum is rounded at each item"] = function()
		load()
		local sums = {}
		for i = 0, 39 do
			local items = ItemModule.new()
			for _, item in Vars.content:items() do
				items:add(item, (i * 13 + item.id * 7) % 97)
			end
			local sum = items:sum(function(item: any, amount: number): number
				return f32(amount * f32(f32(0.1) + f32(item.id * f32(0.03))))
			end)
			table.insert(sums, Num.floatToIntBits(sum))
		end
		assert.equal(sums, vectors["item sums"])
	end,

	["a mod's unit type isn't the entity of the base game's by that name"] = function()
		load()
		local base, name, entity = table.unpack(vectors["dagger entities"])
		assert.truthy(UnitTypes.dagger.constructor == EntityMapping.map(base), base)
		Vars.content:setCurrentMod({ name = "reading" })
		local unit = UnitType.new("dagger")
		Vars.content:setCurrentMod(nil)
		assert.equal(unit.name, name)
		assert.truthy(unit.constructor == EntityMapping.map(entity), entity)
	end,

	["a carried building's layers are rounded at each step, so they tie where Java's do"] = function()
		local layers = {}
		for _, z in
			{
				20,
				29,
				29.8,
				30,
				30.1,
				30.5,
				31,
				34,
				35,
				35.0001,
				35.1,
				35.2,
				40,
				49.5,
				50,
				60,
				85,
				89,
				89.5,
				90,
				90.9,
				91,
				110,
			}
		do
			table.insert(layers, f32(z))
		end
		local beforeZ = Draw.z()
		for i, at in layers do
			local out = {}
			-- Draw.z skips a batch's own layer, zField. This one has none, so it hears of every layer, as Java's does.
			Core.batch = {
				z = function(_: any, z: number)
					table.insert(out, Num.floatToIntBits(z))
				end,
			}
			Draw.z(at)
			local payload = BuildPayload.new({
				payloadDraw = function()
					for _, z in layers do
						Draw.z(z)
					end
				end,
			})
			payload.drawShadow = function() end
			payload:draw()
			assert.equal(out, vectors["payload layers"][i], `carried at layer {at}`)
		end
		Draw.z(beforeZ)
	end,
})
