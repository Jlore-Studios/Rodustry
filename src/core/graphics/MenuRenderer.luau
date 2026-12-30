--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/MenuRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: its SpriteCache is two lists to keep, and how long it took isn't logged.

-- What is behind the main menu: a world made up as the menu opens, and units flying over it.
--
-- new() puts its world in Vars.world and draws from Mathf.rand, as upstream's does, so a host makes one only where no
-- game runs.
local Blocks = require("../content/Blocks")
local CacheBatch = require("../arc/graphics/g2d/CacheBatch")
local CachedTile = require("../world/CachedTile")
local Camera = require("../arc/graphics/Camera")
local Color = require("../arc/graphics/Color")
local Core: any = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Fill = require("../arc/graphics/g2d/Fill")
local FrameBuffer = require("../arc/graphics/gl/FrameBuffer")
local Log = require("../arc/util/Log")
local Mat = require("../arc/math/Mat")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Ridged = require("../arc/util/noise/Ridged")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Simplex = require("../arc/util/noise/Simplex")
local Structs = require("../arc/util/Structs")
local Team = require("../game/Team")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local UnitTypes: any = require("../content/UnitTypes")
local Vars: any = require("../Vars")

local f32 = Num.f32
local tilesize = Vars.tilesize

local darkness = f32(0.3)

local MenuRenderer = {}
MenuRenderer.__index = MenuRenderer

export type MenuRenderer = typeof(setmetatable(
	{} :: {
		width: number,
		height: number,
		cacheFloor: any,
		cacheWall: any,
		camera: any,
		mat: any,
		shadows: any,
		batch: any,
		time: number,
		flyerRot: number,
		flyers: number,
		flyerType: any,
	},
	MenuRenderer
))

function MenuRenderer.new(): MenuRenderer
	local mobile = Vars.mobile
	local self: MenuRenderer = setmetatable({
		width = if not mobile then 100 else 60,
		height = if not mobile then 50 else 40,
		cacheFloor = nil :: any,
		cacheWall = nil :: any,
		camera = Camera.new(),
		mat = Mat.new(),
		shadows = nil :: any,
		batch = nil :: any,
		time = 0,
		flyerRot = 45,
		flyers = if Mathf.chance(0.2) then Mathf.randomInt(35) else Mathf.randomInt(15),
		--no longer random or "dynamic", mod units in the menu look jarring, and it's not worth the configuration effort
		flyerType = Seq.with(
			UnitTypes.flare,
			UnitTypes.horizon,
			UnitTypes.zenith,
			UnitTypes.mono,
			UnitTypes.poly,
			UnitTypes.mega,
			UnitTypes.alpha,
			UnitTypes.beta,
			UnitTypes.gamma
		):random(),
	}, MenuRenderer)

	Time.mark()
	self:generate()
	self:cache()
	Log.debug("Time to generate menu: @", { Time.elapsed() })
	return self
end

function MenuRenderer.generate(self: MenuRenderer)
	local world, width, height = Vars.world, self.width, self.height
	local air = Blocks.air

	--suppress tile change events.
	world:setGenerating(true)

	local tiles = world:resize(width, height)
	--only uses base game ores now, mod ones usually contrast too much with the floor
	local ores = Seq.with(
		Blocks.oreCopper,
		Blocks.oreLead,
		Blocks.oreScrap,
		Blocks.oreCoal,
		Blocks.oreTitanium,
		Blocks.oreThorium
	)
	self.shadows = FrameBuffer.new(width, height)
	local offset = Mathf.randomInt(100000)
	local s1, s2, s3 = offset, offset + 1, offset + 2
	local selected = Structs.random({
		{ Blocks.sand, Blocks.sandWall },
		{ Blocks.shale, Blocks.shaleWall },
		{ Blocks.ice, Blocks.iceWall },
		{ Blocks.sand, Blocks.sandWall },
		{ Blocks.shale, Blocks.shaleWall },
		{ Blocks.ice, Blocks.iceWall },
		{ Blocks.moss, Blocks.sporePine },
		{ Blocks.dirt, Blocks.dirtWall },
		{ Blocks.dacite, Blocks.daciteWall },
	})
	local selected2 = Structs.random({
		{ Blocks.basalt, Blocks.duneWall },
		{ Blocks.basalt, Blocks.duneWall },
		{ Blocks.stone, Blocks.stoneWall },
		{ Blocks.stone, Blocks.stoneWall },
		{ Blocks.moss, Blocks.sporeWall },
		{ Blocks.salt, Blocks.saltWall },
	})

	local ore1 = ores:random()
	ores:remove(ore1)
	local ore2 = ores:random()

	local tr1 = Mathf.random(f32(0.65), f32(0.85))
	local tr2 = Mathf.random(f32(0.65), f32(0.85))
	local doheat = Mathf.chance(0.25)
	local tendrils = Mathf.chance(0.25)
	local tech = Mathf.chance(0.25)
	local secSize = 10

	local floord, walld = selected[1], selected[2]
	local floord2, walld2 = selected2[1], selected2[2]

	for x = 0, width - 1 do
		Threads.rest()
		for y = 0, height - 1 do
			local floor = floord
			local ore = air
			local wall = air

			if Simplex.noise2d(s1, 3, 0.5, 1 / 20, x, y) > 0.5 then
				wall = walld
			end

			if Simplex.noise2d(s3, 3, 0.5, 1 / 20, x, y) > 0.5 then
				floor = floord2
				if wall ~= air then
					wall = walld2
				end
			end

			if Simplex.noise2d(s2, 3, 0.3, 1 / 30, x, y) > tr1 then
				ore = ore1
			end

			if Simplex.noise2d(s2, 2, 0.2, 1 / 15, x, y + 99999) > tr2 then
				ore = ore2
			end

			if doheat then
				local heat = Simplex.noise2d(s3, 4, 0.6, 1 / 50, x, y + 9999)
				local base = 0.65

				if heat > base then
					ore = air
					wall = air
					floor = Blocks.basalt

					if heat > base + 0.1 then
						floor = Blocks.hotrock

						if heat > base + 0.15 then
							floor = Blocks.magmarock
						end
					end
				end
			end

			if tech then
				local mx, my = x % secSize, y % secSize
				local sclx, scly = x // secSize, y // secSize
				if
					Simplex.noise2d(s1, 2, f32(0.1), 0.5, sclx, scly) > f32(0.4)
					and (mx == 0 or my == 0 or mx == secSize - 1 or my == secSize - 1)
				then
					floor = Blocks.darkPanel3
					if Mathf.dst(mx, my, secSize // 2, secSize // 2) > secSize / 2 + 1 then
						floor = Blocks.darkPanel4
					end

					if wall ~= air and Mathf.chance(0.7) then
						wall = Blocks.darkMetal
					end
				end
			end

			if tendrils then
				if Ridged.noise2d(1 + offset, x, y, f32(1 / 17)) > 0 then
					floor = if Mathf.chance(0.2) then Blocks.sporeMoss else Blocks.moss

					if wall ~= air then
						wall = Blocks.sporeWall
					end
				end
			end

			local tile = CachedTile.new()
			tiles:set(x, y, tile)
			tile.x = x
			tile.y = y
			tile:setFloor(floor:asFloor())
			tile:setBlock(wall)
			tile:setOverlay(ore)
		end
	end

	--don't fire a world load event, it just causes lag and confusion
	world:setGenerating(false)
end

function MenuRenderer.cache(self: MenuRenderer)
	local world, shadows = Vars.world, self.shadows

	--draw shadows
	Draw.proj(0, 0, shadows:getWidth(), shadows:getHeight())
	shadows:begin(Color.clear)
	Draw.color(Color.black)

	for _, tile in world.tiles do
		if tile:block() ~= Blocks.air then
			Fill.rect(tile.x + 0.5, tile.y + 0.5, 1, 1)
		end
	end

	Draw.color()
	shadows:end_()

	local prev = Core.batch

	local batch = CacheBatch.new(prev:newList())
	self.batch = batch
	Core.batch = batch

	-- What a host draws meanwhile is its own.
	local count = 0
	local function rest()
		count += 1
		if count % 64 == 0 then
			Core.batch = prev
			Threads.rest()
			Core.batch = batch
		end
	end

	for _, tile in world.tiles do
		tile:floor():drawBase(tile)
		rest()
	end

	for _, tile in world.tiles do
		tile:overlay():drawBase(tile)
		rest()
	end

	-- A host may bake them (DrawList): all the tiles, with what a wall draws past its own.
	local area = { -tilesize, -tilesize, self.width * tilesize, self.height * tilesize }
	self.cacheFloor = { name = "list", list = batch.cache:seal(), sheet = "menu floor", area = area, disposed = false }
	batch.cache = prev:newList()

	for _, tile in world.tiles do
		tile:block():drawBase(tile)
		rest()
	end

	self.cacheWall = { name = "list", list = batch.cache:seal(), sheet = "menu wall", area = area, disposed = false }
	batch.cache = nil

	Core.batch = prev
end

function MenuRenderer.render(self: MenuRenderer)
	local width, height, camera, graphics = self.width, self.height, self.camera, Core.graphics
	self.time = f32(self.time + Time.delta)
	local scaling = Num.max(
		Scl.scl(4),
		Num.max(
			f32(graphics:getWidth() / f32((width - 1) * tilesize)),
			f32(graphics:getHeight() / f32((height - 1) * tilesize))
		)
	)
	camera.position:set(width * tilesize / 2, height * tilesize / 2)
	camera:resize(f32(graphics:getWidth() / scaling), f32(graphics:getHeight() / scaling))

	self.mat:set(Draw.proj())
	Draw.flush()
	Draw.proj(camera)
	Core.batch:call(self.cacheFloor)
	Draw.color()
	Draw.rect(
		Draw.wrap(self.shadows:getTexture()),
		width * tilesize / 2 - 4,
		height * tilesize / 2 - 4,
		width * tilesize,
		-height * tilesize
	)
	Draw.flush()
	Core.batch:call(self.cacheWall)

	self:drawFlyers()

	Draw.proj(self.mat)
	Draw.color(0, 0, 0, darkness)
	Fill.crect(0, 0, graphics:getWidth(), graphics:getHeight())
	Draw.color()
end

function MenuRenderer.drawFlyers(self: MenuRenderer)
	local flyerType = self.flyerType
	local sample = flyerType.sample
	sample.elevation = 1
	sample.team = Team.sharded
	sample.rotation = self.flyerRot
	sample:setType(flyerType)
	sample:heal()

	self:eachFlyer(function(x: number, y: number)
		sample:set(x, y)
		flyerType:drawShadow(sample)
		flyerType:draw(sample)
	end)
end

-- Java's flyers(Floatc2).
function MenuRenderer.eachFlyer(self: MenuRenderer, cons: (x: number, y: number) -> ())
	local tw = f32(self.width * tilesize + tilesize)
	local th = f32(self.height * tilesize + tilesize)
	local range = 500
	local offset = -100
	local now = self.time

	for i = 0, self.flyers - 1 do
		Tmp.v1:trns(self.flyerRot, f32(now * self.flyerType.speed))

		local sway = Mathf.absin(f32(now + Mathf.randomSeedRange(i + 2, 500)), 10, f32(3.4))
		local bob = Mathf.absin(f32(now + Mathf.randomSeedRange(i + 3, 500)), 10, f32(3.4))
		cons(
			math.fmod(
				f32(f32(f32(Mathf.randomSeedRange(i, range) + Tmp.v1.x) + sway) + offset),
				f32(tw + Mathf.randomSeedInt(i + 5, 0, 500))
			),
			math.fmod(f32(f32(f32(Mathf.randomSeedRange(i + 1, range) + Tmp.v1.y) + bob) + offset), th)
		)
	end
end

function MenuRenderer.dispose(self: MenuRenderer)
	self.cacheFloor.disposed = true
	self.cacheWall.disposed = true
	self.shadows:dispose()
end

return MenuRenderer
