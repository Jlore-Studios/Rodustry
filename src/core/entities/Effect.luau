--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Effect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data, builders, container and render dispatch; no entities, drawing, sound or world.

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
--   - The nine at(...) overloads (a Position or x and y, then nothing, a rotation, a color, data) are one at(...),
--     and the twelve create(...) overloads one create(...). On a headless server (Vars.headless) they do nothing, as
--     Java's do; on a client every one needs the effect entity and errors.
--   - shake(float, float) is private and shake(float, float, float, float) and shake(float, float, Position) public:
--     one shake(...) for all three, which does nothing on a headless server and errors on a client.
--   - EffectContainer is Effect.EffectContainer. It implements Scaled, whose defaults it copies (CLAUDE.md, rule 3).
--   - The renderer's Cons<EffectContainer> is a Luau function. The dump's renderer lambdas come with Effect, whose
--     own no-op EffectContainer renderer is what a ported effect renders with.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The effect entity (M9): add and a client's at and create, which make one, and the static shake, floorDust,
--     floorDustAngle, decal, scorch, rubble and shockwaveDust helpers, which read the world, the camera or the clock.
--     A client's shouldCreate reads the renderer's toggle and errors too.
--   - Rendering: render(id, ...) (Draw) and each effect's renderer contents; wrap (WrapEffect).
--   - load() does nothing, as upstream's does.
local Layer = require("../graphics/Layer")
local Scaled = require("../arc/math/Scaled")

local Effect = {}
Effect.__index = Effect

export type Effect = any

local function notPorted(what: string): never
	error(`Effect: not yet ported ({what})`, 3)
end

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

function Effect.wrap(_self: Effect, _color: any, _rotation: number?): any
	return notPorted("WrapEffect")
end

-- Vars and Fx, on first use: Vars loads the content, which loads this module.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

local fxModule: any = nil
local function fx(): any
	if fxModule == nil then
		fxModule = (require :: any)("../content/Fx")
	end
	return fxModule
end

-- What shouldCreate asks first: a headless server creates no effect, and nobody creates Fx.none.
local function never(self: Effect): boolean
	return vars().headless or self == fx().none
end

-- Every upstream at(...) form: at(pos), at(pos, parentize), at(pos, rotation), at(x, y), at(x, y, rotation),
-- at(x, y, color), at(x, y, rotation, color), at(x, y, rotation, color, data) and at(x, y, rotation, data).
function Effect.at(self: Effect, _x: any, _y: any?, _rotation: any?, _color: any?, _data: any?)
	if never(self) then
		return
	end
	notPorted("EffectState (M9)")
end

function Effect.shouldCreate(self: Effect): boolean
	if never(self) then
		return false
	end
	return notPorted("Vars.renderer")
end

-- Every upstream create(...) form.
function Effect.create(self: Effect, _x: any, _y: any?, _rotation: any?, _color: any?, _data: any?)
	if never(self) then
		return
	end
	notPorted("EffectState (M9)")
end

function Effect.add(_self: Effect)
	notPorted("EffectState (M9)")
end

function Effect.render(_self: Effect): number
	return notPorted("rendering")
end

-- Renders with this effect's renderer.
function Effect.renderContainer(self: Effect, e: any)
	self.renderer(e)
end

function Effect.get(id: number): any?
	if id >= #Effect.all or id < 0 then
		return nil
	end
	return Effect.all[id + 1]
end

-- The private shake(float, float) and the two public ones. Shaking moves a client's renderer; a headless server has
-- neither that nor a camera.
function Effect.shake(_intensity: number, _duration: number, _x: any?, _y: number?)
	if not vars().headless then
		notPorted("the renderer")
	end
end

function Effect.floorDust()
	notPorted("the world")
end

function Effect.floorDustAngle()
	notPorted("the world")
end

function Effect.decal()
	notPorted("rendering")
end

function Effect.scorch()
	notPorted("rendering")
end

function Effect.rubble()
	notPorted("rendering")
end

function Effect.shockwaveDust()
	notPorted("the world")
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
	return self.time / self.lifetime
end

return Effect
