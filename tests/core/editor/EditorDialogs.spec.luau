--!strict
-- Rodustry: original file (GPL-3.0).
-- The editor's dialogs against data/upstream/vectors/editor-dialogs.json (tools/extract/VectorsEditorDialogs.java): the
-- scene's whole tree and drawing after every step of each case.
local fs = require("@lune/fs")
local dialogs = require("../../dialogs")
local json = require("../../../tools/json")
local BannedContentDialog = require("../../../src/core/editor/BannedContentDialog")
local BaseDialog = require("../../../src/core/ui/dialogs/BaseDialog")
local Class = require("../../../src/core/java/Class")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local GameState = require("../../../src/core/core/GameState")
local JavaEnum = require("../../../src/core/java/JavaEnum")
local MapLoadDialog = require("../../../src/core/editor/MapLoadDialog")
local MapResizeDialog = require("../../../src/core/editor/MapResizeDialog")
local ObjectSet = require("../../../src/core/arc/struct/ObjectSet")
local Planets = require("../../../src/core/content/Planets")
local Num = require("../../../src/core/java/Num")
local PlanetGenerator = require("../../../src/core/maps/generators/PlanetGenerator")
local PlanetGrid = require("../../../src/core/graphics/g3d/PlanetGrid")
local Sector: any = require("../../../src/core/type/Sector")
local SectorGenerateDialog = require("../../../src/core/editor/SectorGenerateDialog")
local Seq = require("../../../src/core/arc/struct/Seq")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/editor-dialogs.json"))
local f32 = Num.f32
local tell = dialogs.tell

local function banned(name: string, type: any, every: number, typed: { string })
	dialogs.hosted(vectors, function()
		local had = {}
		for _, u in Vars.content:getBy(type) do
			if u.id % 17 == 3 or u.id % 9 == 3 then
				had[u] = { u.uiIcon, u.localizedName }
				u.uiIcon = (Core.atlas :: any):find(u.name)
				u.localizedName = u.name
			end
		end
		local dialog: any
		local set = ObjectSet.new()
		local ok, e = pcall(dialogs.play, vectors.cases[name], typed, function()
			dialog = BannedContentDialog.new("@bannedblocks", type, function(u): boolean
				return u.id % every == 3
			end)
		end, {
			show = function()
				dialog:showSet(set)
			end,
			tell = function()
				for _, u in set:toSeq():sort() do
					tell(u.name)
				end
			end,
		})
		for u, was in had do
			u.uiIcon, u.localizedName = was[1], was[2]
		end
		if not ok then
			error(e, 0)
		end
	end)
end

local SEARCHES = { "", "Ab", "  b   c  ", "-", "zz" }

return {
	["a dialog is Java's, and pauses the game while it's open"] = function()
		dialogs.hosted(vectors, function()
			-- Java's case has a class of its own, for what is protected.
			local Paused: any = setmetatable({}, BaseDialog)
			Paused.__index, Paused.__newindex = Paused, (BaseDialog :: any).__newindex
			Class.define(
				Paused,
				{ name = "Paused", kind = "class", super = "mindustry.ui.dialogs.BaseDialog", opaque = true }
			)
			local d: any
			dialogs.play(vectors.cases.base, {}, function()
				d = setmetatable({}, Paused)
				BaseDialog.construct(d, "a title")
				d.cont:add("abc")
				d:addCloseButton()
				d.shouldPause = true
				d:onResize(function()
					tell("resized")
				end)
			end, {
				show = function()
					d:show()
				end,
				hide = function()
					d:hide()
				end,
				overlay = function()
					d:makeButtonOverlay()
				end,
				color = function(v)
					d:setTitleColor(Color.new(v, 0.5, 0.25, 1))
				end,
				state = function(v)
					Vars.state:set(JavaEnum.values(GameState.State)[v + 1])
				end,
				tell = function()
					tell(Vars.state:getState().name)
				end,
				close = function(v)
					d:addCloseButton(v)
				end,
			})
		end)
	end,

	["a map's new size is asked for as Java does"] = function()
		dialogs.hosted(vectors, function()
			local size = 0
			local vars = Vars :: any
			vars.editor = {
				width = function(): number
					return size
				end,
				height = function(): number
					return size + 13
				end,
			}
			local d: any
			local typed = { "", "49", "50", "800", "801", "123", "-7", "ab", "0", "-", "99999" }
			dialogs.play(vectors.cases.resize, typed, function()
				d = MapResizeDialog.new(tell)
			end, {
				world = function(v)
					size = v
				end,
				show = function()
					d:show()
				end,
			})
		end)
	end,

	["the map to load is asked for as Java does"] = function()
		dialogs.hosted(vectors, function()
			local vars = Vars :: any
			local maps = Seq.new()
			vars.maps = {
				all = function(): any
					return maps
				end,
			}
			local d: any
			dialogs.play(vectors.cases.load, {}, function()
				d = MapLoadDialog.new(function(map)
					tell(map:name())
				end)
			end, {
				maps = function(v)
					maps:clear()
					for i = 0, v - 1 do
						maps:add({
							name = function(): string
								return string.rep("map abc ", i % 3 + 1) .. i
							end,
							safeTexture = function(): any
								return (Core.atlas :: any):find("error").texture
							end,
						})
					end
				end,
				show = function()
					d:show()
				end,
			})
		end)
	end,

	["a sector to generate is asked for as Java does"] = function()
		dialogs.hosted(vectors, function()
			-- The dump's planets have no sectors of the port's, nor generators, of which this asks for a sector's size.
			local had = {}
			for _, planet in Vars.content:planets() do
				had[planet] = { planet.localizedName, planet.sectors, planet.generator }
				planet.localizedName = planet.name
			end
			for planet, make in
				{
					[(Planets :: any).erekir] = { 2, f32(f32(f32(2000 * f32(1.07)) * 6) / 5) },
					[(Planets :: any).serpulo] = { 3, 3200 },
				} :: any
			do
				local presets = planet.sectors
				planet.generator = setmetatable({
					getSizeScl = function(): number
						return make[2]
					end,
				}, PlanetGenerator)
				planet.sectors = Seq.new()
				for _, tile in PlanetGrid.create(make[1]).tiles do
					local sector = Sector.new(planet, tile)
					sector.preset = presets:get(sector.id).preset
					planet.sectors:add(sector)
				end
			end
			local vars = Vars :: any
			vars.world = {
				loadSector = function(_self, sector, params)
					tell(sector.planet.name, sector.id, params.seedOffset, params.saveInfo, sector.preset == nil)
				end,
			}
			vars.logic = {
				reset = function()
					tell("reset")
				end,
			}
			local tags = StringMap.new()
			vars.editor = {
				tags = tags,
				clearOp = function()
					tell("clear")
				end,
				updateRenderer = function()
					tell("renderer")
				end,
				load = function(_self, run)
					tell("load")
					run()
				end,
			}
			local d: any
			local typed = { "", "0", "1", "17", "-1", "271", "272", "99999", "ab", "15", "-8" }
			local ok, e = pcall(dialogs.play, vectors.cases.sector, typed, function()
				d = SectorGenerateDialog.new()
			end, {
				show = function()
					d:show()
				end,
				tell = function()
					tell(tags:get("genfilters") or "null", Vars.state.rules.sector == nil)
					for _, i in { 0, 15, 17 } do
						local preset = (Planets :: any).serpulo.sectors:get(i).preset
						tell(if preset == nil then "null" else preset.name)
					end
				end,
			})
			for planet, was in had do
				planet.localizedName, planet.sectors, planet.generator = was[1], was[2], was[3]
			end
			if not ok then
				error(e, 0)
			end
		end)
	end,

	["the blocks to ban are asked for as Java does"] = function()
		banned("blocks", ContentType.block, 17, SEARCHES)
	end,

	["the units to ban are asked for as Java does"] = function()
		banned("units", ContentType.unit, 9, SEARCHES)
	end,
}
