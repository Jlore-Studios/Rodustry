--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/MinimapRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: update() draws its pixels into the texture at once, not one by one, a host can have the picture made a few rows a frame, and for panes the units come as dots (view/Dots) in their group's order, on the big map too, and the places under attack as marks (view/Marks), whose color goes in steps on the small one, and the set of changed tiles isn't gone through while it is empty and lets go of a large table.

-- The map in the corner, and the big one: a picture of the world, a pixel a tile, and what is drawn over it.
--
-- getRegion() is the part of the picture to show, and getTexture() all of it: its image (Texture.image) is another
-- Pixmap each time it changes, so a host can tell by that.
--
-- drawEntities leaves whatever transform was set before it.
--
-- later isn't upstream's, and a host's to set: updateAll then only notes that the picture is to be made, and update() makes some of its rows a
-- frame, from the camera's outward. Whoever asks for the pixels (getPixmap) gets all of them.
local Align = require("../arc/util/Align")
local Block: any = require("../world/Block")
local Blocks: any = require("../content/Blocks")
local Color = require("../arc/graphics/Color")
local Core: any = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local EventType: any = require("../game/EventType")
local Events: any = require("../arc/Events")
local Fill = require("../arc/graphics/g2d/Fill")
local Fonts: any = require("../ui/Fonts")
local GlyphLayout = require("../arc/graphics/g2d/GlyphLayout")
local Groups: any = require("../gen/Groups")
local Icon: any = require("../gen/Icon")
local IntSet = require("../arc/struct/IntSet")
local Interp: any = require("../arc/math/Interp")
local Lines = require("../arc/graphics/g2d/Lines")
local MapIO = require("../io/MapIO")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("./Pal")
local Pixmap = require("../arc/graphics/Pixmap")
local Point2 = require("../arc/math/geom/Point2")
local Pools = require("../arc/util/pooling/Pools")
local Rect = require("../arc/math/geom/Rect")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Shaders: any = require("./Shaders")
local Team = require("../game/Team")
local Texture: any = require("../arc/graphics/Texture")
local TextureRegion = require("../arc/graphics/g2d/TextureRegion")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Units = require("../entities/Units")
local Vars: any = require("../Vars")

local f32 = Num.f32
local writeu32, byteswap = buffer.writeu32, bit32.byteswap
local tilesize = Vars.tilesize

local baseSize, updateInterval = 16, 2
-- The port's: in how many steps a mark on the small map goes from orange to scarlet in a second or so, where a host takes them. In the
-- first it stays while the place is hit again and again.
local SHADES = 4
-- How many tiles a frame makes with `later` for each tick that it is long, in whole rows, for how many ticks at most, and after how many
-- rows the picture is shown again: that copies all of it.
local TILES, LONG, SHOWS = 600, 8, 64
-- For how many changed tiles the set of them keeps its room. A base that falls changes thousands at once, and the next frames a few.
local KEPT = 200

local MinimapRenderer = {}
MinimapRenderer.__index = MinimapRenderer

MinimapRenderer.later = false

export type MinimapRenderer = typeof(setmetatable(
	{} :: {
		units: Seq.Seq,
		pixmap: any,
		texture: any,
		region: any,
		rect: Rect.Rect,
		zoom: number,
		updates: IntSet.IntSet,
		-- How often updates was emptied, which BlockRenderer.recacheWall asks.
		emptied: number,
		updateCounter: number,
		-- Whether so many units were on the small map that a host has one dot for those that lie on each other (src/view/Specks).
		crowded: boolean,
		-- With `later`: how many rows of the picture were gone through, or nil if it is whole, the row that was the first, and the colors that
		-- tiles of the same kind have (painter).
		made: number?,
		first: number,
		known: { [number]: number },
	},
	MinimapRenderer
))

function MinimapRenderer.new(): MinimapRenderer
	local self: MinimapRenderer = setmetatable({
		units = Seq.new(),
		pixmap = nil :: any,
		texture = nil :: any,
		region = nil :: any,
		rect = Rect.new(),
		zoom = 4,
		updates = IntSet.new(),
		emptied = 0,
		updateCounter = 0,
		crowded = false,
		made = nil :: number?,
		first = 0,
		known = {},
	}, MinimapRenderer)

	Events.on(EventType.WorldLoadEvent, function(_event: any)
		self:reset()
		self:updateAll()
	end)

	Events.on(EventType.TileChangeEvent, function(event: any)
		if not Vars.ui.editor:isShown() then
			self:update(event.tile)

			--update floor below block.
			if event.tile:block().solid and event.tile.y > 0 and event.tile:isCenter() then
				event.tile:getLinkedTiles(function(t: any)
					local tile = Vars.world:tile(t.x, t.y - 1)
					if tile ~= nil and tile:block() == Blocks.air then
						self:update(tile)
					end
				end)
			end
		end
	end)

	Events.on(EventType.TilePreChangeEvent, function(e: any)
		--update floor below a *recently removed* block.
		if e.tile:block().solid and e.tile.y > 0 then
			local tile = Vars.world:tile(e.tile.x, e.tile.y - 1)
			if tile:block() == Blocks.air then
				Time.run(0, function()
					self:update(tile)
				end)
			end
		end
	end)

	Events.on(EventType.BuildTeamChangeEvent, function(event: any)
		self:update(event.build.tile)
	end)

	return self
end

local function realBlock(tile: any): any
	--TODO doesn't work properly until player goes and looks at block
	if tile.build ~= nil and Vars.state.rules.fog and not tile.build.wasVisible then
		return Blocks.air
	end
	return tile:block()
end

local function colorFor(tile: any): number
	if tile == nil then
		return 0
	end
	local world, air = Vars.world, Blocks.air
	local floor, overlay = tile:floor(), tile:overlay()
	local real = realBlock(tile)
	local bc = real:minimapColor(tile)
	if bc == 0 and tile:block() == air and overlay == air then
		bc = floor:minimapColor(tile)
	end

	local color = Tmp.c1:setInt(if bc == 0 then MapIO.colorFor(real, floor, overlay, tile:team()) else bc)
	color:mul(f32(1 - Mathf.clamp(f32(world:getDarkness(tile.x, tile.y) / 4))))

	if real == air and tile.y < world:height() - 1 and realBlock(world:tile(tile.x, tile.y + 1)).solid then
		color:mul(f32(0.7))
	elseif floor.isLiquid and (tile.y >= world:height() - 1 or not world:tile(tile.x, tile.y + 1):floor().isLiquid) then
		color:mul(f32(0.84), f32(0.84), f32(0.9), 1)
	end

	return color:rgba()
end

-- What of colorFor isn't told by the kinds of a tile's blocks: more ids than this, or darkness that isn't a whole number. And the
-- darkness that is black.
local IDS, DARKS, BLACK = 4096, 8, 4

-- Paints a row of tiles into the picture, for a pass over many of them, in which the rules stay as they are. Tiles of one kind have one color:
-- `known` keeps it by all that colorFor goes by. A block or a floor with a color of its own for each tile is asked.
--
-- In the row itself is what nearly all of them are, those without a building: it is that of `color` below, without its calls.
local function painter(known: { [number]: number }, pixmap: any): (y: number) -> ()
	local world, air = Vars.world, Blocks.air
	local edge, high = world:edgeDarkness(), world:height()
	local plain: { [any]: boolean } = {}
	local function isPlain(block: any): boolean
		local is = plain[block]
		if is == nil then
			is = block.minimapColor == Block.minimapColor and block.id < IDS
			plain[block] = is
		end
		return is
	end
	local function color(tile: any): number
		local block, floor, overlay, real = tile:block(), tile:floor(), tile:overlay(), realBlock(tile)
		if not (isPlain(real) and isPlain(floor) and isPlain(overlay)) then
			return colorFor(tile)
		end
		local x, y = tile.x, tile.y
		-- World.getDarkness
		local dark = edge(x, y)
		if tile:isDarkened() then
			dark = math.max(dark, tile.data)
		end
		-- From 4 on it is black. Outside of a small map's limits it goes on to some hundred.
		dark = math.min(dark, BLACK)
		if dark % 1 ~= 0 or dark < 0 then
			return colorFor(tile)
		end
		local shade = 0
		if real == air and y < high - 1 and realBlock(world:tile(x, y + 1)).solid then
			shade = 1
		elseif floor.isLiquid and (y >= high - 1 or not world:tile(x, y + 1):floor().isLiquid) then
			shade = 2
		end
		local kind = ((real.id * IDS + floor.id) * IDS + overlay.id) * 256 + tile:getTeamID()
		kind = (kind * DARKS + dark) * 6 + shade * 2 + (if block == air then 1 else 0)
		local found = known[kind]
		if found == nil then
			found = colorFor(tile)
			known[kind] = found
		end
		return found
	end
	local array, wide = world.tiles.array, world.tiles.width
	local pixels, derelict = pixmap.pixels, Team.derelict.id
	return function(y: number)
		local row, to = y * wide, (high - 1 - y) * wide * 4
		local over = if y < high - 1 then row + wide else nil
		-- The three of the tile before, and whether their kind alone says the color.
		local block, floor, overlay: any = nil, nil, nil
		local simple, kinds = false, 0
		for x = 1, wide do
			local tile = array[row + x]
			local found: number? = nil
			if tile.build == nil then
				if tile.blockField ~= block or tile.floorField ~= floor or tile.overlayField ~= overlay then
					block, floor, overlay = tile.blockField, tile.floorField, tile.overlayField
					simple = isPlain(block) and isPlain(floor) and isPlain(overlay)
					kinds = ((block.id * IDS + floor.id) * IDS + overlay.id) * 256 + derelict
				end
				if simple then
					local dark = edge(x - 1, y)
					if block ~= air and block:isDarkened(tile) then
						dark = math.max(dark, tile.data)
					end
					if dark > BLACK then
						dark = BLACK
					end
					if dark % 1 == 0 and dark >= 0 then
						local shade, up = 0, if over ~= nil then array[over + x] else nil
						if
							block == air
							and up ~= nil
							and (if up.build == nil then up.blockField else realBlock(up)).solid
						then
							shade = 1
						elseif floor.isLiquid and (up == nil or not up.floorField.isLiquid) then
							shade = 2
						end
						found = known[(kinds * DARKS + dark) * 6 + shade * 2 + (if block == air then 1 else 0)]
					end
				end
			end
			writeu32(pixels, to + (x - 1) * 4, byteswap(found or color(tile)))
		end
	end
end

-- The rows still to make with `later`, of `most` tiles: the next is as far above the first as the one before was below it.
local function makeRows(self: MinimapRenderer, most: number)
	local tiles, pixmap = Vars.world.tiles, self.pixmap
	local width, height = tiles.width, tiles.height
	-- Another world is on its way, whose load makes a picture of its own.
	if pixmap:isDisposed() or pixmap.width ~= width or pixmap.height ~= height then
		return
	end
	local count = math.max(most // width, 1)
	local made = self.made :: number
	local paint = painter(self.known, pixmap)
	local first = self.first
	local rows = 0
	while rows < count and made < height * 2 do
		-- 0, 1, -1, 2, -2, ...: what is outside of the map is passed over.
		local y = if made % 2 == 1 then first + (made + 1) // 2 else first - made // 2
		made += 1
		if y >= 0 and y < height then
			paint(y)
			rows += 1
		end
	end
	if made >= height * 2 then
		self.made = nil
		table.clear(self.known)
		self.texture:draw(pixmap)
	else
		if made // SHOWS ~= (self.made :: number) // SHOWS then
			self.texture:draw(pixmap)
		end
		self.made = made
	end
end

-- update(): once a frame. update(tile): the tile, and what is about it, changed.
function MinimapRenderer.update(self: MinimapRenderer, tile: any?)
	if tile ~= nil then
		self:updateTile(tile)
		return
	end

	if self.made ~= nil then
		-- Long frames are few, and a large map would take a minute of them.
		makeRows(self, TILES * Mathf.clamp(Time.delta, 1, LONG))
	end

	--updates are batched to occur every 2 frames
	self.updateCounter = f32(self.updateCounter + Time.delta)
	if self.updateCounter >= updateInterval then
		self.updateCounter = math.fmod(self.updateCounter, updateInterval)

		local updates = self.updates
		-- The port's: mostly there are none, and to find that out each would go through a table as large as the most there ever were.
		if updates.size > 0 then
			local pixmap, changed = self.pixmap, false
			updates:each(function(pos: number)
				local at = Vars.world:tile(pos)
				if at == nil then
					return
				end

				pixmap:set(at.x, pixmap.height - 1 - at.y, colorFor(at))
				changed = true
			end)

			-- Upstream draws each pixel into the texture by itself, which here would copy its image each time.
			if changed then
				self.texture:draw(pixmap)
			end

			updates:clear(KEPT)
		end
		self.emptied += 1
	end
end

function MinimapRenderer.getPixmap(self: MinimapRenderer): any
	if self.made ~= nil then
		makeRows(self, math.huge)
	end
	return self.pixmap
end

function MinimapRenderer.getTexture(self: MinimapRenderer): any
	return self.texture
end

function MinimapRenderer.zoomBy(self: MinimapRenderer, amount: number)
	self.zoom = f32(self.zoom + amount)
	self:setZoom(self.zoom)
end

function MinimapRenderer.setZoom(self: MinimapRenderer, amount: number)
	local world = Vars.world
	self.zoom = Mathf.clamp(amount, 1, math.min(world:width(), world:height()) / baseSize / 2)
end

function MinimapRenderer.getZoom(self: MinimapRenderer): number
	return self.zoom
end

function MinimapRenderer.reset(self: MinimapRenderer)
	self.updates:clear(KEPT)
	self.emptied += 1
	self.made = nil
	if self.pixmap ~= nil then
		self.pixmap:dispose()
		self.texture:dispose()
	end
	self:setZoom(4)
	self.pixmap = Pixmap.new(Vars.world:width(), Vars.world:height())
	self.texture = Texture.new(self.pixmap)
	self.region = TextureRegion.new(self.texture)
end

-- Where the camera is, in tiles, kept sz from the world's edges.
local function center(sz: number): (number, number)
	local world, position = Vars.world, Core.camera.position
	return Mathf.clamp(f32(position.x / tilesize), sz, f32(world:width() - sz)),
		Mathf.clamp(f32(position.y / tilesize), sz, f32(world:height() - sz))
end

function MinimapRenderer.drawEntities(
	self: MinimapRenderer,
	x: number,
	y: number,
	w: number,
	h: number,
	fullView: boolean
)
	local world, state, renderer = Vars.world, Vars.state, Vars.renderer
	local rules, units, rect = state.rules, self.units, self.rect

	-- The port's: a host may take a crowd's units as one step of its list, without a look at each.
	local specks: any, many = nil, math.huge
	if not fullView and Core.batch.specks ~= nil then
		specks, many = Core.batch:specks()
	end
	if not (specks ~= nil and self.crowded) then
		specks = nil
	end

	if specks ~= nil then
		units:clear()
	elseif not fullView then
		self:updateUnitArray()
	else
		units:clear()
		Groups.unit:copy(units)
	end

	local sz = f32(baseSize * self.zoom)
	local dx, dy = center(sz)

	rect:set(
		f32(f32(dx - sz) * tilesize),
		f32(f32(dy - sz) * tilesize),
		f32(f32(sz * 2) * tilesize),
		f32(f32(sz * 2) * tilesize)
	)

	Tmp.m2:set(Draw.trans())

	local scaleFactor: number
	local trans = Tmp.m1:idt()
	trans:translate(x, y)
	if not fullView then
		scaleFactor = f32(w / rect.width)
		trans:scl(Tmp.v1:set(scaleFactor, f32(h / rect.height)))
		trans:translate(-rect.x, -rect.y)
	else
		scaleFactor = f32(w / world:unitWidth())
		trans:scl(Tmp.v1:set(scaleFactor, f32(h / world:unitHeight())))
	end
	trans:translate(tilesize / 2, tilesize / 2)
	Draw.trans(trans)

	scaleFactor = f32(1 / scaleFactor)

	local batch = Core.batch
	local size = f32(f32(Scl.scl(1) * tilesize) * 3)
	if specks ~= nil then
		local array, scale = Groups.unit.array, trans.val[1]
		if specks:fits(size * scale) and scale == trans.val[5] then
			local half = tilesize / 2
			local there = specks:gather(
				array.items,
				array.size,
				rect.x - half,
				rect.y - half,
				rect.width,
				scale,
				size,
				Vars.player.team,
				rules.fog
			)
			self.crowded = there >= many * 0.75
			batch:call(specks)
		else
			-- One look closer has icons.
			specks = nil
			self:updateUnitArray()
		end
	end

	-- The port's: a host may take them all in one step of its list (src/view/Dots). The first has the color of what came before it.
	local dots = if specks == nil
			and batch.dots ~= nil
			and batch.colorPacked == Color.whiteFloatBits
			and trans.val[1] == trans.val[5]
		then batch:dots()
		else nil
	if dots ~= nil then
		dots.whole = fullView
		local viewer, width = Vars.player.team, size
		local team: any, color = nil, 0
		for _, unit in units do
			if (rules.fog and unit:inFogTo(viewer)) or not unit.type.drawMinimap then
				continue
			end
			local region = unit:icon()
			if unit.team ~= team then
				team = unit.team
				Draw.mixcol(team.color, 1)
				color = batch.mixColorPacked
			end
			local height = f32(f32(width * region.height) / region.width)
			dots:add(unit, region, unit.x, unit.y, width, height, f32(unit.rotation - 90), color)
		end
		if not fullView then
			self.crowded = units.size >= many
		end
		units:clear()
		Draw.reset()
		batch:call(dots)
	end

	for _, unit in units do
		if unit:inFogTo(Vars.player.team) or not unit.type.drawMinimap then
			continue
		end

		local scale = f32(f32(Scl.scl(1) * tilesize) * 3)
		local region = unit:icon()

		Draw.mixcol(unit.team.color, 1)
		Draw.rect(
			region,
			unit.x,
			unit.y,
			scale,
			f32(f32(scale * region.height) / region.width),
			f32(unit.rotation - 90)
		)
		Draw.reset()
	end

	if fullView then
		for _, player in Groups.player do
			if not player:dead() and Vars.net:active() then
				self:drawLabel(player.x, player.y, player.name, player.color, scaleFactor)
			end
			if player.pingTime > 0 and renderer.showPings then
				local rad = 12
				local pingX, pingY = player.pingX, player.pingY
				local top = f32(pingY + f32(scaleFactor * 30))

				Draw.color(Tmp.c1:set(player.color):mul(Color.darkGray))
				Lines.stroke(Scl.scl(f32(scaleFactor * 9)))
				Lines.poly(pingX, pingY, 4, f32(scaleFactor * rad), 0)

				Fill.poly(pingX, top, 3, f32(scaleFactor * 16), -90)

				Draw.color(player.color)
				Lines.stroke(Scl.scl(f32(scaleFactor * 3)))
				Lines.poly(pingX, pingY, 4, f32(scaleFactor * rad), 0)

				Fill.poly(pingX, top, 3, f32(scaleFactor * 10), -90)

				local at = f32(pingY + f32(scaleFactor * 50))
				if player.pingText ~= nil then
					local above = f32(pingY + f32(scaleFactor * 65))
					self:drawLabel(pingX, above, player.name, player.color, f32(scaleFactor * f32(0.7)), false)
					self:drawLabel(pingX, at, player.pingText, Color.white, scaleFactor, false)
				else
					self:drawLabel(pingX, at, player.name, player.color, scaleFactor, false)
				end

				Draw.color()
			end
		end
	end

	Draw.reset()

	if rules.fog then
		if fullView then
			local z = self.zoom
			--max zoom out fixes everything, somehow?
			self:setZoom(99999)
			self:getRegion()
			self.zoom = z
		end
		Draw.shader(Shaders.fog)
		local staticTex, dynamicTex = renderer.fog:getStaticTexture(), renderer.fog:getDynamicTexture()

		--crisp pixels
		dynamicTex:setFilter(Texture.TextureFilter.nearest)

		Tmp.tr1:set(dynamicTex)
		Tmp.tr1:set(0, 1, 1, 0)

		local wf = world:width() * tilesize
		local hf = world:height() * tilesize

		local alpha = rules.dynamicColor.a
		Draw.color(rules.dynamicColor, if alpha ~= alpha then 0.5 else math.max(0.5, alpha))
		Draw.rect(Tmp.tr1, wf / 2, hf / 2, wf, hf)

		if rules.staticFog then
			staticTex:setFilter(Texture.TextureFilter.nearest)

			Tmp.tr1.texture = staticTex
			--must be black to fit with borders
			Draw.color(0, 0, 0, 1)
			Draw.rect(Tmp.tr1, wf / 2, hf / 2, wf, hf)
		end

		Draw.color()
		Draw.shader()
	end

	--TODO might be useful in the standard minimap too
	if fullView then
		self:drawSpawns()

		if not Vars.mobile then
			--draw bounds for camera - not drawn on mobile because you can't shift it by tapping anyway
			local r = Core.camera:bounds(Tmp.r1)
			Lines.stroke(f32(Scl.scl(3) * scaleFactor))
			Draw.color(Pal.accent)
			Lines.rect(r.x, r.y, r.width, r.height)
			Draw.reset()
		end
	end

	local indicators = Vars.control.indicators:list()
	local items = indicators.items
	local fin = math.fmod(f32(Time.globalTime / 30), 1)
	local rad = f32(f32(f32(fin * 5) + tilesize) - 2)
	Lines.stroke(Scl.scl(f32(f32(f32(1 - fin) * 4) + 0.5)))
	-- The port's: a host may take them all in one step of its list (src/view/Marks), and then on the small map a color goes in steps.
	local marks = if indicators.size > 0 and batch.marks ~= nil
		then batch:marks(rad, Lines.getStroke(), indicators.size, fullView)
		else nil

	for i = 0, indicators.size - 1 do
		-- An Indicator (game/AttackIndicators).
		local pos = Num.int32(items[i * 2 + 1])
		local ix, iy = Point2.x(pos), Point2.y(pos)
		local ticks, offset = Num.intBitsToFloat(items[i * 2 + 2]), 0

		--fix multiblock offset - this is suboptimal
		local build = world:build(pos)
		if build ~= nil then
			offset = f32(build.block.offset / tilesize)
		end

		local old = Mathf.clamp(f32(ticks / 70))
		local px, py = f32(f32(f32(ix + 0.5) + offset) * tilesize), f32(f32(f32(iy + 0.5) + offset) * tilesize)
		if marks ~= nil then
			Draw.color(Color.orange, Color.scarlet, if fullView then old else old * SHADES // 1 / SHADES)
			marks:add(pos, px, py, batch.colorPacked)
		else
			Draw.color(Color.orange, Color.scarlet, old)
			Lines.square(px, py, rad)
		end
	end
	if marks ~= nil then
		batch:call(marks)
	end

	Draw.reset()

	--TODO autoscale markers
	rules.objectives:eachRunning(function(obj: any)
		for _, marker in obj.markers do
			if marker.minimap ~= -1 then
				marker:draw(1)
			end
		end
	end)
	for _, marker in state.markers.mapMarkers do
		marker:draw(1)
	end
	Draw.reset()

	Draw.trans(Tmp.m2)
end

function MinimapRenderer.drawSpawns(_self: MinimapRenderer)
	local state = Vars.state
	local rules = state.rules
	if rules.hideSpawns or not state:hasSpawns() or not rules.waves then
		return
	end

	local icon = Icon.units:getRegion()

	Lines.stroke(Scl.scl(3))

	local teamColor = rules.waveTeam.color
	Draw.color(teamColor, Tmp.c2:set(teamColor):value(f32(1.2)), Mathf.absin(Time.time, 16, 1))

	local rad = rules.dropZoneRadius
	local curve = Mathf.curve(math.fmod(Time.time, 240), 120, 240)

	for _, tile in Vars.spawner:getSpawns() do
		local tx, ty = tile:worldx(), tile:worldy()

		Draw.rect(icon, tx, ty, icon.width, icon.height)
		Lines.circle(tx, ty, rad)
		if curve > 0 then
			Lines.circle(tx, ty, f32(rad * Interp.pow3Out(curve)))
		end
	end

	Draw.reset()
end

function MinimapRenderer.getRegion(self: MinimapRenderer): any
	local texture = self.texture
	if texture == nil then
		return nil
	end

	local world = Vars.world
	local sz = Mathf.clamp(f32(baseSize * self.zoom), baseSize, math.min(world:width(), world:height()))
	local dx, dy = center(sz)
	local invTexWidth = f32(1 / texture.width)
	local invTexHeight = f32(1 / texture.height)
	local x, y = f32(dx - sz), f32(f32(world:height() - dy) - sz)
	local width, height = f32(sz * 2), f32(sz * 2)
	self.region:set(
		f32(x * invTexWidth),
		f32(y * invTexHeight),
		f32(f32(x + width) * invTexWidth),
		f32(f32(y + height) * invTexHeight)
	)
	return self.region
end

function MinimapRenderer.updateAll(self: MinimapRenderer)
	local pixmap = self.pixmap
	if pixmap:isDisposed() or self.texture:isDisposed() then
		return
	end
	table.clear(self.known)
	if MinimapRenderer.later then
		self.made = 0
		self.first = Mathf.clamp(Core.camera.position.y // tilesize, 0, Vars.world:height() - 1)
		return
	end
	local paint = painter(self.known, pixmap)
	for y = 0, Vars.world.tiles.height - 1 do
		Threads.rest()
		paint(y)
	end
	table.clear(self.known)
	self.texture:draw(pixmap)
end

-- Java's update(Tile).
function MinimapRenderer.updateTile(self: MinimapRenderer, tile: any)
	local world = Vars.world
	if world:isGenerating() or not Vars.state:isGame() then
		return
	end

	if tile.build ~= nil and tile:isCenter() then
		tile:getLinkedTiles(function(other: any)
			if not other:isCenter() then
				self:updatePixel(other)
			end

			if tile:block().solid and other.y > 0 then
				local low = world:tile(other.x, other.y - 1)
				if not low:solid() then
					self:updatePixel(low)
				end
			end
		end)
	end

	self:updatePixel(tile)
end

function MinimapRenderer.updatePixel(self: MinimapRenderer, tile: any)
	self.updates:add(tile:pos())
end

function MinimapRenderer.updateUnitArray(self: MinimapRenderer)
	local units = self.units
	local sz = f32(baseSize * self.zoom)
	local dx, dy = center(sz)

	units:clear()
	if Core.scene ~= nil and Core.scene.panes ~= nil then
		-- The port's: a host that keeps what it shows has the same sprite for a unit as before, if they come in the same order. The
		-- tree's changes as they move.
		local x, y, size = f32(f32(dx - sz) * tilesize), f32(f32(dy - sz) * tilesize), f32(f32(sz * 2) * tilesize)
		for _, unit in Groups.unit do
			local half = unit.hitSize / 2
			if unit.x + half > x and unit.x - half < x + size and unit.y + half > y and unit.y - half < y + size then
				units:add(unit)
			end
		end
		return
	end
	Units.nearby(
		f32(f32(dx - sz) * tilesize),
		f32(f32(dy - sz) * tilesize),
		f32(f32(sz * 2) * tilesize),
		f32(f32(sz * 2) * tilesize),
		function(unit: any)
			units:add(unit)
		end
	)
end

function MinimapRenderer.drawLabel(
	_self: MinimapRenderer,
	x: number,
	y: number,
	text: string,
	color: any,
	scaleFactor: number,
	bg: boolean?
)
	local font = Fonts.outline
	local l = Pools.obtain(GlyphLayout, GlyphLayout.new)
	local ints = font:usesIntegerPositions()
	font:getData():setScale(f32(f32(f32(1 / 1.25) / Scl.scl(1)) * scaleFactor))
	font:setUseIntegerPositions(false)

	l:setText(font, text, color, f32(90 * scaleFactor), Align.left, false)

	if bg ~= false then
		local margin = f32(3 * scaleFactor)
		Draw.color(0, 0, 0, 0.2)
		Fill.rect(x, f32(f32(y + f32(l.height / 2)) - f32(l.height / 2)), f32(l.width + margin), f32(l.height + margin))
		Draw.color()
	end

	font:setColor(color)
	font:draw(text, f32(x - f32(l.width / 2)), f32(y + f32(l.height / 2)), f32(90 * scaleFactor), Align.left, false)
	font:setUseIntegerPositions(ints)

	font:getData():setScale(1)

	Pools.free(l)
end

return MinimapRenderer
