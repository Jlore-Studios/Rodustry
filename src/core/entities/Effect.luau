--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Effect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a listener takes effects as events, and a place has only so many marks.

-- A visual effect: a puff of smoke, a muzzle flash. An Effect is not content: ContentData.loadEffects builds each
-- one from the dump (src/core/content/data/effect.luau) into Fx's fields (Fx.none, Fx.hitBulletSmall), giving each
-- its id in dump order, as the constructor does.
--
-- The translation:
--   - Effect(float, float, Cons), Effect(float, Cons) and Effect() are one new(life?, clipsize?, renderer?), told
--     apart as they run: with a function second, the second is the renderer; otherwise it is the clip size.
--   - A builder that shares its name with a field takes set (Block's setRequirements): startDelay(d) is
--     setStartDelay, layer(l) is setLayer, baseRotation(d) is setBaseRotation, followParent(follow) is
--     setFollowParent, rotWithParent(follow) is setRotWithParent, and the container's data() is getData.
--   - The nine at(...) overloads (a Position or x and y, then nothing, a rotation, a color, data) are one at(...).
--   - render(int, Color, ...) keeps its name, and render(EffectContainer), which a subclass overrides, is
--     renderContainer.
--   - shake(float, float) is private and shake(float, float, float, float) and shake(float, float, Position) public:
--     the private one is a local.
--   - EffectContainer is Effect.EffectContainer. It implements Scaled, whose defaults it copies (CLAUDE.md, rule 3).
--   - The renderer's Cons<EffectContainer> is a Luau function. A content effect's comes from Fx.renderers.
--   - A game without a view (Vars.renderer is nil) is a headless one: it makes no effects, shakes or decals.
--   - Effect.listener, a port addition, takes them as events: what a server sends to its players' views
--     (docs/PLAN.md, M14). It sees every effect created, wherever the camera is. What an effect draws from Mathf's
--     generator only when it is seen (a decal's sprite) comes from a generator of its own, so listening never changes
--     the world. A client that plays an event calls create on the same effect.
--   - A place on the ground shows so many marks at a time (PLACE), and one more takes the oldest's. Upstream has no such limit: where enemies
--     die for minutes on one lane, 1,500 scorches lay on each other, a black strip that costs as much as a base. Only what is seen
--     changes: a listener hears of all of them, and each is made as before.
--   - Effect.all has the dump's effects first (ContentData.loadEffects), then those the units' inits and packs make.
local Angles = require("../arc/math/Angles")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Layer = require("../graphics/Layer")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local lazy = require("../java/lazy")
local Pal = require("../graphics/Pal")
local Rand = require("../arc/math/Rand")
local Scaled = require("../arc/math/Scaled")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")

local f32 = Num.f32

local Effect = {}
Effect.__index = Effect

export type Effect = any

-- What a game without a view says it would have shown. color is only valid during the call.
export type Listener = {
	create: ((effect: Effect, x: number, y: number, rotation: number, color: any, data: any) -> ())?,
	shake: ((intensity: number, duration: number, x: number, y: number) -> ())?,
	decal: ((region: string, x: number, y: number, rotation: number, lifetime: number, color: any) -> ())?,
}

Effect.listener = nil :: Listener?

-- The port's: whether an effect is left out, as a client may have it while its frames are late (roblox/client/Detail, src/view/Sparing).
Effect.spares = nil :: ((effect: any, x: number, y: number) -> boolean)?

local shakeFalloff = 10000

-- Every effect, by id from 1: Java's static all, which the constructor appends to.
Effect.all = {} :: { any }

-- Effect(life, clipsize, renderer), Effect(life, renderer) and Effect(), for custom implementations: a second
-- argument that is a function is the renderer, otherwise the clip size.
function Effect.new(life: number?, clipsize: any?, renderer: ((any) -> ())?): Effect
	local self = setmetatable({}, Effect)
	if type(clipsize) == "function" and renderer == nil then
		renderer = clipsize
		clipsize = 50
	end
	self.id = #Effect.all
	table.insert(Effect.all, self)
	-- Runs when the effect renders.
	self.renderer = if renderer ~= nil then renderer else function(_e: any) end
	self.lifetime = if life ~= nil then life else 50
	-- Clip size.
	self.clip = if clipsize ~= nil then clipsize else 0
	-- Time delay before the effect starts.
	self.startDelay = 0
	-- Amount added to rotation.
	self.baseRotation = 0
	-- If true, parent unit data are followed.
	self.followParent = true
	-- If this and followParent are true, the effect will offset and rotate with the parent's rotation.
	self.rotWithParent = false
	self.layer = Layer.effect
	self.layerDuration = 0
	return self
end

function Effect.setStartDelay(self: Effect, d: number): Effect
	self.startDelay = d
	return self
end

function Effect.init(_self: Effect) end

function Effect.setFollowParent(self: Effect, follow: boolean): Effect
	self.followParent = follow
	return self
end

function Effect.setRotWithParent(self: Effect, follow: boolean): Effect
	self.rotWithParent = follow
	return self
end

function Effect.setLayer(self: Effect, l: number, duration: number?): Effect
	self.layer = l
	if duration ~= nil then
		self.layerDuration = duration
	end
	return self
end

function Effect.setBaseRotation(self: Effect, d: number): Effect
	self.baseRotation = d
	return self
end

-- wrap(color) and wrap(color, rotation).
function Effect.wrap(self: Effect, color: any, rotation: number?): any
	return (require :: any)("./effect/WrapEffect").new(self, color, rotation)
end

-- These use the effects, or are used by what they use, so they load on first use (CLAUDE.md, rule 3).
local loadedVars: any, loadedContentData: any

local function Vars(): any
	if loadedVars == nil then
		loadedVars = (require :: any)("../Vars")
	end
	return loadedVars
end

local function ContentData(): any
	if loadedContentData == nil then
		loadedContentData = (require :: any)("../content/ContentData")
	end
	return loadedContentData
end

-- Decal needs the entities, which need the content.
local Decal = lazy(function(): any
	return (require :: any)("./Decal")
end)

local EntityProcess = lazy(function(): any
	return (require :: any)("./EntityProcess")
end)

local EffectState = lazy(function(): any
	return (require :: any)("./EffectState")
end)

local function headless(): boolean
	return Vars().headless or Vars().renderer == nil
end

-- Fx.none, for the effects that wrap another; nil until Fx makes it.
function Effect.none(): any
	return ContentData().field("Fx.none")
end

-- at(pos), at(pos, parentize), at(pos, rotation), at(x, y), at(x, y, rotation), at(x, y, color),
-- at(x, y, rotation, color), at(x, y, rotation, data) and at(x, y, rotation, color, data).
function Effect.at(self: Effect, a: any, b: any?, c: any?, d: any?, e: any?)
	if type(a) == "table" then
		local rotation = if type(b) == "number" then b else 0
		self:create(a:getX(), a:getY(), rotation, Color.white, if b == true then a else nil)
	elseif type(c) == "table" then
		self:create(a, b, 0, c, nil)
	elseif d ~= nil and getmetatable(d :: any) == Color then
		self:create(a, b, c, d, e)
	else
		-- at(x, y, rotation, data), or a null color, which Java can't set an entity's to either.
		self:create(a, b, c or 0, Color.white, d)
	end
end

function Effect.shouldCreate(self: Effect): boolean
	if self == Effect.none() then
		return false
	end
	local listener = Effect.listener
	return (listener ~= nil and listener.create ~= nil) or (not headless() and Vars().renderer.enableEffects)
end

function Effect.create(self: Effect, x: number, y: number, rotation: number, color: any, data: any)
	if not self:shouldCreate() then
		return
	end

	local listener = Effect.listener
	if listener ~= nil and listener.create ~= nil then
		listener.create(self, x, y, rotation, color, data)
	end
	if headless() or not Vars().renderer.enableEffects then
		return
	end
	if Effect.spares ~= nil and Effect.spares(self, x, y) then
		return
	end

	if Core.camera:bounds(Tmp.r1):overlaps(Tmp.r2:setCentered(x, y, self.clip)) then
		if not self.initialized then
			self.initialized = true
			self:init()
		end

		if self.startDelay <= 0 then
			self:add(x, y, rotation, color, data)
		else
			Time.run(self.startDelay, function()
				self:add(x, y, rotation, color, data)
			end)
		end
	end
end

function Effect.add(self: Effect, x: number, y: number, rotation: number, color: any, data: any)
	local entity = EffectState().create()
	entity.effect = self
	entity.rotation = f32(self.baseRotation + rotation)
	entity.data = data
	entity.lifetime = self.lifetime
	entity:set(x, y)
	entity.color:set(color)
	if self.followParent and EntityProcess().is(data, "PosComp") then
		entity.parent = data
		entity.rotWithParent = self.rotWithParent
	end
	entity:add()
end

-- Renders the effect at one moment of its life, and returns the lifetime it then has: a renderer can set it.
function Effect.render(
	self: Effect,
	id: number,
	color: any,
	life: number,
	lifetime: number,
	rotation: number,
	x: number,
	y: number,
	data: any
): number
	local container = Effect.container
	container:set(id, color, life, lifetime, rotation, x, y, data)
	Draw.z(self.layer)
	Draw.reset()
	self:renderContainer(container)
	Draw.reset()

	return container.lifetime
end

-- Renders with this effect's renderer.
function Effect.renderContainer(self: Effect, e: any)
	self.renderer(e)
end

function Effect.get(id: number): any?
	local all = Effect.all
	if id >= #all or id < 0 then
		return nil
	end
	return all[id + 1]
end

-- shake(intensity, duration, x, y) and shake(intensity, duration, loc).
function Effect.shake(intensity: number, duration: number, a: any, b: number?)
	local x: number, y: number = a, b :: any
	if type(a) == "table" then
		x, y = a:getX(), a:getY()
	end
	local listener = Effect.listener
	if listener ~= nil and listener.shake ~= nil then
		listener.shake(intensity, duration, x, y)
	end
	if Core.camera == nil then
		return
	end

	local distance = Core.camera.position:dst(x, y)
	if distance < 1 then
		distance = 1
	end

	if not headless() then
		local falloff = Mathf.clamp(f32(1 / f32(f32(distance * distance) / shakeFalloff)))
		Vars().renderer:shake(f32(falloff * intensity), duration)
	end
end

function Effect.floorDust(x: number, y: number, size: number)
	local tile = Vars().world:tileWorld(x, y)
	if tile ~= nil then
		local color = tile:getFloorColor()
		ContentData().field("Fx.unitLand"):at(x, y, size, color)
	end
end

function Effect.floorDustAngle(effect: any, x: number, y: number, angle: number)
	local tile = Vars().world:tileWorld(x, y)
	if tile ~= nil then
		local color = tile:getFloorColor()
		effect:at(x, y, angle, color)
	end
end

-- Whether anything would show a decal.
local function showsDecals(): boolean
	local listener = Effect.listener
	return not headless() or (listener ~= nil and listener.decal ~= nil)
end

-- A place is this many units wide and high, and shows this many scorches, and this many wrecks and rubble.
local PLACE = 24
local SCORCHES, REMAINS = 1, 9
-- Its marks, each with its id then: one that is gone may be another by now (EntityProcess's pools).
type Place = { at: number, marks: { any }, ids: { number } }
local places: { [number]: Place } = {}

-- Has the oldest mark of a place make room for a new one.
local function crowd(mark: any, x: number, y: number, scorch: boolean)
	local key = (math.floor(x / PLACE) * 65536 + math.floor(y / PLACE)) * 2 + (if scorch then 1 else 0)
	local place = places[key]
	if place == nil then
		place = { at = 0, marks = {}, ids = {} }
		places[key] = place
	end
	local at = place.at % (if scorch then SCORCHES else REMAINS) + 1
	local oldest = place.marks[at]
	if oldest ~= nil and oldest.id == place.ids[at] and oldest.added then
		oldest:remove()
	end
	place.at, place.marks[at], place.ids[at] = at, mark, mark.id
end

-- decal(region, x, y, rotation) and decal(region, x, y, rotation, lifetime, color).
function Effect.decal(region: any, x: number, y: number, rotation: number, lifetimeArg: number?, colorArg: any?)
	if not showsDecals() or region == nil then
		return
	end
	local lifetime = lifetimeArg or 3600
	local color = if colorArg == nil then Pal.rubble else colorArg
	local listener = Effect.listener
	local listening = listener ~= nil and listener.decal ~= nil
	if not listening and not Core.atlas:isFound(region) then
		return
	end

	local tile = Vars().world:tileWorld(x, y)
	if tile == nil or not tile:floor():hasSurface() then
		return
	end

	if listener ~= nil and listener.decal ~= nil then
		listener.decal(region.name, x, y, rotation, lifetime, color)
	end
	if not headless() and Core.atlas:isFound(region) then
		local decal = Decal().create()
		decal:set(x, y)
		decal.rotation = rotation
		decal.lifetime = lifetime
		decal.color:set(color)
		decal.region = region
		decal:add()
		crowd(decal, x, y, string.sub(region.name or "", 1, 7) == "scorch-")
	end
end

-- Picks what only a view sees (the header says why it isn't Mathf's).
local decalRand = Rand.new(0)

-- A region by name: a game without a view has no atlas, and passes the name on.
local function regionNamed(name: string): any
	return if Core.atlas ~= nil then Core.atlas:find(name) else { name = name }
end

function Effect.scorch(x: number, y: number, sizeArg: number)
	if not showsDecals() then
		return
	end

	local size = Mathf.clampInt(sizeArg, 0, 9)

	local region = regionNamed(`scorch-{size}-{decalRand:randomInt(2)}`)
	Effect.decal(region, x, y, decalRand:randomInt(4) * 90, 3600, Pal.rubble)
end

function Effect.rubble(x: number, y: number, blockSize: number)
	if not showsDecals() then
		return
	end

	-- The sizes with a second sprite, for a game without an atlas: upstream's sprites/rubble has 1's and 2's.
	local second = if Core.atlas ~= nil then Core.atlas:has(`rubble-{blockSize}-1`) else blockSize <= 2
	local region = regionNamed(`rubble-{blockSize}-{if second then decalRand:randomInt(0, 1) else 0}`)
	Effect.decal(region, x, y, decalRand:randomInt(4) * 90, 3600, Pal.rubble)
end

function Effect.shockwaveDust(x: number, y: number, rad: number, densityArg: number?)
	local density = densityArg or 1
	local spacing = 12
	local waves = math.max(1, Mathf.ceil(f32(rad / spacing)))
	for i = 0, waves - 1 do
		Time.run(f32(i * 3.5), function()
			local radius = 1 + spacing * i
			local rays = Mathf.ceil(f32(f32(f32(f32(radius * Mathf.PI) * 2) / 6) * density))
			for r = 0, rays - 1 do
				if Mathf.chance(f32(f32(0.7) - f32(i * f32(0.02)))) then
					local angle = f32(f32(r * 360) / rays)
					local ox, oy = Angles.trnsx(angle, radius), Angles.trnsy(angle, radius)
					local t = Vars().world:tileWorld(f32(x + ox), f32(y + oy))
					if t ~= nil then
						local rotation = f32(angle + Mathf.range(30))
						local color = Tmp.c1:set(t:getFloorColor()):mul(f32(f32(1.7) + Mathf.range(f32(0.15))))
						ContentData().field("Fx.podLandDust"):at(t:worldx(), t:worldy(), rotation, color)
					end
				end
			end
		end)
	end
end

function Effect.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Effect then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- The object an effect renders with: its position, time, color and data.
local EffectContainer = {}
EffectContainer.__index = EffectContainer
Effect.EffectContainer = EffectContainer

export type EffectContainer = typeof(setmetatable(
	{} :: {
		x: number,
		y: number,
		time: number,
		lifetime: number,
		rotation: number,
		color: any,
		id: number,
		data: any,
		innerContainer: any?,
	},
	EffectContainer
))

-- Scaled's defaults, taking the container as self (CLAUDE.md, rule 3).
EffectContainer.fout = Scaled.fout
EffectContainer.foutInterp = Scaled.foutInterp
EffectContainer.finInterp = Scaled.finInterp
EffectContainer.finpow = Scaled.finpow
EffectContainer.foutpow = Scaled.foutpow
EffectContainer.finpowdown = Scaled.finpowdown
EffectContainer.foutpowdown = Scaled.foutpowdown
EffectContainer.fslope = Scaled.fslope

function EffectContainer.new(): EffectContainer
	return setmetatable(
		{
			x = 0,
			y = 0,
			time = 0,
			lifetime = 0,
			rotation = 0,
			color = nil,
			id = 0,
			data = nil,
			innerContainer = nil,
		} :: any,
		EffectContainer
	)
end

function EffectContainer.set(
	self: EffectContainer,
	id: number,
	color: any,
	life: number,
	lifetime: number,
	rotation: number,
	x: number,
	y: number,
	data: any
)
	self.x = x
	self.y = y
	self.color = color
	self.time = life
	self.lifetime = lifetime
	self.id = id
	self.rotation = rotation
	self.data = data
end

function EffectContainer.getData(self: EffectContainer): any
	return self.data
end

function EffectContainer.inner(self: EffectContainer): EffectContainer
	if self.innerContainer == nil then
		self.innerContainer = EffectContainer.new()
	end
	return self.innerContainer :: EffectContainer
end

function EffectContainer.scaled(self: EffectContainer, lifetime: number, cons: (EffectContainer) -> ())
	if self.innerContainer == nil then
		self.innerContainer = EffectContainer.new()
	end
	if self.time <= lifetime then
		local inner = self.innerContainer :: EffectContainer
		inner:set(self.id, self.color, self.time, lifetime, self.rotation, self.x, self.y, self.data)
		cons(inner)
	end
end

function EffectContainer.fin(self: EffectContainer): number
	return f32(self.time / self.lifetime)
end

Effect.container = EffectContainer.new()

return Effect
