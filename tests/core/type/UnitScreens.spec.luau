--!strict
-- Rodustry: original file (GPL-3.0).
-- What a unit shows of itself against data/upstream/vectors/units-screens.json (tools/extract/VectorsUnitsScreens.java):
-- UnitType.display's table with its bars, payloads and who commands the unit, the abilities' panels, and the count beside
-- the items that a player's unit carries.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")
local scenes = require("../../scenes")
local screens = require("../../screens")
local BuildPayload = require("../../../src/core/world/blocks/payloads/BuildPayload")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentLoader = require("../../../src/core/core/ContentLoader")
local ContentType = require("../../../src/core/ctype/ContentType") :: any
local Core = require("../../../src/core/arc/Core") :: any
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local EnergyFieldAbility = require("../../../src/core/entities/abilities/EnergyFieldAbility")
local Font = require("../../../src/core/arc/graphics/g2d/Font")
local Fonts = require("../../../src/core/ui/Fonts")
local GameState = require("../../../src/core/core/GameState")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local LogicAI = require("../../../src/core/ai/types/LogicAI")
local Num = require("../../../src/core/java/Num")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Settings = require("../../../src/core/arc/Settings")
local ShieldArcAbility = require("../../../src/core/entities/abilities/ShieldArcAbility")
local Team = require("../../../src/core/game/Team") :: any
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion")
local Tile = require("../../../src/core/world/Tile")
local Time = require("../../../src/core/arc/util/Time")
local UnitPayload = require("../../../src/core/world/blocks/payloads/UnitPayload")
local Vars = require("../../../src/core/Vars") :: any

local vectors = json.decode(fs.readFile("data/upstream/vectors/units-screens.json"))
local f32 = Num.f32

local online = false

-- Runs as the recorder's cases do. The content is this spec's own.
local content: any = nil
local function hosted(run: () -> ())
	screens.hosted(vectors, function()
		Core.bundle = I18NBundle.createEmptyBundle()
		local map = ObjectMap.new()
		for key, text in vectors.bundle do
			map:put(key, text)
		end
		Core.bundle:setProperties(map)
		Core.settings = Settings.new()
		if content == nil then
			content = ContentLoader.new()
			Vars.content = content
			content:createBaseContent()
			content:init()
		end
		Vars.content = content
		Vars.state = GameState.new()
		Vars.renderer = { pixelate = false }
		Vars.net = {
			active = function()
				return online
			end,
		}
		for _, name in { "item", "unit", "block" } do
			for _, shown in content:getBy(ContentType[name]) do
				shown.uiIcon = Core.atlas:find(shown.name .. "-shown")
				shown.fullIcon = Core.atlas:find(shown.name .. "-full")
				shown.localizedName = shown.name
			end
		end
		for _, type_ in Vars.content:units() do
			type_.itemCircleRegion = Core.atlas:find("ring-item")
		end
		-- Java's side puts this text in Fonts' map, where the port keeps characters only.
		local emoji = Fonts.getUnicodeStr
		Fonts.getUnicodeStr = function(name: string): string
			return if name == "micro-processor" then "bc" else emoji(name)
		end
		online = false
		local ok, err = pcall(run)
		Fonts.getUnicodeStr = emoji
		if not ok then
			error(err, 0)
		end
	end)
end

local function unit(name: string): any
	local type_ = Vars.content:unit(name)
	local made = type_:create(Team.sharded)
	made.health = f32(type_.health * 0.75)
	return made
end

local function display(case: string, u: any)
	screens.play(vectors.cases[case], function(root)
		u.type:display(u, root)
		root:add("after")
	end, {
		health = function(v)
			u.health = f32(v * u.maxHealth)
		end,
		shield = function(v)
			u.shield = v
		end,
		flag = function(v)
			u.flag = v
		end,
		data = function(v)
			for _, a in u.abilities do
				a.data = v
			end
		end,
		block = function(v)
			local name = if v < 1 then "copper-wall" elseif v < 2 then "router" else "titanium-wall-large"
			u.payloads:add(BuildPayload.new(Vars.content:block(name), Team.sharded))
		end,
		unit = function(v)
			u.payloads:add(UnitPayload.new(unit(if v < 1 then "dagger" else "nova")))
		end,
		drop = function()
			u.payloads:clear()
		end,
	})
end

return keep({ Core, Vars }, {
	["a unit's table has its icon, its name and its health"] = function()
		hosted(function()
			display("plain", unit("dagger"))
		end)
	end,

	["the shields of a force field and of an arc have bars"] = function()
		hosted(function()
			display("field", unit("quasar"))
			display("arc", unit("tecta"))
			local arcs = unit("tecta")
			arcs.abilities = { arcs.abilities[1], ShieldArcAbility.new() }
			display("arcs", arcs)
		end)
	end,

	["a carrier shows how much it carries, and each payload"] = function()
		hosted(function()
			display("carrier", unit("quad"))
			local quad = Vars.content:unit("quad")
			local capacity = quad.payloadCapacity
			quad.payloadCapacity = 0
			display("empty", unit("quad"))
			quad.payloadCapacity = capacity
			display("both", unit("oct"))
		end)
	end,

	["a player's unit has the player's name, and others who last commanded them"] = function()
		hosted(function()
			local color = Color.new(0.5, 0.25, 1, 1)
			local player = {
				components = { PlayerComp = true },
				coloredName = function(): string
					return `[#{string.upper(color:toString())}]cab`
				end,
			}
			local u = unit("alpha")
			u.controller = player
			u.lastCommanded = "bab"
			display("player", u)
			online = true
			display("playerOnline", u)
			display("uncommanded", unit("dagger"))
		end)
	end,

	["a processor's unit says whose it is, where that is, and its flag"] = function()
		hosted(function()
			for i = 0, 15 do
				online = i % 2 == 1
				local asked = i // 2 % 2 == 1
				Core.settings:put("mouseposition", asked and i < 8)
				Core.settings:put("position", asked and i >= 8)
				local u = unit("flare")
				local ai = LogicAI.new()
				if i // 4 % 2 == 1 then
					ai.controller = Vars.content:block("micro-processor"):newBuilding()
					ai.controller.tile = Tile.new(i * 13, 200 - i * 7)
					if i ~= 7 then
						ai.controller.lastAccessed = "[#ff0000]abc cab"
					end
				end
				u:setController(ai)
				u.lastCommanded = "nobody"
				display(`logic{i}`, u)
			end
		end)
	end,

	["every ability's panel is Java's"] = function()
		hosted(function()
			screens.play(vectors.cases.panels, function(root)
				for _, type_ in Vars.content:units() do
					local any, energy = false, false
					for _, a in type_.abilities do
						any = true
						energy = energy or EnergyFieldAbility.instanceOf(a)
					end
					if any and not energy then
						for _, a in type_.abilities do
							a:displayTable(root)
						end
						root:row()
					end
				end
			end, {})
		end)
	end,

	["the count of the items a player's unit carries"] = function()
		hosted(function()
			local clock = Time.time
			Fonts.outline = Font.new(
				Font.FontData.new(scenes.fontFile(vectors.digits), false),
				TextureRegion.newInt((Fonts.def :: any):getRegion().texture, 16, 32, 256, 256),
				true
			)
			local u = unit("mono")
			u.isLocal = function(): boolean
				return true
			end
			u.x, u.y = 30.25, -14.5
			u.rotation, u.itemTime = 0, 0
			Time.time = 0
			local ok, e = pcall(screens.play, vectors.cases.carried, function() end, {
				amount = function(v)
					u.stack:set(Vars.content:item(if v % 2 == 0 then "copper" else "lead"), v)
				end,
				time = function(v)
					u.itemTime = v
				end,
				rotation = function(v)
					u.rotation = v
				end,
				clock = function(v)
					Time.time = v
				end,
				pixelate = function(v)
					Vars.renderer.pixelate = v > 0
				end,
				items = function()
					u.type:drawUnitItems(u)
					Draw.reset()
				end,
			})
			Time.time = clock
			assert.equal(if ok then nil else e, nil)
		end)
	end,
})
