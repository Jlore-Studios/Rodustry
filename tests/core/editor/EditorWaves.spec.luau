--!strict
-- Rodustry: original file (GPL-3.0).
-- The dialog of a map's waves against data/upstream/vectors/editor-waves.json (tools/extract/VectorsEditorWaves.java): the
-- scene's whole tree and drawing after every step, the graph's among them, and the groups.
local fs = require("@lune/fs")
local assert = require("../../assert")
local dialogs = require("../../editordialogs")
local json = require("../../../tools/json")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Button = require("../../../src/core/arc/scene/ui/Button")
local ClickListener = require("../../../src/core/arc/scene/event/ClickListener")
local ContentLoader = require("../../../src/core/core/ContentLoader")
local Core = require("../../../src/core/arc/Core")
local InputEvent = require("../../../src/core/arc/scene/event/InputEvent")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local Maps = require("../../../src/core/maps/Maps") :: any
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Seq = require("../../../src/core/arc/struct/Seq")
local SpawnGroup = require("../../../src/core/game/SpawnGroup") :: any
local StringMap = require("../../../src/core/arc/struct/StringMap")
local StatusEffects = require("../../../src/core/content/StatusEffects") :: any
local Team = require("../../../src/core/game/Team") :: any
local TextField = require("../../../src/core/arc/scene/ui/TextField")
local Tile = require("../../../src/core/world/Tile") :: any
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any
local WaveInfoDialog = require("../../../src/core/editor/WaveInfoDialog")
local WaveSpawner = require("../../../src/core/ai/WaveSpawner") :: any
local Waves = require("../../../src/core/game/Waves") :: any
local World = require("../../../src/core/core/World") :: any

local vectors = dialogs.shared(json.decode(fs.readFile("data/upstream/vectors/editor-waves.json")))
local tell = dialogs.tell

local W, H = 6, 5

local function group(type_: any, begin: number, stop: number, spacing: number): any
	local out = SpawnGroup.new(type_)
	out.begin = begin
	out["end"] = stop
	out.spacing = spacing
	return out
end

local function rules(n: number): any
	local out = Seq.new()
	if n == 1 then
		local dagger = group(UnitTypes.dagger, 4, 10, 1)
		local flare = group(UnitTypes.flare, 2, SpawnGroup.never, 3)
		local mace = group(UnitTypes.mace, 2, 40, 2)
		dagger.unitScaling = 2
		dagger.max = 30
		flare.shields = 20.700000762939453
		flare.shieldScaling = 5
		flare.effect = StatusEffects.boss
		flare.unitScaling = 0
		mace.effect = StatusEffects.none
		mace.spawn = Point2.pack(1, 2)
		mace.team = Team.crux
		mace.unitAmount = 3
		mace.unitScaling = 0.699999988079071
		out:addAll({
			dagger,
			flare,
			mace,
			group(UnitTypes.horizon, 1, 5, 1),
			group(UnitTypes.horizon, 1, 5, 1),
		})
	elseif n == 2 then
		out:add(group(UnitTypes.fortress, 0, 3, 1))
	end
	return out
end

local function spawns(n: number)
	local tiles = Vars.world:resize(W, H)
	for i = 0, W * H - 1 do
		local x, y = i % W, i // W
		tiles:set(x, y, Tile.new(x, y, Blocks.stone, if i < n then Blocks.spawn else Blocks.air, Blocks.air))
	end
end

local function plain(e: any): boolean
	return getmetatable(e) == Button
end

local function click(n: number, button: any)
	local card = dialogs.all(Button, plain)[n + 1]
	for _, l in card:getListeners() do
		if Obj.instanceOf(l, ClickListener) and l:getButton() == button then
			l:clicked(InputEvent.new(), -1, -1)
		end
	end
end

return {
	["a map's waves are shown, sorted, found and edited as in Java"] = function()
		-- Java's content wasn't initialized, which makes one more unit, and the graph's colors go by how many there are. An
		-- earlier spec can have left one that is.
		Vars.content = ContentLoader.new()
		Vars.content:createBaseContent()
		local typed = {
			"",
			"3",
			"0",
			"12",
			"2.5",
			"x",
			"0.25",
			"[{type:nova,begin:3,end:7,scaling:2,max:9},{type:zenith,effect:shocked,shields:12,spawn:65538,team:2}]",
			"[abc",
			"[]",
			"abc",
			"[{type:nothing}]",
			"7",
			"1",
		}
		local spawner = Vars.spawner
		local waves: any
		local ok, e = pcall(dialogs.acting, vectors, "waves", typed, function()
			(Core :: any).bundle:setProperties(StringMap.of("waves.none", string.rep("abc ", 20)))
			Vars.world = World.new()
			Vars.maps = setmetatable({}, Maps)
			Vars.spawner = WaveSpawner.new()
			for _, effect in Vars.content:statusEffects() do
				effect.localizedName = `a {effect.name}`
			end
			UnitTypes.horizon.localizedName = "abc abc abc abc abc"
			spawns(0)
			waves = WaveInfoDialog.new()
		end, {
			show = function()
				waves:show()
			end,
			rules = function(v)
				Vars.state.rules.spawns = rules(v)
			end,
			spawns = spawns,
			card = function(v)
				click(v, KeyCode.mouseLeft)
			end,
			middle = function(v)
				click(v, KeyCode.mouseMiddle)
			end,
			random = function()
				local before = waves.groups
				local copy = before:copy()
				-- Java's waves are of a difficulty that its vectors can't show
				local generate = Waves.generate
				local difficulty: number?
				function Waves.generate(asked: number, ...: any): any
					difficulty = difficulty or asked
					return generate(asked, ...)
				end
				local clicked, why =
					pcall(waves.buttons:getChildren():get(2).fireClick, waves.buttons:getChildren():get(2))
				Waves.generate = generate
				if not clicked then
					error(why, 0)
				end
				assert.equal(difficulty, Num.f32(0.1))
				tell(before.size, waves.groups ~= before and waves.groups.size > 3)
				tell(waves.tableField:getChildren().size == waves.groups.size)
				waves.groups = copy
				waves:buildGroups()
			end,
			long = function()
				for _, field in dialogs.all(TextField) do
					field:setProgrammaticChangeEvents(false)
					field:appendText(string.rep("3", 20))
					tell(#field:getText())
				end
			end,
			tell = function()
				tell(
					Vars.maps:writeWaves(waves.groups),
					waves.groups:indexOf(waves.expandedGroup, true),
					Vars.state.rules.spawns == waves.groups
				)
			end,
		})
		Vars.spawner = spawner
		if not ok then
			error(e, 0)
		end
	end,
}
