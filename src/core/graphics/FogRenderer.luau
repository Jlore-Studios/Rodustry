--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/FogRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an event is two halves of a long, and a left team's isn't drawn. A host can say that the dynamic fog stays as it was drawn last (stands).

-- Highly experimental fog-of-war renderer.
--
-- The fog is two frame buffers of a pixel a tile, white where the player's team sees: the dynamic one is drawn anew each
-- frame, and the static one keeps all that was ever seen. Shaders.fog then draws each over the screen in its rule's
-- color, darkest where the buffer is black. A pixel at the edge of either is never white.
--
-- Where a host spreads work over frames (Spread), what a team has seen comes into the static fog by and by as its player comes to it: the
-- rows of the map that are on the screen at once, the others from there outward. So do many events of one frame, those on the screen first.
local Bits = require("../arc/struct/Bits")
local BlockFlag = require("../world/meta/BlockFlag")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Fill = require("../arc/graphics/g2d/Fill")
local FogControl = require("../game/FogControl")
local FrameBuffer = require("../arc/graphics/gl/FrameBuffer")
local LongSeq = require("../arc/struct/LongSeq")
local Num = require("../java/Num")
local Rect = require("../arc/math/geom/Rect")
local ScissorStack = require("../arc/graphics/g2d/ScissorStack")
local Shaders = require("./Shaders")
local Spread = require("./Spread")
local Texture = require("../arc/graphics/Texture")
local Tmp = require("../arc/util/Tmp")
local Vars: any = require("../Vars")

local f32, idiv, imod = Num.f32, Num.idiv, Num.imod
local FogEvent = FogControl.FogEvent
local tilesize = Vars.tilesize

local FogRenderer = {}
FogRenderer.__index = FogRenderer

-- Whether a buffer stays as it was drawn last, for a host that doesn't show each drawing of it: then drawFog leaves the dynamic one as it is.
FogRenderer.stands = nil :: ((frameBuffer: any) -> boolean)?

export type FogRenderer = typeof(setmetatable(
	{} :: {
		staticFog: FrameBuffer.FrameBuffer,
		dynamicFog: FrameBuffer.FrameBuffer,
		events: any,
		rect: any,
		lastTeam: any,
		-- With Spread: how many of the events were gone through, those of them that aren't on the screen, and how many of these are drawn.
		heard: number,
		far: any,
		farDrawn: number,
		-- And what was seen as the player came to the team, with the rows of the map that have yet to be drawn: the next one below what is
		-- there and the next one above.
		copied: { seen: any, below: number, above: number }?,
	},
	FogRenderer
))

-- What is under way with Spread is another map's or another team's.
local function forget(self: FogRenderer)
	self.far:clear()
	self.heard, self.farDrawn, self.copied = 0, 0, nil
end

function FogRenderer.new(): FogRenderer
	local self: FogRenderer = setmetatable({
		staticFog = FrameBuffer.new(),
		dynamicFog = FrameBuffer.new(),
		events = LongSeq.new(),
		rect = Rect.new(),
		lastTeam = nil :: any,
		heard = 0,
		far = LongSeq.new(),
		farDrawn = 0,
		copied = nil :: any,
	}, FogRenderer)

	Events.on(EventType.WorldLoadEvent, function(_event: any)
		self.lastTeam = nil
		self.events:clear()
		forget(self)
	end)
	return self
end

function FogRenderer.handleEvent(self: FogRenderer, hi: number, lo: number)
	self.events:add(hi, lo)
end

function FogRenderer.getStaticTexture(self: FogRenderer): any
	return self.staticFog:getTexture()
end

function FogRenderer.getDynamicTexture(self: FogRenderer): any
	return self.dynamicFog:getTexture()
end

local function poly(x: number, y: number, rad: number)
	Fill.poly(x, y, 20, rad)
end

local function renderEvent(hi: number, lo: number)
	local x, y = FogEvent.x(hi, lo), FogEvent.y(hi, lo)
	local tile = Vars.world:tile(x, y)
	local o = 0
	-- visual offset for uneven blocks; this is not reflected on the CPU, but it doesn't really matter
	if tile ~= nil and tile:block().size % 2 == 0 and tile:isCenter() then
		o = 0.5
	end
	Fill.poly(x + 0.5 + o, y + 0.5 + o, 20, f32(FogEvent.radius(hi, lo) + f32(0.3)))
end

-- A row of what was seen, a rectangle for each part of it that hangs together.
local function drawRow(seen: any, width: number, y: number)
	local at, last = y * width + 1, y * width + width - 2
	while true do
		local from = seen:nextSetBit(at)
		if from < 0 or from > last then
			return
		end
		local to = math.min(seen:nextClearBit(from), last + 1)
		local x = from - y * width
		Fill.rect(x + (to - from) / 2, y + 0.5, to - from, 1)
		at = to
	end
end

-- A step of what is under way with Spread, in the static fog. Returns whether there is more.
local function step(self: FogRenderer, width: number, height: number, view: any): boolean
	local events, far = self.events, self.far
	while self.heard < events.size do
		local hi, lo = events:get(self.heard)
		self.heard += 1
		local reach = FogEvent.radius(hi, lo) + 1
		local x, y = FogEvent.x(hi, lo) - reach, FogEvent.y(hi, lo) - reach
		if view:overlaps(x * tilesize, y * tilesize, reach * 2 * tilesize, reach * 2 * tilesize) then
			renderEvent(hi, lo)
			return true
		end
		far:add(hi, lo)
	end
	events:clear()
	self.heard = 0
	if self.farDrawn < far.size then
		renderEvent(far:get(self.farDrawn))
		self.farDrawn += 1
		return true
	end
	far:clear()
	self.farDrawn = 0
	local copied = self.copied
	if copied == nil then
		return false
	end
	if copied.below >= 1 then
		drawRow(copied.seen, width, copied.below)
		copied.below -= 1
	end
	if copied.above <= height - 2 then
		drawRow(copied.seen, width, copied.above)
		copied.above += 1
	end
	if copied.below < 1 and copied.above > height - 2 then
		self.copied = nil
		return false
	end
	return true
end

function FogRenderer.drawFog(self: FogRenderer)
	local staticFog, dynamicFog = self.staticFog, self.dynamicFog
	local world, rules, player = Vars.world, Vars.state.rules, Vars.player

	-- there is no fog.
	if Vars.fogControl:getDiscovered(player.team) == nil then
		return
	end

	-- resize if world size changes
	local clearStatic = staticFog:resizeCheck(world:width(), world:height())

	dynamicFog:resize(world:width(), world:height())

	-- The team that the player has left, if any.
	local left: any = nil
	if rules.staticFog and player.team ~= self.lastTeam then
		self:copyFromCpu()
		left = self.lastTeam
		if Spread.on() and left ~= nil then
			-- As below: what the left team's units see isn't for this one's map.
			local own = LongSeq.new()
			for i = 0, self.events.size - 1 do
				local hi, lo = self.events:get(i)
				if FogEvent.team(hi, lo) ~= left.id then
					own:add(hi, lo)
				end
			end
			self.events:clear()
			self.events:addAll(own)
		end
		self.lastTeam = player.team
		clearStatic = false
	end

	local width, height = staticFog:getWidth(), staticFog:getHeight()

	-- draw dynamic fog every frame
	local stands = FogRenderer.stands
	if stands == nil or not stands(dynamicFog) then
		Draw.proj(0, 0, width * tilesize, height * tilesize)
		dynamicFog:begin(Color.black)
		ScissorStack.push(self.rect:set(1, 1, width - 2, height - 2))

		local team = player.team

		for _, build in Vars.indexer:getFlagged(team, BlockFlag.hasFogRadius) do
			poly(build.x, build.y, f32(build:fogRadius() * tilesize))
		end

		for _, unit in team:data().units do
			poly(unit.x, unit.y, f32(unit.type.fogRadius * tilesize))
		end

		dynamicFog:end_()
		ScissorStack.pop()
		Draw.proj(Core.camera)
	end

	-- grab static events
	local events = self.events
	if rules.staticFog and (clearStatic or events.size > 0 or self.far.size > 0 or self.copied ~= nil) then
		-- set projection to whole map
		Draw.proj(0, 0, width, height)

		-- if the buffer resized, it contains garbage now, clearStatic it.
		if clearStatic then
			staticFog:begin(Color.black)
			self.copied = nil
		else
			staticFog:begin()
		end

		ScissorStack.push(self.rect:set(1, 1, width - 2, height - 2))

		Draw.color(Color.white)

		if Spread.on() then
			local view = Core.camera:bounds(Tmp.r1)
			Spread.each(function(): boolean
				return step(self, width, height, view)
			end)
		else
			-- process new static fog events
			for i = 0, events.size - 1 do
				local hi, lo = events:get(i)
				-- Upstream draws in every frame, before anything can change the team: there the left team's are on its own map by now. A client
				-- of the port has some that wait.
				if left == nil or FogEvent.team(hi, lo) ~= left.id then
					renderEvent(hi, lo)
				end
			end
			events:clear()
		end

		staticFog:end_()
		ScissorStack.pop()
		Draw.proj(Core.camera)
	end

	local linear = Texture.TextureFilter.linear
	if rules.staticFog then
		staticFog:getTexture():setFilter(linear)
	end
	dynamicFog:getTexture():setFilter(linear)

	Draw.shader(Shaders.fog)
	local a = rules.dynamicColor.a
	Draw.color(rules.dynamicColor, if a ~= a then 0.5 else Num.max(0.5, a))
	Draw.fbo(dynamicFog:getTexture(), world:width(), world:height(), tilesize)
	-- TODO ai check?
	if rules.staticFog then
		-- TODO why does this require a half-tile offset while dynamic does not
		Draw.color(rules.staticColor, 1)
		Draw.fbo(staticFog:getTexture(), world:width(), world:height(), tilesize, tilesize / 2)
	end
	Draw.shader()
end

function FogRenderer.copyFromCpu(self: FogRenderer)
	local world = Vars.world
	local ww, wh = world:width(), world:height()
	local staticFog = self.staticFog
	staticFog:resize(ww, wh)
	staticFog:begin(Color.black)
	Draw.proj(0, 0, staticFog:getWidth(), staticFog:getHeight())
	Draw.color()

	local data = Vars.fogControl:getDiscovered(Vars.player.team)
	local len = ww * wh
	forget(self)
	if data ~= nil and Spread.on() then
		-- As it is now: what the team sees from here on comes as events.
		local seen = Bits.new(len)
		seen:setBits(data)
		local view = Core.camera:bounds(Tmp.r1)
		local bottom = math.clamp(view.y // tilesize - 1, 1, math.max(wh - 2, 1))
		local top = math.clamp((view.y + view.height) // tilesize + 1, bottom, math.max(wh - 2, 1))
		for y = bottom, math.min(top, wh - 2) do
			drawRow(seen, ww, y)
		end
		self.copied = { seen = seen, below = bottom - 1, above = top + 1 }
	elseif data ~= nil then
		for i = 0, len - 1 do
			if data:get(i) then
				-- TODO slow, could do scanlines instead at the very least.
				local x, y = imod(i, ww), idiv(i, ww)

				-- manually clip with 1 pixel of padding so the borders are never fully revealed
				if x > 0 and y > 0 and x < ww - 1 and y < wh - 1 then
					Fill.rect(x + 0.5, y + 0.5, 1, 1)
				end
			end
		end
	end

	staticFog:end_()
	Draw.proj(Core.camera)
end

return FogRenderer
