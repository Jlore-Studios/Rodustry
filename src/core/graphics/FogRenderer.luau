--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/FogRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an event is two halves of a long; rest().

-- Highly experimental fog-of-war renderer.
--
-- The fog is two frame buffers of a pixel a tile, white where the player's team sees: the dynamic one is drawn anew each
-- frame, and the static one keeps all that was ever seen. Shaders.fog then draws each over the screen in its rule's
-- color, darkest where the buffer is black. A pixel at the edge of either is never white.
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
local Texture = require("../arc/graphics/Texture")
local Vars: any = require("../Vars")

local f32, idiv, imod = Num.f32, Num.idiv, Num.imod
local FogEvent = FogControl.FogEvent
local tilesize = Vars.tilesize

local FogRenderer = {}
FogRenderer.__index = FogRenderer

export type FogRenderer = typeof(setmetatable(
	{} :: {
		staticFog: FrameBuffer.FrameBuffer,
		dynamicFog: FrameBuffer.FrameBuffer,
		events: any,
		rect: any,
		lastTeam: any,
		-- How many of events were there as the world was last not drawn.
		rested: number,
	},
	FogRenderer
))

function FogRenderer.new(): FogRenderer
	local self: FogRenderer = setmetatable({
		staticFog = FrameBuffer.new(),
		dynamicFog = FrameBuffer.new(),
		events = LongSeq.new(),
		rect = Rect.new(),
		lastTeam = nil :: any,
		rested = 0,
	}, FogRenderer)

	Events.on(EventType.WorldLoadEvent, function(_event: any)
		self.lastTeam = nil
		self.events:clear()
		self.rested = 0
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

-- The world isn't drawn in this frame (roblox/client/Stage). Not upstream's, which draws it in each: what waits now it has drawn before its
-- player can go over to another team, and here it would come to be on that team's map.
function FogRenderer.rest(self: FogRenderer)
	local rules = Vars.state.rules
	if rules.fog and rules.staticFog and Vars.fogControl:getDiscovered(Vars.player.team) ~= nil then
		self.rested = self.events.size
	end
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

	local first = 0
	if rules.staticFog and player.team ~= self.lastTeam then
		self:copyFromCpu()
		first = self.rested
		self.lastTeam = player.team
		clearStatic = false
	end

	local width, height = staticFog:getWidth(), staticFog:getHeight()

	-- draw dynamic fog every frame
	do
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
	if rules.staticFog and (clearStatic or events.size > 0) then
		-- set projection to whole map
		Draw.proj(0, 0, width, height)

		-- if the buffer resized, it contains garbage now, clearStatic it.
		if clearStatic then
			staticFog:begin(Color.black)
		else
			staticFog:begin()
		end

		ScissorStack.push(self.rect:set(1, 1, width - 2, height - 2))

		Draw.color(Color.white)

		-- process new static fog events
		for i = first, events.size - 1 do
			renderEvent(events:get(i))
		end
		events:clear()
		self.rested = 0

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
	if data ~= nil then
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
