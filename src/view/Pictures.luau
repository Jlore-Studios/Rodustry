--!strict
-- Rodustry: original file (GPL-3.0).
-- What units drew, kept from one frame to the next. A unit's body, its cell, its outline and its weapons are the same sprites in
-- each frame, at another place. So as long as nothing changed that they are made of, the unit isn't asked to draw: the draw list
-- (DrawList.own) gets what it drew last, at the place and the turn that it has now.
--
-- A Picture is what one unit drew on one layer, as a draw list of its own that is only read (DrawList.seal). The draw list has it as one
-- command, PICTURE. On a layer all of a unit's sprites come right after each other, as upstream's sorting has it, so nothing is
-- lost by taking them together. Upstream's own code draws every picture (UnitType.draw): what is here only says when it has to.
--
-- What a unit's sprites are made of, by what becomes of them when it changes:
--
--   its place, its turn, a mech's sway       the picture is put there
--   health below all of it, which pulses     its cells take the new color
--   a hit's or a repair's flash              all that has it takes the new mix color
--   its walk, its legs, its tracks           what is under its body is drawn again, by the type's drawMech, drawLegs or drawTank
--   its engines, which pulse                 drawn each time, between what is under them and what is over them on their layer
--   its shadow, if it flies or has legs      drawn each time: it is one sprite, whose color goes by the floor
--   its light, in a world that has light     asked for each time (UnitType.drawLight): it is no sprite, but one of LightRenderer's circles
--   a mech's step, an insect's in a crowd    what is under its body, with its soft shadow, is a cell of its type's sheet (Strides), if there is one
--   any of these, in a crowd                 its body is a cell of a sheet of its type and team (Bodies), if there is one
--   where its weapons point and how far they are drawn back, heat, elevation, drowning, team, type, sprites    all is drawn again
--
-- A unit that has more to show than that draws itself as ever, and nothing of it is kept: a player's, one with a shield, items, a payload,
-- one that builds or mines, one that is pointed at, that has a trail, that has parts that move, and
-- any whose type or weapons draw by code of their own (kindOf, odd).
--
-- tests/view/Pictures.spec.luau draws every unit of the content both ways. Whatever a unit's drawing comes to read has to be in one of
-- those lists, or that spec fails.
local Ability = require("../core/entities/abilities/Ability") :: any
local Arrivals = require("./Arrivals")
local Core = require("../core/arc/Core") :: any
local Bodies = require("./Bodies")
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local DrawList = require("./DrawList") :: any
local Layer = require("../core/graphics/Layer") :: any
local Mathf = require("../core/arc/math/Mathf")
local Num = require("../core/java/Num")
local Reach = require("./Reach")
local Rect = require("../core/arc/math/geom/Rect") :: any
local StatusEffect = require("../core/type/StatusEffect") :: any
local Rough = require("./Rough")
local Strides = require("./Strides")
local Team = require("../core/game/Team") :: any
local Time = require("../core/arc/util/Time") :: any
local Treads = require("./Treads")
local UnitType = require("../core/type/UnitType") :: any
local Vars = require("../core/Vars") :: any
local Vec2 = require("../core/arc/math/geom/Vec2") :: any
local Weapon = require("../core/type/Weapon") :: any
local Wholes = require("./Wholes") :: any

local f32 = Num.f32
local readf32, writef32, readu8, readu32 = buffer.readf32, buffer.writef32, buffer.readu8, buffer.readu32
local floor, ceil, max, min, sin, cos, rad = math.floor, math.ceil, math.max, math.min, math.sin, math.cos, math.rad
local TURN = math.pi * 2

local Pictures = {}
Pictures.__index = Pictures

-- A picture as a list: DrawList's fields that are read. And besides:
export type Picture = {
	data: buffer,
	records: number,
	count: number,
	order: { number },
	sources: { any },
	images: { any },
	-- What it sorts by, and its layer.
	key: number,
	z: number,
	-- Another number each time that something in it changes, so that a renderer knows what it has: tone if that is no more than the
	-- colors of sprites.
	version: number,
	tone: number,
	-- Whether its sprites are better off as sprites of their own than as a group. Nil is false.
	loose: boolean?,
	-- Where the unit was as it was drawn, and how it was turned, in degrees. Its sprites turn with it around that place.
	x: number,
	y: number,
	turn: number,
	-- The box that all of it is within as it was drawn: where its middle is from there, and how far it goes to each side of that.
	middleX: number,
	middleY: number,
	halfX: number,
	halfY: number,
}

-- One of a body's, or false where its engines go.
type Slice = any

-- What is known of a type.
type Kind = {
	-- Whether what its units draw can be kept.
	plain: boolean,
	-- The textures of the cells, its own and its weapons'.
	cells: { [any]: boolean },
}

-- The units of a type and a team that a picture draws in one loop (join, spread), and what of them is the same for all in this picture.
type Crowd = {
	kind: any,
	team: any,
	-- The picture that it was last looked at in, and whether there can be one in it.
	picture: number,
	able: boolean,
	count: number,
	units: { any },
	-- Whose each is, by DrawList.own's numbers.
	owners: { number },
	components: any,
	-- Whether they may have something to build, or a payload, and whether they are mechs, or insects.
	plans: boolean,
	payloads: boolean,
	mech: boolean,
	-- Whether they fly. Only those that are to be one sprite each (Wholes) are a crowd then, and which those are. How many there were in view.
	flies: boolean,
	whole: any,
	seen: number,
	-- Whether each gives light.
	lit: boolean,
	-- The team that looks on, if fog may hide them from it.
	viewer: any,
	-- The unit that is pointed at.
	selected: any,
	player: any,
	-- Where one may be to be seen.
	left: number,
	bottom: number,
	right: number,
	top: number,
	-- And how much further out one is that upstream doesn't draw either: beyond its clip size.
	beyond: number,
	tiles: any,
	wide: number,
	high: number,
	-- What Strides and Bodies know of them.
	strides: any,
	bodies: any,
}

-- What is kept of a unit, in its field `pictured`: what its sprites were made of when they were drawn last, and the pictures of
-- them. What changes in every frame isn't worth a picture: there is one once it was drawn the same twice.
type Kept = {
	by: any,
	epoch: number,
	-- The unit's paint (src/view/Paints) and how much of that was there, or -1.
	paint: any,
	coat: number,
	kind: any,
	team: any,
	elevation: number,
	drown: number,
	drownFloor: any,
	-- Three numbers for each weapon: its turn, its recoil and its heat.
	mounts: { number },
	-- In their order, with false where the engines go.
	body: { Slice }?,
	-- The mix color that applyColor gave, whether the unit flashed then, and whether it was hurt.
	mix: number,
	flashed: boolean,
	hurt: boolean,

	-- The same of what is under the body.
	under: { Picture }?,
	underEpoch: number,
	walk: number,
	base: number,
	hit: number,
	heal: number,
	floor: any,
	legs: { number },
	-- Which of its body is its soft shadow and nothing else, or 0: the sheet of its type's legs has that already.
	shade: number,
	-- How far a mech's body is from its place.
	swayX: number,
	swayY: number,
}

export type Pictures = typeof(setmetatable(
	{} :: {
		atlas: any,
		scale: number,
		kinds: { [any]: Kind },
		-- Another number for other sprites.
		epoch: number,
		-- The unit that draws itself now to be kept, for take, and how many requests the list had before.
		unit: any,
		requests: number,
		-- What has mechs' and insects' legs as one sprite (Strides.new), if a host gave it.
		strides: any,
		-- What has the bodies of a crowd as one sprite each (Bodies.new), if a host gave it.
		bodies: any,
		-- What has each unit of a large crowd as one sprite (Wholes.new), if a host gave it.
		wholes: any,
		-- By type and team, and those of this picture that have someone.
		crowds: { [any]: { [any]: Crowd } },
		gathered: { Crowd },
		-- How many units that fly this picture has so far.
		soaring: number,
	},
	Pictures
))

-- DrawList's: a record's bytes, where a sprite has its mix color and its color.
local STRIDE, MIX, COLOR = 92, 8, 12
local F_001, F_002 = f32(0.01), f32(0.02)

-- What draws a unit. A type that has one of its own isn't plain.
local DRAWS = {
	"draw",
	"applyColor",
	"applyOutlineColor",
	"drawEngines",
	"drawLegs",
	"drawLight",
	"drawMech",
	"drawOutline",
	"drawShadow",
	"drawTank",
	"drawUnitBody",
	"drawUnitCell",
	"drawUnitItems",
	"drawUnitSoftShadow",
	"drawWeaponOutlines",
	"drawWeapons",
}

-- The records of any picture, in order, from 0, and nothing, for what none of them has.
-- How many times as far off as a unit its shadow may be (Wholes).
local SLACK = 3
local numbers: { number } = {}
local NONE = table.freeze({})

local sway = Vec2.new()
local view = Rect.new()

function Pictures.new(): Pictures
	return setmetatable(
		{
			atlas = nil,
			scale = 0,
			kinds = {},
			epoch = 0,
			unit = nil,
			requests = 0,
			strides = nil,
			bodies = nil,
			wholes = nil,
			crowds = {},
			gathered = {},
			soaring = 0,
		} :: any,
		Pictures
	)
end

local bits = buffer.create(4)
-- A layer as a draw list keeps it.
local function layered(z: number): number
	writef32(bits, 0, z)
	return readf32(bits, 0)
end

-- The layer of what is under a body on that layer, and of its shadow.
local function underOf(z: number): number
	return layered(f32(z - F_002))
end

local function shadowOf(z: number): number
	return layered(Num.min(Layer.darkness, f32(z - 1)))
end

local function kindOf(self: Pictures, kind: any): Kind
	local known: Kind = { plain = false, cells = {} }
	self.kinds[kind] = known
	for _, name in DRAWS do
		if kind[name] ~= UnitType[name] then
			return known
		end
	end
	if kind.parts.size > 0 or kind.trailLength > 0 or kind.segments > 0 or kind.engineLayer > 0 then
		return known
	end
	for i = 0, kind.engines.size - 1 do
		local engine = kind.engines:get(i)
		if engine.draw ~= UnitType.UnitEngine.draw then
			return known
		end
	end
	for _, ability in kind.abilities do
		if ability.draw ~= Ability.draw then
			return known
		end
	end
	known.cells[kind.cellRegion.texture] = true
	local z = f32(kind.groundLayer + Mathf.clamp(f32(kind.hitSize / 4000), 0, F_001))
	for _, weapon in kind.weapons do
		if weapon.draw ~= Weapon.draw or weapon.drawOutline ~= Weapon.drawOutline or weapon.parts.size > 0 then
			return known
		end
		for _, body in { z, kind.flyingLayer } do
			local layer = layered(f32(body + weapon.layerOffset))
			-- What is drawn again by itself has a layer to itself.
			if layer == underOf(body) or layer == shadowOf(body) then
				return known
			end
		end
		if weapon.cellRegion ~= nil and weapon.cellRegion:found() then
			known.cells[weapon.cellRegion.texture] = true
		end
	end
	-- A cell is known by its texture (recolor), so nothing else may have that.
	local others = { kind.region, kind.outlineRegion, kind.softShadowRegion }
	for _, weapon in kind.weapons do
		table.insert(others, weapon.region)
		table.insert(others, weapon.outlineRegion)
		table.insert(others, weapon.heatRegion)
	end
	for _, region in others do
		if known.cells[region.texture] then
			return known
		end
	end
	known.plain = true
	return known
end

-- The textures of the cells of a type whose bodies can be cells of a sheet in a crowd (Bodies), or nil.
function Pictures.cellsOf(kind: any): { [any]: boolean }?
	local known = kindOf({ kinds = {} } :: any, kind)
	-- The engines of one on the ground don't run (runs).
	local rests = not kind.flying and (kind.engines.size == 0 or kind.useEngineElevation)
	return if known.plain and rests then known.cells else nil
end

-- The components that a unit may have which draw nothing by themselves, or what this file knows.
local KNOWN = {}
for _, name in
	{
		"BuilderComp",
		"BuildingTetherComp",
		"DrawComp",
		"ElevationMoveComp",
		"EntityComp",
		"HealthComp",
		"HitboxComp",
		"ItemsComp",
		"LegsComp",
		"MechComp",
		"MinerComp",
		"PayloadComp",
		"PhysicsComp",
		"PosComp",
		"RotComp",
		"ShieldComp",
		"StatusComp",
		"SyncComp",
		"TankComp",
		"TeamComp",
		"UnitComp",
		"VelComp",
		"WeaponsComp",
	}
do
	KNOWN[name] = true
end
-- By an entity class's components, whether all of them are known.
local classes: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function plainClass(components: { [string]: boolean }): boolean
	local known = true
	for name in components do
		known = known and KNOWN[name] == true
	end
	classes[components] = known
	return known
end

-- Whether a unit has more to draw than what is kept.
local function odd(unit: any): boolean
	local components = unit.components
	local plain = classes[components]
	if plain == nil then
		plain = plainClass(components)
	end
	local renderer = Vars.renderer
	local overlays = if renderer ~= nil then renderer.overlays else nil
	if
		not plain
		or unit.dead
		or unit.shieldAlpha > 0
		or unit.itemTime > 0.01
		or unit.lastActive ~= nil
		or unit.mineTile ~= nil
		or (unit.payloads ~= nil and unit.payloads.size > 0)
		-- With a look of its own (Appearances), or another reason to draw otherwise.
		or rawget(unit, "draw") ~= nil
		or not unit:isAdded()
		or unit:isPlayer()
		or unit:isLocal()
		or unit:activelyBuilding()
		or (overlays ~= nil and overlays.unitFade > 0.001 and overlays.lastSelect == unit)
	then
		return true
	end
	if unit.statuses.size > 0 then
		for _, entry in unit.statuses do
			if entry.effect.draw ~= StatusEffect.draw then
				return true
			end
		end
	end
	return false
end

-- Whether a unit's weapons look as they did.
local function sameMounts(kept: Kept, unit: any): boolean
	local were, n = kept.mounts, 0
	for _, mount in unit.mounts do
		local turn, recoil, heat = were[n + 1], were[n + 2], were[n + 3]
		if turn ~= mount.rotation or recoil ~= mount.recoil or heat ~= mount.heat then
			-- Not all of them show it.
			local weapon = mount.weapon
			if
				turn == nil
				or (turn ~= mount.rotation and weapon.rotate)
				or (recoil ~= mount.recoil and weapon.recoil ~= 0)
				or (heat ~= mount.heat and weapon.heatRegion:found())
			then
				return false
			end
		end
		n += 3
	end
	return were[n + 1] == nil
end

local function noteBody(self: Pictures, kept: Kept, unit: any)
	kept.epoch, kept.kind, kept.team, kept.elevation = self.epoch, unit.type, unit.team, unit.elevation
	kept.drown, kept.drownFloor = unit.drownTime, unit.lastDrownFloor
	local were, n = kept.mounts, 0
	for _, mount in unit.mounts do
		were[n + 1], were[n + 2], were[n + 3] = mount.rotation, mount.recoil, mount.heat
		n += 3
	end
	were[n + 1] = nil
end

local function sameBody(self: Pictures, kept: Kept, unit: any): boolean
	return kept.epoch == self.epoch
		and kept.kind == unit.type
		and kept.team == unit.team
		and kept.elevation == unit.elevation
		and kept.drown == unit.drownTime
		and kept.drownFloor == unit.lastDrownFloor
		and sameMounts(kept, unit)
end

-- What legs are drawn by: where the unit is, since its feet stay as it goes, where each one's foot and joint are, and how far its
-- step is.
local function noteLegs(kept: Kept, unit: any)
	local were, n = kept.legs, 2
	were[1], were[2] = unit.x, unit.y
	for _, leg in unit.legs do
		local foot, joint = leg.base, leg.joint
		were[n + 1], were[n + 2], were[n + 3], were[n + 4] = foot.x, foot.y, joint.x, joint.y
		were[n + 5] = if leg.moving then leg.stage else -1
		n += 5
	end
	were[n + 1] = nil
end

local function sameLegs(kept: Kept, unit: any): boolean
	local were, n = kept.legs, 2
	if were[1] ~= unit.x or were[2] ~= unit.y then
		return false
	end
	for _, leg in unit.legs do
		local foot, joint = leg.base, leg.joint
		if
			were[n + 1] ~= foot.x
			or were[n + 2] ~= foot.y
			or were[n + 3] ~= joint.x
			or were[n + 4] ~= joint.y
			or were[n + 5] ~= (if leg.moving then leg.stage else -1)
		then
			return false
		end
		n += 5
	end
	return were[n + 1] == nil
end

-- The floor that colors a mech's legs, or nil.
local function wet(unit: any): any
	if not unit.components.MechComp or unit:isFlying() then
		return nil
	end
	local on = unit:floorOn()
	return if on.isLiquid then on else nil
end

local function noteUnder(kept: Kept, unit: any)
	kept.underEpoch = kept.epoch
	kept.walk, kept.base = unit.walkTime or unit.treadTime or 0, unit.baseRotation or 0
	kept.hit, kept.heal = math.max(unit.hitTime, 0), math.max(unit.healTime, 0)
	kept.floor = wet(unit)
	if unit.legs ~= nil then
		noteLegs(kept, unit)
	end
	if unit.components.MechComp then
		unit.type:sway(unit, sway)
		kept.swayX, kept.swayY = sway.x, sway.y
	end
end

local function sameUnder(kept: Kept, unit: any): boolean
	return kept.underEpoch == kept.epoch
		and kept.walk == (unit.walkTime or unit.treadTime or 0)
		and kept.base == (unit.baseRotation or 0)
		and kept.hit == math.max(unit.hitTime, 0)
		and kept.heal == math.max(unit.healTime, 0)
		and kept.floor == wet(unit)
		and (unit.legs == nil or sameLegs(kept, unit))
end

-- How what is under a body turns with it. Feet and a mech's legs have a turn of their own, which is noted.
local function underTurn(unit: any): number
	return if unit.components.TankComp then unit.rotation else 0
end

-- Draws what is under a unit's body, as UnitType.draw does.
local function drawUnder(kind: any, unit: any, z: number)
	Draw.z(f32(z - F_002))
	local components = unit.components
	if components.MechComp then
		kind:drawMech(unit)
	end
	if components.TankComp then
		kind:drawTank(unit)
	end
	if components.LegsComp then
		kind:drawLegs(unit)
	end
end

local function newPicture(key: number, z: number, x: number, y: number, turn: number): Picture
	return setmetatable({
		data = buffer.create(STRIDE * 4),
		records = 0,
		count = 0,
		order = numbers,
		sources = {},
		images = NONE,
		shaders = NONE,
		blendings = {},
		oneBlending = false,
		owners = NONE,
		owned = 0,
		looks = NONE,
		looked = false,
		key = key,
		z = z,
		version = 1,
		tone = 1,
		x = x,
		y = y,
		turn = turn,
		middleX = 0,
		middleY = 0,
		halfX = 0,
		halfY = 0,
	}, DrawList) :: any
end

-- Finds the box around a picture. False if it has none, since a sprite is nowhere.
local function measure(picture: any): boolean
	local left, bottom, right, top = math.huge, math.huge, -math.huge, -math.huge
	for i = 0, picture.count - 1 do
		for n = 0, 3 do
			local x, y = picture:corner(i, n)
			if (x + y) * 0 ~= 0 then
				return false
			end
			left, right = math.min(left, x), math.max(right, x)
			bottom, top = math.min(bottom, y), math.max(top, y)
		end
	end
	picture.middleX, picture.middleY = (left + right) / 2 - picture.x, (bottom + top) / 2 - picture.y
	picture.halfX, picture.halfY = (right - left) / 2, (top - bottom) / 2
	return true
end

-- Takes the list's requests from `from` to `to` into pictures, one for each layer. They were drawn at x, y and at that turn. Nil if
-- something among them can't be in one.
local function gather(list: any, from: number, to: number, x: number, y: number, turn: number): { Picture }?
	local requests, requestZ, data = list.requests, list.requestZ, list.data
	local into: { Picture } = {}
	for i = from, to do
		local r, key = requests[i], requestZ[i]
		if type(r) ~= "number" then
			return nil
		end
		local at = r * STRIDE
		local z = readf32(data, at + 4)
		if
			readu8(data, at) > DrawList.QUAD
			or list.images[r + 1]
			or list.sources[r + 1] == nil
			or (list.looked and list.looks[r + 1] ~= nil)
			-- These are drawn into buffers (Renderer.draw).
			or (z > Layer.buildBeam - 1 and z < Layer.shields + 2)
		then
			return nil
		end
		local picture: Picture? = nil
		for _, one in into do
			if one.key == key then
				picture = one
				break
			end
		end
		if picture == nil then
			picture = newPicture(key, z, x, y, turn)
			table.insert(into, picture :: Picture)
		end
		local its: any = picture
		local n = its.count
		local size = buffer.len(its.data)
		if (n + 1) * STRIDE > size then
			local grown = buffer.create(size * 2)
			buffer.copy(grown, 0, its.data)
			its.data = grown
		end
		buffer.copy(its.data, n * STRIDE, data, at, STRIDE)
		its.sources[n + 1], its.blendings[n + 1] = list.sources[r + 1], list.blendings[r + 1]
		its.count, its.records = n + 1, n + 1
		if numbers[n + 1] == nil then
			numbers[n + 1] = n
		end
	end
	for _, picture in into do
		if not measure(picture) then
			return nil
		end
	end
	return into
end

-- Has the pictures of the list's last requests, from `from`, in their place, if there can be any.
local function swap(list: any, from: number, x: number, y: number, turn: number): { Picture }?
	if from > list.numRequests then
		return {}
	end
	local pictures = gather(list, from, list.numRequests, x, y, turn)
	if pictures ~= nil then
		list:rewind(from - 1, list.requests[from])
		for _, picture in pictures do
			list:again(picture, x, y, turn)
		end
	end
	return pictures
end

-- Whether a unit's engines show (UnitType.drawEngines).
local function runs(kind: any, unit: any): boolean
	return kind.engines.size > 0 and (if kind.useEngineElevation then unit.elevation else 1) > f32(0.0001)
end

-- The first request of the engines' circles, two for each, from `from`, or nil if they aren't where they should be.
local function enginesAt(list: any, from: number, count: number): number?
	local circle = Core.atlas:find("circle").texture
	for i = from, list.numRequests - count + 1 do
		local all = true
		for n = i, i + count - 1 do
			local r = list.requests[n]
			all = all and type(r) == "number" and list.sources[r + 1] == circle
		end
		if all then
			return i
		end
	end
	return nil
end

-- Which of a body's pictures is the soft shadow alone, or 0.
local function shadeOf(kind: any, body: { Slice }): number
	for n, picture in body do
		if picture and picture.count == 1 and picture.sources[1] == kind.softShadowRegion.texture then
			return n
		end
	end
	return 0
end

-- Has a body's pictures where they go now, with its engines among them. Without the one of number `but`.
local function putBody(kept: Kept, list: any, unit: any, z: number, but: number)
	local x, y = unit.x, unit.y
	local atX, atY = x + kept.swayX, y + kept.swayY
	for n, picture in kept.body :: { Slice } do
		if n == but then
			continue
		elseif picture then
			list:again(picture, atX, atY, unit.rotation)
		else
			unit.x, unit.y = atX, atY
			Draw.z(z)
			unit.type:drawEngines(unit)
			unit.x, unit.y = x, y
		end
	end
end

-- After a unit that again() let draw itself.
function Pictures.take(self: Pictures, list: any)
	local unit = self.unit
	if unit == nil then
		return
	end
	self.unit = nil
	local kept: Kept, kind = unit.pictured, unit.type
	-- What is under the body comes first, and stays as it is this time.
	local requestZ = list.requestZ
	local z = layered(kind:bodyLayer(unit))
	local shadow, under = DrawList.keyOf(shadowOf(z)), DrawList.keyOf(underOf(z))
	local from = self.requests + 1
	while from <= list.numRequests and requestZ[from] == shadow do
		from += 1
	end
	while from <= list.numRequests and requestZ[from] == under do
		from += 1
	end
	local x, y, turn = unit.x + kept.swayX, unit.y + kept.swayY, unit.rotation
	local engines = if runs(kind, unit) then kind.engines.size * 2 else 0
	local first = if engines > 0 then enginesAt(list, from, engines) else list.numRequests + 1
	if first == nil then
		return
	end
	local lower = gather(list, from, first - 1, x, y, turn)
	local upper = gather(list, first + engines, list.numRequests, x, y, turn)
	if lower == nil or upper == nil then
		return
	end
	local body: { Slice } = lower :: any
	if engines > 0 then
		table.insert(body, false)
		table.move(upper, 1, #upper, #body + 1, body :: any)
	end
	kept.body = body
	local components = unit.components
	kept.shade = if components.MechComp or components.LegsComp then shadeOf(kind, body) else 0
	if from <= list.numRequests then
		list:rewind(from - 1, list.requests[from])
	end
	putBody(kept, list, unit, z, 0)
	kind:applyColor(unit)
	kept.mix, kept.flashed = layered(Core.batch.mixColorPacked), unit.hitTime > 0 or unit.healTime > 0
	kept.hurt = Mathf.clamp(unit:healthf()) < 1
	Draw.reset()
end

-- Gives all records that have a mix color another one.
local function remix(pictures: { Slice }, from: number, to: number)
	for _, picture in pictures do
		if not picture then
			continue
		end
		local data, found = picture.data, false
		for at = MIX, (picture.count - 1) * STRIDE + MIX, STRIDE do
			if readf32(data, at) == from then
				writef32(data, at, to)
				found = true
			end
		end
		if found then
			picture.version += 1
		end
	end
end

local function recolor(pictures: { Slice }, cells: { [any]: boolean }, color: number)
	writef32(bits, 0, color)
	color = readf32(bits, 0)
	for _, picture in pictures do
		if not picture then
			continue
		end
		local data = picture.data
		for n, source in picture.sources do
			local at = (n - 1) * STRIDE + COLOR
			if cells[source] and readu8(data, at - COLOR) == DrawList.SPRITE and readf32(data, at) ~= color then
				writef32(data, at, color)
				picture.tone += 1
			end
		end
	end
end

-- Draws a unit whose body is a cell of its sheet (Bodies), as UnitType.draw does.
local function drawCell(self: Pictures, list: any, unit: any, sheet: any)
	local kind = unit.type
	local z = kind:bodyLayer(unit)
	if unit:isFlying() or kind.shadowElevation > 0 then
		Draw.z(shadowOf(z))
		kind:drawShadow(unit)
	end
	local x, y = unit.x, unit.y
	if unit.components.MechComp then
		kind:sway(unit, sway)
		x, y = x + sway.x, y + sway.y
	end
	list:z(f32(z - F_002))
	if self.strides == nil or not self.strides:again(list, unit) then
		drawUnder(kind, unit, z)
		if kind.drawSoftShadow then
			Draw.z(Num.min(f32(z - F_001), Layer.bullet - 1))
			kind:drawUnitSoftShadow(x, y, unit.rotation, 1)
		end
	end
	Draw.z(z)
	self.bodies:draw(list, unit, sheet, x, y)
	if Vars.state.rules.lighting then
		local atX, atY = unit.x, unit.y
		unit.x, unit.y = x, y
		kind:drawLight(unit)
		unit.x, unit.y = atX, atY
	end
	Draw.z(z)
	Draw.reset()
end

-- Whether one of a unit's statuses draws something.
local function marked(unit: any): boolean
	for _, entry in unit.statuses do
		if entry.effect.draw ~= StatusEffect.draw then
			return true
		end
	end
	return false
end

-- controller.components ~= nil, by its class: an AI has none, which takes a look at each class that it comes from.
local composed: { [any]: boolean } = {}
local function hasComponents(controller: any): boolean
	local class = getmetatable(controller)
	if class == nil then
		return controller.components ~= nil
	end
	local has = composed[class]
	if has == nil then
		has = controller.components ~= nil
		composed[class] = has
	end
	return has
end

local function newCrowd(kind: any, team: any): Crowd
	return {
		kind = kind,
		team = team,
		picture = -1,
		able = false,
		count = 0,
		units = {},
		owners = {},
		components = nil,
		plans = false,
		payloads = false,
		mech = false,
		flies = false,
		whole = nil,
		seen = 0,
		lit = false,
		viewer = nil,
		selected = nil,
		player = nil,
		left = 0,
		bottom = 0,
		right = 0,
		top = 0,
		beyond = 0,
		tiles = nil,
		wide = 0,
		high = 0,
		strides = nil,
		bodies = nil,
	}
end

-- Finds out whether a type's units in a team can be a crowd in this picture, which begins, as far as that is the same for all of them. It is
-- asked again for each picture, so nothing here can be out of date.
local function look(self: Pictures, crowd: Crowd, unit: any)
	crowd.picture, crowd.able, crowd.count = self.bodies.picture, false, 0
	local seen = crowd.seen
	crowd.flies, crowd.whole, crowd.seen = false, nil, 0
	-- Of a picture that never came to its end.
	table.clear(crowd.units)
	local kind, team = crowd.kind, crowd.team
	local rules, player, renderer = Vars.state.rules, Vars.player, Vars.renderer
	local known = self.kinds[kind]
	if
		known == nil
		or not known.plain
		or self.atlas ~= Core.atlas
		or self.scale ~= Draw.sclField
		or not kind.healFlash
		or kind.sway ~= UnitType.sway
		or kind.bodyLayer ~= UnitType.bodyLayer
		or not (classes[unit.components] or plainClass(unit.components))
	then
		return
	end
	local components = unit.components
	local mech, insect = components.MechComp == true, unit.legs ~= nil
	if (mech and insect) or components.TankComp or (kind.engines.size > 0 and not kind.useEngineElevation) then
		return
	end
	local reach = Reach.of(kind)
	if reach == nil then
		return
	end
	local far = reach
	if not mech and not insect then
		if not kind.flying or self.wholes == nil then
			return
		end
		local whole = self.wholes:crowd(kind, team, "flier", nil, self.bodies:known(kind, team), seen)
		crowd.flies, crowd.whole, crowd.able = true, whole, whole ~= nil
		if whole ~= nil then
			-- And its shadow.
			far = math.max(far, whole.sheet.reach * 1.5 + 20)
		end
	else
		local bodies = self.bodies:crowd(kind, team)
		local strides = if bodies ~= nil then self.strides:crowd(kind, insect) else nil
		if strides == nil then
			return
		end
		crowd.able, crowd.mech, crowd.bodies, crowd.strides = true, mech, bodies, strides
		far = math.max(far, strides.sheet.reach * 1.5)
	end
	crowd.components = components
	crowd.plans, crowd.payloads = components.BuilderComp == true, components.PayloadComp == true
	local overlays = if renderer ~= nil then renderer.overlays else nil
	crowd.selected = if overlays ~= nil and overlays.unitFade > 0.001 then overlays.lastSelect else nil
	crowd.player = player
	crowd.viewer = if rules.fog and team ~= player.team then player.team else nil
	crowd.lit = rules.lighting and rules.unitLight and kind.lightRadius > 0
	Core.camera:bounds(view)
	crowd.left, crowd.bottom = view.x - far, view.y - far
	crowd.right, crowd.top = view.x + view.width + far, view.y + view.height + far
	crowd.beyond = math.max(0, kind.clipSize / 2 - far)
	local tiles = Vars.world.tiles
	crowd.tiles, crowd.wide, crowd.high = tiles.array, tiles.width, tiles.height
	table.insert(self.gathered, crowd)
end

-- DrawList.own, before anything else is asked of a unit: whether it is one of a crowd, of which each looks like all others of its type and team but
-- for its place and turns, its step, its recoil, its health and a hit's flash. Those are drawn together, once all are known (spread), or not at all if
-- they are out of view. It says of the same units as `again` that they are a cell, where it is sure; whatever is another way `again` looks at.
function Pictures.join(self: Pictures, list: any, unit: any): boolean
	local kind, team, bodies = unit.type, unit.team, self.bodies
	if bodies == nil or self.strides == nil then
		return false
	end
	local ofTeams = self.crowds[kind]
	local crowd: Crowd? = if ofTeams ~= nil then ofTeams[team] else nil
	if crowd == nil or crowd.picture ~= bodies.picture then
		if crowd == nil then
			if ofTeams == nil then
				ofTeams = {}
				self.crowds[kind] = ofTeams
			end
			crowd = newCrowd(kind, team)
			ofTeams[team] = crowd :: Crowd
		end
		look(self, crowd :: Crowd, unit)
	end
	local its = crowd :: Crowd
	local x, y, flies = unit.x, unit.y, its.flies
	if
		its.viewer ~= nil
		and (its.lit or (x >= its.left and x <= its.right and y >= its.bottom and y <= its.top))
		and rawget(unit, "draw") == nil
		and unit:inFogTo(its.viewer)
	then
		-- UnitType.draw leaves out all of it, its light too.
		return true
	end
	if flies and x >= its.left and x <= its.right and y >= its.bottom and y <= its.top then
		its.seen += 1
		self.soaring += 1
	end
	if not its.able then
		return false
	end
	local beyond = its.beyond
	if
		(x < its.left - beyond or x > its.right + beyond or y < its.bottom - beyond or y > its.top + beyond)
		and unit.mineTile == nil
		and not its.lit
		and not (its.plans and unit.plans.size > 0)
	then
		-- Nothing of it is seen, whatever it has to show. One that builds or mines has a beam that reaches further, and so may a light.
		return true
	end
	local controller = unit.controller
	if
		unit.dead
		or not unit.added
		or unit.components ~= its.components
		or unit.elevation ~= (if flies then 1 else 0)
		or unit.shieldAlpha > 0
		or unit.itemTime > 0.01
		or unit.drownTime > 0
		or unit.lastActive ~= nil
		or unit.mineTile ~= nil
		or rawget(unit, "draw") ~= nil
		or unit.paint ~= nil
		or unit == its.selected
		or (controller ~= nil and (controller == its.player or hasComponents(controller)))
		or (its.plans and unit.plans.size > 0)
		or (its.payloads and unit.payloads.size > 0)
		or (unit.statuses.size > 0 and marked(unit))
	then
		return false
	end
	if flies then
		-- Those that go over to it aren't all there yet (Wholes.STEP).
		if unit.hitTime > 0 or unit.healTime > 0 or unit.id % 16 >= its.whole.share * 16 then
			return false
		end
	elseif its.mech then
		-- On what is liquid its legs have the floor's color.
		local column, row = floor(x / 8 + 0.5), floor(y / 8 + 0.5)
		if column >= 0 and row >= 0 and column < its.wide and row < its.high then
			local tile = its.tiles[row * its.wide + column + 1]
			if tile ~= nil and tile.floorField.isLiquid then
				return false
			end
		end
	end
	if x < its.left or x > its.right or y < its.bottom or y > its.top then
		-- Out of view. Its light may not be, which DrawList.sees knows.
		return not its.lit
	elseif x ~= x or y ~= y then
		return false
	end
	local n, owned = its.count + 1, list.owned + 1
	its.count, its.units[n], its.owners[n] = n, unit, owned
	list.owned, list.entities[owned], list.entityX[owned], list.entityY[owned] = owned, unit, x, y
	if unit.pictured ~= nil then
		-- What was kept of it isn't looked after meanwhile.
		unit.pictured = nil
	end
	return true
end

-- What is known of a type, with the sprites that there are now.
local function knownOf(self: Pictures, kind: any): Kind
	if self.atlas ~= Core.atlas or self.scale ~= Draw.sclField then
		-- Other sprites: nothing that was kept is right.
		self.atlas, self.scale, self.kinds = Core.atlas, Draw.sclField, {}
		self.epoch += 1
	end
	return self.kinds[kind] or kindOf(self, kind)
end

-- One of many that nobody has shown yet, in place of itself: its icon, until its sheets are there (Arrivals). Whether it did; if not, it draws itself.
local function stand(self: Pictures, list: any, unit: any): boolean
	local kind = unit.type
	if not kind.fullIcon:found() or unit:isPlayer() or (unit.statuses.size > 0 and (unit:isBoss() or marked(unit))) then
		return false
	elseif unit:inFogTo(Vars.player.team) or (DrawList.sees ~= nil and not DrawList.sees(unit)) then
		return true
	end
	local components, known = unit.components, knownOf(self, kind)
	local insect = components.LegsComp == true
	local waits = false
	if known.plain and (insect or components.MechComp) and not kind.flying then
		local body, legs = self.bodies:awaits(kind, unit.team), self.strides:awaits(kind, insect)
		if body and legs and Arrivals.changes() then
			Arrivals.changed()
			return false
		end
		waits = body ~= nil and legs ~= nil
	end
	if not Arrivals.stands(unit, waits) then
		return false
	end
	if waits then
		-- They are made as if it drew itself.
		self.bodies:of(unit, known.cells)
		self.strides:of(unit)
		if insect then
			Treads.sheeted(unit)
		end
	end
	local owned = list.owned + 1
	list.owned, list.owner = owned, owned
	list.entities[owned], list.entityX[owned], list.entityY[owned] = unit, unit.x, unit.y
	Draw.z(kind:bodyLayer(unit))
	kind:applyColor(unit)
	Draw.rect(kind.fullIcon, unit.x, unit.y, unit.rotation - 90)
	Draw.reset()
	if kind.drawCell and (unit.team ~= Team.sharded or unit:damaged()) and kind.cellRegion:found() then
		-- An icon has the cell in the color of sharded. Whose a unit is has to be seen.
		kind:drawUnitCell(unit)
	end
	list.owner = 0
	return true
end

-- Those of a picture that are new.
local news: { any } = {}

-- EntityGroup.draw for what a client draws: those of a crowd have no box to ask for first. Any other is drawn as there, if its box is in view.
function Pictures.group(group: any, draw: (any) -> ())
	local list = Core.batch
	local pictures = list.pictures
	if not list.filed or pictures == nil or not list.sort or list.flushing or pictures.bodies == nil then
		group:draw(draw)
		return
	end
	local viewport = group.viewport
	Core.camera:bounds(viewport)
	local left, bottom = viewport.x, viewport.y
	local right, top = left + viewport.width, bottom + viewport.height
	local array, rests, count = group.array, DrawList.rests, 0
	local most = if pictures.strides ~= nil then Arrivals.begin() else nil
	table.clear(news)
	local some = Arrivals.some()
	group.indexField = 0
	while group.indexField < array.size do
		local item = array.items[group.indexField + 1]
		local unit = item.mounts ~= nil
		if unit then
			count += 1
			if count % 16 == 0 and rests ~= nil then
				rests()
			end
			local stood = some and Arrivals.of(item) == false
			if (not stood or Arrivals.changes()) and pictures:join(list, item) then
				if stood then
					Arrivals.changed()
				end
				Arrivals.note(item)
				group.indexField += 1
				continue
			end
			list.asked = item
		end
		local half, x, y = item:clipSize() / 2, item.x, item.y
		if x + half > left and x - half < right and y + half > bottom and y - half < top then
			local was = if unit then Arrivals.of(item) else true
			if was == nil and most ~= nil then
				table.insert(news, item)
			elseif was ~= false or not stand(pictures, list, item) then
				if unit then
					Arrivals.note(item)
				end
				draw(item)
			end
		end
		group.indexField += 1
	end
	local many = #news > (most or 0)
	for i, unit in news do
		if i % 16 == 0 and rests ~= nil then
			rests()
		end
		list.asked = unit
		if not many or not stand(pictures, list, unit) then
			Arrivals.note(unit)
			draw(unit)
		end
	end
	table.clear(news)
	list.asked = nil
end

-- The arrays of a file, with room for cells of a sheet.
local function open(list: any, z: number, sheet: any): any
	local file = list:file(layered(z))
	local reach = sheet.reach
	DrawList.run(file, sheet.regions[1].texture, reach * 2, reach * 2, sheet.radius)
	return file
end

-- Draws all of a crowd, as drawCell does one.
local function drawCrowd(list: any, crowd: Crowd)
	local kind, units, owners, count, mech = crowd.kind, crowd.units, crowd.owners, crowd.count, crowd.mech
	local strides, bodies = crowd.strides, crowd.bodies
	strides.count += count
	bodies.count += count
	local z = kind:bodyLayer(units[1])
	if kind.shadowElevation > 0 then
		Draw.z(shadowOf(z))
		for i = 1, count do
			list.owner = owners[i]
			kind:drawShadow(units[i])
		end
		list.owner = 0
	end

	local under, over = open(list, f32(z - F_002), strides.sheet), open(list, z, bodies.sheet)
	local steps, cells = strides.sheet.regions, bodies.sheet.regions
	local STEPS, KINDS, period = Strides.STEPS, Bodies.KINDS, strides.period
	local underCells, underX, underY, underTurns = under.regions, under.xs, under.ys, under.turns
	local underColors, underOwners, n = under.colors, under.owners, under.count
	local overCells, overX, overY, overTurns = over.regions, over.xs, over.ys, over.turns
	local overColors, overOwners, m = over.colors, over.owners, over.count
	-- A mech's sway (UnitType.sway): walkExtend goes from 0 to 4 in four strides.
	local side, front = kind.mechSideSway, kind.mechFrontSway
	local round = kind.mechStride * 4
	local sways = mech and (side ~= 0 or front ~= 0)
	local places: { number } = bodies.levels
	local moves = false
	for _, places_ in places do
		moves = moves or places_ > 1
	end
	local now, plain, lit = Time.time, DrawList.PLAIN, crowd.lit
	for i = 1, count do
		local unit, owner = units[i], owners[i]
		local x, y, base = unit.x, unit.y, unit.baseRotation
		local walked = if mech then unit.walkTime else unit.totalLength
		if not mech then
			Treads.sheeted(unit)
		end
		n += 1
		underCells[n] = steps[min(floor(walked % period / period * STEPS), STEPS - 1) + 1]
		underX[n], underY[n], underTurns[n], underColors[n], underOwners[n] = x, y, base - 90, plain, owner

		if sways then
			local along = walked % round / round * TURN
			local angle = rad(base)
			local c, s = cos(angle), sin(angle)
			local aside, ahead = sin(along) * side, sin(along * 2) * front
			x -= s * aside + c * ahead
			y += c * aside - s * ahead
		end
		if lit then
			-- From where the body is, as UnitType.draw has it.
			unit.x, unit.y = x, y
			kind:drawLight(unit)
			unit.x, unit.y = underX[n], underY[n]
		end
		local first = 1
		if moves then
			local times = KINDS
			for k, mount in unit.mounts do
				local most = places[k]
				if most > 1 then
					local far = mount.recoil
					if far > 0 then
						local pow = mount.weapon.recoilPow
						if pow ~= 1 then
							far = far ^ pow
						end
						first += min(most - 1, floor(far * (most - 1) + 0.5)) * times
					end
					times *= most
				end
			end
		end
		local turn = unit.rotation - 90
		m += 1
		overCells[m], overX[m], overY[m], overTurns[m] = cells[first], x, y, turn
		overColors[m], overOwners[m] = plain, owner
		if unit.hitTime > 0 or unit.healTime > 0 then
			kind:applyColor(unit)
			writef32(bits, 0, Core.batch.mixColorPacked)
			m += 1
			overCells[m], overX[m], overY[m], overTurns[m] = cells[first + 2], x, y, turn
			overColors[m], overOwners[m] = readu32(bits, 0), owner
			Draw.reset()
		end
		local health = unit.health / unit.maxHealth
		if health < 1 then
			-- As UnitType.cellColor.
			local rest = 1 - (if health < 0 then 0 else health)
			local bright = 1 - rest + (sin(now / (max(5 - 5 * rest, 1) * 2)) + 1) * rest / 2
			if bright < 1 then
				-- Black, as clear as Color.toFloatBits has it.
				m += 1
				overCells[m], overX[m], overY[m], overTurns[m] = cells[first + 1], x, y, turn
				overColors[m], overOwners[m] = floor((1 - bright) * 127.5) * 0x2000000, owner
			end
		end
	end
	under.count, over.count = n, m
end

-- The shadows that a crowd's units cast, each a sprite, for those that are one sprite each.
local function drawCast(list: any, crowd: Crowd, its: any, z: number)
	local kind, units, owners = crowd.kind, crowd.units, crowd.owners
	local file = list:apart(shadowOf(z))
	-- It is far below: who sees it come a little later.
	file.slack = SLACK
	local sheet, plain = its.sheet, DrawList.PLAIN
	local shadow, reach = sheet.regions[#sheet.regions], sheet.reach
	DrawList.run(file, shadow.texture, reach * 2, reach * 2, sheet.radius)
	-- As UnitType.drawShadow has it.
	local e = math.clamp(if crowd.flies then 1 else 0, kind.shadowElevation, 1) * kind.shadowElevationScl
	local offX, offY = UnitType.shadowTX * e, UnitType.shadowTY * e
	local tiles, wide, high = crowd.tiles, crowd.wide, crowd.high
	local share, n = its.share * 16, file.count
	for i = 1, crowd.count do
		local unit = units[i]
		if share < 16 and unit.id % 16 >= share then
			continue
		end
		local x, y = unit.x + offX, unit.y + offY
		local column, row = floor(x / 8 + 0.5), floor(y / 8 + 0.5)
		local tile = if column >= 0
				and row >= 0
				and column < wide
				and row < high
			then tiles[row * wide + column + 1]
			else nil
		if tile ~= nil and tile.floorField.canShadow then
			n += 1
			file.regions[n], file.xs[n], file.ys[n], file.turns[n] = shadow, x, y, unit.rotation - 90
			file.colors[n], file.owners[n] = plain, owners[i]
		end
	end
	file.count = n
end

-- Draws all of a crowd with a sprite for each.
local function drawWhole(list: any, crowd: Crowd, its: any)
	local kind, units, owners, count, mech = crowd.kind, crowd.units, crowd.owners, crowd.count, crowd.mech
	local strides, bodies = crowd.strides, crowd.bodies
	local z = kind:bodyLayer(units[1])
	if its.casts then
		drawCast(list, crowd, its, z)
	end
	local file, over = list:apart(layered(z))
	local sheet, flash = its.sheet, bodies.sheet
	DrawList.run(file, sheet.regions[1].texture, sheet.reach * 2, sheet.reach * 2, sheet.radius)
	local cells, xs, ys, turns = file.regions, file.xs, file.ys, file.turns
	local colors, by, n = file.colors, file.owners, file.count
	local regions, STEPS, TURNS, HURT = its.sheet.regions, Wholes.STEPS, Wholes.TURNS, Wholes.HURT
	local span, period, plain, lit = its.span, strides.period, DrawList.PLAIN, crowd.lit
	-- Those that go over to it aren't all there yet (Wholes.STEP).
	local share, rest = its.share * 16, nil :: any
	for i = 1, count do
		local unit = units[i]
		if share < 16 and unit.id % 16 >= share then
			rest = rest or { units = {}, owners = {} }
			table.insert(rest.units, unit)
			table.insert(rest.owners, owners[i])
			continue
		end
		local rotation = unit.rotation
		local walked = if mech then unit.walkTime else unit.totalLength
		if not mech then
			Treads.sheeted(unit)
		end
		n += 1
		cells[n] = regions[floor((rotation - unit.baseRotation) % span / span * TURNS + 0.5) % TURNS * STEPS + min(
			floor(walked % period / period * STEPS),
			STEPS - 1
		) + 1]
		xs[n], ys[n], turns[n], by[n] = unit.x, unit.y, rotation - 90, owners[i]
		local health = unit.health / unit.maxHealth
		colors[n] = if health >= 1 then plain else HURT[max(1, ceil(health * 4))]
		if unit.hitTime > 0 or unit.healTime > 0 then
			-- As drawCrowd has it, with the weapons at rest.
			kind:applyColor(unit)
			writef32(bits, 0, Core.batch.mixColorPacked)
			DrawList.run(over, flash.regions[1].texture, flash.reach * 2, flash.reach * 2, flash.radius)
			local m = over.count + 1
			over.count = m
			over.regions[m], over.xs[m], over.ys[m] = flash.regions[3], unit.x, unit.y
			over.turns[m], over.colors[m], over.owners[m] = rotation - 90, readu32(bits, 0), owners[i]
			Draw.reset()
		end
		if lit then
			kind:drawLight(unit)
		end
	end
	strides.count += n - file.count
	bodies.count += n - file.count
	file.count = n
	if rest ~= nil then
		local others = table.clone(crowd)
		others.units, others.owners, others.count = rest.units, rest.owners, #rest.units
		drawCrowd(list, others)
	end
end

-- The same of those that fly.
local function drawSoaring(list: any, crowd: Crowd, its: any)
	local kind, units, owners, count = crowd.kind, crowd.units, crowd.owners, crowd.count
	local z = kind:bodyLayer(units[1])
	drawCast(list, crowd, its, z)
	local file = list:apart(layered(z))
	local sheet, HURT, plain, lit = its.sheet, Wholes.HURT, DrawList.PLAIN, crowd.lit
	local body, reach = sheet.regions[1], sheet.reach
	DrawList.run(file, body.texture, reach * 2, reach * 2, sheet.radius)
	local n = file.count
	for i = 1, count do
		local unit = units[i]
		n += 1
		file.regions[n], file.xs[n], file.ys[n] = body, unit.x, unit.y
		file.turns[n], file.owners[n] = unit.rotation - 90, owners[i]
		local health = unit.health / unit.maxHealth
		file.colors[n] = if health >= 1 then plain else HURT[max(1, ceil(health * 4))]
		if lit then
			kind:drawLight(unit)
		end
	end
	file.count = n
end

local function before(one: Crowd, other: Crowd): boolean
	if one.kind ~= other.kind then
		return one.kind.id < other.kind.id
	end
	return one.team.id < other.team.id
end

-- Before the list sorts what it has: draws the crowds that `join` gathered.
function Pictures.spread(self: Pictures, list: any)
	local gathered = self.gathered
	-- One that flies has as many sprites as two that walk.
	Rough.counted += self.soaring * 2
	self.soaring = 0
	if #gathered == 0 then
		return
	end
	for _, crowd in gathered do
		if not crowd.flies then
			Rough.counted += crowd.count
		end
	end
	-- What lies on one layer lies as it did in the last picture, whoever was the first in this one.
	table.sort(gathered, before)
	local z = list.zField
	for _, crowd in gathered do
		if DrawList.rests ~= nil then
			DrawList.rests()
		end
		if crowd.count > 0 then
			local way = if crowd.flies then "flier" elseif crowd.mech then "mech" else "insect"
			local its = crowd.whole
			if its == nil and self.wholes ~= nil then
				its = self.wholes:crowd(crowd.kind, crowd.team, way, crowd.strides, crowd.bodies, crowd.count)
			end
			if its == nil then
				drawCrowd(list, crowd)
			elseif crowd.flies then
				drawSoaring(list, crowd, its)
			else
				drawWhole(list, crowd, its)
			end
			table.clear(crowd.units)
			crowd.count = 0
		end
		-- Nobody joins what is drawn.
		crowd.able, crowd.selected, crowd.player, crowd.tiles, crowd.whole = false, nil, nil, nil, nil
		crowd.viewer = nil
	end
	table.clear(gathered)
	list:z(z)
end

-- DrawList.own, before a unit draws itself: whether the list has all of it already. If not, take() has to come after it.
function Pictures.again(self: Pictures, list: any, unit: any): boolean
	self.unit = nil
	local kind = unit.type
	local known = knownOf(self, kind)
	if not known.plain or odd(unit) then
		unit.pictured = nil
		return false
	elseif unit:inFogTo(Vars.player.team) then
		return true
	end
	local flashes = unit.hitTime > 0 or unit.healTime > 0
	if flashes and not kind.healFlash then
		-- What color it flashes in is what was drawn last (applyColor).
		unit.pictured = nil
		return false
	end
	-- A skin that the client paints: the sheets are of the sprites as they are.
	local paint = unit.paint
	if self.bodies ~= nil and paint == nil and not runs(kind, unit) then
		local sheet = self.bodies:of(unit, known.cells)
		if sheet ~= nil then
			-- What was kept of it isn't looked after meanwhile.
			unit.pictured = nil
			drawCell(self, list, unit, sheet)
			return true
		end
	end
	local kept: Kept = unit.pictured
	local coat = if paint ~= nil then paint.version else -1
	if kept == nil or kept.by ~= self or kept.paint ~= paint or kept.coat ~= coat or not sameBody(self, kept, unit) then
		if kept == nil or kept.by ~= self then
			kept = { by = self, mounts = {}, legs = {}, shade = 0, swayX = 0, swayY = 0 } :: any
			unit.pictured = kept
		end
		kept.paint, kept.coat = paint, coat
		kept.body, kept.under = nil, nil
		noteBody(self, kept, unit)
		noteUnder(kept, unit)
		return false
	end
	local under = sameUnder(kept, unit)
	if not under then
		kept.under = nil
		noteUnder(kept, unit)
	end
	local body = kept.body
	if body == nil then
		self.unit, self.requests = unit, list.numRequests
		return false
	end

	local batch = Core.batch
	if flashes or kept.flashed then
		kind:applyColor(unit)
		local mix = layered(batch.mixColorPacked)
		if mix ~= kept.mix then
			remix(body, kept.mix, mix)
			kept.mix = mix
		end
		kept.flashed = flashes
		Draw.reset()
	end
	local hurt = Mathf.clamp(unit:healthf()) < 1
	if hurt or kept.hurt then
		Draw.color(kind:cellColor(unit))
		recolor(body, known.cells, batch.colorPacked)
		kept.hurt = hurt
		Draw.reset()
	end

	local z = kind:bodyLayer(unit)
	if unit:isFlying() or kind.shadowElevation > 0 then
		Draw.z(shadowOf(z))
		kind:drawShadow(unit)
	end
	local x, y = unit.x, unit.y
	local lower, but = kept.under, 0
	if kept.shade > 0 and self.strides ~= nil and paint == nil then
		list:z(f32(z - F_002))
		if self.strides:again(list, unit) then
			but = kept.shade
		end
	end
	if but == 0 and lower ~= nil then
		local turn = underTurn(unit)
		for _, picture in lower do
			list:again(picture, x, y, turn)
		end
	elseif but == 0 then
		local from = list.numRequests + 1
		drawUnder(kind, unit, z)
		if under then
			kept.under = swap(list, from, x, y, underTurn(unit))
		end
	end
	putBody(kept, list, unit, z, but)
	if Vars.state.rules.lighting then
		-- From where the body is, as UnitType.draw has it.
		unit.x, unit.y = x + kept.swayX, y + kept.swayY
		kind:drawLight(unit)
		unit.x, unit.y = x, y
	end
	Draw.z(z)
	Draw.reset()
	return true
end

-- For Lasers.
Pictures.gather = gather

return Pictures
