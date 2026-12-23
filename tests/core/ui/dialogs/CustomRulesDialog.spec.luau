--!strict
-- Rodustry: original file (GPL-3.0).
-- CustomRulesDialog against upstream's: the "rules" case of tools/extract/VectorsArcMapDialogs.java.
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local Button = require("../../../../src/core/arc/scene/ui/Button")
local CheckBox = require("../../../../src/core/arc/scene/ui/CheckBox")
local Color = require("../../../../src/core/arc/graphics/Color")
local ContentType = require("../../../../src/core/ctype/ContentType")
local CustomRulesDialog = require("../../../../src/core/ui/dialogs/CustomRulesDialog")
local Fonts = require("../../../../src/core/ui/Fonts")
local JsonIO = require("../../../../src/core/io/JsonIO")
local Log = require("../../../../src/core/arc/util/Log")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local Rules = require("../../../../src/core/game/Rules")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Team = require("../../../../src/core/game/Team")
local TextField = require("../../../../src/core/arc/scene/ui/TextField")
local Vars = require("../../../../src/core/Vars") :: any
local Weather = require("../../../../src/core/type/Weather") :: any
local SpawnGroup = require("../../../../src/core/game/SpawnGroup") :: any
local UnitTypes = require("../../../../src/core/content/UnitTypes") :: any
local Weathers = require("../../../../src/core/content/Weathers") :: any
local screens = require("../../../screens")

local tell = dialogs.tell

-- Every element of the last tree.
local function each(run: (any) -> ())
	local all = {}
	local i = 0
	while screens.element(i) ~= nil do
		table.insert(all, screens.element(i))
		i += 1
	end
	for _, e in all do
		run(e)
	end
end

-- Writes a number of its own in every field but the first.
local function fill(text: (number) -> string)
	local n = 0
	local valid = ""
	each(function(e)
		if Obj.instanceOf(e, TextField) then
			n += 1
			if n > 1 then
				e:setText(text(n))
				e:change()
				valid ..= if e:isValid() then "1" else "0"
			end
		end
	end)
	tell(valid)
end

return keep({}, {
	["every rule, what's searched for, the weather, and a menu that copies and resets them"] = function()
		local rules: any
		local built = ""
		local rand: any = Mathf.rand
		local seeds = { rand.seed0hi, rand.seed0lo, rand.seed1hi, rand.seed1lo }
		local names = {}

		local function build()
			Vars.ui = dialogs.asking()
			-- a field keeps only what its font has
			local letter = Fonts.def:getData():getGlyph(string.byte("b"))
			for _, ch in { string.byte("ghijklmnopqrstuvwxyz.-", 1, -1) } do
				Fonts.def:getData():setGlyph(ch, letter)
			end
			Vars.ui.picker = {
				showColor = function(_: any, color: any, cons: (any) -> ())
					tell("picks " .. color:toString())
					cons(Color.valueOf("336699cc"))
				end,
			}
			Log.logger = function(level: any, text: string)
				tell(`{level.name} {string.split(text, "\n")[1]}`)
			end
			for _, planet in Vars.content:planets() do
				names[planet] = planet.localizedName
				planet.localizedName = planet.name
			end
			dialogs.items()
			for _, weather in Vars.content:getBy(ContentType.weather) do
				names[weather] = weather.localizedName
				weather.localizedName = weather.name
			end
			rand:setSeed(5)
			rules = Rules.new()
			rules.spawns = Seq.with(SpawnGroup.new(UnitTypes.dagger))
			rules.weather:add(Weather.WeatherEntry.new(Weathers.rain))
			rules.weather:add(Weather.WeatherEntry.new())
			rules.weather:get(1).weather = nil
			dialogs.all = { CustomRulesDialog.new(), CustomRulesDialog.new(true) }
			for _, dialog in dialogs.all do
				for _, name in { "bannedBlocks", "bannedUnits" } do
					local had = dialog[name]
					local count = Vars.content:getBy(had.type):select(had.pred).size
					built ..= `{tostring(had.title:getText())} {had.type.name} {count} `
					function had.showSet(_: any, set: any)
						tell(`bans {set.size}`)
					end
				end
			end
		end

		local ok, thrown = pcall(dialogs.playMaps, "rules", build, {
			built = function()
				tell(string.sub(built, 1, -2))
			end,
			rules = function(v: number)
				dialogs.all[v + 1]:showRules(rules, function(): any
					tell("resets")
					local made = Rules.new()
					made.waves = true
					made.winWave = 7
					return made
				end)
			end,
			json = function()
				tell(JsonIO.write(rules))
			end,
			turn = function()
				each(function(e)
					if Obj.instanceOf(e, CheckBox) then
						e:fireClick()
					end
				end)
			end,
			fill = function(v: number)
				fill(function(n)
					return Num.floatToString(v + n)
				end)
			end,
			fillint = function(v: number)
				fill(function(n)
					return tostring(v + n)
				end)
			end,
			every = function(v: number)
				fill(function()
					return dialogs.vectors("mapdialogs").texts[v + 1]
				end)
			end,
			light = function()
				each(function(e)
					if getmetatable(e) == Button then
						e:fireClick()
					end
				end)
			end,
			team = function(v: number)
				rules.defaultTeam = Team.baseTeams[v + 1]
			end,
			added = function(v: number)
				local d = dialogs.all[v + 1]
				local function told(f: number)
					tell(Num.floatToString(f))
				end
				d.additionalSetup:add(function()
					d:category("abc")
					d:number("@abc", true, told, function(): number
						return 2.5
					end, function(): boolean
						return true
					end)
					d:number("@cab", told, function(): number
						return 3
					end, function(): boolean
						return false
					end)
					tell("adds " .. d.currentName)
				end)
			end,
			seed = function(v: number)
				rand:setSeed(v)
			end,
		})
		for content, name in names do
			content.localizedName = name
		end
		rand.seed0hi, rand.seed0lo, rand.seed1hi, rand.seed1lo = table.unpack(seeds)
		if not ok then
			error(thrown, 0)
		end
	end,
})
