--!strict
-- Rodustry: original file (GPL-3.0).
-- MinimapRenderer against Java's by minimaps.json (tools/extract/VectorsRenderers.java): three worlds of every kind of
-- tile, each pixel of the picture as they load and as they change, and fourteen frames of each of what is drawn over it,
-- as the map in the corner and the big one, with fog, units, players, their pings, markers, spawns and attacks.
local assert = require("../../assert")
local AttackIndicators = require("../../../src/core/game/AttackIndicators")
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local BlockRenderer = require("../../../src/core/graphics/BlockRenderer")
local Color = require("../../../src/core/arc/graphics/Color")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local EventType: any = require("../../../src/core/game/EventType")
local Events: any = require("../../../src/core/arc/Events")
local Fill = require("../../../src/core/arc/graphics/g2d/Fill")
local FogRenderer = require("../../../src/core/graphics/FogRenderer")
local Fonts: any = require("../../../src/core/ui/Fonts")
local GameState: any = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local Icon: any = require("../../../src/core/gen/Icon")
local LAccess: any = require("../../../src/core/logic/LAccess")
local MapObjectives: any = require("../../../src/core/game/MapObjectives")
local Mat = require("../../../src/core/arc/math/Mat")
local MinimapRenderer = require("../../../src/core/graphics/MinimapRenderer")
local Num = require("../../../src/core/java/Num")
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local SpawnGroup: any = require("../../../src/core/game/SpawnGroup")
local Sprites = require("../../../src/view/Sprites")
local Team: any = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local TextureRegionDrawable = require("../../../src/core/arc/scene/style/TextureRegionDrawable")
local Seq = require("../../../src/core/arc/struct/Seq") :: any
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local frames = require("../../frames")
local gamefonts = require("../../gamefonts")
local json = require("../../../tools/json")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")

local f32 = Num.f32

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/minimaps.json"))

local function find(name: string): any
	return Vars.content:block(name)
end

-- The pixels that changed since the last time, against Java's; and the texture's picture is the pixmap's.
local function painted(map: any, was: { number }, want: { number }, where: string): string?
	local pixmap = map:getPixmap()
	local at = 1
	for i = 0, pixmap.width * pixmap.height - 1 do
		local x, y = i % pixmap.width, i // pixmap.width
		local now = pixmap:getRaw(x, y) % 4294967296
		if now ~= was[i + 1] then
			if want[at] ~= i or want[at + 1] ~= now then
				local before = string.format("%08x", was[i + 1])
				return `{where}: pixel {x}, {y} is {string.format("%08x", now)}, not {before}; Java's next is {want[at]}: {want[at + 1]}`
			end
			at += 2
			was[i + 1] = now
		end
	end
	if at <= #want then
		return `{where}: pixel {want[at]} did not change, Java {want[at + 1]}`
	end
	assert.equal(buffer.tostring(map:getTexture().image.pixels) == buffer.tostring(pixmap.pixels), true, where)
	return nil
end

local function change(map: any, op: { any })
	local world = Vars.world
	local kind, tile = op[1], world:tile(op[2], op[3])
	if kind == "block" then
		tile:setBlock(find(op[4]), Team.get(op[5]), op[6])
	elseif kind == "sort" then
		tile.build.sortItem = Vars.content:item("titanium")
	elseif kind == "wall" then
		tile:setBlock(find(op[4]))
	elseif kind == "floor" then
		tile:setFloor(find(op[4]):asFloor())
	elseif kind == "team" then
		tile.build:changeTeam(Team.malis)
	else
		assert.equal(kind, "seen")
		tile.build.wasVisible = not tile.build.wasVisible
		map:update(tile)
	end
end

-- For a host that keeps what it shows, the units are those that the tree has there, in the order of their group.
local function sameUnits(map: any, where: string): string?
	local function ids(): { number }
		local out = {}
		for i, unit in map.units do
			out[i + 1] = unit.id
		end
		return out
	end
	Groups.unit:updatePhysics()
	map:updateUnitArray()
	local tree = ids()
	Groups.unit:tree():clear()
	local scene = Core.scene
	Core.scene = { panes = {} }
	map:updateUnitArray()
	Core.scene = scene
	local kept = ids()
	local at: { [number]: number } = {}
	for i, unit in Groups.unit:copy(Seq.new()) do
		at[unit.id] = i
	end
	for i = 2, #kept do
		if at[kept[i - 1]] >= at[kept[i]] then
			return `{where}: {kept[i - 1]} comes before {kept[i]}`
		end
	end
	table.sort(tree)
	table.sort(kept)
	return if table.concat(tree, " ") ~= table.concat(kept, " ")
		then `{where}: units {table.concat(kept, " ")}, the tree's {table.concat(tree, " ")}`
		else nil
end

local function run(map: any, fog: any, list: any, w: any, name: string, failures: { string })
	local rules, world, state = Vars.state.rules, Vars.world, Vars.state
	local fogX = 0
	Groups.clear()
	rules.fog, rules.staticFog, rules.borderDarkness = false, false, w.border
	rules.objectives:clear()
	state.markers:clear()
	state.teams = Teams.new()
	Vars.player.team = Team.sharded
	-- VectorsRenderers.fog.
	local function visible(_self: any, team: any, x: number): boolean
		return not rules.fog or team:isAI() or math.clamp(x, 0, w.width - 1) >= fogX
	end
	Vars.fogControl = {
		isVisibleTile = visible,
		isDiscovered = function(_self: any, team: any): boolean
			return not rules.staticFog or not rules.fog or team:isAI()
		end,
		isVisible = function(self: any, team: any, x: number, _y: number): boolean
			return visible(self, team, World.toTile(x))
		end,
		getDiscovered = function(): any
			return nil
		end,
	}
	local tiles = world:resize(w.width, w.height)
	world:beginMapLoad()
	tiles:fill()
	local at = 0
	for _, tile in tiles do
		at += 1
		local cell = w.cells[at]
		local ground, wall = cell % 10, cell // 100
		tile:setFloor(find(vectors.grounds[ground + 1]):asFloor())
		tile:setOverlay(find(vectors.ores[cell // 10 % 10 + 1]))
		tile:setBlock(find(vectors.stones[wall + 1]))
		if ground == 6 or wall == 5 then
			at += 1
			tile.extraData = w.cells[at]
		end
	end
	assert.equal(at, #w.cells)
	world:endMapLoad()
	Events.fire(EventType.WorldLoadEvent.new())
	local was = table.create(w.width * w.height, 0)
	table.insert(failures, painted(map, was, w.loaded, `{name}, loaded`))

	local units: { any } = {}
	for i, entry in w.units do
		local unit = Vars.content:unit(entry[1]):create(Team.get(entry[2]))
		unit:set(f32(entry[3]), f32(entry[4]))
		unit.rotation = f32(entry[5])
		unit:add()
		units[i] = unit
	end
	for i, p in w.players do
		Groups.player:add({
			id = -i,
			name = p[1],
			color = Color.new(f32(p[2]), f32(p[3]), f32(p[4]), 1),
			x = f32(p[5]),
			y = f32(p[6]),
			pingTime = p[7],
			pingX = f32(p[8]),
			pingY = f32(p[9]),
			pingText = if p[10] == "" then nil else p[10],
			dead = function(): boolean
				return p[11]
			end,
			getX = function(self: any): number
				return self.x
			end,
			getY = function(self: any): number
				return self.y
			end,
			remove = function(self: any)
				Groups.player:remove(self)
			end,
			removed = function() end,
		})
	end
	local spawns: { any } = {}
	for i, spot in w.spawns do
		spawns[i] = world:tile(spot[1], spot[2])
	end
	Vars.spawner = {
		getSpawns = function(): { any }
			return spawns
		end,
	}
	local goal = MapObjectives.FlagObjective.new("flag", "text")
	for i = 0, 2 do
		local marker = MapObjectives.ShapeMarker.new(f32(w.marks[i * 2 + 1]), f32(w.marks[i * 2 + 2]))
		marker.minimap = if i == 1 then -1 else 0
		if i < 2 then
			goal.markers[i + 1] = marker
		else
			state.markers.mapMarkers:add(marker)
		end
	end
	rules.objectives.all:add(goal)
	-- One that waits for that one, so it shows nothing yet.
	local later = MapObjectives.FlagObjective.new("later", "text")
	local hidden = MapObjectives.ShapeMarker.new(50, 60)
	hidden.minimap = 0
	later.markers = { hidden }
	later:parent(goal)
	rules.objectives.all:add(later)
	local indicators = AttackIndicators.new()
	Vars.control = { indicators = indicators }

	local frame = frames.new(list)
	frame.buffers = { [fog:getStaticTexture()] = "static", [fog:getDynamicTexture()] = "dynamic" }
	local now: any
	Vars.ui = {
		editor = {
			isShown = function(): boolean
				return now.editor
			end,
		},
	}
	Vars.net = {
		active = function(): boolean
			return now.online
		end,
		client = function(): boolean
			return false
		end,
	}
	for f, want in w.frames do
		now = want
		local where = `{name}, frame {f}`
		Time.setDeltaProvider(function()
			return 1
		end)
		rules.fog, rules.staticFog, fogX = want.fog, want.static, want.fogX
		for _, op in want.ops do
			change(map, op)
		end
		Time.update()
		Time.delta = if (f - 1) % 3 == 0 then 0.75 else 2.5
		map:update()
		table.insert(failures, painted(map, was, want.pixels, where))

		for i = 1, 6, 2 do
			indicators:add(want.hits[i], want.hits[i + 1])
		end
		Time.delta = f32(want.hits[7])
		indicators:update()

		Vars.player.team = Team.get(want.team)
		Vars.renderer.showPings = want.pings
		Vars.mobile = want.mobile
		rules.waves, rules.hideSpawns = want.waves, want.hidden
		rules.spawns:clear()
		if want.spawns > 0 then
			rules.spawns:add(SpawnGroup.new(Vars.content:unit("dagger")))
		end
		rules.dropZoneRadius = f32(want.radius)
		rules.dynamicColor:set(f32(0.1), f32(0.2), f32(0.3), 1).a = if want.alpha == "NaN" then 0 / 0 else want.alpha
		Scl.setProduct(want.scl)
		Time.time, Time.globalTime = f32(want.time), f32(want.globalTime)
		if (f - 1) % 3 == 0 then
			map:zoomBy(f32(want.by))
		else
			map:setZoom(f32(want.by))
		end
		if not drawn.near(map:getZoom(), want.zoom) then
			table.insert(failures, `{where}: zoom {map:getZoom()}, Java {want.zoom}`)
		end
		local camera = Core.camera
		camera.position:set(f32(want.camera[1]), f32(want.camera[2]))
		camera:resize(f32(want.camera[3]), f32(want.camera[4]))
		camera:update()

		frame.projection, frame.noted = nil, { 0, 0, 0, 0 }
		list:begin()
		Draw.reset()
		Draw.z(0)
		Draw.proj(camera)
		Draw.trans(Mat.new():translate(3, 4))
		map:drawEntities(f32(want.at[1]), f32(want.at[2]), f32(want.at[3]), f32(want.at[4]), f % 2 == 0)
		if f % 2 == 1 then
			table.insert(failures, sameUnits(map, where))
		end
		-- How it leaves the batch.
		Fill.rect(10, 20, 30, 40)
		list:finish()
		table.insert(failures, frames.difference(where, frames.events(frame), want.drawn))
		Draw.trans(Mat.new())
		local region = map:getRegion()
		for i, value in { region.u, region.v, region.u2, region.v2 } do
			if math.abs(value - want.region[i]) > 1e-6 then
				table.insert(failures, `{where}: region's {i} is {value}, Java {want.region[i]}`)
			end
		end
		assert.equal(
			{ fog:getStaticTexture():getMagFilter().name, fog:getDynamicTexture():getMagFilter().name },
			want.filters,
			where
		)
	end
end

return keep({ Core, Vars, Time, Fonts, Icon, MinimapRenderer }, {
	["the map is Java's, and what is drawn over it"] = function()
		Vars.init()
		-- Not a client yet: what draws the blocks isn't here.
		Vars.headless = true
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.state = GameState.new()
		Vars.state:set(GameState.State.playing)
		local rules = Vars.state.rules
		rules.unitCap = 50
		local list = drawn.setupRenderer()
		Core.atlas = Sprites.atlas()
		local scl = Draw.sclField
		Draw.sclField = 1 / Core.atlas:find("scale_marker").width
		Fonts.outline = gamefonts.font("outline", gamefonts.world())
		Icon.units = TextureRegionDrawable.new(Core.atlas:find("router"))
		for _, names in { vectors.grounds, vectors.ores, vectors.stones } do
			for _, name in names do
				find(name):load()
			end
		end
		for _, name in { "dagger", "flare", "fortress", "crawler", "mono" } do
			Vars.content:unit(name).uiIcon = Core.atlas:find(name)
		end
		Vars.content:unit("crawler").drawMinimap = false
		Vars.player = { team = Team.sharded }
		local map: any, fog: any, blocks: any
		local _, registered = listeners.capture(function()
			Vars.indexer = BlockIndexer.new()
			Vars.world = World.new()
			-- As a game has: it says what is seen as it is placed.
			blocks = BlockRenderer.new()
			fog = FogRenderer.new()
			map = MinimapRenderer.new()
		end)
		Vars.renderer.fog, Vars.renderer.minimap, Vars.renderer.blocks = fog, map, blocks
		listeners.add(registered)
		local failures: { string } = {}
		local ok, err = xpcall(function()
			for i, w in vectors.worlds do
				run(map, fog, list, w, `world {i - 1}`, failures)
				-- As it found it.
				local font = Fonts.outline
				assert.equal({ font:usesIntegerPositions(), font:getScaleX() }, { true, 1 } :: { any })
			end

			-- With `later` the picture is made a few rows a frame, and is the same in the end, also where a tile changed
			-- before its row came or after.
			local function pixels(): string
				return buffer.tostring(map.pixmap.pixels)
			end
			local world = Vars.world
			Time.delta = 2.5
			buffer.fill(map.pixmap.pixels, 0, 0)
			MinimapRenderer.later = true
			Core.camera.position:set(80, 12 * 8)
			map:updateAll()
			assert.equal(pixels() == string.rep("\0", #pixels()), true)
			local steps = 0
			while map.made ~= nil do
				steps += 1
				map:update()
				if steps == 1 then
					assert.equal(
						map.pixmap:getRaw(3, map.pixmap.height - 1 - 12) ~= 0,
						true,
						"the camera's row is there"
					)
					world:tile(3, 12):setBlock(find(vectors.stones[2]))
					world:tile(5, 1):setFloor(find(vectors.grounds[3]):asFloor())
				end
				assert.truthy(steps < 1000)
			end
			map:update()
			local some = pixels()
			assert.equal(buffer.tostring(map:getTexture().image.pixels) == some, true)
			-- Whoever asks for the pixels has them all.
			map:updateAll()
			map:getPixmap()
			assert.equal(map.made, nil)
			assert.equal(pixels() == some, true)
			MinimapRenderer.later = false
			buffer.fill(map.pixmap.pixels, 0, 0)
			map:updateAll()
			assert.equal(pixels() == some, true)
			-- A host that says how many units may come has no more of them in a frame than that, in the order of the group.
			local many = {}
			for i = 1, 7 do
				many[i] = { x = 40, y = 40, hitSize = 8 }
			end
			local scene, group, comes = Core.scene, Groups.unit, MinimapRenderer.comes
			Core.scene, Groups.unit, map.units = { panes = {} }, many, Seq.new()
			Core.camera.position:set(40, 40)
			local came = {}
			for _, most in { 3, 3, 3, 3 } do
				MinimapRenderer.comes = most
				map:updateUnitArray()
				table.insert(came, map.units.size)
				assert.equal(map.units:get(map.units.size - 1) == many[map.units.size], true)
			end
			MinimapRenderer.comes = nil
			map.units:clear()
			map:updateUnitArray()
			table.insert(came, map.units.size)
			map.units:clear()
			Core.scene, Groups.unit, MinimapRenderer.comes = scene, group, comes
			assert.equal(came, { 3, 6, 7, 7, 7 })
			-- Another world on its way isn't painted over this one's picture.
			MinimapRenderer.later = true
			map:updateAll()
			world:resize(world:width() + 1, world:height())
			map:update()
			assert.equal(map.made, 0)
			world:resize(world:width() - 1, world:height())
			world.tiles:fill()
			map:reset()
			assert.equal(map.made, nil)
			MinimapRenderer.later = false
			map:updateAll()

			-- Far outside of the map's limits it is black, which is one color for each kind too: hardly any tile is asked by itself.
			rules.limitMapArea = true
			rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 2, 3, 5, 6
			local getDarkness, asked = world.getDarkness, 0
			world.getDarkness = function(...: any): number
				asked += 1
				return getDarkness(...)
			end
			map:updateAll()
			world.getDarkness = nil
			local limited = pixels()
			assert.equal(limited ~= some, true)
			assert.truthy(asked < world:width() * world:height() / 4, `{asked} tiles asked`)
			for _, at in world.tiles do
				map:updatePixel(at)
			end
			Time.delta = 2.5
			map:update()
			assert.equal(pixels() == limited, true, "as each tile's own color")
			rules.limitMapArea = false
			map:updateAll()

			-- What changes while a world is made, or in the menu, is nothing to paint.
			local tile = Vars.world:tile(20, 20)
			map:update(tile)
			local pending = map.updates.size
			assert.equal(pending > 0, true)
			map.updates:clear()
			Vars.world:setGenerating(true)
			map:update(tile)
			Vars.world:setGenerating(false)
			Vars.state:set(GameState.State.menu)
			map:update(tile)
			Vars.state:set(GameState.State.playing)
			assert.equal(map.updates.size, 0)

			-- A new world's picture is another one, and what waited for the last one is forgotten.
			map:updatePixel(tile)
			local pixmap, texture = map:getPixmap(), map:getTexture()
			map:reset()
			assert.equal({ pixmap:isDisposed(), texture:isDisposed(), map.updates.size }, { true, true, 0 } :: { any })
			assert.equal(map:getZoom(), math.clamp(4, 1, f32(math.min(Vars.world:width(), Vars.world:height()) / 32)))
			map:getTexture():dispose()
			map:updateAll()
			local empty = map:getPixmap()
			assert.equal(buffer.tostring(empty.pixels), string.rep("\0", empty.width * empty.height * 4))
		end, debug.traceback)
		listeners.remove(registered)
		Scl.setProduct(1)
		Draw.sclField = scl
		Groups.clear()
		drawn.teardownRenderer()
		assert.equal(ok, true, tostring(err))
		assert.equal(failures, {})
	end,

	["a block whose color on the map is its setting has the map paint it anew"] = function()
		Vars.init()
		Vars.headless = true
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.state = GameState.new()
		local _, registered = listeners.capture(function()
			Vars.world = World.new()
		end)
		assert.equal(#registered > 0, true)
		Vars.world:beginMapLoad()
		Vars.world:resize(20, 20):fill()
		Vars.world:endMapLoad()
		local repainted: { any } = {}
		Vars.renderer = {
			minimap = {
				update = function(_self: any, tile: any)
					table.insert(repainted, { tile.x, tile.y })
				end,
			},
			blocks = { recacheBuilding = function() end },
		}
		local copper = Vars.content:item("copper")
		for i, entry in { { "sorter", copper }, { "duct-router", copper }, { "illuminator", 0x11223344 } } :: { any } do
			local tile = Vars.world:tile(i * 5, 5)
			tile:setBlock(find(entry[1]), Team.sharded, 0)
			tile.build:configured(nil, entry[2])
			assert.equal(#repainted, 0, "a server has no map")
			Vars.headless = false
			tile.build:configured(nil, entry[2])
			assert.equal(repainted, { { i * 5, 5 } }, entry[1])
			if i == 3 then
				tile.build:control(LAccess.enabled, 1, 0, 0, 0)
				assert.equal(#repainted, 1, "it says nothing of the color")
				tile.build:control(LAccess.color, Color.white:toDoubleBits(), 0, 0, 0)
				assert.equal(#repainted, 2, "a processor's color")
			end
			Vars.headless = true
			table.clear(repainted)
		end
		Groups.clear()
	end,
})
